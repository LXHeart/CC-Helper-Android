package com.cchelper.app

import java.io.InputStream
import java.io.InterruptedIOException
import java.nio.charset.CharacterCodingException
import java.util.concurrent.CountDownLatch
import java.util.concurrent.FutureTask
import java.util.concurrent.TimeUnit
import org.junit.Assert.*
import org.junit.Test

class BackupDocumentTest {
    @Test fun declaredAndActualByteLengthsAreCheckedBeforeReturningText() {
        val doc = BackupDocument(4) {}
        assertThrows(BackupDocument.TooLarge::class.java) { doc.read(5) { error("opened") } }
        assertEquals("中\n", doc.read(4) { "中\n".byteInputStream() })
        for (declared in listOf(-1L, 1L)) {
            assertThrows(BackupDocument.TooLarge::class.java) {
                doc.read(declared) { "中\n!".byteInputStream() }
            }
        }
        assertThrows(CharacterCodingException::class.java) {
            doc.read(-1) { byteArrayOf(-1).inputStream() }
        }
    }

    @Test fun cancelClosesBlockedProviderAndDiscardsLateBytes() {
        val started = CountDownLatch(1)
        val closed = CountDownLatch(1)
        val stop = CountDownLatch(1)
        val doc = BackupDocument { stop.countDown() }
        val input = object : InputStream() {
            override fun read(): Int = error("single byte")
            override fun read(bytes: ByteArray, offset: Int, size: Int): Int {
                started.countDown()
                check(closed.await(5, TimeUnit.SECONDS))
                bytes[offset] = 65
                return 1
            }
            override fun close() = closed.countDown()
        }
        val task = FutureTask {
            assertThrows(InterruptedIOException::class.java) { doc.read(-1) { input } }
        }
        Thread(task).start()
        assertTrue(started.await(2, TimeUnit.SECONDS))
        doc.cancel()
        assertTrue(stop.await(2, TimeUnit.SECONDS))
        task.get(2, TimeUnit.SECONDS)
    }
}
