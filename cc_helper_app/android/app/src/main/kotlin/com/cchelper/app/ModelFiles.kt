package com.cchelper.app

import java.io.File
import java.io.FileOutputStream
import java.net.HttpURLConnection
import java.security.MessageDigest
import java.util.concurrent.Executor
import java.util.concurrent.Executors
import java.util.concurrent.FutureTask
import java.util.concurrent.atomic.AtomicReference

internal data class Artifact(val name: String, val bytes: Long, val sha: String, val source: String)
internal class ModelFailure(val code: String): Exception()

internal enum class ModelState { MISSING, PENDING, INVALID, READY }

/** Keep metadata reads off the inference queue. Only short metadata changes take this monitor. */
internal class ModelFiles {
    private data class Verdict(val modified: Long, val valid: Boolean)
    private val checked = mutableMapOf<Artifact, Verdict>()

    // Adopt only the exact V16 cache directory. Normal SHA-256 verification still
    // runs before decoding and never trusts a successful rename as validation.
    @Synchronized fun migrateZipformer(cache: File, root: File, files: List<Artifact>) {
        val old = File(cache, "zipformer-zh-int8-2025-04-01")
        val dest = File(root, "zipformer")
        if (!old.isDirectory || dest.exists() || File(root, "zipformer.tmp").exists()) return
        if (old.list()?.toSet() != files.map { it.name }.toSet()) return
        if (old.canonicalFile != File(cache.canonicalFile, old.name)) return
        if (files.any { file ->
            val path = File(old, file.name)
            !path.isFile || path.length() != file.bytes || path.canonicalFile != File(old.canonicalFile, file.name)
        }) return
        old.renameTo(dest)
    }

    @Synchronized fun forget(files: List<Artifact>) = files.forEach { checked.remove(it) }

    // Only used after the already hashed and tested staging directory was atomically renamed.
    @Synchronized fun installed(dir: File, files: List<Artifact>) {
        for (file in files) checked[file] = Verdict(File(dir, file.name).lastModified(), true)
    }

    @Synchronized fun state(dir: File, files: List<Artifact>): ModelState {
        if (!dir.exists()) return ModelState.MISSING
        var state = ModelState.READY
        for (file in files) {
            val path = File(dir, file.name)
            if (!path.isFile || path.length() != file.bytes) return ModelState.INVALID
            val verdict = checked[file]
            if (verdict == null || verdict.modified != path.lastModified()) state = ModelState.PENDING
            else if (!verdict.valid) return ModelState.INVALID
        }
        return state
    }

    @Synchronized fun storage(root: File, bundles: Map<String, List<Artifact>>): Map<String, Long> {
        val info = mutableMapOf("free" to root.usableSpace)
        var used = 0L
        for (file in root.walkTopDown().filter { it.isFile }) {
            val size = file.length()
            used += size
            val parent = file.parentFile?.name ?: continue
            if (!parent.endsWith(".tmp")) continue
            val key = parent.removeSuffix(".tmp")
            val artifact = bundles[key]?.find { it.name == file.name } ?: continue
            val partial = "partial_$key"
            info[partial] = (info[partial] ?: 0L) + size.coerceAtMost(artifact.bytes)
        }
        for ((key, files) in bundles) {
            info[key] = files.sumOf { it.bytes }
            info.putIfAbsent("partial_$key", 0L)
        }
        info["used"] = used
        return info
    }

    @Synchronized fun status(root: File, bundles: Map<String, List<Artifact>>): Map<String, Boolean> {
        val result = mutableMapOf<String, Boolean>()
        for ((key, files) in bundles) {
            val state = state(File(root, key), files)
            result[key] = state == ModelState.READY
            if (state == ModelState.PENDING) result["pending_$key"] = true
            if (state == ModelState.INVALID) result["invalid_$key"] = true
        }
        result["legacy"] = listOf("qwen", "qwen.tmp").any { File(root, it).exists() }
        return result
    }

