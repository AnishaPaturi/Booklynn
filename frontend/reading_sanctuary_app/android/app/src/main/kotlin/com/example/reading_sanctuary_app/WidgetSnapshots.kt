package com.example.reading_sanctuary_app

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.Uri
import android.os.Bundle
import android.view.View
import android.widget.RemoteViews
import android.widget.RemoteViewsService
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Locale

/**
 * Reads the shared versioned widget snapshots published by Flutter. Every
 * reader validates the schema version and account so stale or foreign account
 * snapshots can never reach a widget.
 */
internal object WidgetSnapshots {
    private val allowedKinds = setOf(
        "now_playing", "shelf", "reader", "streak", "voice", "today", "goals", "calendar", "bookshelf"
    )

    fun version(context: Context, kind: String): Long = runCatching {
        val raw = BooklynnWidgetData.preferences(context).getString("widget_snapshot_$kind", null)
        if (raw == null) 0L else JSONObject(raw).optLong("dataVersion")
    }.getOrDefault(0L)

    fun payload(context: Context, kind: String): JSONObject? {
        if (!BooklynnWidgetData.signedIn(context)) return null
        val prefs = BooklynnWidgetData.preferences(context)
        val raw = prefs.getString("widget_snapshot_$kind", null) ?: return null
        return runCatching {
            val envelope = JSONObject(raw)
            val schema = envelope.optInt("schemaVersion", 0)
            if (schema !in 1..2) return null
            val owner = envelope.optString("accountId")
            val active = BooklynnWidgetData.accountId(context)
            if (active == null || owner != active || envelope.optString("kind") != kind) return null
            envelope.optJSONObject("data")
        }.getOrNull()
    }

    fun availability(context: Context, kind: String, payload: JSONObject?): String {
        if (payload == null) return "unavailable"
        val value = payload.optString("availability", "ok")
        return if (value.isBlank()) "ok" else value
    }

    fun dark(context: Context): Boolean =
        BooklynnWidgetData.preferences(context).getString("widget_snapshot_theme", "light") == "dark"

    fun applyBackground(context: Context, views: RemoteViews, dark: Boolean) {
        views.setInt(
            R.id.widget_container,
            "setBackgroundResource",
            if (dark) R.drawable.widget_clay_dark_card else R.drawable.widget_clay_card_warm
        )
    }

    fun openApp(context: Context, requestCode: Int, route: String): PendingIntent {
        val intent = Intent(context, MainActivity::class.java)
            .setAction(Intent.ACTION_VIEW)
            .setData(Uri.parse("booklynn://open/$requestCode/${route.hashCode()}"))
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
            .putExtra("booklynn_widget_route", route)
        return PendingIntent.getActivity(
            context, requestCode, intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
    }

    fun providerClick(
        context: Context, provider: Class<out AppWidgetProvider>, id: Int,
        authority: String, action: String, kind: String, step: Int = 0,
        mutable: Boolean = false
    ): PendingIntent {
        val intent = Intent(context, provider)
            .setAction(action)
            .setData(Uri.parse("booklynn://$authority/$id/$kind/$step"))
            .putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, id)
            .putExtra("kind", kind)
            .putExtra("step", step)
        return PendingIntent.getBroadcast(
            context, id + kind.hashCode() * 31 + step,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or
                (if (mutable) PendingIntent.FLAG_MUTABLE else PendingIntent.FLAG_IMMUTABLE)
        )
    }

    fun family(context: Context, id: Int): String {
        val options = AppWidgetManager.getInstance(context).getAppWidgetOptions(id)
        val width = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 250)
        val height = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT, 180)
        return when {
            width >= 320 && height >= 220 -> "large"
            width >= 220 -> "medium"
            else -> "small"
        }
    }

    fun weekdayLetter(context: Context, key: String): String = runCatching {
        val parser = SimpleDateFormat("yyyy-MM-dd", Locale.US)
        val date = parser.parse(key) ?: return ""
        SimpleDateFormat("EEEEE", Locale.getDefault()).format(date)
    }.getOrDefault("")

    fun shortDate(value: String): String {
        if (value.isBlank()) return ""
        return runCatching {
            val parser = SimpleDateFormat("yyyy-MM-dd", Locale.US)
            val date = parser.parse(value.take(10)) ?: return value
            SimpleDateFormat("MMM d", Locale.getDefault()).format(date)
        }.getOrDefault(value.take(10))
    }
}

// MARK: - Today's Activity

class TodayActivityWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        val signedIn = BooklynnWidgetData.signedIn(context)
        val prefs = BooklynnWidgetData.preferences(context)
        val snapshot = WidgetSnapshots.payload(context, "today")
        val date = snapshot?.optString("date").orEmpty()
        val expired = date.isNotEmpty() && date != SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Calendar.getInstance().time)
        val payload = if (expired) null else snapshot
        val dark = WidgetSnapshots.dark(context)
        val availability = WidgetSnapshots.availability(context, "today", payload)
        ids.forEach { id ->
            val views = RemoteViews(context.packageName, R.layout.widget_today_activity)
            WidgetSnapshots.applyBackground(context, views, dark)
            views.setOnClickPendingIntent(R.id.widget_container,
                WidgetSnapshots.openApp(context, id, "/reading-activity"))
            if (!signedIn) {
                views.setTextViewText(R.id.widget_today_title, "Today's activity")
                views.setTextViewText(R.id.widget_today_pages, "Sign in to Booklynn to view today's activity.")
                views.setTextViewText(R.id.widget_today_chapters, "")
                views.setTextViewText(R.id.widget_today_minutes, "")
                views.setTextViewText(R.id.widget_today_goal_text, "")
                views.setTextViewText(R.id.widget_today_week, "")
                views.setViewVisibility(R.id.widget_today_goal_bar, View.GONE)
                views.setViewVisibility(R.id.widget_today_week, View.GONE)
                views.setViewVisibility(R.id.widget_today_minutes, View.GONE)
                views.setViewVisibility(R.id.widget_today_chapters, View.GONE)
                manager.updateAppWidget(id, views)
                return@forEach
            }
            if (payload == null || availability == "unavailable") {
                val hasLegacy = !expired && prefs.contains("today_pages_read")
                if (!hasLegacy) {
                    views.setTextViewText(R.id.widget_today_title, "Today's activity")
                    views.setTextViewText(R.id.widget_today_pages, "Today's activity is not available yet.")
                    views.setTextViewText(R.id.widget_today_chapters, "Open Booklynn or Reading Activity to refresh.")
                    views.setTextViewText(R.id.widget_today_minutes, "")
                    views.setTextViewText(R.id.widget_today_goal_text, "")
                    views.setTextViewText(R.id.widget_today_week, "")
                    views.setViewVisibility(R.id.widget_today_goal_bar, View.GONE)
                    views.setViewVisibility(R.id.widget_today_week, View.GONE)
                    manager.updateAppWidget(id, views)
                    return@forEach
                }
            }
            val pages = payload?.optInt("pagesRead") ?: prefs.getInt("today_pages_read", 0)
            val chaptersRead = payload?.optInt("chaptersRead") ?: 0
            val chaptersListened = payload?.optInt("chaptersListened") ?: prefs.getInt("today_chapters_listened", 0)
            val readingMin = payload?.optInt("readingMinutes") ?: prefs.getInt("today_reading_minutes", 0)
            val listeningMin = payload?.optInt("listeningMinutes") ?: prefs.getInt("today_listening_minutes", 0)
            val booksCompleted = payload?.optInt("booksCompleted") ?: 0
            val hasGoal = payload?.optBoolean("hasGoal") ?: false
            val goalTarget = payload?.optInt("goalTarget") ?: 0
            val goalCurrent = payload?.optInt("goalCurrent") ?: 0
            val goalPercent = payload?.optInt("goalPercent") ?: 0
            val goalRemaining = payload?.optInt("goalRemaining") ?: 0
            val goalLabel = payload?.optString("goalLabel")?.ifBlank { "Daily reading" } ?: "Daily reading"
            val goalComplete = payload?.optBoolean("goalComplete") ?: false
            val cached = availability == "stale"

            val family = WidgetSnapshots.family(context, id)
            views.setTextViewText(R.id.widget_today_title,
                if (cached) "Today's activity · Cached" else "Today's activity")
            views.setTextViewText(R.id.widget_today_pages,
                if (family == "small") "$pages pages read"
                else "Reading: $pages pages · $chaptersRead chapters · ${readingMin}m")
            views.setTextViewText(R.id.widget_today_chapters,
                if (family == "small") "$chaptersListened chapters heard"
                else "Listening: $chaptersListened chapters heard · ${listeningMin}m · $booksCompleted finished")
            views.setTextViewText(R.id.widget_today_minutes,
                if (family == "small") "${readingMin}m reading · ${listeningMin}m listening"
                else "Total active: ${readingMin + listeningMin} min")
            if (hasGoal && goalTarget > 0) {
                views.setTextViewText(R.id.widget_today_goal_text,
                    "$goalLabel: $goalCurrent / $goalTarget" +
                        if (goalComplete) " · Complete" else " · $goalRemaining to go ($goalPercent%)")
                views.setProgressBar(R.id.widget_today_goal_bar, 100, goalPercent, false)
                views.setViewVisibility(R.id.widget_today_goal_bar, View.VISIBLE)
            } else {
                views.setTextViewText(R.id.widget_today_goal_text, "Set a daily goal in Booklynn")
                views.setViewVisibility(R.id.widget_today_goal_bar, View.GONE)
            }
            val week = payload?.optJSONArray("week")
            if (week != null && week.length() > 0) {
                val labels = mutableListOf<String>()
                for (i in 0 until week.length()) {
                    val day = week.optJSONObject(i) ?: continue
                    val minutes = day.optInt("readingMinutes") + day.optInt("listeningMinutes")
                    val mark = if (minutes > 0) "■" else "·"
                    labels.add("${WidgetSnapshots.weekdayLetter(context, day.optString("date"))} $mark")
                }
                views.setTextViewText(R.id.widget_today_week, "7 days: " + labels.joinToString("  "))
                views.setViewVisibility(R.id.widget_today_week, View.VISIBLE)
            } else {
                views.setViewVisibility(R.id.widget_today_week, View.GONE)
            }
            manager.updateAppWidget(id, views)
        }
    }
}

