package com.cchelper.app.widget

import android.content.Context
import android.graphics.Color
import android.view.View
import android.widget.RemoteViews
import com.cchelper.app.R
import org.json.JSONObject

/**
 * 六类桌面小组件 provider（批 9 S6 · 工程设计 §5.2 + design-spec §6.5；
 * 方向 C 可操作版修订 · proposal-c 2026-12-06 §5.2）。
 *
 * 【同源纪律】原生**不自算任何业务数值**：计数 / 汇总 / 剩余天数 / 连续数 /
 *   金额 / 体重换算全部读 Dart 投影文件（`errors[domain]` 三态表裁决渲染分支）。
 *
 * 【点击契约】（方向 C §5.2；原 WDG-AC-08「无桌面写控件」随采纳修订）
 *   · 标题/计数 → 列表；某行 → 该条详情（全部深链，既有行为不变）；
 *   · 待办行勾选 = `todo.complete`、撤销 = `todo.uncomplete`（15 秒硬窗口
 *     AD-034 由命令层裁决；窗口过了原生按 `undoExpiresAt` 置灰不可点）；
 *   · 习惯行「打卡」= `habit.checkin`、「撤销」= `habit.undoCheckin`
 *     （当天可撤、无窗口）；
 *   · 物品 / 笔记 / 记账 / 体重无写入口（用户点名范围外，§5.2）。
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
        ScheduleWidgetProvider(),
        SingleHabitWidgetProvider(),
        SpendWidgetProvider(),
        OverviewWidgetProvider(),
        QuickActionsWidgetProvider(),
    )
}

/** 待办：计数右上 + 撤销窗口内的勾选 / 撤销行（WDG-AC-02；方向 C §5.2）。 */
class TodoWidgetProvider : CcWidgetProvider() {
    override val domainKey = "todo"
    override val targetKey = "todo"
    override val layoutId = R.layout.widget_todo
    override val titleIconRes = R.drawable.widget_ic_todo

    override fun domainTitle() = "待办"

    override fun emptyText(context: Context) =
        context.getString(R.string.widget_empty_todo)

    override fun renderDomain(
        context: Context,
        views: RemoteViews,
        projection: JSONObject,
        capacity: Int,
        palette: WidgetPalette,
    ) {
        val todo = projection.optJSONObject("todo") ?: JSONObject()
        val overdue = todo.optInt("overdue", 0)
        val today = todo.optInt("today", 0)
        val total = todo.optInt("openTotal", 0)
        // 标题计数（方向 C：计数置右上；逾期用 --danger，数字不截断 §6.4）。
        views.setTextViewText(R.id.widget_summary, "今天 $today · 逾期 $overdue")
        views.setTextColor(R.id.widget_summary, palette.textSub)
        renderRows(
            context, views, todo.optJSONArray("rows"), total, capacity,
            R.layout.widget_row_todo, "todo", palette,
            toRow = { row ->
                val id = row.optString("id", "")
                val title = row.optString("title", "")
                if (id.isEmpty() || title.isEmpty()) {
                    null
                } else {
                    val completedAt = row.optLong("completedAt", 0L)
                    val done = completedAt > 0L
                    RowSpec(
                        rowId = id,
                        title = title,
                        subtitle = rowSubtitle(context, row),
                        // 已完成行 = 灰字（§5.2：完成用灰字 + 蓝实底对勾表达，
                        // 白名单不保证删除线 → 不画删除线）。
                        titleColor = if (done) palette.textSub else palette.text,
                        subtitleColor = palette.textSub,
                        dangerColor = palette.danger,
                        danger = !done && row.optBoolean("overdue", false),
                        completedAt = completedAt,
                        undoExpiresAt = row.optLong("undoExpiresAt", 0L),
                        writeError = DashboardWidgetProvider.stringOrEmpty(row, "writeError").ifEmpty { null },
                    )
                }
            },
            decorate = { rowViews, spec -> decorateRow(context, rowViews, spec, palette) },
        )
    }

