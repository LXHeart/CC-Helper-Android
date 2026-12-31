package com.cchelper.app

import java.io.File
import java.io.InputStreamReader
import java.io.Writer

/** 严格流式解码，移除 BOM 并统一成 UTF-8。无 BOM 的 UTF-8 通过检查后直接改名。
 * 返回 false 表示二进制文件。调用方登记并统一清理失败、中断时的源文件和产物。 */
internal fun prepareText(source: File, target: File, active: () -> Unit): Boolean {
    val reuse = source.inputStream().buffered().use { input ->
        input.mark(3)
        val a = input.read()
        val b = input.read()
        val charset = when {
            a == 0xff && b == 0xfe -> Charsets.UTF_16LE
            a == 0xfe && b == 0xff -> Charsets.UTF_16BE
            a == 0xef && b == 0xbb && input.read() == 0xbf -> Charsets.UTF_8
            else -> null
        }
        if (charset == null) input.reset()
        val reader = InputStreamReader(input, (charset ?: Charsets.UTF_8).newDecoder())
        val writer: Writer? = if (charset == null) null else target.bufferedWriter()
        writer.use {
            val block = CharArray(16384)
            var count = 0
            var controls = 0
            while (true) {
                active()
                val n = reader.read(block)
                if (n < 0) break
                for (i in 0 until n) {
                    when (val c = block[i]) {
                        '\u0000' -> return false
                        '\t', '\n', '\r', '\u000c' -> Unit
                        else -> if (c.isISOControl()) controls++
                    }
                }
                count += n
                it?.write(block, 0, n)
            }
            if (controls * 10 > count) return false
        }
        charset == null
    }
    active()
    if (reuse) check(source.renameTo(target))
    return true
}
