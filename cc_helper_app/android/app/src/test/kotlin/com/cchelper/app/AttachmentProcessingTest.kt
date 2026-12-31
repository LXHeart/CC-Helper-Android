package com.cchelper.app

import java.io.ByteArrayOutputStream
import java.io.File
import java.io.InputStream
import java.io.InterruptedIOException
import java.util.concurrent.CountDownLatch
import java.util.concurrent.FutureTask
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicLong
import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder

class AttachmentProcessingTest {
    @get:Rule val folder = TemporaryFolder()

    @Test fun failedSourceIsGoneBeforeNextItemAndSuccessKeepsOnlyTheOutput() {
        val sources = mutableListOf<File>()
        val failed = folder.newFile()
        val next = folder.newFile()
        val output = folder.newFile()
        val work = AttachmentProcessing(100, { 0L }) {}
        val copied = withAttachmentSource(sources, failed) { file ->
            file.outputStream().use { work.copy("oversize".byteInputStream(), it, 2) }
        }
        assertFalse(copied)
        withAttachmentSource(sources, next) { file ->
            assertFalse(failed.exists())
            assertEquals(listOf(file), sources)
            file.writeText("kept")
            file.copyTo(output, overwrite = true)
        }
        assertFalse(next.exists())
        assertTrue(sources.isEmpty())
        assertEquals("kept", output.readText())
    }

    @Test fun interruptedItemCleansUpButFailedDeletionIsRetriedByBatch() {
        val sources = mutableListOf<File>()
        val temporary = folder.newFile()
        assertThrows(InterruptedIOException::class.java) {
            withAttachmentSource(sources, temporary) { throw InterruptedIOException() }
        }
        assertFalse(temporary.exists())
        val busy = folder.newFolder()
        val child = File(busy, "child").apply { writeText("busy") }
        withAttachmentSource(sources, busy) {}
        assertEquals(listOf(busy), sources)
        child.delete()
        sources.forEach { assertTrue(it.delete()) }
    }

    @Test fun timeoutStopsLateWritesAndRetryDoesNotWaitForTheOldProvider() {
        val now = AtomicLong(0)
        val cancelled = CountDownLatch(1)
        val old = AttachmentProcessing(100, now::get, cancelled::countDown)
        val reading = CountDownLatch(1)
        val release = CountDownLatch(1)
        val closed = CountDownLatch(1)
        val source = object : InputStream() {
            var first = true
            override fun read(): Int = error("unexpected single byte read")
            override fun read(buffer: ByteArray, off: Int, len: Int): Int {
                if (first) {
                    first = false
                } else {
                    reading.countDown()
                    check(release.await(5, TimeUnit.SECONDS))
                }
                buffer[off] = 42
                return 1
            }
            override fun close() = closed.countDown()
        }
        val sink = ByteArrayOutputStream()
        val task = FutureTask {
            assertThrows(InterruptedIOException::class.java) { old.copy(source, sink, 10) }
        }
        old.execute { task.run() }
        try {
            assertTrue(reading.await(2, TimeUnit.SECONDS))
            now.set(100)
            assertTrue(old.expired)
            old.cancel()
            assertTrue(cancelled.await(1, TimeUnit.SECONDS))
            assertTrue(closed.await(1, TimeUnit.SECONDS))

            val next = AttachmentProcessing(100, now::get) {}
            val retry = FutureTask {
                val out = ByteArrayOutputStream()
                assertTrue(next.copy("abc".byteInputStream(), out, 3))
                out.toString()
            }
            next.execute { retry.run() }
            assertEquals("abc", retry.get(1, TimeUnit.SECONDS))
        } finally {
            release.countDown()
        }
        task.get(1, TimeUnit.SECONDS)
        assertArrayEquals(byteArrayOf(42), sink.toByteArray())
    }

    @Test fun pageClosedMidReadDropsThatChunkImmediately() {
        val work = AttachmentProcessing(100, { 0L }) {}
        val source = object : InputStream() {
            override fun read(): Int = error("unexpected single byte read")
            override fun read(buffer: ByteArray, off: Int, len: Int): Int {
                work.cancel()
                return 1
            }
        }
        val sink = ByteArrayOutputStream()
        assertThrows(InterruptedIOException::class.java) { work.copy(source, sink, 10) }
        assertEquals(0, sink.size())
    }

    @Test fun deadlineIsCheckedEvenBeforeTheMainThreadTimerRuns() {
        var now = 0L
        val work = AttachmentProcessing(100, { now }) {}
        now = 100
        val sink = ByteArrayOutputStream()
        assertThrows(InterruptedIOException::class.java) { work.copy("a".byteInputStream(), sink, 1) }
        assertEquals(0, sink.size())
    }

    @Test fun sourceLimitIsAppliedBeforeWritingEachChunk() {
        val work = AttachmentProcessing(100, { 0L }) {}
        val sink = ByteArrayOutputStream()
        assertFalse(work.copy("abc".byteInputStream(), sink, 2))
        assertEquals(0, sink.size())
    }
}
