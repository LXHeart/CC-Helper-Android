package com.cchelper.app.widget

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.net.Uri
import android.view.View
import android.widget.RemoteViews
import com.cchelper.app.R
import org.json.JSONArray
import org.json.JSONObject

/** One renderer and snapshot for independent cards and the combined overview. */
abstract class DashboardWidgetProvider(private val kind: String) : CcWidgetProvider() {
    override val domainKey = "dashboard"
    override val widgetKind get() = kind
    override val targetKey = "schedule"
    override val layoutId = R.layout.widget_dashboard
    override val titleIconRes get() = when (kind) {
        "habit" -> R.drawable.widget_ic_habits
        "spend" -> R.drawable.widget_ic_ledger
        else -> R.drawable.widget_ic_todo
    }
    override fun domainTitle() = titleFor(kind)
    override fun emptyText(context: Context) = "打开应用后更新"

    override fun buildViews(context: Context, projection: JSONObject?, capacity: Int, appWidgetId: Int, config: WidgetInstanceConfig): RemoteViews {
        val p = paletteOf(projection).withStyle(config.style)
        val dash = projection?.optJSONObject("dashboard")
        val views = RemoteViews(context.packageName, layoutId)
        val configure = configureIntent(context, appWidgetId)
        val options = AppWidgetManager.getInstance(context).getAppWidgetOptions(appWidgetId)
        val height = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT,
            when (kind) { "overview" -> 344; "habit", "spend" -> 160; else -> 216 })
        val scale = context.resources.configuration.fontScale.coerceAtLeast(1f)
        val compact = kind in setOf("habit", "spend") && height < 220 * scale
        val width = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, if (compact) 110 else 250)
        val narrowHeader = compact && width < 142 * scale
        views.setInt(R.id.dashboard_content, "setGravity", if (compact) android.view.Gravity.CENTER_VERTICAL else android.view.Gravity.TOP)
        views.setViewVisibility(R.id.dashboard_subtitle, if (compact) View.GONE else View.VISIBLE)
        views.setViewVisibility(R.id.widget_footer, if (compact) View.GONE else View.VISIBLE)
        views.styleCard(p, widgetKind, context, appWidgetId)
        views.setTextViewText(R.id.widget_title, if (narrowHeader && kind == "habit") "习惯" else titleFor(kind))
        views.setTextViewTextSize(R.id.widget_title, android.util.TypedValue.COMPLEX_UNIT_SP, if (narrowHeader) 12f else 15f)
        val day = projection?.optString("dateKey")?.takeLast(2)?.toIntOrNull()
        val showDay = kind == "overview" && day != null && p.style == WidgetStyle.PAPER && scale <= 1.1f
        views.setViewVisibility(R.id.dashboard_day, if (showDay) View.VISIBLE else View.GONE)
        if (showDay) {
            views.setTextViewText(R.id.dashboard_day, day.toString())
            views.setTextColor(R.id.dashboard_day, p.blueD)
        }
        views.setViewVisibility(R.id.widget_title_icon, if (narrowHeader || showDay) View.GONE else View.VISIBLE)
        views.setTextColor(R.id.widget_title, p.text)
        views.setImageViewResource(R.id.widget_title_icon, titleIconRes)
        views.setInt(R.id.widget_title_icon, "setColorFilter", p.blueD)
        views.setTextViewText(R.id.dashboard_subtitle, "")
        views.setTextColor(R.id.dashboard_subtitle, p.textSub)
        views.removeAllViews(R.id.dashboard_content)
        views.setTextViewText(R.id.widget_footer, "")
        views.setTextColor(R.id.widget_footer, p.textSub)
        val grouping = if (config.grouping == "followApp") dash?.optString("grouping", "module") ?: "module" else config.grouping
        val scheduleTarget = "schedule?range=${config.range}&grouping=$grouping"
        val mainTarget = when (kind) {
            "habit" -> if (config.habitId.isEmpty()) "habits" else "habits:${config.habitId}"
            "spend" -> ledgerTarget(dash?.optJSONObject("ledger"), config.spendRange)
            else -> scheduleTarget
        }
        views.setOnClickPendingIntent(R.id.widget_title, deepLink(context, mainTarget, null))
        views.setOnClickPendingIntent(R.id.widget_root, deepLink(context, mainTarget, null))
        if (projection == null || dash == null) {
            val placeholder = if (appWidgetId == AppWidgetManager.INVALID_APPWIDGET_ID) config.style.label else "打开应用后更新"
            addText(context, views, placeholder, p.textSub, deepLink(context, mainTarget, null))
            return views
        }
        val stale = isStale(projection)
        val updated = projection.optLong("computedAtMillis", 0)
        val date = java.util.Date(updated)
        val dateText = android.text.format.DateFormat.getDateFormat(context).format(date)
        val timeText = android.text.format.DateFormat.getTimeFormat(context).format(date)
        views.setTextViewText(R.id.widget_footer, if (updated <= 0) "" else if (stale) "上次计算 $dateText $timeText · 打开更新" else "更新 $dateText $timeText")
        if (kind == "habit") {
            views.setTextViewText(R.id.dashboard_subtitle, dash.optJSONObject("habits")?.optString("dateKey", "") ?: "")
            views.addView(R.id.dashboard_content, habitView(context, dash.optJSONObject("habits"), config.habitId, p, configure, stale, compact, views))
        } else if (kind == "spend") {
            views.addView(R.id.dashboard_content, spendView(context, dash.optJSONObject("ledger"), config.spendRange, p, compact, stale, views))
        } else {
            val range = dash.optJSONObject("schedule")?.optJSONObject(config.range)
            val total = range?.optInt("total", 0) ?: 0
            val status = range?.optString("status", "readError") ?: "readError"
            val rangeLabel = when (config.range) { "next7Days" -> "未来7天"; "undated" -> "未定日期"; else -> "今天" }
            val groupLabel = if (grouping == "date") "日期混排" else "模块分组"
            views.setTextViewText(R.id.dashboard_subtitle, "$rangeLabel · $groupLabel" + if (status == "readError") "" else " · $total 项待处理")
            if (config.grouping == "followApp" && dash.optString("groupingStatus") == "readError") {
                addText(context, views, "分组设置读取失败，暂按模块显示", p.danger, configure)
            }
            if (status in setOf("readError", "partial")) {
                val errors = range?.optJSONArray("errors") ?: JSONArray()
                val names = (0 until errors.length()).map { when(errors.optString(it)) { "todo" -> "待办"; "items" -> "物品"; "habits" -> "习惯"; else -> "数据" } }
                addText(context, views, "${names.joinToString("、").ifEmpty { "安排" }}读取失败，打开重试", p.danger, deepLink(context, scheduleTarget, null))
            }
            val rows = range?.optJSONArray(if (grouping == "date") "dateRows" else "moduleRows") ?: JSONArray()
            // Reserve measured text scale and all fixed sections. A short card may
            // show only its count and View all rather than clip an action button.
            val reserve = if (kind == "overview") 145 + 76 * scale else 65 + 49 * scale
            val errorHeight = (if (status in setOf("partial", "readError")) 42 * scale else 0f) +
                (if (config.grouping == "followApp" && dash.optString("groupingStatus") == "readError") 42 * scale else 0f)
            val available = (height - reserve - errorHeight).coerceAtLeast(0f)
            val rowCount = (available / (48 * scale)).toInt().coerceIn(0, if (kind == "overview") 3 else 6)
            var shownPending = 0
            for (i in 0 until minOf(rowCount, rows.length())) {
                val row = rows.optJSONObject(i) ?: continue
                views.addView(R.id.dashboard_content, scheduleRow(context, row, p, stale, i))
                if (row.optLong("completedAt", 0L) <= 0L) shownPending++
            }
            val more = (total - shownPending).coerceAtLeast(0)
            val tail = if (rows.length() == 0 && status == "empty") "这个范围没有待处理事项" else if (more > 0) "另有 $more 项 · 查看全部" else "查看全部安排"
            addText(context, views, tail, p.blueD, deepLink(context, scheduleTarget, null))
            if (kind == "overview") {
                val pair = RemoteViews(context.packageName, R.layout.widget_dashboard_pair)
                pair.removeAllViews(R.id.dashboard_left)
                pair.removeAllViews(R.id.dashboard_right)
                pair.addView(R.id.dashboard_left, habitView(context, dash.optJSONObject("habits"), config.habitId, p, configure, stale, true))
                pair.addView(R.id.dashboard_right, spendView(context, dash.optJSONObject("ledger"), config.spendRange, p, true, stale))
                views.addView(R.id.dashboard_content, pair)
            }
        }
        return views
    }

    private fun scheduleRow(context: Context, data: JSONObject, p: WidgetPalette, stale: Boolean, index: Int): RemoteViews {
        val row = RemoteViews(context.packageName, R.layout.widget_dashboard_row)
        row.styleRow(context, R.id.dashboard_row_root, p.rowSurface(kind, index))
        val id = data.optString("id")
        val module = data.optString("module")
        val title = data.optString("title")
        row.setTextViewText(R.id.dashboard_row_title, title)
        row.setTextColor(R.id.dashboard_row_title, p.text)
        val subtitle = listOf(data.optString("group"), data.optString("subtitle"))
            .filter { it.isNotBlank() }.distinct().joinToString(" · ")
        row.setTextViewText(R.id.dashboard_row_sub, subtitle)
        row.setViewVisibility(R.id.dashboard_marker, if (p.style == WidgetStyle.PAPER) View.VISIBLE else View.GONE)
        row.setTextColor(R.id.dashboard_marker, if (module == "items") p.danger else p.blueD)
        row.setTextColor(R.id.dashboard_row_sub, p.textSub)
        val error = stringOrEmpty(data, "writeError")
        row.setViewVisibility(R.id.dashboard_row_error, if (error.isEmpty()) View.GONE else View.VISIBLE)
        row.setTextViewText(R.id.dashboard_row_error, if (error == "undo_window_expired") "撤销时间已过" else "操作失败，请重试")
        row.setTextColor(R.id.dashboard_row_error, p.danger)
        val open = deepLink(context, module, id)
        row.setOnClickPendingIntent(R.id.dashboard_row_content, open)
        var action = stringOrEmpty(data, "action")
        if (action == "todo.uncomplete" && System.currentTimeMillis() >= data.optLong("undoExpiresAt", 0)) action = ""
        if (stale) action = ""
        val label = when (action) { "todo.complete" -> "完成"; "todo.uncomplete" -> "撤销"; "habit.checkin" -> "打卡"; else -> "查看" }
        row.setTextViewText(R.id.dashboard_row_action, label)
        row.setTextColor(R.id.dashboard_row_action, p.blueD)
        row.setContentDescription(R.id.dashboard_row_action, "$label $title")
        row.setOnClickPendingIntent(R.id.dashboard_row_action, if (action.isEmpty()) open else actionIntent(context, action, id))
        return row
    }

    private fun habitView(context: Context, habits: JSONObject?, id: String, p: WidgetPalette, configure: PendingIntent, stale: Boolean, compact: Boolean, header: RemoteViews? = null): RemoteViews {
        val view = RemoteViews(context.packageName, R.layout.widget_dashboard_habit)
        val single = kind == "habit"
        view.styleRow(context, R.id.dashboard_habit_root, if (single) Color.TRANSPARENT else p.rowSurface("habit", 0))
        val status = habits?.optString("status", "readError") ?: "readError"
        val rows = habits?.optJSONArray("rows") ?: JSONArray()
        val row = (0 until rows.length()).mapNotNull { rows.optJSONObject(it) }.firstOrNull { it.optString("id") == id }
        val available = status in setOf("ok", "empty") && row != null && id.isNotEmpty()
        val name = if (available) row!!.optString("name") else "单习惯"
        val done = available && row!!.optBoolean("doneToday")
        val message = when {
            status == "readError" -> "习惯读取失败"
            id.isEmpty() -> "选择一个习惯"
            !available -> "原习惯已不存在"
            stringOrEmpty(row!!, "writeError").isNotEmpty() -> "操作失败，请重试"
            done -> "今天已打卡"
            else -> "今天未打卡"
        }
        view.setViewVisibility(R.id.dashboard_habit_streak, if (compact) View.GONE else View.VISIBLE)
        view.setViewVisibility(R.id.dashboard_habit_status, if (compact && context.resources.configuration.fontScale > 1.35f) View.GONE else View.VISIBLE)
        val failed = status == "readError" || (available && stringOrEmpty(row!!, "writeError").isNotEmpty())
        val decorated = single && available && !failed && !stale && context.resources.configuration.fontScale <= 1.1f
        val showLeaves = decorated && p.style == WidgetStyle.PAPER
        view.setViewVisibility(R.id.habit_leaves, if (showLeaves) View.VISIBLE else View.GONE)
        if (showLeaves) {
            val count = row!!.optInt("streak").coerceIn(0, 5)
            val leaves = listOf(R.id.leaf1, R.id.leaf2, R.id.leaf3, R.id.leaf4, R.id.leaf5)
            for ((index, leaf) in leaves.withIndex()) {
                view.setInt(leaf, "setColorFilter", if (index < count) p.blueD else p.line)
            }
        }
        val compressedStatus = compact && context.resources.configuration.fontScale > 1.35f
        val compactName = when {
            status == "readError" -> "读取失败"
            failed -> "操作失败"
            id.isNotEmpty() && !available -> "习惯失效"
            else -> name
        }
        view.setTextViewText(R.id.dashboard_habit_name, if (compressedStatus) compactName else name)
        if (compressedStatus) view.setTextViewTextSize(R.id.dashboard_habit_name, android.util.TypedValue.COMPLEX_UNIT_SP, 13f)
        view.setTextColor(R.id.dashboard_habit_name, p.text)
        val streak = row?.optInt("streak") ?: 0
        if (header != null && available && !failed) {
            header.setTextViewText(R.id.widget_title, name)
            view.setViewVisibility(R.id.dashboard_habit_name, View.GONE)
        }
        val halo = decorated && p.style == WidgetStyle.DUSK
        if (halo) {
            view.setViewVisibility(R.id.habit_halo, View.VISIBLE)
            view.setTextColor(R.id.habit_halo, p.text)
            view.setTextViewText(R.id.habit_halo, "连续\n$streak 天")
            view.setViewVisibility(R.id.dashboard_habit_status, View.GONE)
            view.setViewVisibility(R.id.dashboard_habit_streak, View.GONE)
        }
        if (decorated && p.style == WidgetStyle.MOSAIC) {
            view.setTextViewTextSize(R.id.dashboard_habit_status, android.util.TypedValue.COMPLEX_UNIT_SP, 19f)
        }
        val showStreak = compact && available && !failed && !stale
        view.setTextViewText(R.id.dashboard_habit_status, if (showStreak) "连续 $streak 天" else message)
        view.setTextColor(R.id.dashboard_habit_status, if (failed) p.danger else p.textSub)
        if (showLeaves) {
            view.setTextViewTextSize(R.id.dashboard_habit_status, android.util.TypedValue.COMPLEX_UNIT_SP, 11f)
        }
        view.setTextViewText(R.id.dashboard_habit_streak, if (available) "连续 ${row!!.optInt("streak")} 天" else "每张卡片可以选不同习惯")
        view.setTextColor(R.id.dashboard_habit_streak, p.textSub)
        val label = if (status == "readError") "打开重试" else if (!available) "选择习惯" else if (stale) "打开更新" else if (done) "撤销打卡" else "打卡"
        view.setTextViewText(R.id.dashboard_habit_action_label, label)
        view.setTextColor(R.id.dashboard_habit_action_label, if (done) p.blueD else Color.WHITE)
        view.setInt(R.id.dashboard_habit_action_bg, "setColorFilter", if (done) p.block2 else p.blue)
        view.setContentDescription(R.id.dashboard_habit_action, "$label $name")
        val open = deepLink(context, "habits", if (available) id else null)
        view.setOnClickPendingIntent(R.id.dashboard_habit_root, open)
        view.setOnClickPendingIntent(R.id.dashboard_habit_name, open)
        view.setOnClickPendingIntent(R.id.dashboard_habit_action, if (status == "readError") open else if (!available) configure else if (stale) open else actionIntent(context, if (done) "habit.undoCheckin" else "habit.checkin", id))
        return view
    }

    private fun spendView(context: Context, ledger: JSONObject?, range: String, p: WidgetPalette, compact: Boolean, stale: Boolean, header: RemoteViews? = null): RemoteViews {
        val view = RemoteViews(context.packageName, R.layout.widget_dashboard_spend)
        view.styleRow(context, R.id.dashboard_spend_root, if (kind == "overview") p.rowSurface("spend", 0) else Color.TRANSPARENT)
        view.setViewVisibility(R.id.dashboard_spend_open, if (compact) View.GONE else View.VISIBLE)
        val glow = kind == "spend" && p.style == WidgetStyle.DUSK
        view.setViewVisibility(R.id.spend_glow, if (glow) View.VISIBLE else View.GONE)
        if (glow) {
            val pad = (context.resources.displayMetrics.density * 6).toInt()
            view.setViewPadding(R.id.dashboard_spend_note, pad, pad, pad, pad)
        }
        val readable = ledger?.optString("status") in setOf("ok", "empty")
        val today = range == "today"
        val label = if (stale) "上次支出" else if (today) "今日支出" else "本月支出"
        if (header != null && context.resources.configuration.fontScale <= 1.1f) {
            header.setTextViewText(R.id.widget_title, label)
            view.setViewVisibility(R.id.dashboard_spend_label, View.GONE)
        } else {
            view.setTextViewText(R.id.dashboard_spend_label, label)
        }
        view.setTextColor(R.id.dashboard_spend_label, p.textSub)
        view.setTextViewText(R.id.dashboard_spend_value, if (readable) yuan(ledger!!.optLong(if (today) "todayExpenseFen" else "monthExpenseFen")) else "读取失败")
        view.setTextColor(R.id.dashboard_spend_value, if (readable) p.text else p.danger)
        view.setTextViewText(R.id.dashboard_spend_note, if (!readable) "打开重试" else if (stale) ledger!!.optString(if (today) "dateKey" else "monthKey") else if (today) "本月 ${yuan(ledger!!.optLong("monthExpenseFen"))}" else ledger!!.optString("monthKey"))
        view.setTextColor(R.id.dashboard_spend_note, if (glow) p.text else p.textSub)
        view.setTextColor(R.id.dashboard_spend_open, p.blueD)
        view.setOnClickPendingIntent(R.id.dashboard_spend_value, deepLink(context, ledgerTarget(ledger, range), null))
        view.setOnClickPendingIntent(R.id.dashboard_spend_note, deepLink(context, ledgerTarget(ledger, if (stale) range else "month"), null))
        view.setOnClickPendingIntent(R.id.dashboard_spend_open, deepLink(context, ledgerTarget(ledger, "month"), null))
        return view
    }

    private fun addText(context: Context, views: RemoteViews, value: String, color: Int, click: PendingIntent? = null) {
        val row = RemoteViews(context.packageName, R.layout.widget_dashboard_text)
        row.setTextViewText(R.id.dashboard_text, value)
        row.setTextColor(R.id.dashboard_text, color)
        if (click != null) row.setOnClickPendingIntent(R.id.dashboard_text, click)
        views.addView(R.id.dashboard_content, row)
    }

    companion object {
        fun titleFor(kind: String) = when (kind) {
            "schedule" -> "日常安排"
            "habit" -> "单习惯"
            "spend" -> "支出"
            else -> "日常概览"
        }
        fun configureIntent(context: Context, id: Int): PendingIntent = PendingIntent.getActivity(context, id,
            Intent(context, WidgetConfigureActivity::class.java).putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, id)
                .setData(Uri.parse("cchelper://widget-config/$id")), PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        fun stringOrEmpty(obj: JSONObject, key: String): String = if (obj.isNull(key)) "" else obj.optString(key, "")
        fun ledgerTarget(ledger: JSONObject?, range: String): String {
            val key = if (range == "today") "date" else "month"
            val value = ledger?.optString(if (range == "today") "dateKey" else "monthKey", "") ?: ""
            return if (value.isEmpty()) "ledger" else "ledger?$key=$value&direction=expense"
        }
        fun yuan(fen: Long): String {
            val digits = fen.toString().removePrefix("-").padStart(3, '0')
            val whole = digits.dropLast(2).reversed().chunked(3).joinToString(",").reversed()
            return "${if(fen < 0) "-" else ""}¥$whole.${digits.takeLast(2)}"
        }
        private fun isStale(projection: JSONObject): Boolean {
            val today = java.text.SimpleDateFormat("yyyy-MM-dd", java.util.Locale.US).format(java.util.Date())
            val zone = projection.optString("zone", "")
            return projection.optString("dateKey") != today || (zone.isNotEmpty() && zone != java.util.TimeZone.getDefault().id)
        }
    }
}