// MARK: - Reading Goals

class ReadingGoalsWidgetProvider : AppWidgetProvider() {
    companion object {
        private const val ACTION = "booklynn.widget.goals"
        private const val MULTI = "booklynn.widget.goals.multi"
    }

    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        ids.forEach { id -> render(context, manager, id) }
    }

    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == MULTI) {
            ids(intent)?.forEach { render(context, AppWidgetManager.getInstance(context), it) }
            return
        }
        if (intent.action != ACTION) {
            super.onReceive(context, intent)
            return
        }
        val id = intent.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, -1)
        if (id !in AppWidgetManager.getInstance(context).getAppWidgetIds(
                ComponentName(context, ReadingGoalsWidgetProvider::class.java))) return
        if (intent.getStringExtra("kind") == "cycle" && BooklynnWidgetData.signedIn(context)) {
            val prefs = BooklynnWidgetData.preferences(context)
            val count = goalCount(context)
            if (count > 0) {
                val next = (prefs.getInt("goals_index:$id", 0) + 1) % count
                prefs.edit().putInt("goals_index:$id", next).apply()
            }
        }
        render(context, AppWidgetManager.getInstance(context), id)
    }

    private fun ids(intent: Intent): IntArray? = intent.getIntArrayExtra(AppWidgetManager.EXTRA_APPWIDGET_IDS)

    private fun goals(context: Context): JSONArray {
        val payload = WidgetSnapshots.payload(context, "goals") ?: return JSONArray()
        return payload.optJSONArray("activeGoals")
            ?: payload.optJSONArray("goals")
            ?: JSONArray()
    }

    private fun goalCount(context: Context): Int {
        val payload = WidgetSnapshots.payload(context, "goals")
        if (payload != null) return goals(context).length()
        val prefs = BooklynnWidgetData.preferences(context)
        return if (prefs.getInt("goals_annual_target", 0) > 0 || prefs.getInt("goals_weekly_target", 0) > 0) 2 else 0
    }

    private fun render(context: Context, manager: AppWidgetManager, id: Int) {
        val views = RemoteViews(context.packageName, R.layout.widget_reading_goals)
        val signedIn = BooklynnWidgetData.signedIn(context)
        val prefs = BooklynnWidgetData.preferences(context)
        val payload = WidgetSnapshots.payload(context, "goals")
        val dark = WidgetSnapshots.dark(context)
        WidgetSnapshots.applyBackground(context, views, dark)
        views.setOnClickPendingIntent(R.id.widget_container, WidgetSnapshots.openApp(context, id, "/statistics/goals"))
        if (!signedIn) {
            views.setTextViewText(R.id.widget_goals_title, "Reading goals")
            views.setTextViewText(R.id.widget_goals_cycle, "—")
            views.setTextViewText(R.id.widget_goals_selected_label, "Sign in to Booklynn to track goals.")
            views.setTextViewText(R.id.widget_goals_selected_text, "")
            views.setTextViewText(R.id.widget_goals_selected_meta, "")
            views.setViewVisibility(R.id.widget_goals_annual_bar, View.GONE)
            views.setViewVisibility(R.id.widget_goals_selected_meta, View.GONE)
            manager.updateAppWidget(id, views)
            return
        }
        val items = goals(context)
        if (payload != null && items.length() == 0) {
            views.setTextViewText(R.id.widget_goals_title, payload.optString("label", "Reading Goals"))
            views.setTextViewText(R.id.widget_goals_cycle, "—")
            views.setTextViewText(R.id.widget_goals_selected_label, "No reading goals yet.")
            views.setTextViewText(R.id.widget_goals_selected_text, "Tap to set a reading goal in Booklynn.")
            views.setTextViewText(R.id.widget_goals_selected_meta, "")
            views.setViewVisibility(R.id.widget_goals_annual_bar, View.GONE)
            manager.updateAppWidget(id, views)
            return
        }
        val index = if (items.length() > 0) prefs.getInt("goals_index:$id", 0).coerceIn(0, items.length() - 1) else 0
        val goal = if (items.length() > 0) items.optJSONObject(index) else null
        val label = payload?.optString("label")?.ifBlank { "Reading goals" } ?: "Reading goals"
        val current = goal?.optInt("current") ?: 0
        val target = goal?.optInt("target") ?: 0
        val percent = goal?.optInt("percent") ?: 0
        val unit = goal?.optString("unit") ?: ""
        val remaining = goal?.optInt("remaining") ?: 0
        val completed = goal?.optBoolean("completed") ?: false
        val expired = goal?.optBoolean("expired") ?: false
        val daysRemaining = goal?.optInt("daysRemaining") ?: 0
        views.setTextViewText(R.id.widget_goals_title, label)
        views.setTextViewText(R.id.widget_goals_cycle,
            if (items.length() > 1) "${index + 1}/${items.length()} ↻" else "↻")
        views.setOnClickPendingIntent(R.id.widget_goals_cycle,
            WidgetSnapshots.providerClick(context, ReadingGoalsWidgetProvider::class.java,
                id, "goals-widget", ACTION, "cycle"))
        if (goal != null) {
            views.setTextViewText(R.id.widget_goals_selected_label,
                goal.optString("label", "Goal") + if (goal.optBoolean("available", true)) "" else " · unavailable")
            views.setTextViewText(R.id.widget_goals_selected_text,
                if (target > 0) "$current / $target $unit · $percent%" else "Goal not set")
            views.setViewVisibility(R.id.widget_goals_annual_bar, View.VISIBLE)
            views.setProgressBar(R.id.widget_goals_annual_bar, 100, percent.coerceIn(0, 100), false)
            val meta = when {
                completed -> "Goal complete"
                expired -> "Goal period ended"
                target > 0 -> "$remaining $unit left" + if (daysRemaining > 0) " · $daysRemaining days" else ""
                else -> ""
            }
            views.setTextViewText(R.id.widget_goals_selected_meta, meta)
            views.setViewVisibility(R.id.widget_goals_selected_meta, if (meta.isEmpty()) View.GONE else View.VISIBLE)
        } else {
            val annualCur = prefs.getInt("goals_annual_current", 0)
            val annualTarget = prefs.getInt("goals_annual_target", 0)
            val annualPct = if (annualTarget > 0) ((annualCur * 100) / annualTarget).coerceIn(0, 100) else 0
            views.setTextViewText(R.id.widget_goals_selected_label, "Annual books")
            views.setTextViewText(R.id.widget_goals_selected_text,
                if (annualTarget > 0) "$annualCur / $annualTarget books · $annualPct%" else "Annual goal not set")
            views.setViewVisibility(R.id.widget_goals_annual_bar, if (annualTarget > 0) View.VISIBLE else View.GONE)
            views.setProgressBar(R.id.widget_goals_annual_bar, 100, annualPct, false)
            views.setTextViewText(R.id.widget_goals_selected_meta, "")
            views.setViewVisibility(R.id.widget_goals_selected_meta, View.GONE)
        }
        manager.updateAppWidget(id, views)
    }
}

