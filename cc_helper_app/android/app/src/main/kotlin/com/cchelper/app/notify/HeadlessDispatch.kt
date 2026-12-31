package com.cchelper.app.notify

import java.util.concurrent.atomic.AtomicBoolean

/** 一次广播只有一个截止时间，独立的计时线程也能在主线程构建引擎时结束广播。 */
internal class HeadlessDispatch(
    private val deadline: Long,
    private val now: () -> Long,
    private val schedule: (Long, () -> Unit) -> (() -> Unit),
    private val onError: (Exception) -> Unit,
    private val onDone: () -> Unit,
) {
    private val finished = AtomicBoolean()
    @Volatile private var cancelTimer: (() -> Unit)? = null

    fun start(initialize: () -> Unit) = guarded {
        val cancel = schedule((deadline - now()).coerceAtLeast(0), ::finish)
        cancelTimer = cancel
        if (active()) initialize() else cancel()
    }

    /** 同步操作返回时也要核对时钟，不能依赖超时任务抢先执行。 */
    fun active(): Boolean {
        if (now() >= deadline) finish()
        return !finished.get()
    }

    fun guarded(block: () -> Unit) {
        if (!active()) return
        try {
            block()
            active()
        } catch (error: Exception) {
            finish()
            onError(error)
        }
    }

    fun finish() {
        if (!finished.compareAndSet(false, true)) return
        cancelTimer?.invoke()
        onDone()
    }
}
