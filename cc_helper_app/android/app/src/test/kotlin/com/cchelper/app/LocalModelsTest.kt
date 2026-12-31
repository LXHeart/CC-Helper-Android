package com.cchelper.app

import java.io.File
import java.io.IOException
import java.io.InputStream
import java.net.HttpURLConnection
import java.net.URL
import java.io.RandomAccessFile
import java.security.MessageDigest
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.CountDownLatch
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder

class LocalModelsTest {
    @Test fun cancelledPolishOnlyInterruptsItsOwnActiveInference() {
        val stopped = mutableListOf<Long>()
        val active = ShortGeneration { stopped.add(it) }
        val current = active.begin()
        val queued = ShortGeneration { stopped.add(it) }
        queued.cancel()
        assertTrue(queued.cancelled)
        assertTrue(runCatching { queued.begin() }.exceptionOrNull() is ModelFailure)
        assertTrue(stopped.isEmpty())
        active.cancel()
        active.cancel()
        assertEquals(listOf(current), stopped)
        val next = ShortGeneration { stopped.add(it) }
        assertTrue(next.begin() > current)
        assertFalse(next.cancelled)
    }

    @get:Rule val temp = TemporaryFolder()
    private val files = listOf(Artifact("model", 3,
        "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad", ""))

    @Test fun oldZipformerCacheNeedsValidationAndCannotReplaceAnInstall() {
        val cache = temp.newFolder()
        val root = temp.newFolder()
        val old = File(cache, "zipformer-zh-int8-2025-04-01").apply { mkdir() }
        val dest = File(root, "zipformer")
        val models = ModelFiles()
        File(old, "model").writeText("bad")
        models.migrateZipformer(cache, root, files)
        assertEquals(ModelState.PENDING, models.state(dest, files))
        assertEquals(ModelState.INVALID, models.verify(dest, files) {})
        old.mkdir()
        File(old, "model").writeText("abc")
        models.migrateZipformer(cache, root, files)
        assertEquals("bad", File(dest, "model").readText())
    }

    @Test fun manualRecheckIgnoresCachedVerdictWithUnchangedTimestamp() {
        val models = ModelFiles()
        val dir = temp.newFolder()
        val model = File(dir, "model")
        model.writeText("abc")
        assertTrue(models.matches(model, files.single()) {})
        models.installed(dir, files)
        assertEquals(ModelState.READY, models.state(dir, files))
        val before = model.lastModified()
        model.writeText("bad")
        assertTrue(model.setLastModified(before))
        models.forget(files)
        assertEquals(ModelState.INVALID, models.verify(dir, files) {})
    }

    @Test fun metadataIsReadableDuringHashAndReflectsPublishedChanges() {
        val models = ModelFiles()
        val root = temp.newFolder()
        val dir = File(root, "a").apply { mkdir() }
        File(dir, "model").writeText("abc")
        val partial = File(root, "b.tmp").apply { mkdir() }
        File(partial, "model").writeText("a")
        val bundles = mapOf("a" to files, "b" to listOf(files.single().copy(source = "b")))
        val entered = CountDownLatch(1)
        val release = CountDownLatch(1)
        val worker = Executors.newSingleThreadExecutor()
        try {
            val job = worker.submit<ModelState> {
                models.verify(dir, files) {
                    entered.countDown()
                    check(release.await(5, TimeUnit.SECONDS))
                }
            }
            assertTrue(entered.await(2, TimeUnit.SECONDS))
            val start = System.nanoTime()
            val status = models.status(root, bundles)
            val storage = models.storage(root, bundles)
            println("CC-0138 snapshot us=" + (System.nanoTime() - start) / 1000)
            assertFalse(job.isDone)
            assertEquals(true, status["pending_a"])
            assertEquals(false, status["b"])
            assertEquals(1L, storage["partial_b"])
            assertEquals(4L, storage["used"])
            release.countDown()
            assertEquals(ModelState.READY, job.get(2, TimeUnit.SECONDS))
            assertEquals(true, models.status(root, bundles)["a"])
            dir.deleteRecursively()
            assertEquals(false, models.status(root, bundles)["a"])
            assertEquals(1L, models.storage(root, bundles)["used"])
        } finally {
            release.countDown()
            worker.shutdownNow()
        }
    }

