package com.example.reading_sanctuary_app

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.view.View
import android.widget.RemoteViews
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Locale

class ReadingStreakWidgetProvider : AppWidgetProvider() {
    companion object {
        private const val KEY = "reading_check_in_dates"
        private const val FROZEN_KEY = "reading_frozen_dates"
        private const val ACTION = "booklynn.widget.streak"

        fun dates(context: Context): Set<String> =
            BooklynnWidgetData.preferences(context).getStringSet(KEY, emptySet()).orEmpty()

        fun frozenDates(context: Context): Set<String> =
            BooklynnWidgetData.preferences(context).getStringSet(FROZEN_KEY, emptySet()).orEmpty()

        fun syncDates(context: Context, remoteDates: Collection<String>, remoteFrozen: Collection<String>) {
            if (!BooklynnWidgetData.signedIn(context)) return
            val merged = dates(context) + remoteDates.filter { it.isNotBlank() }
            val mergedFrozen = remoteFrozen.filter { it.isNotBlank() }.toSet()
            BooklynnWidgetData.preferences(context).edit()
                .putStringSet(KEY, merged)
                .putStringSet(FROZEN_KEY, mergedFrozen)
                .apply()
            BooklynnWidgetData.refresh(context, ReadingStreakWidgetProvider::class.java)
            BooklynnWidgetData.refresh(context, ReadingCalendarWidgetProvider::class.java)
        }

        fun syncExtras(
            context: Context,
            streak: Int?,
            checkedInToday: Boolean?,
            longest: Int?,
            lastActiveDate: String?,
            totalActiveDays: Int?,
        ) {
            if (!BooklynnWidgetData.signedIn(context)) return
            val prefs = BooklynnWidgetData.preferences(context)
            val edit = prefs.edit()
            if (streak != null) edit.putInt("reading_streak", streak.coerceAtLeast(0))
            if (checkedInToday != null) edit.putBoolean("streak_checked_in_today", checkedInToday)
            if (longest != null) edit.putInt("reading_longest_streak", longest.coerceAtLeast(0))
            if (!lastActiveDate.isNullOrBlank()) edit.putString("streak_last_active_date", lastActiveDate)
            if (totalActiveDays != null) edit.putInt("streak_total_active_days", totalActiveDays.coerceAtLeast(0))
            edit.apply()
            BooklynnWidgetData.refresh(context, ReadingStreakWidgetProvider::class.java)
            BooklynnWidgetData.refresh(context, ReadingCalendarWidgetProvider::class.java)
        }

        fun checkIn(context: Context) {
            if (!BooklynnWidgetData.signedIn(context)) return
            val today = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Calendar.getInstance().time)
            val activeDays = dates(context)
            if (today in activeDays) return
            BooklynnWidgetData.preferences(context).edit()
                .putStringSet(KEY, activeDays + today)
                .putBoolean("streak_checked_in_today", true)
                .apply()
            BooklynnWidgetData.refresh(context, ReadingStreakWidgetProvider::class.java)
            BooklynnWidgetData.refresh(context, ReadingCalendarWidgetProvider::class.java)
        }
    }

    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        ids.forEach { id -> render(context, manager, id) }
    }

    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == ACTION) {
            val id = intent.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, -1)
            if (id in AppWidgetManager.getInstance(context).getAppWidgetIds(
                    ComponentName(context, ReadingStreakWidgetProvider::class.java))) {
                render(context, AppWidgetManager.getInstance(context), id)
            }
            return
        }
        super.onReceive(context, intent)
    }

    private fun render(context: Context, manager: AppWidgetManager, id: Int) {
        val views = RemoteViews(context.packageName, R.layout.widget_reading_streak)
        val signedIn = BooklynnWidgetData.signedIn(context)
        val prefs = BooklynnWidgetData.preferences(context)
        WidgetSnapshots.applyBackground(context, views, WidgetSnapshots.dark(context))
        views.setOnClickPendingIntent(R.id.widget_container, WidgetSnapshots.openApp(context, id, "/reading-activity"))
        if (!signedIn) {
            views.setTextViewText(R.id.widget_streak_count, "Reading streak")
            views.setTextViewText(R.id.widget_streak_check_in, "Sign in to track your streak")
            views.setTextViewText(R.id.widget_streak_longest, "")
            views.setTextViewText(R.id.widget_streak_week, "")
            views.setViewVisibility(R.id.widget_streak_longest, View.GONE)
            views.setViewVisibility(R.id.widget_streak_week, View.GONE)
            manager.updateAppWidget(id, views)
            return
        }
        val payload = WidgetSnapshots.payload(context, "streak")
        val legacyDates = dates(context)
        val legacyFrozen = frozenDates(context)
        val todayKey = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Calendar.getInstance().time)
        val current: Int
        val longest: Int
        val todayQualified: Boolean
        val totalActiveDays: Int
        val weekLabels = mutableListOf<String>()
        if (payload != null) {
            // Canonical values computed by the shared Dart streak math.
            current = payload.optInt("current", 0)
            longest = payload.optInt("longest", current)
            todayQualified = payload.optBoolean("todayQualified", false)
            totalActiveDays = payload.optInt("totalActiveDays", 0)
            val week = payload.optJSONArray("week")
            if (week != null) {
                for (i in 0 until week.length()) {
                    val day = week.optJSONObject(i) ?: continue
                    val letter = WidgetSnapshots.weekdayLetter(context, day.optString("date"))
                    val mark = when {
                        day.optBoolean("active") && day.optBoolean("today") -> "◉"
                        day.optBoolean("active") -> "●"
                        day.optBoolean("today") -> "◎"
                        else -> "○"
                    }
                    weekLabels.add("$letter$mark")
                }
            }
        } else {
            // Legacy fallback: stored synced check-in values only.
            current = prefs.getInt("reading_streak", 0).coerceAtLeast(
                streakFromDates(legacyDates, legacyFrozen, todayKey)
            )
            longest = prefs.getInt("reading_longest_streak", current).coerceAtLeast(current)
            todayQualified = prefs.getBoolean("streak_checked_in_today", false) || todayKey in legacyDates
            totalActiveDays = prefs.getInt("streak_total_active_days", legacyDates.size).coerceAtLeast(legacyDates.size)
        }
        val hasData = payload != null || legacyDates.isNotEmpty() || prefs.contains("reading_streak")
        if (!hasData) {
            views.setTextViewText(R.id.widget_streak_count, "Streak unavailable")
            views.setTextViewText(R.id.widget_streak_check_in, "Open Reading Activity to refresh")
            views.setTextViewText(R.id.widget_streak_longest, "")
            views.setTextViewText(R.id.widget_streak_week, "")
            views.setViewVisibility(R.id.widget_streak_longest, View.GONE)
            views.setViewVisibility(R.id.widget_streak_week, View.GONE)
            manager.updateAppWidget(id, views)
            return
        }
        views.setTextViewText(R.id.widget_streak_count, "$current " + if (current == 1) "day" else "days")
        views.setTextViewText(R.id.widget_streak_longest,
            "Longest $longest " + (if (longest == 1) "day" else "days") +
                " · $totalActiveDays active " + (if (totalActiveDays == 1) "day" else "days"))
        views.setViewVisibility(R.id.widget_streak_longest, View.VISIBLE)
        views.setTextViewText(R.id.widget_streak_week, weekLabels.joinToString("  "))
        views.setViewVisibility(R.id.widget_streak_week, if (weekLabels.isEmpty()) View.GONE else View.VISIBLE)
        views.setTextViewText(R.id.widget_streak_check_in,
            if (todayQualified) "Today's reading goal qualified" else "Read today to keep your streak alive")
        views.setInt(R.id.widget_streak_check_in, "setBackgroundResource",
            if (todayQualified) R.drawable.widget_clay_complete else R.drawable.widget_clay_chip)
        views.setContentDescription(R.id.widget_streak_count,
            "$current day streak, longest $longest days, $totalActiveDays active days" +
                if (todayQualified) ", today qualified" else ", not yet qualified today")
        manager.updateAppWidget(id, views)
    }

    private fun streakFromDates(activeDays: Set<String>, frozenDays: Set<String>, todayKey: String): Int {
        val day = Calendar.getInstance()
        val format = SimpleDateFormat("yyyy-MM-dd", Locale.US)
        if (todayKey !in activeDays && todayKey !in frozenDays) day.add(Calendar.DAY_OF_YEAR, -1)
        var streak = 0
        var guard = 0
        while (guard < 100000) {
            guard++
            val key = format.format(day.time)
            if (key in activeDays) streak++
            else if (key !in frozenDays) break
            day.add(Calendar.DAY_OF_YEAR, -1)
        }
        return streak
    }
}
