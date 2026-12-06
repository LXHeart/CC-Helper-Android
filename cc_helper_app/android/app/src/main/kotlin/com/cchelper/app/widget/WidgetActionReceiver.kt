package com.cchelper.app.widget

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/**
 * 小组件**写动作** receiver（方向 C 可操作版 · proposal-c §5.2）。
 *
 * 【路径定版】桌面卡片按钮（勾完成 / 打卡 / 撤销 / 重试）→
 *   PendingIntent.getBroadcast → 本 receiver → `startHeadless(action, id)`
 *   → bg 通道 `run` 载荷送 Dart 命令层（TodoCommands / HabitsCommands，
 *   唯一校验：15 秒撤销窗口 AD-034、习惯只许今天）→ 重算投影 →
 *   既有 `commit` 原子写 + updateAllWidgets。
 *
 * 【候选 B 不采纳的记录】前台透明 Activity 中转会先弹 Activity，与
 *   「桌面就地操作」不符（proposal-c §5.2 裁决），不实现。
 *
 * 【纪律】
 *   · exported=false（仅本 app 的 PendingIntent 可达；动作码闭集校验，
 *     未知 action / 缺 id 直接丢弃——不猜、不执行）；
 *   · goAsync() 保活进程至 headless 跑完（或 9 秒超时，Q4 同款纪律）；
 *   · 原生不裁决业务：窗口 / 当天语义全在 Dart 命令层，失败经
 *     `writeError` 行级字段如实回显（「没打上，重试」）。
 */
class WidgetActionReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val action = intent.getStringExtra(EXTRA_ACTION) ?: return
        if (action !in ALLOWED_ACTIONS) return
        val id = intent.getStringExtra(EXTRA_ID)
        if (id.isNullOrEmpty()) return
        val pending = goAsync()
        val started = WidgetProjectionNative.startHeadless(
            context.applicationContext,
            action,
            id,
        ) { pending.finish() }
        if (!started) pending.finish()
    }

    companion object {
        /** 动作码 extras 键（与 bg 通道 `run` 载荷键一致）。 */
        const val EXTRA_ACTION = "action"
        const val EXTRA_ID = "id"

        /** 合法动作码闭集（与 Dart kWidgetActions 逐字一致）。 */
        val ALLOWED_ACTIONS = setOf(
            "todo.complete",
            "todo.uncomplete",
            "habit.checkin",
            "habit.undoCheckin",
        )
    }
}
