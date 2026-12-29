package com.cchelper.app.widget

import android.app.Activity
import android.app.Instrumentation
import android.content.Context
import android.content.res.Configuration
import android.graphics.Bitmap
import android.graphics.Canvas
import android.os.Bundle
import android.view.View
import android.view.ViewGroup
import android.widget.FrameLayout
import android.widget.TextView
import com.cchelper.app.R
import org.json.JSONArray
import org.json.JSONObject
import java.io.File

/** Real Android RemoteViews apply/reapply checks; runs only in the isolated app. */
class WidgetRenderInstrumentation : Instrumentation() {
    private var assertions = 0
    override fun onCreate(arguments: Bundle?) { super.onCreate(arguments); start() }
    override fun onStart() {
        val result = Bundle()
        try {
            check(targetContext.packageName == "com.cchelper.app.widgettest") { "Requires -PwidgetTestApp=true" }
            var failure: Throwable? = null
            runOnMainSync {
                try {
                    verify()
                } catch (error: Throwable) {
                    failure = error
                }
            }
            failure?.let { throw it }
            result.putString("stream", "PASS: $assertions assertions; real apply/reapply, config isolation, geometry and PNG captures\n")
            finish(Activity.RESULT_OK, result)
        } catch (error: Throwable) {
            result.putString("stream", "FAIL: ${error.stackTraceToString()}\n")
            finish(Activity.RESULT_CANCELED, result)
        }
    }
    private fun requireThat(value: Boolean, message: String) { assertions++; check(value) { message } }
    private fun fixture(): JSONObject {
        val today = java.text.SimpleDateFormat("yyyy-MM-dd", java.util.Locale.US).format(java.util.Date())
        val month = today.take(7)
        val common = JSONObject().put("id", "fixture-todo").put("title", "取快递")
            .put("name", "牛奶").put("dueDate", today).put("days", 1)
            .put("writeError", JSONObject.NULL).put("completedAt", JSONObject.NULL)
        val habits = JSONArray().put(JSONObject().put("id", "habit-a").put("name", "阅读")
            .put("doneToday", false).put("streak", 7).put("writeError", JSONObject.NULL))
            .put(JSONObject().put("id", "habit-b").put("name", "跑步").put("doneToday", true).put("streak", 2))
        val scheduleRow = JSONObject(common.toString()).put("module", "todo").put("subtitle", "今天 · 16:00")
            .put("group", "待办").put("action", "todo.complete")
        val range = JSONObject().put("status", "ok").put("total", 4).put("errors", JSONArray())
            .put("dateRows", JSONArray().put(scheduleRow)).put("moduleRows", JSONArray().put(scheduleRow))
        return JSONObject().put("schema", 1).put("dateKey", today).put("monthKey", month)
            .put("zone", java.util.TimeZone.getDefault().id).put("computedAtMillis", System.currentTimeMillis())
            .put("errors", JSONObject())
            .put("todo", JSONObject().put("openTotal", 4).put("today", 4).put("rows", JSONArray().put(common)))
            .put("items", JSONObject().put("total", 1).put("todayCount", 1).put("rows", JSONArray().put(common)))
            .put("notes", JSONObject().put("total", 1).put("rows", JSONArray().put(common)))
            .put("habits", JSONObject().put("total", 2).put("rows", habits))
            .put("ledger", JSONObject().put("expenseFen", 38600).put("monthKey", month))
            .put("weight", JSONObject().put("latestDisplay", "68.4").put("unit", "kg"))
            .put("dashboard", JSONObject().put("grouping", "module").put("groupingStatus", "ok")
                .put("schedule", JSONObject().put("today", range).put("next7Days", range).put("undated", range))
                .put("habits", JSONObject().put("status", "ok").put("total", 2).put("dateKey", today).put("rows", habits))
                .put("ledger", JSONObject().put("status", "ok").put("todayExpenseFen", 3600).put("monthExpenseFen", 38600).put("dateKey", today).put("monthKey", month)))
    }
    private fun render(context: Context, provider: CcWidgetProvider, data: JSONObject?, id: Int = 90001): View =
        provider.buildViews(context, data, 3, id).apply(context, FrameLayout(context))
    private fun texts(view: View): List<String> = if (view.visibility != View.VISIBLE) emptyList() else
        (if (view is TextView) listOf(view.text.toString()) else emptyList()) +
            (if (view is ViewGroup) (0 until view.childCount).flatMap { texts(view.getChildAt(it)) } else emptyList())
    private fun verifyHabit(view: View, name: String, action: String) {
        val root = view.findViewById<View>(R.id.widget_root)
        requireThat(texts(view) == listOf(name), "single habit expected $name, got ${texts(view)}")
        requireThat(root.hasOnClickListeners() && root.contentDescription == action,
            "single habit expected action $action, got ${root.contentDescription}")
    }
    private fun verify() {
        val c = targetContext
        val fixture = fixture()
        val original = WidgetInstanceConfig(range = "next7Days", grouping = "date", habitId = "habit-a")
        requireThat(WidgetInstanceStore.save(c, 90001, original), "save A")
        requireThat(WidgetInstanceStore.save(c, 90002, WidgetInstanceConfig(habitId = "habit-b", spendRange = "month")), "save B")
        requireThat(WidgetInstanceStore.read(c, 90001) == original, "B must not overwrite A")
        WidgetInstanceStore.delete(c, 90002)
        requireThat(WidgetInstanceStore.read(c, 90002) == WidgetInstanceConfig(), "deletion clears only B")
        requireThat(WidgetInstanceStore.read(c, 90001) == original, "A survives B deletion")
        requireThat(WidgetInstanceConfig.parse("{broken") == WidgetInstanceConfig(), "corrupt config defaults")
        requireThat(WidgetInstanceConfig.parse("{\"habitId\":null}").habitId == "", "null ID is not literal null")
        requireThat(WidgetInstanceConfig.parse("""{"habitId":"old","spendRange":"month"}""") ==
            WidgetInstanceConfig(habitId = "old", spendRange = "month"), "legacy selections survive migration")
        requireThat(WidgetInstanceConfig.parse("""{"style":"bad"}""").style == WidgetStyle.PAPER, "unknown style defaults")
        val alternate = original.copy(style = WidgetStyle.DUSK)
        requireThat(WidgetInstanceStore.save(c, 90002, alternate), "save alternate style")
        requireThat(WidgetInstanceStore.read(c, 90002) == alternate && WidgetInstanceStore.read(c, 90001) == original,
            "instances have independent styles")
        val samples = JSONObject(fixture.toString())
        for (key in listOf("items", "notes", "todo")) {
            val rows = samples.getJSONObject(key).getJSONArray("rows")
            for ((i, name) in listOf("寄出礼物", "周末露营", "预约体检").withIndex()) {
                rows.put(JSONObject(rows.getJSONObject(0).toString()).put("name", name).put("title", name)
                    .put("id", "$key-$i").put("updatedAt", System.currentTimeMillis()))
            }
            samples.getJSONObject(key).put("total", 4)
        }
        val day = samples.getJSONObject("dashboard").getJSONObject("schedule").getJSONObject("next7Days")
        day.getJSONArray("dateRows").put(JSONObject().put("id", "milk").put("module", "items")
            .put("title", "鲜牛奶").put("group", "物品").put("subtitle", "还剩 3 天").put("action", ""))
        requireThat(CcWidgetProviders.all.size == 11, "gallery must include eleven providers")
        for (provider in CcWidgetProviders.all) {
            val kind = provider.widgetKind
            val height = when (kind) {
                "quick" -> 72
                "weight", "ledger" -> 144
                "overview" -> 344
                "habit", "spend" -> 160
                "schedule" -> 216
                else -> 248
            }
            val width = if (kind in setOf("habit", "spend")) 156 else 300
            val view = render(c, provider, samples)
            val palettes = mutableSetOf<Int>()
            for (style in WidgetStyle.entries) {
                val config = original.copy(style = style)
                requireThat(WidgetInstanceConfig.parse(config.toJson()) == config, "style roundtrip $style")
                provider.buildViews(c, samples, 3, 90001, config).reapply(c, view)
                if (provider is SingleHabitWidgetProvider) {
                    verifyHabit(view, "阅读", "阅读，打卡")
                    palettes.add(view.findViewById<TextView>(R.id.single_label).currentTextColor)
                } else {
                    val option = view.findViewById<TextView>(R.id.widget_config)
                    requireThat(option.hasOnClickListeners(), "style picker $kind $style")
                    palettes.add(option.currentTextColor)
                }
                capture(c, view, width, height, "$kind-" + style.key)
            }
            requireThat(palettes.size == 3, "three different styles for $kind")
            provider.buildViews(c, samples, 3, 90001).reapply(c, view)
            requireThat(texts(view) == texts(render(c, provider, samples)), "style reset $kind")
        }
        for (provider in CcWidgetProviders.all.take(6)) {
            val view = render(c, provider, fixture)
            requireThat(texts(view).none { it.contains("操作失败") }, "${provider.domainKey} JSON null is not an error")
            for (state in listOf("empty", "readError")) {
                val next = JSONObject(fixture.toString())
                next.getJSONObject("errors").put(provider.domainKey, state)
                provider.buildViews(c, next, 3).reapply(c, view)
                val rows = view.findViewById<ViewGroup>(R.id.widget_row_container)
                if (rows != null) requireThat(rows.childCount == 1 && rows.findViewById<View>(R.id.empty_icon) != null && rows.findViewById<View>(R.id.widget_row_root) == null, "${provider.domainKey} stale rows after $state")
                val value = view.findViewById<TextView>(R.id.widget_value)
                if (value != null) requireThat(value.text.isEmpty(), "${provider.domainKey} stale value after $state")
                if (state == "readError") requireThat(texts(view).any { it.contains("读取失败") }, "visible read error")
            }
            provider.buildViews(c, null, 3, 90001).reapply(c, view)
            requireThat(texts(view).any { it.contains("打开应用") }, "null placeholder")
            provider.buildViews(c, fixture, 3).reapply(c, view)
            provider.buildViews(c, fixture, 3).reapply(c, view)
            view.findViewById<ViewGroup>(R.id.widget_row_container)?.let {
                requireThat(it.childCount == if (provider.domainKey == "habits") 2 else 1, "reapply must not duplicate rows")
            }
        }
        val undo = JSONObject(fixture.toString())
        undo.getJSONObject("todo").getJSONArray("rows").getJSONObject(0)
            .put("completedAt", System.currentTimeMillis()).put("undoExpiresAt", System.currentTimeMillis() + 15000)
        requireThat(texts(render(c, TodoWidgetProvider(), undo)).any { it.contains("另有 4") }, "undo rows do not reduce pending tail")
        for (provider in CcWidgetProviders.all.drop(6).take(4)) {
            val view = render(c, provider, fixture)
            provider.buildViews(c, null, 3, 90001).reapply(c, view)
            requireThat(texts(view).none { it == "取快递" || it == "阅读" || it == "¥36.00" }, "new widget stale reapply ${provider.javaClass.simpleName}")
            provider.buildViews(c, fixture, 3, 90001).reapply(c, view)
            val first = texts(view)
            provider.buildViews(c, fixture, 3, 90001).reapply(c, view)
            requireThat(texts(view) == first, "new widget reapply is idempotent")
        }
        WidgetInstanceStore.save(c, 90002, WidgetInstanceConfig(habitId = "habit-b"))
        requireThat(texts(render(c, SingleHabitWidgetProvider(), fixture, 90001)).contains("阅读"), "habit A")
        verifyHabit(render(c, SingleHabitWidgetProvider(), fixture, 90002), "跑步", "跑步，撤销打卡")
        requireThat(
            WidgetInstanceStore.save(c, 90001, original.copy(range = "today", grouping = "module")),
            "update A config")
        val refreshedA = render(c, OverviewWidgetProvider(), fixture, 90001)
        requireThat(texts(refreshedA).any { it.contains("今天 · 模块分组") }, "updated instance refreshes")
        requireThat(WidgetInstanceStore.read(c, 90002) == WidgetInstanceConfig(habitId = "habit-b"), "B config stays isolated after A update")
        WidgetInstanceStore.delete(c, 90002)
        requireThat(WidgetInstanceStore.read(c, 90002) == WidgetInstanceConfig(), "removed instance clears config")
        requireThat(WidgetInstanceStore.read(c, 90001).range == "today", "A survives B removal")
        val removed = JSONObject(fixture.toString())
        removed.getJSONObject("dashboard").getJSONObject("habits").put("rows", JSONArray())
        verifyHabit(render(c, SingleHabitWidgetProvider(), removed), "选择习惯", "选择习惯")
        for (scale in listOf(1f, 1.5f)) {
            val config = Configuration(c.resources.configuration).apply { fontScale = scale }
            val context = c.createConfigurationContext(config)
            val cases = listOf(Triple(ScheduleWidgetProvider(), 250, 216), Triple(SingleHabitWidgetProvider(), 110, 160),
                Triple(SpendWidgetProvider(), 110, 160), Triple(OverviewWidgetProvider(), 300, 344), Triple(QuickActionsWidgetProvider(), 250, 72))
            for ((provider, width, height) in cases) {
                val view = render(context, provider, fixture)
                capture(context, view, width, height, "${provider.javaClass.simpleName}-$scale")
                if (provider is DashboardWidgetProvider) {
                    val failed = JSONObject(fixture.toString())
                    val dashboard = failed.getJSONObject("dashboard")
                    for (range in listOf("today", "next7Days", "undated")) {
                        dashboard.getJSONObject("schedule").getJSONObject(range).put("status", "partial")
                            .put("errors", JSONArray().put("todo").put("items"))
                    }
                    dashboard.getJSONObject("habits").put("status", "readError")
                    dashboard.getJSONObject("ledger").put("status", "readError")
                    val errorView = render(context, provider, failed)
                    if (provider is SingleHabitWidgetProvider) {
                        verifyHabit(errorView, "打开更新", "打开更新")
                    } else requireThat(texts(errorView).any { it.contains("读取失败") }, "visible read error at $scale in ${provider.javaClass.simpleName}")
                    capture(context, errorView, width, height, "${provider.javaClass.simpleName}-error-$scale")
                }
            }
            val deletedView = render(context, SingleHabitWidgetProvider(), removed)
            verifyHabit(deletedView, "选择习惯", "选择习惯")
            val writeFailed = JSONObject(fixture.toString())
            writeFailed.getJSONObject("dashboard").getJSONObject("habits").getJSONArray("rows").getJSONObject(0).put("writeError", "storage_error")
            verifyHabit(render(context, SingleHabitWidgetProvider(), writeFailed), "点击重试", "点击重试，打卡")
            val stale = JSONObject(fixture.toString()).put("dateKey", "2026-12-01")
            stale.getJSONObject("dashboard").getJSONObject("ledger").put("dateKey", "2026-12-01")
            val staleView = render(context, SpendWidgetProvider(), stale)
            requireThat(texts(staleView).contains("上次支出") && texts(staleView).contains("2026-12-01"), "compact stale spend identifies actual day")
            capture(context, staleView, 110, 160, "SpendWidgetProvider-stale-$scale")
        }
        val dark = JSONObject(fixture.toString()).put("theme", JSONObject()
            .put("surface", "#16181C").put("text", "#F6F7F8").put("textSub", "#A9AEB8")
            .put("blue", "#2563EB").put("blueD", "#8BAEFF").put("block2", "#2E3138"))
        capture(c, render(c, OverviewWidgetProvider(), dark), 300, 344, "OverviewWidgetProvider-dark")
        capture(c, render(c, SingleHabitWidgetProvider(), dark), 110, 160, "SingleHabitWidgetProvider-dark")
        // Only the isolated test app gets this synthetic read-only snapshot.
        WidgetProjectionNative.writeProjectionAtomic(c, fixture.toString())
        WidgetInstanceStore.delete(c, 90001); WidgetInstanceStore.delete(c, 90002)
    }
    private fun capture(context: Context, view: View, width: Int, height: Int, name: String) {
        val d = context.resources.displayMetrics.density
        val w = (width * d).toInt(); val h = (height * d).toInt()
        view.measure(View.MeasureSpec.makeMeasureSpec(w, View.MeasureSpec.EXACTLY), View.MeasureSpec.makeMeasureSpec(h, View.MeasureSpec.EXACTLY))
        view.layout(0, 0, w, h)
        fun inspect(node: View, clippedBottom: Int, offset: Int) {
            if (node.visibility != View.VISIBLE) return
            val top = offset + node.top
            if (node is TextView && node.text.isNotEmpty()) {
                requireThat(top + node.height <= clippedBottom + 2, "$name clipped text ${node.text}: ${top + node.height} > $clippedBottom")
            }
            if (node is ViewGroup) for (i in 0 until node.childCount) inspect(node.getChildAt(i), minOf(clippedBottom, top + node.height), top)
        }
        inspect(view, h, 0)
        val bitmap = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
        view.draw(Canvas(bitmap))
        val directory = File(context.getExternalFilesDir(null), "widget-render-checks").apply { mkdirs() }
        File(directory, "$name.png").outputStream().use { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) }
        bitmap.recycle()
    }
}
