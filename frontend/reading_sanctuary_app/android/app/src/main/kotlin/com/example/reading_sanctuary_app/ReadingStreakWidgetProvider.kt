package com.example.reading_sanctuary_app

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.widget.RemoteViews
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Locale

class ReadingStreakWidgetProvider : AppWidgetProvider() {
    companion object {
        private const val KEY = "reading_check_in_dates"
        private const val FROZEN_KEY = "reading_frozen_dates"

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

        fun checkIn(context: Context) {
            if (!BooklynnWidgetData.signedIn(context)) return
            val today = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Calendar.getInstance().time)
            val activeDays = dates(context)
            if (today in activeDays) return
            BooklynnWidgetData.preferences(context).edit().putStringSet(KEY, activeDays + today).apply()
            BooklynnWidgetData.refresh(context, ReadingStreakWidgetProvider::class.java)
            BooklynnWidgetData.refresh(context, ReadingCalendarWidgetProvider::class.java)
        }
    }

    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        val activeDays = dates(context)
        val frozenDays = frozenDates(context)
        val day = Calendar.getInstance()
        val format = SimpleDateFormat("yyyy-MM-dd", Locale.US)
        val todayStr = format.format(day.time)
        val checkedIn = todayStr in activeDays
        if (!checkedIn && todayStr !in frozenDays) day.add(Calendar.DAY_OF_YEAR, -1)
        var streak = 0
        while (true) {
            val key = format.format(day.time)
            if (key in activeDays) {
                streak++
            } else if (key !in frozenDays) {
                break
            }
            day.add(Calendar.DAY_OF_YEAR, -1)
        }
        ids.forEach { id ->
            val views = RemoteViews(context.packageName, R.layout.widget_reading_streak)
            views.setTextViewText(R.id.widget_streak_count, "$streak " + if (streak == 1) "day" else "days")
            views.setTextViewText(R.id.widget_streak_check_in, if (checkedIn) "Today’s visit counted" else "Open Booklynn to count today")
            views.setInt(R.id.widget_streak_check_in, "setBackgroundResource",
                if (checkedIn) R.drawable.widget_clay_complete else R.drawable.widget_clay_chip)
            views.setOnClickPendingIntent(R.id.widget_streak_check_in, null)
            manager.updateAppWidget(id, views)
        }
    }
}
