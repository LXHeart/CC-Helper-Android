package com.cchelper.app

import java.io.File
import java.nio.charset.CharacterCodingException
import java.security.MessageDigest
import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder

class AttachmentTextTest {
    @get:Rule val temp = TemporaryFolder()

    @Test fun streamingKeepsAllCharactersNearTwentyMiB() {
        val runtime = Runtime.getRuntime()
        fun used() = runtime.totalMemory() - runtime.freeMemory()
        val text = "中文abc🙂\n".repeat(1023)
        val expectedChunk = text.toByteArray()
        for (charset in listOf(Charsets.UTF_8, Charsets.UTF_16LE, Charsets.UTF_16BE)) {
            val source = temp.newFile()
            val target = File(temp.root, charset.name())
            val chunk = text.toByteArray(charset)
            val expected = MessageDigest.getInstance("SHA-256")
            source.outputStream().buffered().use { out ->
                if (charset != Charsets.UTF_8) out.write("\uFEFF".toByteArray(charset))
                repeat(19 * 1024 * 1024 / chunk.size) {
                    out.write(chunk)
                    expected.update(expectedChunk)
                }
            }
            val baseline = used()
            var peak = baseline
            var checks = 0
            assertTrue(prepareText(source, target) {
                checks++
                peak = maxOf(peak, used())
            })
            println("CC-0135 $charset JVM heap sample peak=$peak delta=${peak - baseline} bytes checks=$checks")
            assertTrue(checks > 500)
            assertEquals(charset != Charsets.UTF_8, source.exists())
            val actual = MessageDigest.getInstance("SHA-256")
            target.inputStream().use { input ->
                val bytes = ByteArray(32768)
                while (true) {
                    val count = input.read(bytes)
                    if (count == -1) break
                    actual.update(bytes, 0, count)
                }
            }
            assertArrayEquals(expected.digest(), actual.digest())
        }
    }

    @Test fun stripsBomAndRejectsBinaryMalformedAndCancelledInput() {
        val source = temp.newFile()
        val target = temp.newFile()
        source.writeText("\uFEFF中文")
        assertTrue(prepareText(source, target) {})
        assertEquals("中文", target.readText())
        source.writeText("ab\u0000")
        assertFalse(prepareText(source, target) {})
        source.writeBytes(byteArrayOf(0xc2.toByte()))
        assertThrows(CharacterCodingException::class.java) { prepareText(source, target) {} }
        source.writeText("valid")
        assertThrows(IllegalStateException::class.java) { prepareText(source, target) { error("stop") } }
        assertTrue(source.isFile)
    }
}