    /** 勾选 / 撤销 / 写失败行装饰（原型 widget-actions/widget-states 镜头）。 */
    private fun decorateRow(
        context: Context,
        views: RemoteViews,
        spec: RowSpec,
        palette: WidgetPalette,
    ) {
        val done = spec.completedAt > 0L
        if (done) {
            // 完成 = 蓝实底白勾（静态资源；blue 浅深同值，主题不随深浅变）。
            views.setViewVisibility(R.id.widget_check_on, View.VISIBLE)
            views.setViewVisibility(R.id.widget_check_off, View.GONE)
        } else {
            // 未完成 = 描边圈（白底静态资源 + faint 染色，白名单 setColorFilter），
            // 点击 = 勾选完成（写失败时同一按钮即重试入口）。
            views.setViewVisibility(R.id.widget_check_on, View.GONE)
            views.setViewVisibility(R.id.widget_check_off, View.VISIBLE)
            views.setInt(R.id.widget_check_off, "setColorFilter", palette.faint)
            views.setContentDescription(
                R.id.widget_check_off,
                context.getString(R.string.widget_todo_complete_action),
            )
            views.setOnClickPendingIntent(
                R.id.widget_check_off,
                actionIntent(context, ACTION_TODO_COMPLETE, spec.rowId),
            )
        }
        // 撤销：仅完成行有撤销入口——15 秒窗口内可点（blue-d），超窗置灰不可点
        // （faint，不接 PendingIntent——置灰判定在渲染时对比当前时刻，周期重画
        // 只重读文件也正确，§5.2）；未完成行无撤销入口（双视图都隐藏）。
        val undoInWindow = done && spec.writeError != "undo_window_expired" &&
            spec.undoExpiresAt > 0L &&
            System.currentTimeMillis() < spec.undoExpiresAt
        when {
            undoInWindow -> {
                views.setContentDescription(
                    R.id.widget_check_on,
                    context.getString(R.string.widget_todo_undo_action),
                )
                views.setViewVisibility(R.id.widget_undo_on, View.VISIBLE)
                views.setViewVisibility(R.id.widget_undo_off, View.GONE)
                views.setTextColor(R.id.widget_undo_on, palette.blueD)
                views.setOnClickPendingIntent(
                    R.id.widget_undo_on,
                    actionIntent(context, ACTION_TODO_UNCOMPLETE, spec.rowId),
                )
                // 原型状态 A：蓝对勾本体也是撤销入口（同动作）。
                views.setOnClickPendingIntent(
                    R.id.widget_check_on,
                    actionIntent(context, ACTION_TODO_UNCOMPLETE, spec.rowId),
                )
            }
            done -> {
                views.setContentDescription(
                    R.id.widget_check_on,
                    context.getString(R.string.widget_todo_view_completed_action),
                )
                views.setViewVisibility(R.id.widget_undo_off, View.VISIBLE)
                views.setViewVisibility(R.id.widget_undo_on, View.GONE)
                views.setTextColor(R.id.widget_undo_off, palette.faint)
                // ⚠️ launcher 对同布局 RemoteViews 走 reapply（动作重放，不重置
                //   未提到的属性）→ 窗口内渲染在 check_on 上留下的撤销
                //   PendingIntent 会**残留**；超窗后必须显式覆盖成深链
                //   （点击已完成的勾 = 打开该条详情），不可点即如实不可点。
                views.setOnClickPendingIntent(
                    R.id.widget_check_on,
                    deepLink(context, targetKey, spec.rowId),
                )
            }
            else -> {
                views.setViewVisibility(R.id.widget_undo_on, View.GONE)
                views.setViewVisibility(R.id.widget_undo_off, View.GONE)
            }
        }
        bindRowFail(context, views, spec, palette.danger)
    }