// MARK: - Reading Calendar

class ReadingCalendarWidgetProvider : AppWidgetProvider() {
    companion object {
        private const val ACTION = "booklynn.widget.calendar"
        private const val MULTI = "booklynn.widget.calendar.multi"

        fun actionClick(context: Context, id: Int, kind: String, step: Int = 0, mutable: Boolean = false) =
            WidgetSnapshots.providerClick(
                context, ReadingCalendarWidgetProvider::class.java,
                id, "calendar-widget", ACTION, kind, step, mutable
            )

        fun calendarHistory(context: Context): Map<String, JSONObject> {
            val payload = WidgetSnapshots.payload(context, "calendar")
            val map = mutableMapOf<String, JSONObject>()
            if (payload != null) {
                val history = payload.optJSONArray("history")
                if (history != null) {
                    for (i in 0 until history.length()) {
                        val item = history.optJSONObject(i) ?: continue
                        val date = item.optString("date")
                        if (date.isNotBlank()) map[date] = item
                    }
                }
                val days = payload.optJSONObject("days")
                days?.keys()?.forEach { key ->
                    days.optJSONObject(key)?.let { if (!map.containsKey(key)) map[key] = it }
                }
            }
            if (map.isEmpty()) {
                // Legacy fallback: check-in dates without minute detail.
                for (date in ReadingStreakWidgetProvider.dates(context)) {
                    map[date] = JSONObject()
                        .put("date", date).put("reading", true).put("listening", false)
                        .put("pagesRead", 0).put("readingMinutes", 0).put("listeningMinutes", 0)
                        .put("chaptersListened", 0).put("booksCompleted", 0)
                }
            }
            return map
        }
    }

    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        ids.forEach { id -> render(context, manager, id) }
    }

    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == MULTI) {
            intent.getIntArrayExtra(AppWidgetManager.EXTRA_APPWIDGET_IDS)?.forEach {
                render(context, AppWidgetManager.getInstance(context), it)
            }
            return
        }
        if (intent.action != ACTION) {
            super.onReceive(context, intent)
            return
        }
        val id = intent.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, -1)
        if (id !in AppWidgetManager.getInstance(context).getAppWidgetIds(
                ComponentName(context, ReadingCalendarWidgetProvider::class.java))) return
        if (BooklynnWidgetData.signedIn(context)) {
            val prefs = BooklynnWidgetData.preferences(context)
            val cal = Calendar.getInstance()
            var year = prefs.getInt("calendar_year:$id", cal.get(Calendar.YEAR))
            var month = prefs.getInt("calendar_month:$id", cal.get(Calendar.MONTH) + 1)
            when (intent.getStringExtra("kind")) {
                "prev", "next", "reset" -> {
                    when (intent.getStringExtra("kind")) {
                        "reset" -> {
                            year = cal.get(Calendar.YEAR)
                            month = cal.get(Calendar.MONTH) + 1
                        }
                        "next" -> {
                            month += 1
                            if (month > 12) {
                                month = 1
                                year += 1
                            }
                        }
                        else -> {
                            month -= 1
                            if (month < 1) {
                                month = 12
                                year -= 1
                            }
                        }
                    }
                    year = year.coerceIn(1900, 3000)
                    prefs.edit()
                        .putInt("calendar_year:$id", year)
                        .putInt("calendar_month:$id", month)
                        .remove("calendar_selected:$id")
                        .apply()
                }
                "select" -> {
                    val date = intent.getStringExtra("calendar_date") ?: ""
                    if (date.matches(Regex("\\d{4}-\\d{2}-\\d{2}"))) {
                        prefs.edit().putString("calendar_selected:$id", date).apply()
                    }
                }
            }
        }
        render(context, AppWidgetManager.getInstance(context), id)
    }

    override fun onDeleted(context: Context, ids: IntArray) {
        val prefs = BooklynnWidgetData.preferences(context)
        val edit = prefs.edit()
        ids.forEach {
            edit.remove("calendar_year:$it").remove("calendar_month:$it").remove("calendar_selected:$it")
        }
        edit.apply()
    }

    private fun render(context: Context, manager: AppWidgetManager, id: Int) {
        val views = RemoteViews(context.packageName, R.layout.widget_reading_calendar)
        val signedIn = BooklynnWidgetData.signedIn(context)
        val prefs = BooklynnWidgetData.preferences(context)
        WidgetSnapshots.applyBackground(context, views, WidgetSnapshots.dark(context))
        if (!signedIn) {
            views.setTextViewText(R.id.widget_calendar_month, "Reading calendar")
            views.setTextViewText(R.id.widget_calendar_summary, "Sign in to Booklynn to view your calendar.")
            views.setTextViewText(R.id.widget_calendar_legend, "")
            views.setTextViewText(R.id.widget_calendar_selected, "")
            views.setViewVisibility(R.id.widget_calendar_grid, View.GONE)
            views.setOnClickPendingIntent(R.id.widget_calendar_prev, null)
            views.setOnClickPendingIntent(R.id.widget_calendar_next, null)
            views.setOnClickPendingIntent(R.id.widget_calendar_today, null)
            views.setOnClickPendingIntent(R.id.widget_container, WidgetSnapshots.openApp(context, id, "/reading-activity/calendar"))
            manager.updateAppWidget(id, views)
            return
        }
        val cal = Calendar.getInstance()
        val year = prefs.getInt("calendar_year:$id", cal.get(Calendar.YEAR)).coerceIn(1900, 3000)
        val month = prefs.getInt("calendar_month:$id", cal.get(Calendar.MONTH) + 1).coerceIn(1, 12)
        val monthTitle = runCatching {
            val c = Calendar.getInstance().apply { set(year, month - 1, 1, 0, 0, 0) }
            SimpleDateFormat("MMMM yyyy", Locale.getDefault()).format(c.time)
        }.getOrDefault("$month/$year")
        val todayKey = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(cal.time)
        val selected = prefs.getString("calendar_selected:$id", null)?.takeIf { it.isNotBlank() }
        val history = calendarHistory(context)
        val monthPrefix = String.format(Locale.US, "%04d-%02d-", year, month)
        val monthEntries = history.filterKeys { it.startsWith(monthPrefix) }
        val activeDays = monthEntries.values.count { day -> day.optBoolean("reading") || day.optBoolean("listening") }

        views.setTextViewText(R.id.widget_calendar_month, monthTitle)
        views.setTextViewText(R.id.widget_calendar_summary, "$activeDays active days this month")
        views.setTextViewText(R.id.widget_calendar_legend, "● Reading  ○ Listening  ◆ Both  ★ Finished")
        views.setOnClickPendingIntent(R.id.widget_calendar_prev, actionClick(context, id, "prev"))
        views.setOnClickPendingIntent(R.id.widget_calendar_next, actionClick(context, id, "next"))
        views.setOnClickPendingIntent(R.id.widget_calendar_today, actionClick(context, id, "reset"))

        val selectedKey = selected ?: todayKey
        val info = history[selectedKey]
        views.setTextViewText(R.id.widget_calendar_selected, if (info != null) {
            val parts = mutableListOf<String>()
            if (info.optBoolean("reading")) parts.add("Reading ${info.optInt("readingMinutes")}m")
            if (info.optBoolean("listening")) parts.add("Listening ${info.optInt("listeningMinutes")}m")
            if (parts.isEmpty()) parts.add("Active day")
            val first = "${WidgetSnapshots.shortDate(selectedKey)} · " + parts.joinToString(" · ")
            val detail = "Pages ${info.optInt("pagesRead")} · Chapters heard ${info.optInt("chaptersListened")} · Finished ${info.optInt("booksCompleted")}"
            "$first\n$detail"
        } else {
            "${WidgetSnapshots.shortDate(selectedKey)} · No recorded activity"
        })

        val gridService = Intent(context, CalendarGridService::class.java)
            .setData(Uri.parse("booklynn://calendar-grid/$id"))
        views.setRemoteAdapter(R.id.widget_calendar_grid, gridService)
        views.setPendingIntentTemplate(R.id.widget_calendar_grid,
            WidgetSnapshots.providerClick(context, ReadingCalendarWidgetProvider::class.java,
                id, "calendar-widget", ACTION, "select", 0, mutable = true))
        views.setViewVisibility(R.id.widget_calendar_grid, View.VISIBLE)
        views.setOnClickPendingIntent(R.id.widget_container,
            WidgetSnapshots.openApp(context, id, "/reading-activity/calendar?date=$selectedKey"))
        manager.updateAppWidget(id, views)
        manager.notifyAppWidgetViewDataChanged(id, R.id.widget_calendar_grid)
    }

}

