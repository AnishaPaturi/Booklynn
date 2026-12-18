package com.example.reading_sanctuary_app

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.content.Intent
import android.view.View
import android.widget.RemoteViews
import java.util.Locale

class AudiobookNowPlayingWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        ids.forEach { id -> render(context, manager, id) }
    }

    private fun formatClock(ms: Int): String {
        val seconds = (ms / 1000).coerceAtLeast(0)
        val hours = seconds / 3600
        val minutes = (seconds % 3600) / 60
        val secs = seconds % 60
        return if (hours > 0) String.format(Locale.US, "%d:%02d:%02d", hours, minutes, secs)
        else String.format(Locale.US, "%02d:%02d", minutes, secs)
    }

    private fun render(context: Context, manager: AppWidgetManager, id: Int) {
        val views = RemoteViews(context.packageName, R.layout.widget_audiobook_now_playing)
        val signedIn = BooklynnWidgetData.signedIn(context)
        val prefs = BooklynnWidgetData.preferences(context)
        WidgetSnapshots.applyBackground(context, views, WidgetSnapshots.dark(context))
        if (!signedIn) {
            views.setTextViewText(R.id.widget_title, "Booklynn")
            views.setTextViewText(R.id.widget_author, "Sign in to Booklynn to listen.")
            views.setTextViewText(R.id.widget_chapter, "")
            views.setTextViewText(R.id.widget_times, "")
            views.setTextViewText(R.id.widget_speed, "")
            views.setViewVisibility(R.id.widget_controls, View.GONE)
            views.setViewVisibility(R.id.widget_times, View.GONE)
            views.setViewVisibility(R.id.widget_speed, View.GONE)
            views.setOnClickPendingIntent(R.id.widget_container,
                WidgetSnapshots.openApp(context, id, "/home"))
            manager.updateAppWidget(id, views)
            return
        }
        val payload = WidgetSnapshots.payload(context, "now_playing")
        val legacy = LauncherAudioCommands.state(context)
        val catalog = BooklynnWidgetData.list(context, "listening_catalog")
        val match = catalog.optJSONObject(0)
        val route = payload?.optString("route")?.ifBlank { legacy.optString("route") }
            ?: legacy.optString("route").ifBlank { match?.optString("route").orEmpty() }
        val title = payload?.optString("title")?.ifBlank { legacy.optString("title") }
            ?.ifBlank { match?.optString("title").orEmpty() }
            ?: legacy.optString("title").ifBlank { match?.optString("title") ?: "No Audiobook Playing" }
        val author = payload?.optString("author")?.ifBlank { legacy.optString("author") }
            ?.ifBlank { match?.optString("author").orEmpty() }
            ?: legacy.optString("author").ifBlank { "Booklynn" }
        val narrator = payload?.optString("narrator").orEmpty()
        val subtitleParts = mutableListOf<String>()
        if (author.isNotBlank()) subtitleParts.add(author)
        if (narrator.isNotBlank()) subtitleParts.add("Narrated by $narrator")
        val subtitle = subtitleParts.joinToString(" · ").ifBlank { "Booklynn Audiobook" }
        val coverPath = payload?.optString("cover")?.ifBlank { legacy.optString("cover") }
            ?.ifBlank { match?.optString("cover").orEmpty() }
            ?: legacy.optString("cover").ifBlank { match?.optString("cover").orEmpty() }
        val playing = payload?.optBoolean("isPlaying") ?: legacy.optBoolean("playing")
        val buffering = payload?.optBoolean("buffering") ?: legacy.optBoolean("buffering")
        val error = payload?.optString("error")?.ifBlank { legacy.optString("error").orEmpty() }
            ?: legacy.optString("error").orEmpty()
        val positionMs = payload?.optInt("positionMs") ?: legacy.optInt("positionMs")
        val durationMs = payload?.optInt("durationMs") ?: legacy.optInt("durationMs")
        val remainingMs = payload?.optInt("remainingMs")
            ?: legacy.optInt("remainingMs", (durationMs - positionMs).coerceAtLeast(0))
        val speed = payload?.optString("speed")?.ifBlank { legacy.optString("speed") }
            ?.ifBlank { prefs.getString("now_playing_speed", "").orEmpty() }
            ?: legacy.optString("speed")
        val chapterTitle = payload?.optString("chapterTitle")?.ifBlank { legacy.optString("chapterTitle") }
            ?: legacy.optString("chapterTitle")
        val chapterNumber = payload?.optInt("chapterNumber") ?: legacy.optInt("chapterNumber")
        val chapterCount = payload?.optInt("chapterCount") ?: legacy.optInt("chapterCount")
        val backMs = (payload?.optInt("skipBackwardMs") ?: legacy.optInt("skipBackwardMs", 15000))
            .let { if (it > 0) it else 15000 }
        val fwdMs = (payload?.optInt("skipForwardMs") ?: legacy.optInt("skipForwardMs", 30000))
            .let { if (it > 0) it else 30000 }

        views.setTextViewText(R.id.widget_title, title)
        views.setTextViewText(R.id.widget_author, if (error.isNotBlank()) error else subtitle)
        val chapterLabel = buildString {
            if (chapterNumber > 0) {
                append("Ch. $chapterNumber")
                if (chapterCount > 0) append("/$chapterCount")
            }
            if (chapterTitle.isNotBlank()) {
                if (isNotEmpty()) append(" · ")
                append(chapterTitle)
            }
        }.ifBlank { "No chapter loaded" }
        views.setTextViewText(R.id.widget_chapter, chapterLabel)
        val stateLabel = when {
            buffering -> "Buffering"
            playing -> "Playing"
            else -> "Paused"
        }
        val timesText = if (durationMs > 0) {
            "${formatClock(positionMs)} / ${formatClock(durationMs)} · ${formatClock(remainingMs)} left · $stateLabel"
        } else stateLabel
        views.setTextViewText(R.id.widget_times, timesText)
        views.setViewVisibility(R.id.widget_times, View.VISIBLE)
        val progress = if (durationMs > 0) ((positionMs.toFloat() / durationMs.toFloat()) * 100).toInt().coerceIn(0, 100) else 0
        views.setProgressBar(R.id.widget_progress, 100, progress, false)

        if (coverPath.startsWith("/")) {
            val file = java.io.File(coverPath)
            if (file.exists()) {
                val bitmap = android.graphics.BitmapFactory.decodeFile(file.absolutePath)
                if (bitmap != null) views.setImageViewBitmap(R.id.widget_cover, bitmap)
            }
        }

        val hasControls = route.startsWith("/audiobooks/") || route.startsWith("/listen/")
        if (error.isBlank() && hasControls) {
            views.setViewVisibility(R.id.widget_controls, View.VISIBLE)
            views.setOnClickPendingIntent(R.id.widget_rewind,
                LauncherAudioCommands.click(context, id, route, "rewind", backMs))
            views.setOnClickPendingIntent(R.id.widget_forward,
                LauncherAudioCommands.click(context, id, route, "forward", fwdMs))
            views.setOnClickPendingIntent(R.id.widget_toggle,
                LauncherAudioCommands.click(context, id, route, "toggle"))
            views.setOnClickPendingIntent(R.id.widget_prev,
                LauncherAudioCommands.click(context, id, route, "previousChapter"))
            views.setOnClickPendingIntent(R.id.widget_next,
                LauncherAudioCommands.click(context, id, route, "nextChapter"))
            views.setOnClickPendingIntent(R.id.widget_speed,
                LauncherAudioCommands.click(context, id, route, "speedUp"))
            views.setTextViewText(R.id.widget_rewind, "−${backMs / 1000}s")
            views.setTextViewText(R.id.widget_forward, "+${fwdMs / 1000}s")
            views.setTextViewText(R.id.widget_toggle, if (playing) "Pause" else "Play")
            views.setViewVisibility(R.id.widget_prev, if (chapterCount > 1) View.VISIBLE else View.GONE)
            views.setViewVisibility(R.id.widget_next, if (chapterCount > 1) View.VISIBLE else View.GONE)
            views.setViewVisibility(R.id.widget_speed, View.VISIBLE)
            views.setTextViewText(R.id.widget_speed, if (speed.isBlank()) "Speed +" else "$speed · +")
        } else {
            views.setViewVisibility(R.id.widget_controls, View.GONE)
            views.setViewVisibility(R.id.widget_speed, View.GONE)
        }
        views.setOnClickPendingIntent(R.id.widget_container,
            WidgetSnapshots.openApp(context, id, route.ifBlank { "/audiobooks" }))
        views.setContentDescription(R.id.widget_title, "$title, $stateLabel, $chapterLabel")
        manager.updateAppWidget(id, views)
    }
}
