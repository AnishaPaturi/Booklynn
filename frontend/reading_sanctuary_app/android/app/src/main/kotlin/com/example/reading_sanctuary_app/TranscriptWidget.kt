package com.example.reading_sanctuary_app

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.view.View
import android.widget.RemoteViews

class TranscriptWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        val signedIn = BooklynnWidgetData.signedIn(context)
        val prefs = BooklynnWidgetData.preferences(context)
        val payload = WidgetSnapshots.payload(context, "voice")
        val dark = WidgetSnapshots.dark(context)
        val legacyText = prefs.getString("latest_transcript", "").orEmpty()
        val hidePreviews = payload?.optBoolean("hidePreviews")
            ?: prefs.getBoolean("widget_hide_transcript_previews", false)
        ids.forEach { id ->
            val views = RemoteViews(context.packageName, R.layout.widget_transcript)
            WidgetSnapshots.applyBackground(context, views, dark)
            views.setOnClickPendingIntent(R.id.widget_container,
                WidgetSnapshots.openApp(context, id, "/voice-recorder"))
            views.setOnClickPendingIntent(R.id.widget_voice_record,
                WidgetSnapshots.openApp(context, id + 101, "/voice-recorder?dictate=1"))
            views.setContentDescription(R.id.widget_voice_record, "Quick record a voice note in Booklynn")
            if (!signedIn) {
                views.setTextViewText(R.id.widget_voice_title, "Voice notes")
                views.setTextViewText(R.id.widget_voice_latest, "Sign in to Booklynn to record voice notes.")
                views.setTextViewText(R.id.widget_voice_second, "")
                views.setTextViewText(R.id.widget_voice_third, "")
                views.setViewVisibility(R.id.widget_voice_second, View.GONE)
                views.setViewVisibility(R.id.widget_voice_third, View.GONE)
                manager.updateAppWidget(id, views)
                return@forEach
            }
            val recordings = payload?.optJSONArray("recordings")
            views.setTextViewText(R.id.widget_voice_title, if (hidePreviews) "Voice notes · previews hidden" else "Voice notes")
            views.setTextViewText(R.id.widget_voice_record, "Quick record")
            if (payload == null && legacyText.isBlank()) {
                views.setTextViewText(R.id.widget_voice_latest,
                    if (hidePreviews) "Transcript previews are hidden." else "No voice notes yet. Tap Quick record to save one.")
                views.setViewVisibility(R.id.widget_voice_second, View.GONE)
                views.setViewVisibility(R.id.widget_voice_third, View.GONE)
                manager.updateAppWidget(id, views)
                return@forEach
            }
            val rows = listOf(
                R.id.widget_voice_row_1 to R.id.widget_voice_latest,
                R.id.widget_voice_row_2 to R.id.widget_voice_second,
                R.id.widget_voice_row_3 to R.id.widget_voice_third,
            )
            if (recordings != null && recordings.length() > 0) {
                val count = minOf(3, recordings.length())
                for (i in 0 until 3) {
                    val rowId = rows[i].first
                    val textId = rows[i].second
                    if (i < count) {
                        val item = recordings.optJSONObject(i) ?: continue
                        val title = item.optString("title", "Voice note")
                        val durationMs = item.optInt("durationMs", 0)
                        val date = WidgetSnapshots.shortDate(item.optString("date"))
                        val minutes = durationMs / 60000
                        val seconds = (durationMs % 60000) / 1000
                        val duration = if (durationMs > 0) String.format("%d:%02d", minutes, seconds) else ""
                        val status = item.optString("status", "empty")
                        val transcript = item.optString("transcript")
                        val statusLabel = when {
                            hidePreviews -> "Hidden"
                            status == "ready" -> "Ready"
                            status == "pending" -> "Transcribing…"
                            status == "failed" -> "Transcription failed"
                            else -> "No transcript"
                        }
                        val preview = when {
                            hidePreviews -> "Transcript hidden"
                            transcript.isNotBlank() -> transcript
                            status == "pending" -> "Transcribing…"
                            status == "failed" -> "Transcription failed"
                            else -> "No transcript"
                        }
                        val meta = listOf(duration, date, statusLabel).filter { it.isNotBlank() }.joinToString(" · ")
                        views.setTextViewText(textId, "$title\n$meta\n$preview")
                        views.setViewVisibility(rowId, View.VISIBLE)
                        views.setViewVisibility(textId, View.VISIBLE)
                        views.setOnClickPendingIntent(rowId, WidgetSnapshots.openApp(context, id + 200 + i, "/voice-recorder"))
                    } else {
                        views.setTextViewText(textId, "")
                        views.setViewVisibility(rowId, View.GONE)
                        views.setViewVisibility(textId, View.GONE)
                    }
                }
            } else {
                val text = if (hidePreviews) "Transcript previews are hidden." else legacyText.ifBlank { "No voice notes yet." }
                views.setTextViewText(R.id.widget_voice_latest, text)
                views.setViewVisibility(R.id.widget_voice_row_1, View.VISIBLE)
                views.setViewVisibility(R.id.widget_voice_latest, View.VISIBLE)
                views.setViewVisibility(R.id.widget_voice_row_2, View.GONE)
                views.setViewVisibility(R.id.widget_voice_row_3, View.GONE)
            }
            manager.updateAppWidget(id, views)
        }
    }
}
