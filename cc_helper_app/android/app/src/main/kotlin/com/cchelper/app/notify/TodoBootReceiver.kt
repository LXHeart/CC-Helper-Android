package com.cchelper.app.notify

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.SystemClock
import org.json.JSONObject

/**
 * todo 恢复对账 receiver（批 9 S4 · 工程设计 §3.4）。
 *
 * 【监听的系统广播】（均为隐式广播豁免清单内的 action，可 Manifest 声明）
 *   · BOOT_COMPLETED —— 开机完成（解锁后凭据存储可访问；未解锁前引擎读不到
 *     私有 JSON，对账会在解锁后的扫描 / 应用启动再补，§3.4 纪律）；
 *   · TIME_SET / TIMEZONE_CHANGED / DATE_CHANGED —— 时间变化 → 按当前墙钟重算；
 *   · SCHEDULE_EXACT_ALARM_PERMISSION_STATE_CHANGED —— exact 权限恢复
 *     （插件 boot receiver **不监听**此 action，可行性 §4.6 → 应用自适配，
 *     §9 Q9 复核项）。
 *
 * 【与插件 boot receiver 并存】（Q9）flutter_local_notifications 的
 * `ScheduledNotificationBootReceiver` 只重排**它自己缓存里的 expiry 排程**；
 * todo 不进插件缓存 → 双恢复器互不干扰。本 receiver 只处理 todo 侧。
 */
class TodoBootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val receivedAt = SystemClock.elapsedRealtime()
        val action = intent.action ?: return
        val payload = when (action) {
            Intent.ACTION_BOOT_COMPLETED -> JSONObject().put("source", "boot")
            Intent.ACTION_TIME_CHANGED -> JSONObject()
                .put("source", "system")
                .put("event", "timeSet")
            Intent.ACTION_TIMEZONE_CHANGED -> JSONObject()
                .put("source", "system")
                .put("event", "timezoneChanged")
            Intent.ACTION_DATE_CHANGED -> JSONObject()
                .put("source", "system")
                .put("event", "dateChanged")
            ACTION_EXACT_PERMISSION_CHANGED -> JSONObject().put("source", "permission")
            else -> return
        }
        val pending = goAsync()
        // startHeadless also calls onDone when no callback has been registered.
        TodoAlarmNative.startHeadless(
            context.applicationContext,
            receivedAt,
            payload.toString(),
        ) { pending.finish() }
    }

    private companion object {
        /** exact 权限变化广播（API 31+；字符串常量框架未提供 compile 26 可见的常量）。 */
        const val ACTION_EXACT_PERMISSION_CHANGED =
            "android.app.action.SCHEDULE_EXACT_ALARM_PERMISSION_STATE_CHANGED"
    }
}
