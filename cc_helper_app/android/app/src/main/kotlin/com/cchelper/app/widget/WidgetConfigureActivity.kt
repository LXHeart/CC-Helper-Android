package com.cchelper.app.widget

import android.app.Activity
import android.appwidget.AppWidgetManager
import android.content.Intent
import android.content.res.ColorStateList
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Typeface
import android.view.View
import android.graphics.drawable.GradientDrawable
import android.os.Bundle
import android.widget.*
import com.cchelper.app.widget.CcWidgetProvider.WidgetPalette
import com.cchelper.app.MainActivity

/** Shared instance editor. Only Save commits; cancel/back leave prior choices intact. */
class WidgetConfigureActivity : Activity() {
    private var widgetId = AppWidgetManager.INVALID_APPWIDGET_ID
    private lateinit var content: LinearLayout
    private lateinit var palette: WidgetPalette
    private var selectedHabit = ""
    private var validHabitIds = emptySet<String>()
    private var projectionHash = 0
    private var habitSelection: (() -> String)? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setResult(RESULT_CANCELED)
        widgetId = intent.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, AppWidgetManager.INVALID_APPWIDGET_ID)
        val info = AppWidgetManager.getInstance(this).getAppWidgetInfo(widgetId)
        val provider = CcWidgetProviders.all.firstOrNull { it.javaClass.name == info?.provider?.className }
        if (widgetId == AppWidgetManager.INVALID_APPWIDGET_ID || info == null || info.provider.packageName != packageName || provider == null) {
            finish(); return
        }
        val kind = provider.widgetKind
        val projection = WidgetProjectionNative.readProjection(this)
        projectionHash = projection.toString().hashCode()
        palette = provider.paletteOf(projection).withStyle(WidgetStyle.PAPER)
        val config = WidgetInstanceStore.read(this, widgetId)
        selectedHabit = savedInstanceState?.getString("habitId") ?: config.habitId
        val scroll = ScrollView(this).apply { setBackgroundColor(palette.surface) }
        content = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(24), dp(18), dp(24), dp(28))
            setBackgroundColor(palette.surface)
        }
        scroll.addView(content)
        setContentView(scroll)
        scroll.setOnApplyWindowInsetsListener { view, insets ->
            view.setPadding(0, insets.systemWindowInsetTop, 0, insets.systemWindowInsetBottom)
            insets
        }
        heading("配置${provider.domainTitle()}", 22)
        text("只影响这张桌面卡片", 14)
        val style = choices(
            "小组件样式",
            WidgetStyle.entries.map { it.label },
            WidgetStyle.entries.map { it.key },
            savedInstanceState?.getString("style") ?: config.style.key,
        )
        val preview = ImageView(this).apply {
            adjustViewBounds = true
            maxHeight = dp(220)
            setPadding(dp(12), dp(12), dp(12), dp(12))
            background = GradientDrawable().apply {
                setColor(palette.block2)
                cornerRadius = dp(18).toFloat()
            }
            scaleType = ImageView.ScaleType.FIT_CENTER
        }
        content.addView(preview, LinearLayout.LayoutParams(-1, -2).apply {
            topMargin = dp(12)
        })
        fun refreshStylePreview() {
            val choice = WidgetStyle.fromKey(style.second()) ?: config.style
            val width = when (kind) { "habit" -> 72; "spend" -> 156; else -> 300 }
            val height = when (kind) {
                "overview" -> 344
                "schedule" -> 216
                "habit" -> 72
                "spend" -> 160
                "quick" -> 72
                "ledger", "weight" -> 144
                else -> 248
            }
            // Rasterize the same RemoteViews so touching the preview cannot trigger a write.
            val view = provider.buildViews(this, projection, 3, widgetId, config.copy(style = choice))
                .apply(this, FrameLayout(this))
            val w = dp(width)
            val h = dp(height)
            view.measure(View.MeasureSpec.makeMeasureSpec(w, View.MeasureSpec.EXACTLY),
                View.MeasureSpec.makeMeasureSpec(h, View.MeasureSpec.EXACTLY))
            view.layout(0, 0, w, h)
            val bitmap = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
            view.draw(Canvas(bitmap))
            preview.setImageBitmap(bitmap)
            preview.contentDescription = choice.label + "预览"
        }
        style.first.setOnCheckedChangeListener { _, _ -> refreshStylePreview() }
        refreshStylePreview()
        val range = if (kind in setOf("schedule", "overview")) choices(
            "安排范围", listOf("今天", "未来7天", "未定日期"), listOf("today", "next7Days", "undated"),
            savedInstanceState?.getString("range") ?: config.range,
        ) else null
        val grouping = if (range != null) choices(
            "排列方式", listOf("跟随应用设置", "按日期混排", "按模块分组"), listOf("followApp", "date", "module"),
            savedInstanceState?.getString("grouping") ?: config.grouping,
        ) else null
        if (range != null) text("今天包含逾期待办、临期物品和今日习惯。未来7天从明天起算；未定日期仅含待办。", 13)
        val spend = if (kind in setOf("spend", "overview")) choices(
            "支出主数字", listOf("今天", "本月"), listOf("today", "month"),
            savedInstanceState?.getString("spendRange") ?: config.spendRange,
        ) else null
        if (kind in setOf("habit", "overview")) {
            heading("固定关注的习惯", 17)
            val habits = projection?.optJSONObject("dashboard")?.optJSONObject("habits")
            val rows = habits?.optJSONArray("rows")
            val names = mutableListOf(if (kind == "overview") "暂不选择" else "请选择习惯")
            val ids = mutableListOf("")
            if (habits?.optString("status") in setOf("ok", "empty")) {
                for (i in 0 until (rows?.length() ?: 0)) {
                    val row = rows?.optJSONObject(i) ?: continue
                    names.add(row.optString("name")); ids.add(row.optString("id"))
                }
            }
            validHabitIds = ids.filter { it.isNotEmpty() }.toSet()
            if (selectedHabit.isNotEmpty() && selectedHabit !in ids) {
                names.add("原习惯不可用，请重新选择"); ids.add(selectedHabit)
            }
            val habitChoice = choices("选择习惯", names, ids, selectedHabit)
            habitSelection = habitChoice.second
            if (validHabitIds.isEmpty() || habits?.optString("status") == "readError") {
                text(if (habits?.optString("status") == "readError") "习惯读取失败。打开应用刷新后再配置。" else "还没有可选习惯。先在应用中添加，再回来选择。", 14)
                button("打开习惯", false) {
                    startActivity(Intent(this, MainActivity::class.java).putExtra(CcWidgetProvider.EXTRA_WIDGET_TARGET, "habits"))
                }
            }
        }
        button("保存到这张卡片", true) {
            selectedHabit = habitSelection?.invoke() ?: selectedHabit
            if (habitSelection != null && selectedHabit != config.habitId &&
                selectedHabit.isNotEmpty() && selectedHabit !in validHabitIds) {
                Toast.makeText(this, "请重新选择可用的习惯", Toast.LENGTH_SHORT).show()
                return@button
            }
            val manager = AppWidgetManager.getInstance(this)
            if (manager.getAppWidgetInfo(widgetId)?.provider != info.provider) {
                finish()
                return@button
            }
            val saved = WidgetInstanceStore.save(this, widgetId, WidgetInstanceConfig(
                range?.second?.invoke() ?: config.range,
                grouping?.second?.invoke() ?: config.grouping,
                selectedHabit,
                spend?.second?.invoke() ?: config.spendRange,
                WidgetStyle.fromKey(style.second()) ?: config.style,
            ))
            if (!saved) { Toast.makeText(this, "设置未保存，请重试", Toast.LENGTH_SHORT).show(); return@button }
            provider.renderAll(this, manager, intArrayOf(widgetId))
            setResult(RESULT_OK, Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, widgetId))
            finish()
        }
        button("取消", false) { finish() }
        // Rotation is locked for the app, but Android can still recreate the activity.
        stateReaders = mapOf("style" to style.second,
            "range" to { range?.second?.invoke() ?: config.range },
            "grouping" to { grouping?.second?.invoke() ?: config.grouping },
            "spendRange" to { spend?.second?.invoke() ?: config.spendRange })
    }

    override fun onResume() {
        super.onResume()
        if (::content.isInitialized && WidgetProjectionNative.readProjection(this).toString().hashCode() != projectionHash) recreate()
    }

    private var stateReaders = emptyMap<String, () -> String>()
    override fun onSaveInstanceState(outState: Bundle) {
        super.onSaveInstanceState(outState)
        stateReaders.forEach { (key, read) -> outState.putString(key, read()) }
        outState.putString("habitId", habitSelection?.invoke() ?: selectedHabit)
    }
    private fun choices(title: String, labels: List<String>, values: List<String>, selected: String): Pair<RadioGroup, () -> String> {
        heading(title, 17)
        val group = RadioGroup(this)
        val inline = title == "小组件样式" && resources.configuration.screenWidthDp >= 360 && resources.configuration.fontScale <= 1.1f
        if (inline) group.orientation = RadioGroup.HORIZONTAL
        labels.forEachIndexed { index, label ->
            group.addView(RadioButton(this).apply {
                id = android.view.View.generateViewId(); text = label; textSize = 16f
                minHeight = dp(48); setTextColor(palette.text)
                buttonTintList = ColorStateList(arrayOf(intArrayOf(android.R.attr.state_checked), intArrayOf()), intArrayOf(palette.blueD, palette.textSub))
                if (inline) {
                    textSize = 13f
                    layoutParams = RadioGroup.LayoutParams(0, -2, 1f)
                }
                tag = values[index]
            })
        }
        content.addView(group)
        val idx = values.indexOf(selected).coerceAtLeast(0)
        group.check(group.getChildAt(idx).id)
        return group to { group.findViewById<RadioButton>(group.checkedRadioButtonId)?.tag as? String ?: values[0] }
    }
    private fun heading(label: String, size: Int) = text(label, size, true)
    private fun text(label: String, size: Int, bold: Boolean = false) {
        content.addView(TextView(this).apply {
            text = label; textSize = size.toFloat(); setTextColor(if (bold) palette.text else palette.textSub)
            if (bold) setTypeface(typeface, Typeface.BOLD)
            setPadding(0, dp(if (bold) 18 else 8), 0, dp(4))
        })
    }
    private fun button(label: String, primary: Boolean, action: () -> Unit) {
        content.addView(Button(this).apply {
            text = label
            isAllCaps = false
            textSize = 16f
            minHeight = dp(48)
            stateListAnimator = null
            elevation = 0f
            setTextColor(if (primary) android.graphics.Color.WHITE else palette.blueD)
            background = GradientDrawable().apply { setColor(if (primary) palette.blue else palette.surface); cornerRadius = dp(16).toFloat() }
            setOnClickListener { action() }
        }, LinearLayout.LayoutParams(-1, dp(52)).apply { topMargin = dp(16) })
    }
    private fun dp(value: Int) = (value * resources.displayMetrics.density).toInt()
}
