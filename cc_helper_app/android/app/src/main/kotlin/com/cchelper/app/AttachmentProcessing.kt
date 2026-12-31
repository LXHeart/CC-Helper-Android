package com.cchelper.app

import java.io.File
import java.io.InputStream
import java.io.InterruptedIOException
import java.io.OutputStream
import java.util.concurrent.SynchronousQueue
import java.util.concurrent.ThreadPoolExecutor
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicBoolean

/** 每个请求独立计时。选择和处理共享时限，避免 Dart 已超时而原生仍繁忙。 */
internal class AttachmentProcessing(
    timeoutMs: Long,
    private val now: () -> Long,
    private val cancelProvider: () -> Unit,
) {
    private val deadline = now() + timeoutMs
    private val cancelled = AtomicBoolean()
    @Volatile private var reading: InputStream? = null
    val expired get() = now() >= deadline

    fun checkActive() {
        if (cancelled.get() || expired) throw InterruptedIOException("attachment cancelled")
    }

    /** 取消提供方和关闭管道都可能阻塞，主线程只标记撤销并交给后台。 */
    fun cancel() {
        if (!cancelled.compareAndSet(false, true)) return
        val input = reading
        cancellations.execute {
            runCatching { cancelProvider() }
            runCatching { input?.close() }
        }
    }

    fun execute(task: () -> Unit) = workers.execute(task)

    /** 返回 false 表示超过大小上限。阻塞读取返回后先检查再写，丢弃迟到的整块。 */
    fun copy(input: InputStream, sink: OutputStream, limit: Long): Boolean {
        reading = input
        try {
            val buffer = ByteArray(64 * 1024)
            var total = 0L
            while (true) {
                checkActive()
                val count = input.read(buffer)
                checkActive()
                if (count < 0) return true
                total += count
                if (total > limit) return false
                sink.write(buffer, 0, count)
            }
        } finally {
            reading = null
        }
    }

    companion object {
        // 正常仅一个在途请求。给无视取消的旧读取保留余量，耗尽时立即报错，不再排队。
        private fun pool(name: String) = ThreadPoolExecutor(
            0, 3, 30L, TimeUnit.SECONDS, SynchronousQueue(),
            { job -> Thread(job, name) },
        )
        private val workers = pool("cc-attachment-processing")
        private val cancellations = pool("cc-attachment-cancel").apply {
            rejectedExecutionHandler = ThreadPoolExecutor.DiscardPolicy()
        }
    }
}

/** 先登记再复制。取消、超限和解码失败都立即删源文件，删除失败则留给整批补扫。 */
internal inline fun <T> withAttachmentSource(
    sources: MutableList<File>,
    source: File,
    process: (File) -> T,
): T {
    sources.add(source)
    try {
        return process(source)
    } finally {
        if (source.delete() || !source.exists()) sources.remove(source)
    }
}
