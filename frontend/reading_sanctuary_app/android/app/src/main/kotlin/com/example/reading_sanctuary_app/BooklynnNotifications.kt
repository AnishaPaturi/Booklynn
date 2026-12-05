package com.example.reading_sanctuary_app

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import org.json.JSONArray
import org.json.JSONObject
import java.util.Calendar

internal object BooklynnNotifications {
    private const val channelId = "booklynn_reading"
    private const val reminder = "reading_reminder"
    private val categories = setOf("reading", "milestones", "reviews", "tbr", "reports")
    private fun prefs(context: Context) = context.getSharedPreferences("booklynn_notifications", Context.MODE_PRIVATE)
    private fun history(context: Context) = JSONArray(prefs(context).getString("history", "[]"))

    fun settings(context: Context): Map<String, Any> {
        val store = prefs(context)
        return mapOf(
            "hour" to store.getInt("hour", 20),
            "minute" to store.getInt("minute", 0),
            "enabled" to categories.filter { store.getBoolean(it, false) },
            "history" to history(context).toString(),
            "allowed" to context.getSystemService(NotificationManager::class.java).areNotificationsEnabled()
        )
    }

    fun configure(context: Context, category: String, enabled: Boolean, hour: Int, minute: Int) {
        require(category in categories && hour in 0..23 && minute in 0..59)
        prefs(context).edit().putBoolean(category, enabled).putInt("hour", hour)
            .putInt("minute", minute).apply()
        if (category == "reading") schedule(context)
    }

    fun schedule(context: Context) {
        val alarms = context.getSystemService(AlarmManager::class.java)
        val intent = Intent(context, ReadingReminderReceiver::class.java).setAction(reminder)
        val alarm = PendingIntent.getBroadcast(
            context, 0, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        alarms.cancel(alarm)
        val store = prefs(context)
        if (!store.getBoolean("reading", false)) return
        val next = Calendar.getInstance().apply {
            set(Calendar.HOUR_OF_DAY, store.getInt("hour", 20))
            set(Calendar.MINUTE, store.getInt("minute", 0))
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
            if (timeInMillis <= System.currentTimeMillis()) add(Calendar.DATE, 1)
        }
        alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, next.timeInMillis, alarm)
    }

    fun reminderFired(context: Context) {
        val today = Calendar.getInstance()
        val key = "daily:${today.get(Calendar.YEAR)}:${today.get(Calendar.DAY_OF_YEAR)}"
        publish(context, key, "reading", "Time to read", "A few pages are waiting for you in Booklynn.")
        schedule(context)
    }

    @Synchronized
    fun publish(context: Context, id: String, category: String, title: String, body: String) {
        val store = prefs(context)
        if (category !in categories || !store.getBoolean(category, false)) return
        val seen = store.getStringSet("seen", emptySet()).orEmpty().toMutableSet()
        if (!seen.add(id)) return
        val previous = history(context)
        val entries = JSONArray().put(JSONObject()
            .put("id", id).put("category", category).put("title", title)
            .put("body", body).put("at", System.currentTimeMillis()).put("read", false))
        for (i in 0 until minOf(99, previous.length())) entries.put(previous.getJSONObject(i))
        store.edit().putString("history", entries.toString()).putStringSet("seen", seen).apply()

        val manager = context.getSystemService(NotificationManager::class.java)
        if (!manager.areNotificationsEnabled()) return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            manager.createNotificationChannel(
                NotificationChannel(channelId, "Reading reminders and activity", NotificationManager.IMPORTANCE_DEFAULT)
            )
        }
        val open = Intent(context, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        val content = PendingIntent.getActivity(
            context, 0, open, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(context, channelId)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(context)
        }
        manager.notify(id.hashCode(), builder.setSmallIcon(android.R.drawable.ic_dialog_info)
            .setContentTitle(title).setContentText(body).setContentIntent(content)
            .setVisibility(Notification.VISIBILITY_PRIVATE).setAutoCancel(true).build())
    }

    @Synchronized
    fun markRead(context: Context, id: String?) {
        val entries = history(context)
        for (i in 0 until entries.length()) {
            val item = entries.getJSONObject(i)
            if (id == null || item.getString("id") == id) item.put("read", true)
        }
        prefs(context).edit().putString("history", entries.toString()).apply()
    }
}

class ReadingReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            "reading_reminder" -> BooklynnNotifications.reminderFired(context)
            Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_TIME_CHANGED,
            Intent.ACTION_TIMEZONE_CHANGED, Intent.ACTION_MY_PACKAGE_REPLACED ->
                BooklynnNotifications.schedule(context)
        }
    }
}
