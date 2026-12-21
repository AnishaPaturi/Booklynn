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
import androidx.work.Constraints
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.NetworkType
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.Worker
import androidx.work.WorkerParameters
import org.json.JSONArray
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.util.Calendar
import java.util.concurrent.TimeUnit

internal object BooklynnNotifications {
    private const val channelId = "booklynn_reading"
    private const val reminder = "reading_reminder"
    private const val syncWorkName = "booklynn_notification_sync"
    const val extraRoute = "booklynn_notification_route"

    private val categories = setOf("reading", "milestones", "reviews", "tbr", "reports", "updates")
    private val defaultEnabled = setOf("reading", "milestones", "reviews", "reports")

    private fun authPrefs(context: Context) =
        context.getSharedPreferences("booklynn_notifications_auth", Context.MODE_PRIVATE)

    fun currentOwner(context: Context): String =
        authPrefs(context).getString("owner", "guest")?.takeIf { it.isNotBlank() } ?: "guest"

    private fun prefs(context: Context, owner: String = currentOwner(context)) =
        context.getSharedPreferences("booklynn_notifications_$owner", Context.MODE_PRIVATE)

    private fun history(context: Context, owner: String = currentOwner(context)) =
        JSONArray(prefs(context, owner).getString("history", "[]"))

    private fun isEnabled(store: android.content.SharedPreferences, category: String): Boolean =
        store.getBoolean(category, category in defaultEnabled)

    fun settings(context: Context): Map<String, Any> {
        val owner = currentOwner(context)
        val store = prefs(context, owner)
        return mapOf(
            "owner" to owner,
            "hour" to store.getInt("hour", 20),
            "minute" to store.getInt("minute", 0),
            "enabled" to categories.filter { isEnabled(store, it) },
            "history" to history(context, owner).toString(),
            "allowed" to context.getSystemService(NotificationManager::class.java).areNotificationsEnabled()
        )
    }

    private fun clearPrevious(context: Context, next: String) {
        if (currentOwner(context) == next) return
        val manager = context.getSystemService(NotificationManager::class.java)
        val entries = history(context)
        for (i in 0 until entries.length()) {
            entries.optJSONObject(i)?.optString("id")?.let { manager.cancel(it.hashCode()) }
        }
        WorkManager.getInstance(context).cancelUniqueWork(syncWorkName)
    }

    @Synchronized
    fun setOwner(context: Context, owner: String) {
        clearPrevious(context, owner)
        authPrefs(context).edit().remove("token").apply()
        authPrefs(context).edit().putString("owner", owner.ifBlank { "guest" }).apply()
        schedule(context)
    }

    @Synchronized
    fun setSession(context: Context, owner: String, baseUrl: String, token: String) {
        clearPrevious(context, owner)
        authPrefs(context).edit()
            .putString("owner", owner.ifBlank { "guest" })
            .putString("baseUrl", baseUrl.trimEnd('/'))
            .putString("token", token)
            .apply()
        schedule(context)
        enqueueBackgroundSync(context)
    }

    @Synchronized
    fun clearSession(context: Context) {
        clearPrevious(context, "guest")
        authPrefs(context).edit()
            .putString("owner", "guest")
            .remove("token")
            .apply()
        WorkManager.getInstance(context).cancelUniqueWork(syncWorkName)
        schedule(context)
    }

    fun configure(context: Context, category: String, enabled: Boolean, hour: Int, minute: Int) {
        require(category in categories && hour in 0..23 && minute in 0..59)
        prefs(context).edit().putBoolean(category, enabled).putInt("hour", hour)
            .putInt("minute", minute).apply()
        if (category == "reading") schedule(context)
    }

    fun configureAll(context: Context, owner: String, enabledCategories: List<String>, hour: Int, minute: Int) {
        require(hour in 0..23 && minute in 0..59)
        val safeOwner = owner.ifBlank { currentOwner(context) }
        val enabledSet = enabledCategories.map { it.lowercase() }.toSet()
        val editor = prefs(context, safeOwner).edit()
            .putInt("hour", hour)
            .putInt("minute", minute)
        for (cat in categories) {
            editor.putBoolean(cat, cat in enabledSet)
        }
        editor.apply()
        schedule(context)
    }

    fun schedule(context: Context) {
        val alarms = context.getSystemService(AlarmManager::class.java)
        val intent = Intent(context, ReadingReminderReceiver::class.java).setAction(reminder)
        val alarm = PendingIntent.getBroadcast(
            context, 0, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        alarms.cancel(alarm)
        if (currentOwner(context) == "guest") return
        val store = prefs(context)
        if (!isEnabled(store, "reading")) return
        val next = Calendar.getInstance().apply {
            set(Calendar.HOUR_OF_DAY, store.getInt("hour", 20))
            set(Calendar.MINUTE, store.getInt("minute", 0))
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
            if (timeInMillis <= System.currentTimeMillis()) add(Calendar.DATE, 1)
        }
        alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, next.timeInMillis, alarm)
    }

    fun enqueueBackgroundSync(context: Context) {
        val constraints = Constraints.Builder()
            .setRequiredNetworkType(NetworkType.CONNECTED)
            .build()
        val request = PeriodicWorkRequestBuilder<NotificationSyncWorker>(30, TimeUnit.MINUTES)
            .setConstraints(constraints)
            .build()
        WorkManager.getInstance(context).enqueueUniquePeriodicWork(
            syncWorkName,
            ExistingPeriodicWorkPolicy.KEEP,
            request
        )
    }