class CalendarGridService : RemoteViewsService() {
    override fun onGetViewFactory(intent: Intent): RemoteViewsFactory {
        val widgetId = intent.data?.lastPathSegment?.toIntOrNull() ?: -1
        return object : RemoteViewsFactory {
            private var cells = listOf<Pair<String, JSONObject?>>()

            override fun onCreate() {}
            override fun onDestroy() { cells = emptyList() }
            override fun onDataSetChanged() {
                val context = applicationContext
                if (!BooklynnWidgetData.signedIn(context) || widgetId < 0) {
                    cells = emptyList()
                    return
                }
                val prefs = BooklynnWidgetData.preferences(context)
                val cal = Calendar.getInstance()
                val year = prefs.getInt("calendar_year:$widgetId", cal.get(Calendar.YEAR)).coerceIn(1900, 3000)
                val month = prefs.getInt("calendar_month:$widgetId", cal.get(Calendar.MONTH) + 1).coerceIn(1, 12)
                val history = ReadingCalendarWidgetProvider.calendarHistory(context)
                val first = Calendar.getInstance().apply {
                    set(year, month - 1, 1, 0, 0, 0)
                    set(Calendar.MILLISECOND, 0)
                }
                val firstWeekday = first.get(Calendar.DAY_OF_WEEK)
                val leading = (firstWeekday - first.firstDayOfWeek + 7) % 7
                val daysInMonth = first.getActualMaximum(Calendar.DAY_OF_MONTH)
                val list = mutableListOf<Pair<String, JSONObject?>>()
                repeat(leading) { list.add("" to null) }
                for (day in 1..daysInMonth) {
                    val key = String.format(Locale.US, "%04d-%02d-%02d", year, month, day)
                    list.add(key to history[key])
                }
                while (list.size % 7 != 0) list.add("" to null)
                cells = list
            }

            override fun getCount() = cells.size
            override fun getViewTypeCount() = 1
            override fun getItemId(position: Int) = position.toLong()
            override fun hasStableIds() = false
            override fun getLoadingView(): RemoteViews? = null

            override fun getViewAt(position: Int): RemoteViews? {
                val (key, info) = cells.getOrNull(position) ?: return null
                val views = RemoteViews(packageName, R.layout.widget_calendar_day)
                if (key.isEmpty()) {
                    views.setTextViewText(R.id.widget_calendar_day, "")
                    views.setContentDescription(R.id.widget_calendar_day, "")
                    return views
                }
                val context = applicationContext
                val dayNumber = key.takeLast(2).trimStart('0').ifEmpty { "0" }
                val prefs = BooklynnWidgetData.preferences(context)
                val todayKey = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Calendar.getInstance().time)
                val selected = prefs.getString("calendar_selected:$widgetId", null) ?: todayKey
                val reading = info?.optBoolean("reading") ?: false
                val listening = info?.optBoolean("listening") ?: false
                val completed = info?.optBoolean("bookCompleted") ?: false
                val symbol = when {
                    reading && listening -> "◆"
                    reading -> "●"
                    listening -> "○"
                    else -> "·"
                }
                val star = if (completed) "★" else ""
                val marker = if (key == todayKey) "[$dayNumber]" else dayNumber
                views.setTextViewText(R.id.widget_calendar_day, "$marker\n$symbol$star")
                views.setTextColor(R.id.widget_calendar_day,
                    if (key == selected) 0xFFFFFFFF.toInt() else 0xFF251C42.toInt())
                views.setInt(R.id.widget_calendar_day, "setBackgroundColor",
                    if (key == selected) 0xFF6C5CE7.toInt() else 0x00FFFFFF)
                val stateLabel = when {
                    reading && listening -> "reading and listening"
                    reading -> "reading"
                    listening -> "listening"
                    else -> "no activity"
                }
                views.setContentDescription(R.id.widget_calendar_day,
                    "$key, $stateLabel" + if (completed) ", book finished" else "" +
                        if (key == todayKey) ", today" else "")
                views.setOnClickFillInIntent(R.id.widget_calendar_day,
                    Intent().putExtra("calendar_date", key))
                return views
            }
        }
    }
}

