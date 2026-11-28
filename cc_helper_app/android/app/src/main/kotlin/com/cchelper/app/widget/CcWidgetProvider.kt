package com.cchelper.app.widget

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.net.Uri
import android.util.Log
import android.widget.RemoteViews
import com.cchelper.app.MainActivity
import com.cchelper.app.R
import org.json.JSONArray
import org.json.JSONObject

/**
 * 六类只读桌面小组件的**共用基类**（批 9 S6 · 工程设计 §5.1/§5.2 + design-spec §6.4/§6.5）。
 *
 * 【只读纪律】（WDG-AC-08 / AD-021）
 *   · 布局里没有任何写控件（无勾选框冒充可完成、无打卡按钮、无录入框）；
 *   · 全部点击 = PendingIntent 深链进应用（标题/计数 → 列表；行 → 对应详情）。
 *
 * 【渲染纪律】（WDG-AC-09/10/12、design-spec §6.4）
 *   · 投影文件缺失 → 「打开应用后更新」中性占位（不是 0 值假数据）；
 *   · 域 `errors[domain]` = empty → 空态文案；readError → 「读取失败」（不伪装空）；
 *   · 域 ok 但 rows 少于 total → 尾注「另有 N 条，打开查看」；
 *   · computedAt = 唯一新鲜度来源（「更新于」），周期重画同一份旧摘要不改此时间；
 *   · dateKey ≠ 设备今天（或 zone 变了）→ 明示「上次计算于 X，可能不是当前数据」，
 *     不只换月份标签；
 *   · 色值来自投影 theme（应用令牌真源，Dart 侧解析三档后随投影下发）；
 *     投影缺失时的占位布局用 values/values-night 双套资源（跟随系统深浅）。
 *
 * 【周期】updatePeriodMillis=1800000（系统 30 分钟下限；选择理由见
 *   WidgetProjectionNative 头注「30 分钟单一周期」）。
 */
abstract class CcWidgetProvider : AppWidgetProvider() {

    /** 本 provider 对应的投影域键（`todo/items/notes/habits/ledger/weight`）。 */
    abstract val domainKey: String

    /** 深链模块键（与 Dart `WidgetLaunchTarget.moduleKey` 一致）。 */
    abstract val targetKey: String

