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
import java.util.concurrent.atomic.AtomicBoolean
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

/** Only the pinned VL text model, on the same serial queue as foreground inference and file changes. */
internal class LocalReview(
    private val worker: Executor,
    private val main: Handler,
    private val generation: AtomicLong,
    private val files: List<Artifact>
) {
    private val models = ModelFiles()
    private var sequence = 0L
    private var active: Runnable? = null

    fun cancel() { active?.run() }

    fun start(context: Context, prompt: String, limit: Int, result: MethodChannel.Result): Runnable {
        if (active != null || limit !in 1..256 || prompt.isBlank() || prompt.contains("<|") ||
            prompt.toByteArray().size > 3072) {
            result.error("unavailable", null, null)
            return Runnable {}
        }
        val id = generation.get()
        val ticket = ++sequence
        val cancelled = AtomicBoolean()
        val stop = Runnable {
            if (cancelled.compareAndSet(false, true) && LocalNative.ready) ReviewNative.cancel(ticket)
        }
        active = stop
        main.postDelayed(stop, 40000)
        worker.execute {
            var attempted = false
            var answer: String? = null
            fun checkActive() {
                val power = context.getSystemService(PowerManager::class.java)
                check(!cancelled.get() && generation.get() == id && !power.isPowerSaveMode)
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
                    input.toByteArray(), limit, id, ticket)?.decodeToString(throwOnInvalidSequence = true)
            } catch (_: Throwable) {
                // Errors returned to Flutter never include paths, personal data or prompts.
            } finally {
                if (attempted) LocalNative.release()
                main.post {
                    main.removeCallbacks(stop)
                    active = null
                    if (!attempted) result.error("unavailable", null, null)
                    else if (answer == null || cancelled.get() || id != generation.get()) result.error("failed", null, null)
                    else result.success(answer)
                }
            }
        }
        return stop
    }
}