class ScheduleWidgetProvider : DashboardWidgetProvider("schedule")
class SingleHabitWidgetProvider : DashboardWidgetProvider("habit")
class SpendWidgetProvider : DashboardWidgetProvider("spend")
class OverviewWidgetProvider : DashboardWidgetProvider("overview")

class QuickActionsWidgetProvider : CcWidgetProvider() {
    override val domainKey = "quick"
    override val targetKey = "tools"
    override val layoutId = R.layout.widget_quick_actions
    override val titleIconRes = R.drawable.widget_ic_items
    override fun domainTitle() = "快捷操作"
    override fun emptyText(context: Context) = ""
    override fun buildViews(context: Context, projection: JSONObject?, capacity: Int, appWidgetId: Int, config: WidgetInstanceConfig): RemoteViews {
        val views = RemoteViews(context.packageName, layoutId)
        val p = paletteOf(projection).withStyle(config.style)
        views.styleCard(p, widgetKind, context, appWidgetId)
        val roots = listOf(R.id.quick_ledger, R.id.quick_todo, R.id.quick_notes, R.id.quick_tools)
        val patches = listOf(R.id.quick_ledger_patch, R.id.quick_todo_patch, R.id.quick_notes_patch, R.id.quick_tools_patch)
        val plates = listOf(R.id.quick_ledger_plate, R.id.quick_todo_plate, R.id.quick_notes_plate, R.id.quick_tools_plate)
        val icons = listOf(R.id.quick_ledger_icon, R.id.quick_todo_icon, R.id.quick_notes_icon, R.id.quick_tools_icon)
        val labels = listOf(R.id.quick_ledger_label, R.id.quick_todo_label, R.id.quick_notes_label, R.id.quick_tools_label)
        val targets = listOf("create?module=ledger", "create?module=todo", "create?module=notes", "tools")
        for (i in roots.indices) {
            views.setViewVisibility(patches[i], if (p.style == WidgetStyle.MOSAIC) View.VISIBLE else View.GONE)
            views.setInt(patches[i], "setColorFilter", p.rowSurface(widgetKind, i))
            views.setViewVisibility(plates[i], if (p.style == WidgetStyle.PAPER) View.VISIBLE else View.GONE)
            views.setInt(plates[i], "setColorFilter", p.block2)
            views.setInt(icons[i], "setColorFilter", p.blueD)
            views.setTextColor(labels[i], p.text)
            views.setOnClickPendingIntent(roots[i], deepLink(context, targets[i], null))
        }
        return views
    }
}
