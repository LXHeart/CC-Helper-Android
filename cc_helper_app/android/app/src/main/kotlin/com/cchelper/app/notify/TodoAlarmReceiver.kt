package com.cchelper.app.notify

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.SystemClock

/**
 * todo 闹钟触发 receiver（批 9 S4 · 工程设计 §3.2）。
 *
 * 【职责】只做「启动 headless 引擎 + 送载荷」这一件事——业务裁决（八关
 * 发布门）在 Dart 侧跑，原生不读库、不发通知（可行性 §4.5：插件原生直发
 * 无业务门 → 不可用；本 receiver 是其反面样板）。
 *
 * 【Q4】goAsync 保活至 Dart 跑完或 9 秒超时；未登记回调句柄 → 立即 finish
 * （周期扫描的 todo 对账段兜底，`runTodoReconcileSegment`）。
 */
class TodoAlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val receivedAt = SystemClock.elapsedRealtime()
        val payload = intent.getStringExtra(TodoAlarmNative.EXTRA_PAYLOAD) ?: return
        val pending = goAsync()
        TodoAlarmNative.startHeadless(
            context.applicationContext,
            receivedAt,
            payload,
            beforeInit = { runCatching { TodoAlarmNative.renewHabit(context, intent, payload) } },
        ) { pending.finish() }
    }
}
