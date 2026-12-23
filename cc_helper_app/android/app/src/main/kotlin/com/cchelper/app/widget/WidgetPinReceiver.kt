package com.cchelper.app.widget

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import java.util.UUID

/** Android assigns the instance ID only after the user accepts the launcher prompt. */
class WidgetPinReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val id = intent.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, AppWidgetManager.INVALID_APPWIDGET_ID)
        val manager = AppWidgetManager.getInstance(context)
        val component = manager.getAppWidgetInfo(id)?.provider ?: return
        val provider = CcWidgetProviders.all.firstOrNull { it.javaClass.name == intent.getStringExtra("provider") } ?: return
        if (component != ComponentName(context, provider.javaClass)) return
        val style = WidgetStyle.fromKey(intent.getStringExtra("style")) ?: return
        // A launcher may already have opened the instance editor. Its explicit choice wins.
        if (context.getSharedPreferences(WidgetInstanceStore.PREFS, Context.MODE_PRIVATE).contains(id.toString())) return
        if (WidgetInstanceStore.save(context, id, WidgetInstanceConfig(style = style))) {
            provider.renderAll(context, manager, intArrayOf(id))
        }
    }

    companion object {
        fun callback(context: Context, provider: String, style: WidgetStyle): PendingIntent {
            val intent = Intent(context, WidgetPinReceiver::class.java).apply {
                data = Uri.parse("cchelper://widget-pin/${UUID.randomUUID()}")
                putExtra("provider", provider)
                putExtra("style", style.key)
            }
            // The launcher must be able to fill in EXTRA_APPWIDGET_ID.
            val mutable = if (Build.VERSION.SDK_INT >= 31) PendingIntent.FLAG_MUTABLE else 0
            return PendingIntent.getBroadcast(context, 0, intent, PendingIntent.FLAG_ONE_SHOT or mutable)
        }
    }
}
