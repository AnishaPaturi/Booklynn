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

        fun dates(context: Context): Set<String> =
            BooklynnWidgetData.preferences(context).getStringSet(KEY, emptySet()).orEmpty()

        fun checkIn(context: Context) {
            if (!BooklynnWidgetData.signedIn(context)) return
            val today = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Calendar.getInstance().time)
            val activeDays = dates(context)
            if (today in activeDays) return
            BooklynnWidgetData.preferences(context).edit().putStringSet(KEY, activeDays + today).apply()
            BooklynnWidgetData.refresh(context, ReadingStreakWidgetProvider::class.java)
        }
    }

    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        val activeDays = dates(context)
        val day = Calendar.getInstance()
        val format = SimpleDateFormat("yyyy-MM-dd", Locale.US)
        val checkedIn = format.format(day.time) in activeDays
        if (!checkedIn) day.add(Calendar.DAY_OF_YEAR, -1)
        var streak = 0
        while (format.format(day.time) in activeDays) {
            streak++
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
