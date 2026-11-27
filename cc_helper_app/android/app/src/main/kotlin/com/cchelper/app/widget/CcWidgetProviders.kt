package com.cchelper.app.widget

import android.content.Context
import android.widget.RemoteViews
import com.cchelper.app.R
import org.json.JSONObject

/**
 * 六类只读桌面小组件 provider（批 9 S6 · 工程设计 §5.2 + design-spec §6.5）。
 *
 * 【同源纪律】原生**不自算任何业务数值**：计数 / 汇总 / 剩余天数 / 连续数 /
 *   金额 / 体重换算全部读 Dart 投影文件（`errors[domain]` 三态表裁决渲染分支）。
 *
 * 【点击契约】（WDG-AC-08）标题/计数 → 列表；某行 → 该条详情；无桌面写控件。
 *
 * 【周期】六个 provider 均 `updatePeriodMillis=1800000`（单一 30 分钟系统周期，
 *   见 WidgetProjectionNative 头注的选择记录）。
 */
object CcWidgetProviders {
    /** 六 provider 清单（updateAllWidgets 全量重画用；顺序无业务含义）。 */
    val all: List<CcWidgetProvider> = listOf(
        TodoWidgetProvider(),
        ItemsWidgetProvider(),
        NotesWidgetProvider(),
        HabitsWidgetProvider(),
        LedgerWidgetProvider(),
        WeightWidgetProvider(),
    )
}

/** 待办：逾期 N + 今日到期 N + 少量标题（计数沿 F-02 同源，WDG-AC-02）。 */
class TodoWidgetProvider : CcWidgetProvider() {
    override val domainKey = "todo"
    override val targetKey = "todo"
    override val layoutId = R.layout.widget_todo

    override fun domainTitle() = "待办"

    override fun emptyText(context: Context) =
        context.getString(R.string.widget_empty_todo)

    override fun renderDomain(
        context: Context,
        views: RemoteViews,
        projection: JSONObject,
        capacity: Int,
        text: Int,
        textSub: Int,
        danger: Int,
        okColor: Int,
    ) {
        val todo = projection.optJSONObject("todo") ?: JSONObject()
        val overdue = todo.optInt("overdue", 0)
        val today = todo.optInt("today", 0)
        val total = todo.optInt("openTotal", 0)
        // 标题 = 计数摘要（「逾期 N · 今天 N」；逾期用 --danger，数字不截断 §6.4）。
        views.setTextViewText(R.id.widget_summary, "逾期 $overdue · 今天 $today")
        views.setTextColor(R.id.widget_summary, if (overdue > 0) danger else okColor)
        renderRows(
            context, views, todo.optJSONArray("rows"), total, capacity,
            R.layout.widget_row_two_line, "todo", textSub,
        ) { row ->
            val id = row.optString("id", "")
            val title = row.optString("title", "")
            if (id.isEmpty() || title.isEmpty()) {
                null
            } else {
                RowSpec(
                    rowId = id,
                    title = title,
                    subtitle = rowSubtitle(context, row),
                    titleColor = text,
                    subtitleColor = textSub,
                    dangerColor = danger,
                    danger = row.optBoolean("overdue", false),
                )
            }
        }
    }

    private fun rowSubtitle(context: Context, row: JSONObject): String {
        val dueDate = row.optString("dueDate", "")
        return if (dueDate.isEmpty()) "未定日期" else dueDate
    }
}

/** 物品：最近到期的管理中物品（名称 + 剩余天数；已过期在前，WDG-AC-03 候选）。 */
class ItemsWidgetProvider : CcWidgetProvider() {
    override val domainKey = "items"
    override val targetKey = "items"
    override val layoutId = R.layout.widget_items

    override fun domainTitle() = "物品"

    override fun emptyText(context: Context) =
        context.getString(R.string.widget_empty_items)

    override fun renderDomain(
        context: Context,
        views: RemoteViews,
        projection: JSONObject,
        capacity: Int,
        text: Int,
        textSub: Int,
        danger: Int,
        okColor: Int,
    ) {
        val items = projection.optJSONObject("items") ?: JSONObject()
        val total = items.optInt("total", 0)
        renderRows(
            context, views, items.optJSONArray("rows"), total, capacity,
            R.layout.widget_row_two_line, "items", textSub,
        ) { row ->
            val id = row.optString("id", "")
            val name = row.optString("name", "")
            if (id.isEmpty() || name.isEmpty()) {
                null
            } else {
                val days = row.optInt("days", 0)
                RowSpec(
                    rowId = id,
                    title = name,
                    subtitle = daysLabel(context, days),
                    titleColor = text,
                    subtitleColor = if (days < 0) danger else textSub,
                    dangerColor = danger,
                    danger = days < 0,
                )
            }
        }
    }

    /** 剩余天数口径（数据中心同一措辞；负数=已过期，0=今天到期）。 */
    private fun daysLabel(context: Context, days: Int): String = when {
        days < 0 -> context.getString(R.string.widget_days_expired, -days)
        days == 0 -> context.getString(R.string.widget_days_today)
        else -> context.getString(R.string.widget_days_left, days)
    }
}

/** 笔记：最近更新的派生标题（updatedAt 倒序；**正文永不进投影**）。 */
class NotesWidgetProvider : CcWidgetProvider() {
    override val domainKey = "notes"
    override val targetKey = "notes"
    override val layoutId = R.layout.widget_notes

    override fun domainTitle() = "笔记"

    override fun emptyText(context: Context) =
        context.getString(R.string.widget_empty_notes)

