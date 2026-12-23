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
import android.view.View
import android.widget.RemoteViews
import com.cchelper.app.MainActivity
import com.cchelper.app.R
import org.json.JSONArray
import org.json.JSONObject

/**
 * 六类桌面小组件的**共用基类**（批 9 S6 · 工程设计 §5.1/§5.2 + design-spec §6.4/§6.5；
 * 方向 C 可操作版修订 · proposal-c 2026-12-06 §5.2，AD-021/WDG-AC-08 口径随采纳修订）。
 *
 * 【操作纪律】（方向 C §5.2；原 AD-021「六类只读」已随用户 2026-12-06 采纳修订）
 *   · 只有两类带写入口：**待办勾选完成/撤销**、**习惯打卡/撤卡**（用户点名范围）；
 *     物品 / 记账 / 体重 / 笔记保持只读 + 整卡深链（与既有行为一致）；
 *   · 写路径 = PendingIntent 广播 → `WidgetActionReceiver` → headless → Dart
 *     命令层（唯一校验：撤销 15 秒硬窗口 AD-034、习惯只许当天）→ 原子提交，
 *     原生不裁决任何业务；
 *   · 行级字段（投影 JSON）：`completedAt`/`undoExpiresAt`（撤销窗口，置灰由
 *     渲染时对比 `System.currentTimeMillis()` 判定——周期重画只重读文件也能
 *     正确置灰）、`writeError`（写失败如实渲染「没打上，重试」，不假装已打卡）。
 *
 * 【渲染纪律】（WDG-AC-09/10/12、design-spec §6.4）
 *   · 投影文件缺失 → 「打开应用后更新」中性占位（不是 0 值假数据）；
 *   · 域 `errors[domain]` = empty → 空态文案；readError → 「读取失败」（不伪装空）；
 *   · 域 ok 但 rows 少于 total → 尾注「另有 N 条，打开查看」；
 *   · computedAt = 唯一新鲜度来源（「更新于」），周期重画同一份旧摘要不改此时间；
 *   · dateKey ≠ 设备今天（或 zone 变了）→ 明示「上次计算于 X，可能不是当前数据」，
 *     不只换月份标签；
 *   · 色值来自投影 theme（应用令牌真源，Dart 侧解析三档后随投影下发；方向 C
 *     增补 blue/blueD/faint/block2/text2 五键）；
 *     投影缺失时的占位布局用 values/values-night 双套资源（跟随系统深浅）。
 *
 * 【RemoteViews 白名单纪律】（§5.2 约束）
 *   · 白名单不含 android.view.View → 分隔线用 1px TextView；
 *   · 不保证能设删除线 → 「已完成」用**灰字 + 蓝实底对勾**表达，不画删除线；
 *   · 动态色只能 setBackgroundColor / setTextColor / setColorFilter（ImageView）→
 *     主题相关的图形（描边圈 / 灰底钮）用**白色静态资源 + setColorFilter 染色**。
 *
 * 【周期】updatePeriodMillis=1800000（系统 30 分钟下限；选择理由见
 *   WidgetProjectionNative 头注「30 分钟单一周期」）。
 */
abstract class CcWidgetProvider : AppWidgetProvider() {

    /** 本 provider 对应的投影域键（`todo/items/notes/habits/ledger/weight`）。 */
    abstract val domainKey: String
    open val widgetKind: String get() = domainKey

    /** 深链模块键（与 Dart `WidgetLaunchTarget.moduleKey` 一致）。 */
    abstract val targetKey: String

    /** 本 provider 的布局资源 id。 */
    abstract val layoutId: Int

    /** 本 provider 标题行的线性图标（方向 C：标题行带线性图标，§5.2 重画）。 */
    abstract val titleIconRes: Int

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
     *     清文件」）→ 早期实现在这里直调 invalidate：
     *   用户同时放了「待办 + 笔记」两类 widget，**移除待办**就把笔记 widget 也
     *   打回「打开应用后更新」占位（周期重画重读不到文件），要等下一次业务写入
     *   或回前台才恢复。
     *   → 改为：先查**六个 provider 的 appWidgetIds 是否全空**；全空才
     *     invalidate（真·最后一个 widget 移除）；否则只把**其余类**重画一遍
     *     （让还活着的 widget 立刻按现存投影重渲染，不吃占位）。
     */
    override fun onDeleted(context: Context, appWidgetIds: IntArray) {
        appWidgetIds.forEach { WidgetInstanceStore.delete(context, it) }
    }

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
            val views = buildViews(context, projection, rowCapacity(manager, id), id)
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