    fun reminderFired(context: Context) {
        val today = Calendar.getInstance()
        val key = "daily:${today.get(Calendar.YEAR)}:${today.get(Calendar.DAY_OF_YEAR)}"
        publish(
            context = context,
            id = key,
            category = "reading",
            title = "Time to continue reading!",
            body = "Your current book is waiting for you in Booklynn.",
            actionRoute = "/tracker/reading",
            bypassPreference = false
        )
        schedule(context)
    }

    @Synchronized
    fun publish(
        context: Context,
        id: String,
        category: String,
        title: String,
        body: String,
        actionRoute: String = "/notifications",
        bypassPreference: Boolean = false,
        expectedOwner: String = currentOwner(context)
    ) {
        val owner = currentOwner(context)
        if (owner != expectedOwner || owner == "guest") return
        val store = prefs(context, owner)
        val normalizedCategory = category.lowercase()
        if (normalizedCategory !in categories) return
        if (!bypassPreference && !isEnabled(store, normalizedCategory)) return
        val seen = store.getStringSet("seen", emptySet()).orEmpty().toMutableSet()
        if (!seen.add(id)) return

        val previous = history(context, owner)
        val entries = JSONArray().put(
            JSONObject()
                .put("id", id)
                .put("category", normalizedCategory.uppercase())
                .put("title", title)
                .put("body", body)
                .put("actionRoute", actionRoute)
                .put("at", System.currentTimeMillis())
                .put("read", false)
        )
        for (i in 0 until minOf(99, previous.length())) entries.put(previous.getJSONObject(i))
        store.edit().putString("history", entries.toString()).putStringSet("seen", seen).apply()

        val manager = context.getSystemService(NotificationManager::class.java)
        if (!manager.areNotificationsEnabled()) return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            manager.createNotificationChannel(
                NotificationChannel(
                    channelId,
                    "Reading reminders and activity",
                    NotificationManager.IMPORTANCE_DEFAULT
                )
            )
        }
        val open = Intent(context, MainActivity::class.java)
            .putExtra(extraRoute, actionRoute)
            .putExtra("booklynnNotificationOwner", owner)
            .addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        val content = PendingIntent.getActivity(
            context,
            id.hashCode(),
            open,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(context, channelId)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(context)
        }
        manager.notify(
            id.hashCode(),
            builder.setSmallIcon(android.R.drawable.ic_dialog_info)
                .setContentTitle(title)
                .setContentText(body)
                .setContentIntent(content)
                .setVisibility(Notification.VISIBILITY_PRIVATE)
                .setAutoCancel(true)
                .build()
        )
    }

    @Synchronized
    fun markRead(context: Context, id: String?) {
        val owner = currentOwner(context)
        val entries = history(context, owner)
        for (i in 0 until entries.length()) {
            val item = entries.getJSONObject(i)
            if (id == null || item.getString("id") == id) item.put("read", true)
        }
        prefs(context, owner).edit().putString("history", entries.toString()).apply()
    }

    fun syncUnreadFromBackend(context: Context): Boolean {
        val auth = authPrefs(context)
        val session = auth.all
        val expectedOwner = session["owner"] as? String ?: return true
        val baseUrl = session["baseUrl"] as? String ?: return true
        val token = session["token"] as? String ?: return true
        if (token.isBlank() || baseUrl.isBlank()) return true

        return try {
            val evalConn = (URL("$baseUrl/notifications/evaluate").openConnection() as HttpURLConnection).apply {
                requestMethod = "POST"
                connectTimeout = 10000
                readTimeout = 15000
                setRequestProperty("Authorization", "Bearer $token")
                setRequestProperty("Accept", "application/json")
            }
            evalConn.responseCode
            evalConn.disconnect()

            val listConn = (URL("$baseUrl/notifications?filter=UNREAD").openConnection() as HttpURLConnection).apply {
                requestMethod = "GET"
                connectTimeout = 10000
                readTimeout = 15000
                setRequestProperty("Authorization", "Bearer $token")
                setRequestProperty("Accept", "application/json")
            }
            val code = listConn.responseCode
            if (code in 200..299) {
                val payload = listConn.inputStream.bufferedReader().use { it.readText() }
                val root = JSONObject(payload)
                val items = root.optJSONArray("items") ?: JSONArray()
                for (i in 0 until items.length()) {
                    val item = items.getJSONObject(i)
                    val id = item.optString("id")
                    val category = item.optString("category", "reading").lowercase()
                    val title = item.optString("title")
                    val body = item.optString("body")
                    val route = item.optString("actionRoute", "/notifications")
                    if (id.isNotBlank() && title.isNotBlank()) {
                        publish(
                            context = context,
                            id = id,
                            category = category,
                            title = title,
                            body = body,
                            actionRoute = route,
                            expectedOwner = expectedOwner,
                            bypassPreference = false
                        )
                    }
                }
            }
            listConn.disconnect()
            true
        } catch (_: Exception) {
            false
        }
    }
}

class NotificationSyncWorker(
    appContext: Context,
    params: WorkerParameters
) : Worker(appContext, params) {
    override fun doWork(): Result {
        return if (BooklynnNotifications.syncUnreadFromBackend(applicationContext)) {
            Result.success()
        } else {
            Result.retry()
        }
    }
}

class ReadingReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            "reading_reminder" -> BooklynnNotifications.reminderFired(context)
            Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_TIME_CHANGED,
            Intent.ACTION_TIMEZONE_CHANGED, Intent.ACTION_MY_PACKAGE_REPLACED -> {
                BooklynnNotifications.schedule(context)
                BooklynnNotifications.enqueueBackgroundSync(context)
            }
        }
    }
}