    /** 页脚状态脚注：撤销窗口说明（widget-states 镜头，§5.2 新增文案）。 */
    override fun footerSuffix(
        context: Context,
        projection: JSONObject,
        nowMillis: Long,
    ): String? {
        val todo = projection.optJSONObject("todo") ?: return null
        val rows = todo.optJSONArray("rows") ?: return null
        var anyWriteError = false
        var firstUndoExpiresAt = -1L
        for (i in 0 until rows.length()) {
            val row = rows.optJSONObject(i) ?: continue
            if (DashboardWidgetProvider.stringOrEmpty(row, "writeError").isNotEmpty()) anyWriteError = true
            if (row.optLong("completedAt", 0L) > 0L && firstUndoExpiresAt < 0L) {
                firstUndoExpiresAt = row.optLong("undoExpiresAt", 0L)
            }
        }
        return when {
            firstUndoExpiresAt >= 0L ->
                if (nowMillis < firstUndoExpiresAt) {
                    context.getString(R.string.widget_undo_window_note)
                } else {
                    context.getString(R.string.widget_undo_expired_note)
                }
            anyWriteError -> context.getString(R.string.widget_write_failed_note)
            else -> null
        }
    }

    private fun rowSubtitle(context: Context, row: JSONObject): String {
        val dueDate = row.optString("dueDate", "").ifEmpty { "未定日期" }
        if (row.optLong("completedAt", 0L) <= 0L) return dueDate
        val recent = System.currentTimeMillis() < row.optLong("undoExpiresAt", 0L)
        val suffix = context.getString(
            if (recent) R.string.widget_todo_just_completed else R.string.widget_todo_completed,
        )
        return "$dueDate · $suffix"
    }

    companion object {
        /** 动作码（与 Dart `kWidgetActions` 逐字一致）。 */
        const val ACTION_TODO_COMPLETE = "todo.complete"
        const val ACTION_TODO_UNCOMPLETE = "todo.uncomplete"
    }
}

/** 物品：最近到期的管理中物品（名称 + 剩余天数；计数右上；只读，WDG-AC-03）。 */
class ItemsWidgetProvider : CcWidgetProvider() {
    override val domainKey = "items"
    override val targetKey = "items"
    override val layoutId = R.layout.widget_items
    override val titleIconRes = R.drawable.widget_ic_items

    override fun domainTitle() = "物品"

    override fun emptyText(context: Context) =
        context.getString(R.string.widget_empty_items)

