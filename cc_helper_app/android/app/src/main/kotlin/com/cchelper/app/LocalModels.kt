package com.cchelper.app

import android.content.Context
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.net.URL
import java.security.MessageDigest
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicLong
import javax.net.ssl.HttpsURLConnection

internal object LocalNative {
    val ready = try {
        System.loadLibrary("cc_local")
        true
    } catch (_: LinkageError) { false }

    external fun cancel(id: Long)
    external fun release()
    external fun workers(count: Int)
    external fun embed(path: String, ids: IntArray): FloatArray?
    external fun plan(path: String, prompt: ByteArray, grammar: String, id: Long): String?
}

private data class Artifact(val name: String, val bytes: Long, val sha: String, val source: String)
private const val BGE = "lyf219/bge-small-zh-v1.5-onnx/resolve/master/"
private val bundles = mapOf(
    "bge" to listOf(
        Artifact("bge.onnx", 94835369, "e256a606233996478f0eb6c99c9814e3797043d4a5563b4646b10929546196e5",
            BGE + "bge-small-zh-v1.5.onnx"),
        Artifact("vocab.txt", 109540, "45bbac6b341c319adc98a532532882e91a9cefc0329aa57bac9ae761c27b291c",
            BGE + "vocab.txt")
    ),
    "qwen" to listOf(Artifact("qwen.gguf", 639446688,
        "9465e63a22add5354d9bb4b99e90117043c7124007664907259bd16d043bb031",
        "Qwen/Qwen3-0.6B-GGUF/resolve/master/Qwen3-0.6B-Q8_0.gguf"))
)

private class ModelFailure(val code: String): Exception()

/** Only pinned data files can enter the private directory. No user text in downloads or errors. */
internal class LocalModels(private val context: Context, messenger: BinaryMessenger) {
    companion object {
        private val worker = Executors.newSingleThreadExecutor()
        private val generation = AtomicLong()
        private val main = Handler(Looper.getMainLooper())
        @Volatile private var loaded = false
    }

    private val channel = MethodChannel(messenger, "cc/local_models")
    private val root = File(context.noBackupFilesDir, "local-v1")
    // Worker only. A new process, replacement or change of model file forces revalidation.
    private val verified = mutableMapOf<Artifact, Long>()
    // Synthetic benchmark builds only. Never alter the download catalog or user preferences.
    private var benchmark: Map<String, Artifact> = emptyMap()
    private var benchmarkThreads: Int? = null
    private val idle = Runnable { cancel() }
    private var closed = false

    init { channel.setMethodCallHandler(::handle) }

    fun close() {
        closed = true
        channel.setMethodCallHandler(null)
        cancel()
    }

    fun cancel(release: Boolean = true) {
        main.removeCallbacks(idle)
        val id = generation.incrementAndGet()
        if (loaded) {
            LocalNative.cancel(id)
            if (release) worker.execute { LocalNative.release() }
            else main.postDelayed(idle, 30000)
        }
    }