    /** 本 provider 的布局资源 id。 */
    abstract val layoutId: Int

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
    ) {
        renderAll(context, appWidgetManager, appWidgetIds)
    }

    override fun onAppWidgetOptionsChanged(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int,
        newOptions: android.os.Bundle,
    ) {
        // 尺寸变化（放大/缩小）→ 按可用高度重挑行数（3~5 行随容量，§6.4）。
        renderAll(context, appWidgetManager, intArrayOf(appWidgetId))
    }

    /**
     * 本 provider 的**最后一个实例**被移除 → 只有在**全 app 六个 provider 都
     * 没有实例**时才让投影失效。
     *
     * ⚠️ **批 10 S10-7 · C10-3（缺陷修复）**：`onDisabled` 的语义是
     *   「**该 provider** 的最后一个实例被删除」（AppWidgetProvider 官方文档），
     *   **不是**「全 app 最后一个 widget 被删除」。投影文件
     *   `widget_projection.json` 是**六类 widget 共用的唯一文件**（
     *   `WidgetProjectionNative.invalidate` 注释亦自述「最后一个 widget 被移除时
     *   清文件」）→ 早期实现在这里直调 invalidate：
     *   用户同时放了「待办 + 笔记」两类 widget，**移除待办**就把笔记 widget 也
     *   打回「打开应用后更新」占位（周期重画重读不到文件），要等下一次业务写入
     *   或回前台才恢复。
     *   → 改为：先查**六个 provider 的 appWidgetIds 是否全空**；全空才
     *     invalidate（真·最后一个 widget 移除）；否则只把**其余类**重画一遍
     *     （让还活着的 widget 立刻按现存投影重渲染，不吃占位）。
     */
    override fun onDisabled(context: Context) {
        val manager = AppWidgetManager.getInstance(context)
        if (manager == null) {
            // 取不到 AppWidgetManager → 保守**不删**共享文件（宁留不误删；
            //   下一次业务写入或周期重画会自然覆盖）。
            Log.w(TAG, "onDisabled: AppWidgetManager unavailable; projection kept")
            return
        }
        var remaining = 0
        for (provider in CcWidgetProviders.all) {
            val componentName = ComponentName(context, provider.javaClass)
            remaining += manager.getAppWidgetIds(componentName).size
        }
        if (remaining == 0) {
            // 真·最后一个 widget 也没了 → 投影失效（下次打开应用会重算）。
            WidgetProjectionNative.invalidate(context)
            Log.i(TAG, "onDisabled: last widget removed; projection invalidated")
            return
        }
        // 还有别的类活着 → **保留共享投影**，只重画其余类（本类已无 id）。
        Log.i(TAG, "onDisabled: $remaining widget(s) remain; projection kept ($domainKey)")
        WidgetProjectionNative.updateAllWidgets(context)
    }

    /** 渲染给定 ids（读同一份投影文件；逐 id 按可用高度挑行数）。 */
    fun renderAll(
        context: Context,
        manager: AppWidgetManager,
        ids: IntArray,
    ) {
        val projection = WidgetProjectionNative.readProjection(context)
        for (id in ids) {
            val views = buildViews(context, projection, rowCapacity(manager, id))
            manager.updateAppWidget(id, views)
        }
    }

    /** 可用高 ≥352dp → 5 行；否则 3 行（design-spec §6.4 容量口径）。 */
    private fun rowCapacity(manager: AppWidgetManager, id: Int): Int {
        return try {
            val opts = manager.getAppWidgetOptions(id)
            val dp = opts.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT)
            if (dp >= 352) MAX_ROWS else MIN_ROWS
        } catch (error: Exception) {
            MIN_ROWS
        }
    }

    /** 组装一份 RemoteViews（只读布局 + 深链）。 */
    private fun buildViews(
        context: Context,
        projection: JSONObject?,
        capacity: Int,
    ): RemoteViews {
        val views = RemoteViews(context.packageName, layoutId)
        if (projection == null) {
            // 投影未生成（应用装好后还没打开过 / 文件被清）→ 中性占位，非 0 值假数据。
            views.setTextViewText(R.id.widget_title, domainTitle())
            views.setTextViewText(R.id.widget_body, context.getString(R.string.widget_not_computed))
            views.setOnClickPendingIntent(
                R.id.widget_title,
                deepLink(context, targetKey, null),
            )
            return views
        }
        val theme = projection.optJSONObject("theme") ?: JSONObject()
        val surface = parseColor(theme.optString("surface", "#fffdfa"), Color.WHITE)
        val text = parseColor(theme.optString("text", "#29251f"), Color.BLACK)
        val textSub = parseColor(theme.optString("text-sub", "#6a635a"), Color.DKGRAY)
        val line = parseColor(theme.optString("line", "#ded5c8"), Color.LTGRAY)
        val danger = parseColor(theme.optString("danger", "#a5463d"), Color.rgb(0xA5, 0x46, 0x3D))
        val okColor = parseColor(theme.optString("ok", "#436d54"), Color.rgb(0x43, 0x6D, 0x54))

        views.setInt(R.id.widget_root, "setBackgroundColor", surface)
        views.setTextColor(R.id.widget_title, text)
        views.setTextColor(R.id.widget_body, textSub)
        views.setTextColor(R.id.widget_footer, textSub)
        views.setInt(R.id.widget_header_line, "setBackgroundColor", line)

        // 标题行点击 → 模块列表（行点击才是详情）。
        views.setTextViewText(R.id.widget_title, domainTitle())
        views.setOnClickPendingIntent(
            R.id.widget_title,
            deepLink(context, targetKey, null),
        )

        // 主体：按域三态渲染（读失败 → 「读取失败」；空 → 空态；ok → 摘要）。
        val status = projection.optJSONObject("errors")?.optString(domainKey, "ok") ?: "ok"
        when (status) {
            "readError" -> views.setTextViewText(
                R.id.widget_body,
                context.getString(R.string.widget_read_failed),
            )
            "empty" -> views.setTextViewText(
                R.id.widget_body,
                emptyText(context),
            )
            else ->
                renderDomain(
                    context, views, projection, capacity,
                    text, textSub, danger, okColor,
                )
        }

        // 页脚 = computedAt（真实计算时刻；周期重画同一份旧摘要不改此时间）+
        // 跨日/跨月/跨时区未重算 → 明示「上次计算于 X」，不只换标签（§6.4）。
        val computedAtMillis = projection.optLong("computedAtMillis", 0L)
        views.setTextViewText(R.id.widget_footer, footerText(context, projection, computedAtMillis))
        return views
    }

    /** 各域的摘要渲染（子类覆盖；默认给中性占位——不该到达的分支不冒充数据）。 */
    protected open fun renderDomain(
        context: Context,
        views: RemoteViews,
        projection: JSONObject,
        capacity: Int,
        text: Int,
        textSub: Int,
        danger: Int,
        okColor: Int,
    ) {
        views.setTextViewText(R.id.widget_body, context.getString(R.string.widget_not_computed))
    }

    // ------------------------------------------------------------------
    // 子类渲染共用的小工具
    // ------------------------------------------------------------------

    /** 列表型主体：填行 + 尾注「另有 N 条」。 */
    protected fun renderRows(
        context: Context,
        views: RemoteViews,
        rows: Any?,
        total: Int,
        capacity: Int,
        rowLayoutId: Int,
        rowTargetKey: String,
        textSub: Int,
        toRow: (JSONObject) -> RowSpec?,
    ) {
        // ⚠️ launcher 对同 layoutId 的连续 RemoteViews 走 **reapply**（动作
        //   重放到既有视图树）→ 两次 update 的 addView 会叠加成重复行。
        //   先 removeAllViews 再加行 = 幂等（replay 序列：清空 → 加行）。
        views.removeAllViews(R.id.widget_row_container)
        var shown = 0
        val n = rowsLength(rows)
        for (i in 0 until n) {
            if (shown >= capacity) break
            val rowJson = rowsGet(rows, i) ?: continue
            val spec = toRow(rowJson) ?: continue
            val row = RemoteViews(context.packageName, rowLayoutId)
            row.setTextViewText(R.id.widget_row_title, spec.title)
            row.setTextColor(
                R.id.widget_row_title,
                if (spec.danger) spec.dangerColor else spec.titleColor,
            )
            row.setTextViewText(R.id.widget_row_sub, spec.subtitle)
            row.setTextColor(R.id.widget_row_sub, spec.subtitleColor)
            row.setOnClickPendingIntent(
                R.id.widget_row_root,
                deepLink(context, rowTargetKey, spec.rowId),
            )
            views.addView(R.id.widget_row_container, row)
            shown++
        }
        // 尾注（design-spec §6.4：「另有 N 条，打开查看」；body 复用为尾注行）。
        views.setTextViewText(R.id.widget_body, moreText(context, total, shown))
    }

    /** 「另有 N 条，打开查看」（N ≤ 0 → 空串）。 */
    private fun moreText(context: Context, total: Int, shown: Int): String {
        val more = total - shown
        return if (more > 0) context.getString(R.string.widget_more, more) else ""
    }

    /** 页脚文案（更新于 computedAt + 可选陈旧标注）。 */
    private fun footerText(
        context: Context,
        projection: JSONObject,
        computedAtMillis: Long,
    ): String {
        if (computedAtMillis <= 0) return ""
        val updated = context.getString(
            R.string.widget_updated_at,
            formatMillis(context, computedAtMillis),
        )
        val stale = staleNote(context, projection)
        return if (stale.isNullOrEmpty()) updated else "$updated · $stale"
    }

    /** 陈旧标注（dateKey ≠ 设备今天 或 zone ≠ 设备时区 → 明示「上次计算」，§6.4）。 */
    private fun staleNote(context: Context, projection: JSONObject): String? {
        val dateKey = projection.optString("dateKey", "")
        val zone = projection.optString("zone", "")
        val deviceToday = todayKey()
        val deviceZone = try {
            java.util.TimeZone.getDefault().id
        } catch (error: Exception) {
            ""
        }
        val dateStale = dateKey.isNotEmpty() && dateKey != deviceToday
        val zoneStale = zone.isNotEmpty() && deviceZone.isNotEmpty() && zone != deviceZone
        return if (dateStale || zoneStale) {
            context.getString(R.string.widget_stale, dateKey)
        } else {
            null
        }
    }

    /** 本地今天 `YYYY-MM-DD`（设备本地时区；跨日真重算由 receiver 面 + 前台触发承担）。 */
    private fun todayKey(): String {
        val c = java.util.Calendar.getInstance()
        fun two(v: Int) = v.toString().padStart(2, '0')
        return "${c.get(java.util.Calendar.YEAR)}-" +
            two(c.get(java.util.Calendar.MONTH) + 1) + "-" +
            two(c.get(java.util.Calendar.DAY_OF_MONTH))
    }

    /**
     * computedAt → 「日期 + 时刻」文本（**含日期**，S04-4）。
     *
     * ⚠️ **批 10 S10-7 · S04-4（一致性修复）**：早期只用
     *   `DateFormat.getTimeFormat(context)` → 输出「8:33 PM」式**纯时刻**。
     *   design-spec §6.4 要求「更新于 = 真实数据计算时间 computedAt（**含日期**/
     *   必要时区）」；陈旧态下页脚会拼成
     *   「更新于 8:33 PM · 上次计算于 2026-11-27，可能不是当前数据」——前半句
     *   没有日期，**易被读成当天时刻**（正是要防的误读）。
     *   → 改为 **`getDateFormat` + `getTimeFormat` 按 locale 拼接**（不写死
     *     `M/d HH:mm`：跟随用户系统 locale 的日期/时间顺序与 12/24 小时制，
     *     与系统其余位置一致）。
     *   资源占位符不变（`widget_updated_at` 仍是 `更新于 %1$s`）。
     */
    private fun formatMillis(context: Context, millis: Long): String {
        return try {
            val date = java.util.Date(millis)
            val dateText = android.text.format.DateFormat.getDateFormat(context).format(date)
            val timeText = android.text.format.DateFormat.getTimeFormat(context).format(date)
            // ⚠️ 少数 locale 的 getDateFormat 已含年份外的完整日期 → 两段拼起来
            //   一定同时有日期与时刻（重复分隔符用单空格，不引入新资源串）。
            "$dateText $timeText"
        } catch (error: Exception) {
            millis.toString()
        }
    }

    private fun parseColor(hex: String, fallback: Int): Int {
        return try {
            Color.parseColor(hex)
        } catch (error: Exception) {
            fallback
        }
    }

    /** 深链 PendingIntent（MainActivity singleTop；运行中 → onNewIntent）。 */
    protected fun deepLink(context: Context, target: String, rowId: String?): PendingIntent {
        val intent = Intent(context, MainActivity::class.java).apply {
            action = ACTION_WIDGET_OPEN
            putExtra(EXTRA_WIDGET_TARGET, if (rowId.isNullOrEmpty()) target else "$target:$rowId")
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            // data 去重（同 target 不同 row 的 PendingIntent 不互相覆盖）。
            data = Uri.parse("cchelper://widget/$target${if (rowId.isNullOrEmpty()) "" else "/$rowId"}")
        }
        val requestCode = (target.hashCode() * 31 + (rowId?.hashCode() ?: 0)) and 0x0FFFFFFF
        return PendingIntent.getActivity(
            context,
            requestCode,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    /** 域标题（模块名；摘要数字全部来自投影，原生不自算业务数值）。 */
    protected abstract fun domainTitle(): String

    /** 空态文案（「还没有××，打开应用添加」口径）。 */
    protected abstract fun emptyText(context: Context): String

    /** 一行的展示规格（原生只做文本拼装与配色，数值已在投影里算好）。 */
    protected class RowSpec(
        val rowId: String?,
        val title: String,
        val subtitle: String,
        val titleColor: Int,
        val subtitleColor: Int,
        val dangerColor: Int,
        val danger: Boolean,
    )

    companion object {
        private const val TAG = "CcWidgetProvider"
        const val ACTION_WIDGET_OPEN = "com.cchelper.app.WIDGET_OPEN"
        const val EXTRA_WIDGET_TARGET = "cc_helper_widget_target"
        const val MIN_ROWS = 3
        const val MAX_ROWS = 5

        /** 行数组（安全取长度）。 */
        fun rowsLength(rows: Any?): Int = when (rows) {
            is JSONArray -> rows.length()
            else -> 0
        }

        /** 行数组取第 i 个（越界 / 形状不符 → null）。 */
        fun rowsGet(rows: Any?, i: Int): JSONObject? = when (rows) {
            is JSONArray -> rows.optJSONObject(i)
            else -> null
        }
    }
}