    override fun renderDomain(
        context: Context,
        views: RemoteViews,
        projection: JSONObject,
        capacity: Int,
        palette: WidgetPalette,
    ) {
        val items = projection.optJSONObject("items") ?: JSONObject()
        val total = items.optInt("total", 0)
        // 标题计数（方向 C：计数置右上；数值来自投影 todayCount，原生不自算）。
        val todayCount = items.optInt("todayCount", 0)
        if (todayCount > 0) {
            views.setTextViewText(
                R.id.widget_summary,
                context.getString(R.string.widget_items_due_today, todayCount),
            )
            views.setTextColor(R.id.widget_summary, palette.textSub)
            views.setViewVisibility(R.id.widget_summary, View.VISIBLE)
        } else {
            views.setViewVisibility(R.id.widget_summary, View.GONE)
        }
        renderRows(
            context, views, items.optJSONArray("rows"), total, capacity,
            R.layout.widget_row_two_line, "items", palette,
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
                    titleColor = palette.text,
                    subtitleColor = if (days < 0) palette.danger else palette.textSub,
                    dangerColor = palette.danger,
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

/** 笔记：最近更新的派生标题（updatedAt 倒序；**正文永不进投影**；只读）。 */
class NotesWidgetProvider : CcWidgetProvider() {
    override val domainKey = "notes"
    override val targetKey = "notes"
    override val layoutId = R.layout.widget_notes
    override val titleIconRes = R.drawable.widget_ic_notes

    override fun domainTitle() = "笔记"

    override fun emptyText(context: Context) =
        context.getString(R.string.widget_empty_notes)

    override fun renderDomain(
        context: Context,
        views: RemoteViews,
        projection: JSONObject,
        capacity: Int,
        palette: WidgetPalette,
    ) {
        val notes = projection.optJSONObject("notes") ?: JSONObject()
        val total = notes.optInt("total", 0)
        renderRows(
            context, views, notes.optJSONArray("rows"), total, capacity,
            R.layout.widget_row_two_line, "notes", palette,
        ) { row ->
            val id = row.optString("id", "")
            val title = row.optString("title", "")
            if (id.isEmpty() || title.isEmpty()) {
                null
            } else {
                RowSpec(
                    rowId = id,
                    title = title,
                    subtitle = row.optLong("updatedAt", 0L).takeIf { it > 0L }?.let {
                        val date = java.text.SimpleDateFormat("MM-dd", java.util.Locale.ROOT)
                            .format(java.util.Date(it))
                        context.getString(R.string.widget_updated_at, date)
                    } ?: "",
                    titleColor = palette.text,
                    subtitleColor = palette.textSub,
                    dangerColor = palette.danger,
                    danger = false,
                )
            }
        }
    }
}

/** 习惯：今日状态 + 打卡 / 撤卡行（WDG-AC-05；方向 C §5.2 可操作）。 */
class HabitsWidgetProvider : CcWidgetProvider() {
    override val domainKey = "habits"
    override val targetKey = "habits"
    override val layoutId = R.layout.widget_habits
    override val titleIconRes = R.drawable.widget_ic_habits

    override fun domainTitle() = "习惯"

    override fun emptyText(context: Context) =
        context.getString(R.string.widget_empty_habits)

    override fun renderDomain(
        context: Context,
        views: RemoteViews,
        projection: JSONObject,
        capacity: Int,
        palette: WidgetPalette,
    ) {
        val habits = projection.optJSONObject("habits") ?: JSONObject()
        val total = habits.optInt("total", 0)
        renderRows(
            context, views, habits.optJSONArray("rows"), total, capacity,
            R.layout.widget_row_habit, "habits", palette,
            toRow = { row ->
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
                        titleColor = palette.text,
                        subtitleColor = if (doneToday) palette.okColor else palette.textSub,
                        dangerColor = palette.danger,
                        danger = false,
                        doneToday = doneToday,
                        writeError = DashboardWidgetProvider.stringOrEmpty(row, "writeError").ifEmpty { null },
                    )
                }
            },
            decorate = { rowViews, spec -> decorateRow(context, rowViews, spec, palette) },
        )
    }

    /** 打卡 / 已打卡 / 撤销行装饰（原型 widget-actions/widget-states 镜头）。 */
    private fun decorateRow(
        context: Context,
        views: RemoteViews,
        spec: RowSpec,
        palette: WidgetPalette,
    ) {
        if (!spec.doneToday) {
            // 未打卡 =「打卡」蓝实底钮（白底静态资源 + blue 染色 + 白字），
            // 点击 = 打卡（写失败时同一按钮即重试入口）。
            views.setViewVisibility(R.id.widget_habit_check, View.VISIBLE)
            views.setViewVisibility(R.id.widget_habit_check_done, View.GONE)
            views.setViewVisibility(R.id.widget_undo_on, View.GONE)
            views.setInt(R.id.widget_habit_check_bg, "setColorFilter", palette.blue)
            views.setTextViewText(
                R.id.widget_habit_check_label,
                context.getString(R.string.widget_habit_checkin),
            )
            views.setTextColor(R.id.widget_habit_check_label, Color.WHITE)
            views.setOnClickPendingIntent(
                R.id.widget_habit_check,
                actionIntent(context, ACTION_HABIT_CHECKIN, spec.rowId),
            )
        } else {
            // 已打卡 =「已打卡」灰底钮（block2 染色 + text2 字，不可点）+
            // 「撤销」链接（当天可撤、无窗口，命令层裁决）。
            views.setViewVisibility(R.id.widget_habit_check, View.GONE)
            views.setViewVisibility(R.id.widget_habit_check_done, View.VISIBLE)
            views.setInt(R.id.widget_habit_check_done_bg, "setColorFilter", palette.block2)
            views.setTextViewText(
                R.id.widget_habit_check_done_label,
                context.getString(R.string.widget_habit_checkin_done),
            )
            views.setTextColor(R.id.widget_habit_check_done_label, palette.text2)
            views.setViewVisibility(R.id.widget_undo_on, View.VISIBLE)
            views.setTextColor(R.id.widget_undo_on, palette.blueD)
            views.setOnClickPendingIntent(
                R.id.widget_undo_on,
                actionIntent(context, ACTION_HABIT_UNDO_CHECKIN, spec.rowId),
            )
        }
        bindRowFail(context, views, spec, palette.danger)
    }

    /** 页脚状态脚注：写失败说明（widget-states 镜头，§5.2 新增文案）。 */
    override fun footerSuffix(
        context: Context,
        projection: JSONObject,
        nowMillis: Long,
    ): String? {
        val habits = projection.optJSONObject("habits") ?: return null
        val rows = habits.optJSONArray("rows") ?: return null
        for (i in 0 until rows.length()) {
            val row = rows.optJSONObject(i) ?: continue
            if (DashboardWidgetProvider.stringOrEmpty(row, "writeError").isNotEmpty()) {
                return context.getString(R.string.widget_write_failed_note)
            }
        }
        return null
    }

    companion object {
        /** 动作码（与 Dart `kWidgetActions` 逐字一致）。 */
        const val ACTION_HABIT_CHECKIN = "habit.checkin"
        const val ACTION_HABIT_UNDO_CHECKIN = "habit.undoCheckin"
    }
}

/** 记账：设备当前本月支出 1 组（整数分→元；F-05 不混收入；只读，WDG-AC-06）。 */
class LedgerWidgetProvider : CcWidgetProvider() {
    override val domainKey = "ledger"
    override val targetKey = "ledger"
    override val layoutId = R.layout.widget_ledger
    override val titleIconRes = R.drawable.widget_ic_ledger