    private fun checkActive(id: Long) {
        if (id != generation.get()) throw ModelFailure("cancelled")
        if (Build.VERSION.SDK_INT >= 29 &&
            context.getSystemService(PowerManager::class.java).currentThermalStatus >= PowerManager.THERMAL_STATUS_SEVERE)
            throw ModelFailure("hot")
    }

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        if (call.method == "cancel" || call.method == "release") {
            cancel(release = call.method == "release")
            result.success(null)
            return
        }
        main.removeCallbacks(idle)
        val id = generation.get()
        worker.execute {
            try {
                if (!LocalNative.ready) throw ModelFailure("abi")
                loaded = true
                if (id != generation.get()) throw ModelFailure("cancelled")
                LocalNative.cancel(id)
                val answer = run(call, id)
                main.post {
                    if (!closed) {
                        if (id != generation.get()) result.error("cancelled", null, null)
                        else result.success(answer)
                        if (id == generation.get()) {
                            main.removeCallbacks(idle)
                            main.postDelayed(idle, 30000)
                        }
                    }
                }
            } catch (e: Throwable) {
                val stale = id != generation.get()
                if (loaded && !stale) LocalNative.release()
                val code = if (stale) "cancelled" else (e as? ModelFailure)?.code
                    ?: if (call.method == "install") "download" else "runtime"
                main.post { if (!closed) result.error(code, null, null) }
            }
        }
    }

    private fun run(call: MethodCall, id: Long): Any? {
        root.mkdirs()
        if (call.method == "benchmark") {
            require(context.packageName == "com.cchelper.app.localbench")
            val threads = requireNotNull(call.argument<Int>("threads"))
            require(threads in listOf(1, 2, 4))
            checkActive(id)
            val artifact = when(call.argument<String>("variant")) {
                "int8" -> "bge" to Artifact("int8.onnx", 23994678,
                    "2c95684623dacdbee15b99fc7e0c04c28758623eb998f621af69325410b4228c", "")
                "q4" -> "qwen" to Artifact("q4.gguf",396704416,
                    "1f06f85468d17be76c1212d612c15f9d7d70f54fc553839458d5a8f5ccd4c8fd", "")
                "q5" -> "qwen" to Artifact("q5.gguf",444414624,
                    "7a8b30315d6f281a297dc643ea3ccbb2badcfd600d4052dc83a8a9a6c26133d5", "")
                "default" -> null
                else -> throw ModelFailure("unsupported")
            }
            LocalNative.release()
            benchmarkThreads = threads
            benchmark = if (artifact == null) emptyMap() else mapOf(artifact)
            return null
        }
        if (call.method == "status") {
            return bundles.mapValues { (key, files) ->
                File(root, "$key.tmp").deleteRecursively()
                files.all { File(File(root, key), it.name).length() == it.bytes }
            }
        }
        val key = requireNotNull(call.argument<String>("key"))
        val defaults = bundles.getValue(key)
        val files = benchmark[key]?.let { listOf(it) + defaults.drop(1) } ?: defaults
        require(benchmark.isEmpty() || call.method in listOf("vocab","embed","plan"))
        val dir = File(root, key)
        val path = File(dir, files.first().name).absolutePath
        if (call.method == "delete") {
            LocalNative.release()
            files.forEach { verified.remove(it) }
            if (!dir.deleteRecursively() || !File(root, "$key.tmp").deleteRecursively()) throw ModelFailure("delete")
            return null
        }
        checkActive(id)
        if (call.method == "install") {
            if (dir.exists()) {
                if (files.all { File(dir, it.name).length() == it.bytes }) throw ModelFailure("exists")
                LocalNative.release()
                if (!dir.deleteRecursively()) throw ModelFailure("delete")
            }
            files.forEach { verified.remove(it) }
            if (root.usableSpace < files.sumOf { it.bytes } + 64L * 1024 * 1024) throw ModelFailure("space")
            val stage = File(root, "$key.tmp")
            stage.deleteRecursively()
            check(stage.mkdir())
            LocalNative.release()
            try {
                for (file in files) download(file, stage, id)
                val test = File(stage, files.first().name).absolutePath
                checkActive(id)
                if (key == "bge") {
                    check(LocalNative.embed(test, intArrayOf(101, 2769, 102))?.size == 512)
                    check(File(stage, "vocab.txt").readLines()[101] == "[CLS]")
                } else {
                    check(LocalNative.plan(test, "test".toByteArray(), "root ::= \"ok\"", id) == "ok")
                }
                checkActive(id)
                check(stage.renameTo(dir))
                for (file in files) verified[file] = File(dir, file.name).lastModified()
            } finally {
                LocalNative.release()
                stage.deleteRecursively()
            }
            return null
        }
        if (!files.all { File(dir, it.name).length() == it.bytes }) throw ModelFailure("missing")
        for (file in files) {
            val current = File(dir, file.name)
            val modified = current.lastModified()
            if (verified[file] == modified) continue
            LocalNative.release()
            val digest = MessageDigest.getInstance("SHA-256")
            current.inputStream().use { input ->
                val buffer = ByteArray(256 * 1024)
                while (true) {
                    checkActive(id)
                    val count = input.read(buffer)
                    if (count < 0) break
                    digest.update(buffer, 0, count)
                }
            }
            if (digest.hex() != file.sha || modified != current.lastModified())
                throw ModelFailure("integrity")
            verified[file] = modified
        }
        checkActive(id)
        if (call.method == "embed" || call.method == "plan") {
            LocalNative.workers(benchmarkThreads ?: workerCount(call.method))
        }
        return when (call.method) {
            "vocab" -> { require(key == "bge"); File(dir, "vocab.txt").readLines() }
            "embed" -> {
                require(key == "bge")
                val ids = requireNotNull(call.argument<IntArray>("ids"))
                require(ids.size in 2..512 && ids.all { it in 0..21127 })
                LocalNative.embed(path, ids) ?: throw ModelFailure("runtime")
            }
            "plan" -> {
                require(key == "qwen")
                val prompt = requireNotNull(call.argument<String>("prompt")).toByteArray()
                val grammar = requireNotNull(call.argument<String>("grammar"))
                require(prompt.size < 4096 && grammar.matches(Regex("root ::= [a-z. \"|_]+")))
                LocalNative.plan(path, prompt, grammar, id) ?: throw ModelFailure("runtime")
            }
            else -> throw ModelFailure("unknown")
        }
    }

    // Keep unmeasured devices on the original two-thread configuration.
    private fun workerCount(method: String): Int {
        val power = context.getSystemService(PowerManager::class.java)
        if (power.isPowerSaveMode || (Build.VERSION.SDK_INT >= 29 &&
                power.currentThermalStatus >= PowerManager.THERMAL_STATUS_MODERATE)) return 1
        return if (method == "plan" && Build.MODEL == "M2007J1SC" && Build.DEVICE == "cas" &&
                Build.VERSION.SDK_INT >= 29 && power.currentThermalStatus == PowerManager.THERMAL_STATUS_NONE) 4
            else 2
    }

    private fun MessageDigest.hex() = digest().joinToString("") { "%02x".format(it) }

    private fun download(file: Artifact, stage: File, id: Long) {
        val connectivity = context.getSystemService(ConnectivityManager::class.java)
        fun wifi() {
            checkActive(id)
            if (connectivity.getNetworkCapabilities(connectivity.activeNetwork)
                    ?.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) != true) throw ModelFailure("wifi")
        }
        wifi()
        val digest = MessageDigest.getInstance("SHA-256")
        val conn = URL("https://modelscope.cn/models/" + file.source).openConnection() as HttpsURLConnection
        conn.connectTimeout = 15000
        conn.readTimeout = 20000
        conn.useCaches = false
        conn.setRequestProperty("Accept-Encoding", "identity")
        try {
            check(conn.responseCode == 200 && conn.url.protocol == "https")
            var total = 0L
            conn.inputStream.buffered().use { input ->
                File(stage, file.name).outputStream().use { output ->
                    val buffer = ByteArray(65536)
                    while (true) {
                        if (id != generation.get()) throw ModelFailure("cancelled")
                        val n = input.read(buffer)
                        if (n < 0) break
                        if (total / 1048576 != (total+n) / 1048576) wifi()
                        total += n
                        if (total > file.bytes) throw ModelFailure("integrity")
                        digest.update(buffer, 0, n)
                        output.write(buffer, 0, n)
                    }
                    output.fd.sync()
                }
            }
            if (total != file.bytes || digest.hex() != file.sha)
                throw ModelFailure("integrity")
        } finally { conn.disconnect() }
    }
}