    /** 组装一份 RemoteViews（布局 + 深链 + 可操作行；方向 C 重画）。 */
    open fun buildViews(
        context: Context,
        projection: JSONObject?,
        capacity: Int,
        appWidgetId: Int = AppWidgetManager.INVALID_APPWIDGET_ID,
        config: WidgetInstanceConfig = WidgetInstanceStore.read(context, appWidgetId),
    ): RemoteViews {
        val views = RemoteViews(context.packageName, layoutId)
        val palette = paletteOf(projection).withStyle(config.style)
        // A launcher re-applies actions to its old view tree. Reset every dynamic
        // field before rendering any state, including empty/error/not-computed.
        views.setTextViewText(R.id.widget_body, "")
        views.setTextViewText(R.id.widget_footer, "")
        val list = domainKey in setOf("todo", "items", "notes", "habits")
        val status = projection?.optJSONObject("errors")?.optString(domainKey, "ok") ?: "ok"
        val available = projection != null && status !in setOf("readError", "empty")
        val showBody = if (list) available else !available
        views.setViewVisibility(R.id.widget_body, if (showBody) View.VISIBLE else View.GONE)
        if (list) {
            views.removeAllViews(R.id.widget_row_container)
            if (domainKey in setOf("todo", "items")) views.setTextViewText(R.id.widget_summary, "")
        } else {
            views.setTextViewText(R.id.widget_value, "")
            views.setTextViewText(R.id.widget_value_note, "")
            views.setViewVisibility(R.id.widget_value, if (available) View.VISIBLE else View.GONE)
            views.setViewVisibility(R.id.widget_value_note, if (available) View.VISIBLE else View.GONE)
        }
        val month = projection?.optString("monthKey", "") ?: ""
        val openTarget = if (domainKey == "ledger" && month.matches(Regex("\\d{4}-\\d{2}"))) {
            "ledger?month=$month&direction=expense"
        } else targetKey
        val open = deepLink(context, openTarget, null)
        views.setOnClickPendingIntent(R.id.widget_root, open)
        views.setOnClickPendingIntent(R.id.widget_body, open)
        if (domainKey in setOf("ledger", "weight")) {
            views.setOnClickPendingIntent(R.id.widget_value, open)
            views.setOnClickPendingIntent(R.id.widget_value_note, open)
        } else if (domainKey in setOf("todo", "items")) {
            views.setOnClickPendingIntent(R.id.widget_summary, open)
        }
        // Per-instance style is retained when the launcher reapplies RemoteViews.
        views.styleCard(palette, widgetKind, context, appWidgetId)
        views.setTextColor(R.id.widget_title, palette.text)
        views.setTextViewText(R.id.widget_title, domainTitle())
        views.setImageViewResource(R.id.widget_title_icon, titleIconRes)
        views.setInt(R.id.widget_title_icon, "setColorFilter", palette.blueD)
        if (domainKey == "items" || domainKey == "todo") {
            val dusk = palette.style == WidgetStyle.DUSK
            val space = if (dusk) (context.resources.displayMetrics.density * 62).toInt() else 0
            views.setViewPadding(R.id.widget_summary, 0, 0, space, 0)
            views.setInt(R.id.widget_summary, "setGravity", if (dusk) android.view.Gravity.START else android.view.Gravity.END)
        }
        views.setInt(R.id.widget_header_line, "setBackgroundColor", palette.line)
        views.setViewVisibility(R.id.widget_header_line, if (palette.style == WidgetStyle.PAPER) View.VISIBLE else View.INVISIBLE)
        views.setOnClickPendingIntent(R.id.widget_title, open)
        views.setTextColor(R.id.widget_footer, palette.textSub)
        if (available && projection != null) {
            renderDomain(context, views, projection, capacity, palette)
        } else {
            val message = when {
                projection == null && appWidgetId == AppWidgetManager.INVALID_APPWIDGET_ID -> config.style.label
                projection == null -> context.getString(R.string.widget_not_computed)
                status == "readError" -> context.getString(R.string.widget_read_failed)
                else -> emptyText(context)
            }
            if (list) {
                val empty = RemoteViews(context.packageName, R.layout.widget_empty)
                val plate = if (palette.style == WidgetStyle.MOSAIC) palette.rowSurface(widgetKind, 0) else palette.block2
                empty.setInt(R.id.empty_plate, "setColorFilter", plate)
                empty.setImageViewResource(R.id.empty_icon, titleIconRes)
                empty.setInt(R.id.empty_icon, "setColorFilter", palette.blueD)
                empty.setTextViewText(R.id.empty_label, message)
                empty.setTextColor(R.id.empty_label, palette.textSub)
                views.addView(R.id.widget_row_container, empty)
            } else {
                views.setTextViewText(R.id.widget_body, message)
                views.setTextColor(R.id.widget_body, palette.textSub)
            }
        }
        if (projection == null) return views

        // 页脚 = computedAt（真实计算时刻；周期重画同一份旧摘要不改此时间）+
        // 跨日/跨月/跨时区未重算 → 明示「上次计算于 X」，不只换标签（§6.4）+
        // 方向 C 状态脚注（撤销窗口 / 置灰 / 写失败说明，§5.2 widget-states）。
        val computedAtMillis = projection.optLong("computedAtMillis", 0L)
        var footer = footerText(context, projection, computedAtMillis)
        footerSuffix(context, projection, System.currentTimeMillis())?.let { suffix ->
            footer = if (footer.isEmpty()) suffix else "$footer · $suffix"
        }
        views.setTextViewText(R.id.widget_footer, footer)
        return views
    }