    override fun domainTitle() = "本月支出"

    override fun emptyText(context: Context) =
        context.getString(R.string.widget_empty_ledger)

    override fun renderDomain(
        context: Context,
        views: RemoteViews,
        projection: JSONObject,
        capacity: Int,
        palette: WidgetPalette,
    ) {
        val ledger = projection.optJSONObject("ledger") ?: JSONObject()
        val expenseFen = ledger.optLong("expenseFen", 0L)
        val monthKey = ledger.optString("monthKey", "")
        // 完整金额（分→元两位小数；关键值不截断 §6.4）；本月无支出如实标注。
        views.setTextViewText(R.id.widget_value, formatYuan(expenseFen))
        views.setTextColor(R.id.widget_value, palette.text)
        val note = if (expenseFen == 0L) {
            context.getString(R.string.widget_ledger_no_expense, monthKey)
        } else {
            monthKey
        }
        views.setTextViewText(R.id.widget_value_note, note)
        views.setTextColor(R.id.widget_value_note, palette.textSub)
    }

    /** 分 → 元（整数分换算，无浮点累加；负值如实带负号）。 */
    private fun formatYuan(fen: Long): String {
        // 字符串分组保持整数分精度，Long.MIN_VALUE 也不走 abs 溢出。
        val digits = fen.toString().removePrefix("-").padStart(3, '0')
        val yuan = digits.dropLast(2).reversed().chunked(3).joinToString(",").reversed()
        val text = "$yuan.${digits.takeLast(2)}"
        return if (fen < 0) "-¥$text" else "¥$text"
    }
}

/** 体重：最新值 + 真实变化（只 1 条不造变化；只读，WDG-AC-07）。 */
class WeightWidgetProvider : CcWidgetProvider() {
    override val domainKey = "weight"
    override val targetKey = "weight"
    override val layoutId = R.layout.widget_weight
    override val titleIconRes = R.drawable.widget_ic_weight

    override fun domainTitle() = "体重"

    override fun emptyText(context: Context) =
        context.getString(R.string.widget_empty_weight)

    override fun renderDomain(
        context: Context,
        views: RemoteViews,
        projection: JSONObject,
        capacity: Int,
        palette: WidgetPalette,
    ) {
        val weight = projection.optJSONObject("weight") ?: JSONObject()
        val latest = weight.optString("latestDisplay", "")
        val unit = weight.optString("unit", "kg")
        val latestDate = weight.optString("latestDateKey", "")
        views.setTextViewText(R.id.widget_value, if (latest.isEmpty()) "--" else latest)
        views.setTextColor(R.id.widget_value, palette.text)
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
        views.setTextColor(R.id.widget_value_note, palette.textSub)
    }
}