    override fun renderDomain(
        context: Context,
        views: RemoteViews,
        projection: JSONObject,
        capacity: Int,
        text: Int,
        textSub: Int,
        danger: Int,
        okColor: Int,
    ) {
        val notes = projection.optJSONObject("notes") ?: JSONObject()
        val total = notes.optInt("total", 0)
        renderRows(
            context, views, notes.optJSONArray("rows"), total, capacity,
            R.layout.widget_row_two_line, "notes", textSub,
        ) { row ->
            val id = row.optString("id", "")
            val title = row.optString("title", "")
            if (id.isEmpty() || title.isEmpty()) {
                null
            } else {
                RowSpec(
                    rowId = id,
                    title = title,
                    subtitle = "",
                    titleColor = text,
                    subtitleColor = textSub,
                    dangerColor = danger,
                    danger = false,
                )
            }
        }
    }
}

/** 习惯：今日状态 + 当前连续数（`habitStreak` 同源；未打在前，候选口径）。 */
class HabitsWidgetProvider : CcWidgetProvider() {
    override val domainKey = "habits"
    override val targetKey = "habits"
    override val layoutId = R.layout.widget_habits

    override fun domainTitle() = "习惯"

    override fun emptyText(context: Context) =
        context.getString(R.string.widget_empty_habits)

    override fun renderDomain(
        context: Context,
        views: RemoteViews,
        projection: JSONObject,
        capacity: Int,
        text: Int,
        textSub: Int,
        danger: Int,
        okColor: Int,
    ) {
        val habits = projection.optJSONObject("habits") ?: JSONObject()
        val total = habits.optInt("total", 0)
        renderRows(
            context, views, habits.optJSONArray("rows"), total, capacity,
            R.layout.widget_row_two_line, "habits", textSub,
        ) { row ->
            val id = row.optString("id", "")
            val name = row.optString("name", "")
            if (id.isEmpty() || name.isEmpty()) {
                null
            } else {
                val doneToday = row.optBoolean("doneToday", false)
                RowSpec(
                    rowId = id,
                    title = name,
                    subtitle = if (doneToday) {
                        context.getString(R.string.widget_habit_done, row.optInt("streak", 0))
                    } else {
                        context.getString(R.string.widget_habit_not_done, row.optInt("streak", 0))
                    },
                    titleColor = text,
                    subtitleColor = if (doneToday) okColor else textSub,
                    dangerColor = danger,
                    danger = false,
                )
            }
        }
    }
}

/** 记账：设备当前本月支出 1 组（整数分→元；F-05 不混收入；WDG-AC-06）。 */
class LedgerWidgetProvider : CcWidgetProvider() {
    override val domainKey = "ledger"
    override val targetKey = "ledger"
    override val layoutId = R.layout.widget_ledger

    override fun domainTitle() = "本月支出"

    override fun emptyText(context: Context) =
        context.getString(R.string.widget_empty_ledger)

    override fun renderDomain(
        context: Context,
        views: RemoteViews,
        projection: JSONObject,
        capacity: Int,
        text: Int,
        textSub: Int,
        danger: Int,
        okColor: Int,
    ) {
        val ledger = projection.optJSONObject("ledger") ?: JSONObject()
        val expenseFen = ledger.optLong("expenseFen", 0L)
        val monthKey = ledger.optString("monthKey", "")
        // 完整金额（分→元两位小数；关键值不截断 §6.4）；本月无支出如实标注。
        views.setTextViewText(R.id.widget_value, formatYuan(expenseFen))
        views.setTextColor(R.id.widget_value, text)
        val note = if (expenseFen == 0L) {
            context.getString(R.string.widget_ledger_no_expense, monthKey)
        } else {
            monthKey
        }
        views.setTextViewText(R.id.widget_value_note, note)
        views.setTextColor(R.id.widget_value_note, textSub)
    }

    /** 分 → 元（整数分换算，无浮点累加；负值如实带负号）。 */
    private fun formatYuan(fen: Long): String {
        val negative = fen < 0
        val abs = if (negative) -fen else fen
        val text = "${abs / 100}.${(abs % 100).toString().padStart(2, '0')}"
        return if (negative) "-¥$text" else "¥$text"
    }
}

/** 体重：最新值 + 真实变化（只 1 条不造变化；WDG-AC-07）。 */
class WeightWidgetProvider : CcWidgetProvider() {
    override val domainKey = "weight"
    override val targetKey = "weight"
    override val layoutId = R.layout.widget_weight

    override fun domainTitle() = "体重"

    override fun emptyText(context: Context) =
        context.getString(R.string.widget_empty_weight)

    override fun renderDomain(
        context: Context,
        views: RemoteViews,
        projection: JSONObject,
        capacity: Int,
        text: Int,
        textSub: Int,
        danger: Int,
        okColor: Int,
    ) {
        val weight = projection.optJSONObject("weight") ?: JSONObject()
        val latest = weight.optString("latestDisplay", "")
        val unit = weight.optString("unit", "kg")
        val latestDate = weight.optString("latestDateKey", "")
        views.setTextViewText(R.id.widget_value, if (latest.isEmpty()) "--" else latest)
        views.setTextColor(R.id.widget_value, text)
        // 次行 = 单位 + 真实日期 + 变化（只 1 条 → 无变化，**不造差值**）。
        val hasDelta = weight.optBoolean("hasDelta", false)
        val delta = weight.optString("deltaDisplay", "")
        val parts = mutableListOf<String>()
        if (latestDate.isNotEmpty()) parts.add(latestDate)
        parts.add(unit)
        if (hasDelta && delta.isNotEmpty()) {
            parts.add(context.getString(R.string.widget_weight_delta, delta, unit))
        }
        views.setTextViewText(R.id.widget_value_note, parts.joinToString(" · "))
        views.setTextColor(R.id.widget_value_note, textSub)
    }
}