    fun verify(
        dir: File, files: List<Artifact>, progress: (Int) -> Unit = {}, active: () -> Unit
    ): ModelState {
        val state = state(dir, files)
        if (state != ModelState.PENDING) return state
        val pending = files.filter {
            val modified = File(dir, it.name).lastModified()
            synchronized(this) { checked[it] != Verdict(modified, true) }
        }
        val total = pending.sumOf { it.bytes }.coerceAtLeast(1)
        var bytes = 0L
        var last = -1
        val counter = Any()
        fun advance(n: Int) = synchronized(counter) {
            bytes += n
            val percent = (bytes * 100 / total).toInt().coerceAtMost(100)
            if (percent > last) {
                last = percent
                progress(percent)
            }
        }
        advance(0)
        fun checkFile(file: Artifact): Boolean {
            val path = File(dir, file.name)
            val modified = path.lastModified()
            val valid = matches(path, file, ::advance, active)
            active()
            if (modified != path.lastModified()) return false
            synchronized(this) { checked[file] = Verdict(modified, valid) }
            return valid
        }
        // Only overlap independent large weights. Never split an individual digest.
        val second = pending.drop(1).firstOrNull { it.bytes >= 64L * 1024 * 1024 }
        val other = second?.let { file -> FutureTask { checkFile(file) }.also(hashWorker::execute) }
        val otherValid: Boolean
        val valid = try {
            pending.all { it == second || checkFile(it) }
        } finally {
            // A cancelled request must drain the second reader before a replacement starts.
            otherValid = try { other?.get() ?: true } catch (e: java.util.concurrent.ExecutionException) {
                throw e.cause ?: e
            }
        }
        if (!valid || !otherValid) return ModelState.INVALID
        return state(dir, files)
    }

    private companion object {
        val hashWorker = Executors.newSingleThreadExecutor { r ->
            Thread(r, "cc-model-hash").apply { isDaemon = true }
        }
    }

    fun matches(
        path: File, file: Artifact, advance: (Int) -> Unit = {}, active: () -> Unit
    ): Boolean {
        val digest = MessageDigest.getInstance("SHA-256")
        path.inputStream().use { input ->
            val buffer = ByteArray(256 * 1024)
            while (true) {
                active()
                val n = input.read(buffer)
                if (n < 0) break
                digest.update(buffer, 0, n)
                advance(n)
            }
        }
        return digest.digest().joinToString("") { "%02x".format(it) } == file.sha
    }
}

/** The worker owns one connection at a time. Cancel detaches only the current one. */
internal class ModelTransfer(private val closer: Executor) {
    private val current = AtomicReference<HttpURLConnection?>()

    fun cancel() {
        val connection = current.getAndSet(null) ?: return
        closer.execute { runCatching { connection.disconnect() } }
    }

    fun receive(
        conn: HttpURLConnection, part: File, bytes: Long, active: () -> Unit, progress: () -> Unit
    ) {
        var total = part.length()
        current.set(conn)
        try {
            active()
            conn.connectTimeout = 15000
            conn.readTimeout = 20000
            conn.useCaches = false
            conn.setRequestProperty("Accept-Encoding", "identity")
            if (total > 0) conn.setRequestProperty("Range", "bytes=$total-")
            val code = conn.responseCode
            active()
            check(conn.url.protocol == "https")
            if (code == 429) throw ModelFailure("rateLimit")
            if (code == 200) total = 0
            else check(code == 206 && conn.getHeaderField("Content-Range") ==
                "bytes $total-${bytes - 1}/$bytes")
            conn.inputStream.buffered().use { input ->
                active()
                FileOutputStream(part, total > 0).use { output ->
                    val buffer = ByteArray(65536)
                    while (true) {
                        active()
                        val n = input.read(buffer)
                        active()
                        if (n < 0) break
                        total += n
                        if (total > bytes) throw ModelFailure("integrity")
                        output.write(buffer, 0, n)
                        if (total / 1048576 != (total-n) / 1048576) progress()
                    }
                    output.fd.sync()
                }
            }
        } finally {
            if (current.compareAndSet(conn, null)) conn.disconnect()
        }
        if (total < bytes) throw ModelFailure("download")
    }
}
