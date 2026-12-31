package com.cchelper.app

import java.io.FilterInputStream
import java.io.IOException
import java.io.InputStream
import java.io.InputStreamReader
import java.io.InterruptedIOException

/** SAF 文件长度可能未知。以实际读取的字节为准，保留严格 UTF-8 校验。 */
internal class BackupDocument(
    private val limit: Long = 64L * 1024 * 1024,
    private val stopProvider: () -> Unit,
) {
    class TooLarge : IOException()
    @Volatile private var cancelled = false
    @Volatile private var current: InputStream? = null

    fun cancel() {
        cancelled = true
        val stream = current
        Thread({
            runCatching { stream?.close() }
            runCatching { stopProvider() }
        }, "cc-helper-saf-cancel").start()
    }

    private fun checkActive() {
        if (cancelled) throw InterruptedIOException()
    }

    fun read(length: Long, open: () -> InputStream): String {
        checkActive()
        if (length > limit) throw TooLarge()
        val input = object : FilterInputStream(open()) {
            var remaining = limit
            override fun read(bytes: ByteArray, offset: Int, size: Int): Int {
                checkActive()
                val count = super.read(bytes, offset, minOf(size.toLong(), remaining + 1).toInt())
                checkActive()
                if (count > remaining) throw TooLarge()
                if (count > 0) remaining -= count
                return count
            }
        }
        current = input
        try {
            return InputStreamReader(input, Charsets.UTF_8.newDecoder()).use { reader ->
                val buffer = CharArray(16384)
                val out = StringBuilder()
                while (true) {
                    val count = reader.read(buffer)
                    checkActive()
                    if (count < 0) break
                    out.append(buffer, 0, count)
                }
                out.toString()
            }
        } finally {
            current = null
        }
    }
}
