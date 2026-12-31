package com.cchelper.app.widget

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/**
 * 投影对账 receiver（批 9 S6 · 工程设计 §5.3 失效事件面）。
 *
 * 【监听的系统广播】（隐式广播豁免清单 action，可 Manifest 声明；
 *   与 S4 `TodoBootReceiver` 的事件面同款，两个 receiver 互不干扰）
 *   · DATE_CHANGED —— 跨日 → 「今日/本月」类摘要需要真重算（§5.3）；
 *   · TIMEZONE_CHANGED —— 时区变化 → 本地日可能变化 → 真重算；
 *   · BOOT_COMPLETED —— 开机后按当前墙钟补一次重算（投影文件持久，无需重建）。
 *
 * 【执行方式】按已登记的 callback handle 启动 headless isolate 跑 Dart 重算
 *   （`WidgetProjectionNative.startHeadless`；未登记句柄（应用从未打开）→
 *   直接放弃，周期重画的陈旧标注如实兜底——不伪造新鲜投影）。
 *
 * 【Q4 ~10 秒边界】goAsync() 保活进程；headless 跑完（或 9 秒超时）才 finish。
 */
class WidgetProjectionReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            Intent.ACTION_DATE_CHANGED,
            Intent.ACTION_TIMEZONE_CHANGED,
            Intent.ACTION_BOOT_COMPLETED,
            -> Unit // 三类事件同一处置：重算投影（见下）。
            else -> return
        }
        if (!WidgetProjectionNative.hasInstances(context)) return
        val pending = goAsync()
        WidgetProjectionNative.startHeadless(
            context.applicationContext,
        ) { pending.finish() }
    }
}
