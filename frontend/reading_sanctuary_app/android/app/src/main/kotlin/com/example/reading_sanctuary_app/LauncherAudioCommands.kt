package com.example.reading_sanctuary_app

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.graphics.BitmapFactory
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.util.Base64
import android.widget.RemoteViews
import com.ryanheise.audioservice.AudioServicePlugin
import io.flutter.plugin.common.MethodChannel

internal object LauncherAudioCommands {
    private val commands = ArrayDeque<Map<String, String>>()
    private var channel: MethodChannel? = null
    private var hasPlaybackState = false

    fun connect(context: Context) {
        val engine = AudioServicePlugin.getFlutterEngine(context.applicationContext)
        channel = MethodChannel(engine.dartExecutor.binaryMessenger, "booklynn/widget_playback")
        channel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "take" -> {
                    result.success(commands.toList())
                    commands.clear()
                }
                "state" -> {
                    hasPlaybackState = true
                    val json = call.argument<String>("json") ?: "{}"
                    BooklynnWidgetData.preferences(context).edit().putString("widget_audio_status", json).apply()
                    refreshViews(context)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    fun send(context: Context, route: String, command: String, value: String = "") {
        if (commands.size >= 12) commands.removeFirst()
        commands.addLast(mapOf("route" to route, "command" to command, "value" to value))
        connect(context)
        channel?.invokeMethod("available", null)
    }

    fun refreshViews(context: Context) {
        for (provider in listOf(AudiobookShelfWidgetProvider::class.java,
                                AudiobookNowPlayingWidgetProvider::class.java)) {
            BooklynnWidgetData.refresh(context, provider)
        }
    }

    fun click(context: Context, id: Int, route: String, command: String, value: Int = 0): PendingIntent {
        val intent = Intent(context, LauncherAudioReceiver::class.java).setAction("booklynn.widget.audio")
            .setData(Uri.Builder().scheme("booklynn").authority("audio-widget")
                .appendPath(id.toString()).appendPath(command).appendQueryParameter("route", route).build())
            .putExtra("route", route).putExtra("command", command)
            .putExtra("value", value)
        return PendingIntent.getBroadcast(context, id, intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    }

    fun artwork(cover: String) = runCatching {
        val options = BitmapFactory.Options().apply { inSampleSize = 4 }
        if (cover.startsWith("data:image/")) {
            val bytes = Base64.decode(cover.substringAfter(','), Base64.DEFAULT)
            BitmapFactory.decodeByteArray(bytes, 0, bytes.size, options)
        } else if (cover.startsWith("/")) BitmapFactory.decodeFile(cover, options)
        else null
    }.getOrNull()

    fun state(context: Context): org.json.JSONObject = runCatching {
        if (!BooklynnWidgetData.signedIn(context)) return@runCatching org.json.JSONObject()
        val prefs = BooklynnWidgetData.preferences(context)
        val raw = prefs.getString("widget_audio_status", "{}") ?: "{}"
        val legacy = org.json.JSONObject(raw)
        val snapshot = WidgetSnapshots.payload(context, "now_playing")
        if (snapshot != null && (legacy.length() == 0 || legacy.optString("route").isBlank())) {
            val merged = org.json.JSONObject(snapshot.toString())
            if (!merged.has("playing")) merged.put("playing", merged.optBoolean("isPlaying", false))
            if (!hasPlaybackState && legacy.length() == 0) merged.put("playing", merged.optBoolean("isPlaying", false))
            return@runCatching merged
        }
        legacy
    }.getOrDefault(org.json.JSONObject()).apply {
        if (!hasPlaybackState && !has("isPlaying")) put("playing", false)
    }
}

class LauncherAudioReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (!BooklynnWidgetData.signedIn(context)) return
        val route = intent.getStringExtra("route") ?: return
        val command = intent.getStringExtra("command") ?: return
        val catalog = BooklynnWidgetData.list(context, "listening_catalog")
        val snapshotShelf = WidgetSnapshots.payload(context, "shelf")?.optJSONArray("books")
        val current = LauncherAudioCommands.state(context).optString("route")
        val inSnapshotShelf = snapshotShelf != null && (0 until snapshotShelf.length()).any {
            snapshotShelf.optJSONObject(it)?.optString("route") == route
        }
        if (route != current && !inSnapshotShelf && (0 until catalog.length()).none {
                catalog.optJSONObject(it)?.optString("route") == route
            }) return
        val allowed = setOf(
            "toggle", "rewind", "forward", "previousChapter", "nextChapter", "speedUp", "speedDown",
        )
        if (command !in allowed ||
            !(route.startsWith("/audiobooks/") || route.startsWith("/listen/"))) return
        val pending = goAsync()
        try {
            LauncherAudioCommands.send(context, route, command, intent.getIntExtra("value", 0).toString())
        } finally {
            Handler(Looper.getMainLooper()).postDelayed({ pending.finish() }, 5000)
        }
    }
}

abstract class LauncherPlaybackWidget(private val expanded: Boolean) : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        val latest = LauncherAudioCommands.state(context)
        val route = latest.optString("route")
        val catalog = BooklynnWidgetData.list(context, "listening_catalog")
        fun routePath(value: String) = value.substringBefore('?')
        val current = (0 until catalog.length()).mapNotNull { catalog.optJSONObject(it) }
            .firstOrNull { routePath(it.optString("route")) == routePath(route) }
        val state = if (current != null || latest.optBoolean("playing")) latest else org.json.JSONObject()
        val match = current ?: catalog.optJSONObject(0)
        val selected = state.optString("route").ifBlank { match?.optString("route").orEmpty() }
        ids.forEach { id ->
            val views = RemoteViews(context.packageName,
                if (expanded) R.layout.widget_playback_expanded else R.layout.widget_playback_compact)
            views.setTextViewText(R.id.widget_playback_title,
                state.optString("title").ifBlank { match?.optString("title") ?: "Start an audiobook in Booklynn" })
            val subtitle = state.optString("subtitle").ifBlank { match?.optString("author").orEmpty() }
            views.setTextViewText(R.id.widget_playback_subtitle, subtitle)
            views.setViewVisibility(R.id.widget_playback_subtitle,
                if (subtitle.isBlank()) android.view.View.GONE else android.view.View.VISIBLE)
            val cover = state.optString("cover").ifBlank { match?.optString("cover").orEmpty() }
            LauncherAudioCommands.artwork(cover)?.let { views.setImageViewBitmap(R.id.widget_playback_cover, it) }
            val playing = state.optBoolean("playing")
            views.setTextViewText(R.id.widget_playback_toggle, if (playing) "Pause" else "Play")
            if (selected.isNotBlank()) {
                views.setOnClickPendingIntent(R.id.widget_playback_toggle,
                    LauncherAudioCommands.click(context, id, selected, "toggle"))
                if (expanded) {
                    views.setOnClickPendingIntent(R.id.widget_playback_rewind,
                        LauncherAudioCommands.click(context, id, selected, "rewind"))
                    views.setOnClickPendingIntent(R.id.widget_playback_forward,
                        LauncherAudioCommands.click(context, id, selected, "forward"))
                }
            }
            if (expanded) {
                val percent = state.optInt("percent")
                views.setProgressBar(R.id.widget_playback_progress, 100, percent, false)
                views.setViewVisibility(R.id.widget_playback_progress,
                    if (playing || percent > 0) android.view.View.VISIBLE else android.view.View.GONE)
                val speed = state.optString("speed")
                views.setTextViewText(R.id.widget_playback_speed, speed)
                views.setViewVisibility(R.id.widget_playback_speed,
                    if (speed.isBlank()) android.view.View.GONE else android.view.View.VISIBLE)
            }
            manager.updateAppWidget(id, views)
        }
    }
}

class AudiobookCompactPlaybackWidgetProvider : LauncherPlaybackWidget(false)
class AudiobookExpandedPlaybackWidgetProvider : LauncherPlaybackWidget(true)
