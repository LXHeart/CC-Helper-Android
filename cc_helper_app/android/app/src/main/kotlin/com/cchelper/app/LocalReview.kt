package com.cchelper.app

import android.app.Application
import android.content.Context
import android.os.Build
import android.os.Handler
import android.os.PowerManager
import com.cchelper.outreach.OutreachPlugin
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executor
import java.util.concurrent.atomic.AtomicLong

/** WorkManager starts its own engine, often before MainActivity exists. */
class ReviewApplication : Application(), OutreachPlugin.Reviewer {
    override fun review(prompt: String, limit: Int, result: MethodChannel.Result): Runnable =
        LocalModels.review.start(this, prompt, limit, result)
}

internal object ReviewNative {
    external fun run(path: String, prompt: ByteArray, limit: Int, generation: Long, ticket: Long): ByteArray?
    external fun cancel(ticket: Long)
}

/** 短文本生成共用原生取消序号。只给已出队的任务分号，取消排队任务不会误停当前推理。 */
internal class ShortGeneration(private val interrupt: (Long) -> Unit = ReviewNative::cancel) {
    private companion object { val sequence = AtomicLong() }
    private val ticket = AtomicLong()
    val cancelled get() = ticket.get() < 0

    fun cancel() {
        val running = ticket.getAndSet(-1)
        if (running > 0) interrupt(running)
    }

    fun begin(): Long {
        val next = sequence.incrementAndGet()
        if (!ticket.compareAndSet(0, next)) throw ModelFailure("cancelled")
        return next
    }
}

/** Only the pinned VL text model, on the same serial queue as foreground inference and file changes. */
internal class LocalReview(
    private val worker: Executor,
    private val main: Handler,
    private val generation: AtomicLong,
    private val files: List<Artifact>
) {
    private val models = ModelFiles()
    private var active: Runnable? = null

    fun cancel() { active?.run() }

    fun start(context: Context, prompt: String, limit: Int, result: MethodChannel.Result): Runnable {
        if (active != null || limit !in 1..256 || prompt.isBlank() || prompt.contains("<|") ||
            prompt.toByteArray().size > 3072) {
            result.error("unavailable", null, null)
            return Runnable {}
        }
        val id = generation.get()
        val job = ShortGeneration()
        val stop = Runnable { job.cancel() }
        active = stop
        main.postDelayed(stop, 40000)
        worker.execute {
            var attempted = false
            var answer: String? = null
            fun checkActive() {
                val power = context.getSystemService(PowerManager::class.java)
                check(!job.cancelled && generation.get() == id && !power.isPowerSaveMode)
                if (Build.VERSION.SDK_INT >= 29) check(power.currentThermalStatus < PowerManager.THERMAL_STATUS_SEVERE)
            }
            try {
                checkActive()
                check(LocalNative.ready)
                val dir = File(context.noBackupFilesDir, "local-v1/vl")
                check(models.verify(dir, files, active = ::checkActive) == ModelState.READY)
                checkActive()
                LocalNative.cancel(id)
                LocalNative.release()
                LocalNative.workers(1)
                val input = "<|im_start|>user\n$prompt<|im_end|>\n<|im_start|>assistant\n<think>\n\n</think>\n\n"
                attempted = true
                answer = ReviewNative.run(File(dir, files.first().name).absolutePath,
                    input.toByteArray(), limit, id, job.begin())?.decodeToString(throwOnInvalidSequence = true)
            } catch (_: Throwable) {
                // Errors returned to Flutter never include paths, personal data or prompts.
            } finally {
                if (attempted) LocalNative.release()
                main.post {
                    main.removeCallbacks(stop)
                    active = null
                    if (!attempted) result.error("unavailable", null, null)
                    else if (answer == null || job.cancelled || id != generation.get()) result.error("failed", null, null)
                    else result.success(answer)
                }
            }
        }
        return stop
    }
}