// MARK: - Personal Bookshelf

class PersonalBookshelfWidgetProvider : AppWidgetProvider() {
    companion object {
        private const val ACTION = "booklynn.widget.bookshelf"
    }

    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        ids.forEach { id -> render(context, manager, id) }
    }

    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != ACTION) {
            super.onReceive(context, intent)
            return
        }
        val id = intent.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, -1)
        if (id !in AppWidgetManager.getInstance(context).getAppWidgetIds(
                ComponentName(context, PersonalBookshelfWidgetProvider::class.java))) return
        if (intent.getStringExtra("kind") == "cycle" && BooklynnWidgetData.signedIn(context)) {
            val shelves = shelves(context)
            if (shelves.length() > 0) {
                val prefs = BooklynnWidgetData.preferences(context)
                val next = (prefs.getInt("bookshelf_index:$id", 0) + 1) % shelves.length()
                prefs.edit().putInt("bookshelf_index:$id", next).apply()
            }
        }
        render(context, AppWidgetManager.getInstance(context), id)
    }

    override fun onDeleted(context: Context, ids: IntArray) {
        val edit = BooklynnWidgetData.preferences(context).edit()
        ids.forEach { edit.remove("bookshelf_index:$it") }
        edit.apply()
    }

    private fun shelves(context: Context): JSONArray {
        val payload = WidgetSnapshots.payload(context, "bookshelf") ?: return JSONArray()
        return payload.optJSONArray("shelves") ?: JSONArray()
    }

    private fun render(context: Context, manager: AppWidgetManager, id: Int) {
        val views = RemoteViews(context.packageName, R.layout.widget_personal_bookshelf)
        val signedIn = BooklynnWidgetData.signedIn(context)
        WidgetSnapshots.applyBackground(context, views, WidgetSnapshots.dark(context))
        if (!signedIn) {
            views.setTextViewText(R.id.widget_bookshelf_name, "Personal bookshelf")
            views.setTextViewText(R.id.widget_bookshelf_count, "")
            views.setTextViewText(R.id.widget_bookshelf_empty, "Sign in to Booklynn to see your bookshelf.")
            views.setViewVisibility(R.id.widget_bookshelf_empty, View.VISIBLE)
            views.setViewVisibility(R.id.widget_bookshelf_image, View.GONE)
            views.setTextViewText(R.id.widget_bookshelf_cycle, "—")
            views.setOnClickPendingIntent(R.id.widget_bookshelf_cycle, null)
            views.setOnClickPendingIntent(R.id.widget_container, WidgetSnapshots.openApp(context, id, "/bookshelves"))
            manager.updateAppWidget(id, views)
            return
        }
        val shelves = shelves(context)
        if (shelves.length() == 0) {
            views.setTextViewText(R.id.widget_bookshelf_name, "Personal bookshelf")
            views.setTextViewText(R.id.widget_bookshelf_count, "")
            views.setTextViewText(R.id.widget_bookshelf_empty, "Open Booklynn to create your first bookshelf.")
            views.setViewVisibility(R.id.widget_bookshelf_empty, View.VISIBLE)
            views.setViewVisibility(R.id.widget_bookshelf_image, View.GONE)
            views.setTextViewText(R.id.widget_bookshelf_cycle, "—")
            views.setOnClickPendingIntent(R.id.widget_bookshelf_cycle, null)
            views.setOnClickPendingIntent(R.id.widget_container, WidgetSnapshots.openApp(context, id, "/bookshelves"))
            manager.updateAppWidget(id, views)
            return
        }
        val prefs = BooklynnWidgetData.preferences(context)
        val index = prefs.getInt("bookshelf_index:$id", 0).coerceIn(0, shelves.length() - 1)
        val shelf = shelves.optJSONObject(index) ?: shelves.optJSONObject(0) ?: return
        val name = shelf.optString("name", "Bookshelf")
        val count = shelf.optInt("bookCount", 0)
        val route = shelf.optString("route").ifBlank { "/bookshelves" }
        views.setTextViewText(R.id.widget_bookshelf_name, name)
        views.setTextViewText(R.id.widget_bookshelf_count, if (count == 1) "1 book" else "$count books")
        views.setTextViewText(R.id.widget_bookshelf_cycle,
            if (shelves.length() > 1) "${index + 1}/${shelves.length()} ↻" else "↻")
        views.setOnClickPendingIntent(R.id.widget_bookshelf_cycle,
            WidgetSnapshots.providerClick(context, PersonalBookshelfWidgetProvider::class.java,
                id, "bookshelf-widget", ACTION, "cycle"))
        views.setOnClickPendingIntent(R.id.widget_container, WidgetSnapshots.openApp(context, id, route))
        val snapshot = shelf.optString("snapshot")
        val file = snapshot.takeIf { it.isNotBlank() }?.let {
            if (it.startsWith("/")) File(it) else File(context.filesDir, it)
        }
        val empty = shelf.optBoolean("empty", false) || count == 0
        if (empty) {
            views.setTextViewText(R.id.widget_bookshelf_empty, "This shelf is empty.")
            views.setViewVisibility(R.id.widget_bookshelf_empty, View.VISIBLE)
            views.setViewVisibility(R.id.widget_bookshelf_image, View.GONE)
        } else if (file != null && file.exists()) {
            val bitmap: Bitmap? = runCatching {
                val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
                BitmapFactory.decodeFile(file.path, bounds)
                val options = BitmapFactory.Options().apply {
                    inSampleSize = if (bounds.outWidth > 900) 2 else 1
                }
                BitmapFactory.decodeFile(file.path, options)
            }.getOrNull()
            if (bitmap != null) {
                views.setImageViewBitmap(R.id.widget_bookshelf_image, bitmap)
                views.setViewVisibility(R.id.widget_bookshelf_image, View.VISIBLE)
                views.setViewVisibility(R.id.widget_bookshelf_empty, View.GONE)
                views.setContentDescription(R.id.widget_bookshelf_image,
                    "Snapshot of $name with $count books")
            } else {
                views.setTextViewText(R.id.widget_bookshelf_empty, "Open Booklynn to refresh this shelf.")
                views.setViewVisibility(R.id.widget_bookshelf_empty, View.VISIBLE)
                views.setViewVisibility(R.id.widget_bookshelf_image, View.GONE)
            }
        } else {
            views.setTextViewText(R.id.widget_bookshelf_empty, "Open Booklynn to refresh this shelf.")
            views.setViewVisibility(R.id.widget_bookshelf_empty, View.VISIBLE)
            views.setViewVisibility(R.id.widget_bookshelf_image, View.GONE)
        }
        manager.updateAppWidget(id, views)
    }
}