    /** 主题色板（投影 theme 下发；投影缺失 → C 浅色兜底裸值）。 */
    fun paletteOf(projection: JSONObject?): WidgetPalette {
        val theme = projection?.optJSONObject("theme") ?: JSONObject()
        return WidgetPalette(
            surface = parseColor(theme.optString("surface", "#FFFFFF"), Color.WHITE),
            text = parseColor(theme.optString("text", "#16181C"), Color.BLACK),
            textSub = parseColor(theme.optString("textSub", "#6B7079"), Color.DKGRAY),
            line = parseColor(theme.optString("line", "#EEF0F3"), Color.LTGRAY),
            danger = parseColor(theme.optString("danger", "#C62828"), Color.rgb(0xC6, 0x28, 0x28)),
            okColor = parseColor(theme.optString("ok", "#0F7A4C"), Color.rgb(0x0F, 0x7A, 0x4C)),
            blue = parseColor(theme.optString("blue", "#2563EB"), Color.rgb(0x25, 0x63, 0xEB)),
            blueD = parseColor(theme.optString("blueD", "#1F52E0"), Color.rgb(0x1F, 0x52, 0xE0)),
            faint = parseColor(theme.optString("faint", "#878C95"), Color.GRAY),
            block2 = parseColor(theme.optString("block2", "#EAECEF"), Color.LTGRAY),
            text2 = parseColor(theme.optString("text2", "#2E3138"), Color.DKGRAY),
        )
    }

    /** 各域的摘要渲染（子类覆盖；默认给中性占位——不该到达的分支不冒充数据）。 */
    protected open fun renderDomain(
        context: Context,
        views: RemoteViews,
        projection: JSONObject,
        capacity: Int,
        palette: WidgetPalette,
    ) {
        views.setTextViewText(R.id.widget_body, context.getString(R.string.widget_not_computed))
        views.setTextColor(R.id.widget_body, palette.textSub)
    }

    /** 域级状态脚注（方向 C §5.2 widget-states：撤销窗口 / 置灰 / 写失败说明）。 */
    protected open fun footerSuffix(
        context: Context,
        projection: JSONObject,
        nowMillis: Long,
    ): String? = null

    // ------------------------------------------------------------------
    // 子类渲染共用的小工具
    // ------------------------------------------------------------------

