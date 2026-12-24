package com.cchelper.app.widget

import android.content.Context
import android.graphics.Color
import android.view.View
import android.widget.RemoteViews
import com.cchelper.app.R
import com.cchelper.app.widget.CcWidgetProvider.WidgetPalette

/** The snapshot supplies light/dark mode. The instance owns the design. */
fun WidgetPalette.withStyle(style: WidgetStyle): WidgetPalette {
    val dark = Color.luminance(surface) < 0.45f
    fun tone(day: String, night: String) = Color.parseColor(if (dark) night else day)
    val pine = tone("#286450", "#9ADDBA")
    val paper = copy(
        surface = tone("#FDFEFD", "#172925"), text = tone("#1C302C", "#E3EFE9"),
        textSub = tone("#62736C", "#AABDB6"), line = tone("#DFE8E2", "#30463F"),
        blue = Color.parseColor("#286450"), blueD = pine, okColor = pine,
        faint = tone("#6F8B7F", "#AABDB6"), block2 = tone("#E9F3EC", "#244039"),
        text2 = pine, style = style,
    )
    return when (style) {
        WidgetStyle.PAPER -> paper
        WidgetStyle.MOSAIC -> paper.copy(
            surface = tone("#FFFFFF", "#1C2030"), text = tone("#202031", "#F6F6FF"),
            textSub = tone("#474758", "#DBDDF0"), line = tone("#E9E9F0", "#38394E"),
            blueD = tone("#393281", "#E6E0FF"), blue = Color.parseColor("#17533E"),
            faint = tone("#50516B", "#DDDFF4"),
        )
        WidgetStyle.DUSK -> paper.copy(
            surface = tone("#192542", "#111A34"), text = Color.parseColor("#FCFAFF"),
            textSub = Color.parseColor("#C8CFE9"), line = Color.parseColor("#414F72"),
            blueD = Color.parseColor("#B6F5DE"), blue = Color.parseColor("#436286"),
            okColor = Color.parseColor("#B6F5DE"), danger = Color.parseColor("#FFB68B"),
            block2 = Color.parseColor("#36436B"), text2 = Color.WHITE, faint = Color.parseColor("#AABAD9"),
        )
    }
}

private enum class Tile(day: String, night: String) {
    SUN("#FFEB9A", "#544215"), MINT("#C7F2DA", "#164535"), SKY("#CCE7FF", "#204365"),
    MELON("#FFDCCA", "#613424"), VIOLET("#DFDBFF", "#403576");

    private val light = Color.parseColor(day)
    private val dark = Color.parseColor(night)
    fun color(p: WidgetPalette) = if (Color.luminance(p.surface) < 0.45f) dark else light
}

fun WidgetPalette.rowSurface(kind: String, index: Int): Int {
    if (style == WidgetStyle.DUSK) {
        return if (index == 0 && kind in setOf("todo", "items", "notes", "spend")) block2 else Color.TRANSPARENT
    }
    if (style == WidgetStyle.PAPER) {
        return if (index == 0 && kind in setOf("notes", "spend")) block2 else Color.TRANSPARENT
    }
    val colors = when (kind) {
        "quick" -> listOf(Tile.SUN, Tile.MINT, Tile.VIOLET, Tile.SKY)
        "items" -> listOf(Tile.MELON, Tile.SUN, Tile.MINT, Tile.SKY)
        "notes" -> listOf(Tile.SUN, Tile.VIOLET, Tile.SKY, Tile.MINT)
        "habits" -> listOf(Tile.SKY, Tile.MINT, Tile.SUN, Tile.VIOLET)
        "todo" -> listOf(Tile.MELON, Tile.SKY, Tile.VIOLET, Tile.MINT)
        "habit" -> listOf(Tile.MINT)
        "spend" -> listOf(Tile.SUN)
        else -> listOf(Tile.VIOLET, Tile.SKY, Tile.MELON, Tile.MINT)
    }
    return colors[index % colors.size].color(this)
}

fun RemoteViews.styleCard(p: WidgetPalette, kind: String, context: Context, id: Int) {
    val surface = if (p.style != WidgetStyle.MOSAIC) p.surface else when (kind) {
        "habit" -> Tile.MINT.color(p)
        "spend", "ledger" -> Tile.SUN.color(p)
        "weight" -> Tile.SKY.color(p)
        else -> p.surface
    }
    setImageViewResource(R.id.widget_background, if (p.style == WidgetStyle.PAPER)
        R.drawable.widget_card_background else R.drawable.widget_rounded_card)
    setInt(R.id.widget_background, "setColorFilter", surface)
    if (kind == "habit") return
    setTextColor(R.id.widget_config, p.blueD)
    setOnClickPendingIntent(R.id.widget_config, DashboardWidgetProvider.configureIntent(context, id))
    if (kind == "quick") return
    val lake = p.style == WidgetStyle.DUSK && kind !in setOf("habit", "spend")
    setViewVisibility(R.id.widget_art, if (lake) View.VISIBLE else View.GONE)
    if (lake) {
        setImageViewResource(R.id.widget_art, R.drawable.widget_lake)
        setInt(R.id.widget_art, "setImageAlpha", if (kind == "overview" || kind == "schedule") 160 else 255)
    }
}

fun RemoteViews.styleRow(context: Context, root: Int, surface: Int) {
    val show = surface != Color.TRANSPARENT
    setViewVisibility(R.id.widget_patch, if (show) View.VISIBLE else View.GONE)
    if (show) {
        setInt(R.id.widget_patch, "setColorFilter", surface)
        val pad = (context.resources.displayMetrics.density * 9).toInt()
        setViewPadding(root, pad, 0, pad, 0)
    }
}
