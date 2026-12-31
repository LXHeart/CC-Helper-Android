package com.cchelper.app.notify

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Test

class HeadlessDispatchTest {
    private var now = 380L
    private var delay = 0L
    private lateinit var timeout: () -> Unit
    private var cancelled = false
    private var finishes = 0
    private var engines = 0
    private var destroyed = 0
    private var sends = 0
    private var errors = 0
    private val main = mutableListOf<() -> Unit>()
    private val dispatch = HeadlessDispatch(
        deadline = 9000,
        now = { now },
        schedule = { wait, callback ->
            delay = wait
            timeout = callback
            { cancelled = true }
        },
        onError = { errors++ },
        onDone = {
            finishes++
            main.add { destroyed += engines }
        },
    )

    private fun loaded(construct: () -> Unit = {}) {
        dispatch.guarded {
            construct()
            engines++
            if (dispatch.active()) sends++
        }
    }

    private fun assertFinished() {
        timeout()
        dispatch.finish()
        loaded()
        main.forEach { it() }
        assertEquals(true, cancelled)
        assertEquals(1, finishes)
        assertEquals(engines, destroyed)
        assertFalse(dispatch.active())
    }

    @Test fun delayedLoaderCannotStartAnEngine() {
        dispatch.start {}
        assertEquals(8620L, delay)
        now = 9000
        loaded()
        assertFinished()
        assertEquals(0, engines)
    }

    @Test fun timeoutWhileMainThreadConstructsEngine() {
        dispatch.start {}
        loaded {
            now = 9100
            timeout()
            assertEquals(1, finishes)
        }
        assertFinished()
        assertEquals(1, destroyed)
        assertEquals(0, sends)
    }

    @Test fun lateDartReadyAndCompletionAreIgnored() {
        dispatch.start {}
        loaded()
        now = 9001
        dispatch.guarded { sends++ }
        assertFinished()
        assertEquals(1, sends)
        assertEquals(1, destroyed)
    }

    @Test fun alarmChannelExpiresBeforeMainThreadCanDestroyEngine() {
        dispatch.start {}
        loaded()
        val alarmActive = dispatch::active
        assertEquals(true, alarmActive())
        now = 9000
        // 计时线程尚未发出通知，Dart 的闹钟请求已排在销毁任务前。
        assertFalse(alarmActive())
        assertEquals(1, finishes)
        assertEquals(0, destroyed)
        assertFinished()
    }

    @Test fun failedCallbackSubmissionCancelsTimerAndDisposesEngineOnce() {
        dispatch.start {}
        dispatch.guarded {
            engines++
            error("Dart callback rejected")
        }
        assertEquals(1, errors)
        assertEquals(true, cancelled)
        assertFinished()
        assertEquals(1, destroyed)
    }

    @Test fun failingInitializationAndNormalCompletionShareCleanup() {
        dispatch.start { error("initialization failed") }
        assertEquals(1, errors)
        assertFinished()
        assertEquals(0, destroyed)
    }

    @Test fun normalCompletionCancelsDeadline() {
        dispatch.start {}
        loaded()
        dispatch.finish()
        assertEquals(true, cancelled)
        assertFinished()
        assertEquals(1, destroyed)
    }
}