    /** 列表型主体：填行 + 尾注「另有 N 条」（行级装饰经 [decorate] 注入；
     *  [toRow] 置尾参 → 只读域沿用 trailing lambda 旧调用形）。 */
    protected fun renderRows(
        context: Context,
        views: RemoteViews,
        rows: Any?,
        total: Int,
        capacity: Int,
        rowLayoutId: Int,
        rowTargetKey: String,
        palette: WidgetPalette,
        decorate: ((RemoteViews, RowSpec) -> Unit)? = null,
        toRow: (JSONObject) -> RowSpec?,
    ) {
        // ⚠️ launcher 对同 layoutId 的连续 RemoteViews 走 **reapply**（动作
        //   重放到既有视图树）→ 两次 update 的 addView 会叠加成重复行。
        //   先 removeAllViews 再加行 = 幂等（replay 序列：清空 → 加行）。
        views.removeAllViews(R.id.widget_row_container)
        var shown = 0
        var shownPending = 0
        val grid = palette.style == WidgetStyle.MOSAIC && rowLayoutId == R.layout.widget_row_two_line
        val tiles = mutableListOf<RemoteViews>()
        val limit = if (grid) (capacity + 1) else capacity
        val n = rowsLength(rows)
        for (i in 0 until n) {
            if (shown >= limit) break
            val rowJson = rowsGet(rows, i) ?: continue
            val spec = toRow(rowJson) ?: continue
            val row = RemoteViews(context.packageName, if (grid) R.layout.widget_row_tile else rowLayoutId)
            val patch = palette.rowSurface(widgetKind, shown)
            row.styleRow(context, R.id.widget_row_root, patch)
            row.setTextViewText(R.id.widget_row_title, spec.title)
            row.setTextColor(
                R.id.widget_row_title,
                if (spec.danger) spec.dangerColor else spec.titleColor,
            )
            row.setTextViewText(R.id.widget_row_sub, spec.subtitle)
            row.setTextColor(R.id.widget_row_sub, spec.subtitleColor)
            if (!grid) {
                row.setViewVisibility(R.id.widget_row_divider,
                    if (shown == 0 || patch != Color.TRANSPARENT) View.GONE else View.VISIBLE)
                row.setInt(R.id.widget_row_divider, "setBackgroundColor", palette.line)
            }
            row.setOnClickPendingIntent(
                R.id.widget_row_root,
                deepLink(context, rowTargetKey, spec.rowId),
            )
            decorate?.invoke(row, spec)
            if (grid) tiles.add(row) else views.addView(R.id.widget_row_container, row)
            shown++
            if (rowTargetKey != "todo" || spec.completedAt <= 0L) shownPending++
        }
        for (pair in tiles.chunked(2)) {
            val line = RemoteViews(context.packageName, R.layout.widget_dashboard_pair)
            line.addView(R.id.dashboard_left, pair.first())
            if (pair.size == 2) line.addView(R.id.dashboard_right, pair.last())
            else line.setViewVisibility(R.id.dashboard_right, View.GONE)
            views.addView(R.id.widget_row_container, line)
        }
        // 尾注（design-spec §6.4：「另有 N 条，打开查看」；body 复用为尾注行）。
        views.setTextViewText(R.id.widget_body, moreText(context, total, shownPending))
        views.setTextColor(R.id.widget_body, palette.textSub)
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
     *   design-spec §6.4 要求「更新于 = 真实数据计算时间 computedAt（**含日期**
     *   与必要时区）」；陈旧态下页脚会拼成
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

    /**
     * 写动作 PendingIntent（方向 C §5.2）：广播 → `WidgetActionReceiver` →
     * headless → Dart 命令层。request code 按 (action, rowId) 去重。
     */
    protected fun actionIntent(
        context: Context,
        action: String,
        rowId: String?,
    ): PendingIntent {
        val intent = Intent(context, WidgetActionReceiver::class.java).apply {
            this.action = ACTION_WIDGET_ACTION
            putExtra(WidgetActionReceiver.EXTRA_ACTION, action)
            putExtra(WidgetActionReceiver.EXTRA_ID, rowId ?: "")
            data = Uri.parse("cchelper://widget-action/$action/${rowId ?: ""}")
        }
        val requestCode = (action.hashCode() * 31 + (rowId?.hashCode() ?: 0)) and 0x0FFFFFFF
        return PendingIntent.getBroadcast(
            context,
            requestCode,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    /** 行级写失败可视化（「没打上，重试」；[writeError] 非空才显示）。 */
    protected fun bindRowFail(context: Context, views: RemoteViews, spec: RowSpec, danger: Int) {
        if (spec.writeError.isNullOrEmpty()) {
            views.setViewVisibility(R.id.widget_row_fail, View.GONE)
        } else {
            views.setViewVisibility(R.id.widget_row_fail, View.VISIBLE)
            val message = if (spec.writeError == "undo_window_expired") {
                R.string.widget_undo_expired_error
            } else {
                R.string.widget_write_failed
            }
            views.setTextViewText(R.id.widget_row_fail, context.getString(message))
            views.setTextColor(R.id.widget_row_fail, danger)
        }
    }

    /** 域标题（模块名；摘要数字全部来自投影，原生不自算业务数值）。 */
    abstract fun domainTitle(): String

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
        /** 完成时刻毫秒（0 = 未完成行；方向 C 撤销窗口行）。 */
        val completedAt: Long = 0L,
        /** 撤销窗口截止毫秒（0 = 无撤销入口；≤ 当前时刻 → 置灰）。 */
        val undoExpiresAt: Long = 0L,
        /** 今天是否已打卡（习惯行按钮态）。 */
        val doneToday: Boolean = false,
        /** 行级写失败标记（非空 = 「没打上，重试」+ 主按钮可重试同动作）。 */
        val writeError: String? = null,
    )

    /** 投影主题色板（Dart 侧随投影下发；缺键按 C 浅色兜底）。 */
    data class WidgetPalette(
        val surface: Int,
        val text: Int,
        val textSub: Int,
        val line: Int,
        val danger: Int,
        val okColor: Int,
        val blue: Int,
        val blueD: Int,
        val faint: Int,
        val block2: Int,
        val text2: Int,
        val style: WidgetStyle = WidgetStyle.PAPER,
    )

    companion object {
        private const val TAG = "CcWidgetProvider"
        const val ACTION_WIDGET_OPEN = "com.cchelper.app.WIDGET_OPEN"
        const val ACTION_WIDGET_ACTION = "com.cchelper.app.WIDGET_ACTION"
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