    @Test fun coldCheckUsesTwoReadersAndHotCheckSkipsValidatedWeights() {
        val models = ModelFiles()
        val dir = temp.newFolder()
        val digest = MessageDigest.getInstance("SHA-256")
        val block = ByteArray(1024 * 1024)
        repeat(64) { digest.update(block) }
        val sha = digest.digest().joinToString("") { "%02x".format(it) }
        val weights = listOf("model", "proj").map {
            val file = File(dir, it)
            RandomAccessFile(file, "rw").use { f -> f.setLength(64L * 1024 * 1024) }
            Artifact(it, file.length(), sha, "")
        }
        val threads = ConcurrentHashMap.newKeySet<Thread>()
        val progress = mutableListOf<Int>()
        fun firstReply(cold: Boolean): String? {
            val start = System.nanoTime()
            val state = models.verify(dir, weights, { progress.add(it) }) { threads.add(Thread.currentThread()) }
            val verified = System.nanoTime()
            if (state != ModelState.READY) return null
            val token = "字"
            println("CC-0137 cold=$cold verifyUs=${(verified-start)/1000} mockTokenUs=${(System.nanoTime()-start)/1000}")
            return token
        }
        assertEquals("字", firstReply(true))
        assertEquals(2, threads.size)
        assertEquals(0, progress.first())
        assertEquals(100, progress.last())
        assertTrue(progress.zipWithNext().all { (a, b) -> a < b })
        progress.clear()
        assertEquals("字", firstReply(false))
        assertTrue(progress.isEmpty())
        models.forget(weights)
        RandomAccessFile(File(dir, "proj"), "rw").use { it.write(42) }
        assertNull(firstReply(true))
    }

    @Test fun equalSizeCorruptionRequiresRepairBeforeUse() {
        val models = ModelFiles()
        val dir = temp.newFolder()
        val model = File(dir, "model")
        model.writeText("abc")
        assertEquals(ModelState.PENDING, models.state(dir, files))
        assertEquals(ModelState.READY, models.verify(dir, files) {})
        val before = model.lastModified()
        model.writeText("bad")
        assertTrue(model.setLastModified(before + 2000))
        assertEquals(ModelState.PENDING, models.state(dir, files))
        assertEquals(ModelState.INVALID, models.verify(dir, files) {})
        assertEquals(ModelState.INVALID, models.state(dir, files))
        models.forget(files)
        model.writeText("abc")
        assertEquals(ModelState.READY, models.verify(dir, files) {})
        assertEquals(ModelState.READY, models.state(dir, files))
    }

    private class Connection(val stream: InputStream, val code: Int) :
        HttpURLConnection(URL("https://example.invalid/model")) {
        val disconnected = CountDownLatch(1)
        override fun connect() {}
        override fun usingProxy() = false
        override fun getInputStream() = stream
        override fun getResponseCode() = code
        override fun getHeaderField(name: String) = if (name == "Content-Range") "bytes 2-2/3" else null
        override fun disconnect() = disconnected.countDown()
    }

    @Test fun rateLimitLeavesDownloadedBytesForRetry() {
        val part = temp.newFile().apply { writeText("ab") }
        val transfer = ModelTransfer { it.run() }
        val error = assertThrows(ModelFailure::class.java) {
            transfer.receive(Connection("slow down".byteInputStream(), 429), part, 3, {}, {})
        }
        assertEquals("rateLimit", error.code)
        assertEquals("ab", part.readText())
        transfer.receive(Connection("c".byteInputStream(), 206), part, 3, {}, {})
        assertTrue(ModelFiles().matches(part, files.single()) {})
    }

    @Test fun cancellationInterruptsBlockedReadAndPreservesResumeRange() {
        val part = temp.newFile()
        val waiting = CountDownLatch(1)
        lateinit var first: Connection
        first = Connection(object: InputStream() {
            var sent = false
            override fun read(): Int = error("unexpected single byte read")
            override fun read(buffer: ByteArray, off: Int, len: Int): Int {
                if (!sent) {
                    sent = true
                    "ab".toByteArray().copyInto(buffer, off)
                    return 2
                }
                waiting.countDown()
                check(first.disconnected.await(5, TimeUnit.SECONDS))
                throw IOException("closed")
            }
        }, 200)
        val executor = Executors.newFixedThreadPool(2)
        val transfer = ModelTransfer(executor)
        try {
            val task = executor.submit {
                assertThrows(IOException::class.java) { transfer.receive(first, part, 3, {}, {}) }
            }
            assertTrue(waiting.await(2, TimeUnit.SECONDS))
            transfer.cancel()
            task.get(2, TimeUnit.SECONDS)
            assertEquals("ab", part.readText())
            val next = Connection("c".byteInputStream(), 206)
            transfer.receive(next, part, 3, {}, {})
            assertEquals("bytes=2-", next.getRequestProperty("Range"))
            assertTrue(ModelFiles().matches(part, files.single()) {})
        } finally {
            executor.shutdownNow()
        }
    }
}
