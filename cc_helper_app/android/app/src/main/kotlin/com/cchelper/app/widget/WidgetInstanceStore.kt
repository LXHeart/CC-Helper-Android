package com.cchelper.app.widget

import android.content.Context
import org.json.JSONObject

/** Device-local presentation only. Host IDs must never be restored on another device. */
data class WidgetInstanceConfig(
    val range: String = "today",
    val grouping: String = "followApp",
    val habitId: String = "",
    val spendRange: String = "today",
) {
    fun toJson() = JSONObject().put("range", range).put("grouping", grouping)
        .put("habitId", habitId).put("spendRange", spendRange).toString()

    companion object {
        fun parse(raw: String?): WidgetInstanceConfig = try {
            val obj = JSONObject(raw ?: "{}")
            WidgetInstanceConfig(
                obj.optString("range").takeIf { it in setOf("today", "next7Days", "undated") } ?: "today",
                obj.optString("grouping").takeIf { it in setOf("followApp", "date", "module") } ?: "followApp",
                DashboardWidgetProvider.stringOrEmpty(obj, "habitId"),
                obj.optString("spendRange").takeIf { it in setOf("today", "month") } ?: "today",
            )
        } catch (_: Exception) { WidgetInstanceConfig() }
    }
}

object WidgetInstanceStore {
    const val PREFS = "cc_widget_instances"
    fun read(context: Context, id: Int) = WidgetInstanceConfig.parse(
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getString(id.toString(), null),
    )
    fun save(context: Context, id: Int, value: WidgetInstanceConfig): Boolean =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
            .putString(id.toString(), value.toJson()).commit()
    fun delete(context: Context, id: Int) {
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().remove(id.toString()).apply()
    }
}
