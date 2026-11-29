package com.example.reading_sanctuary_app

import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.content.ComponentName
import android.content.Context
import android.net.Uri
import android.os.CancellationSignal
import android.os.OperationCanceledException
import android.os.Handler
import android.os.Looper
import android.provider.DocumentsContract
import android.util.Log
import org.json.JSONArray
import org.json.JSONObject
import java.util.concurrent.TimeUnit

class BookScanJob : JobService() {
    private var activeScan: CancellationSignal? = null

    override fun onStartJob(params: JobParameters): Boolean {
        val signal = CancellationSignal()
        activeScan = signal
        Thread({
            for (uri in readableTrees(this)) {
                if (signal.isCanceled) break
                try {
                    val files = SafBookFiles.list(contentResolver, uri, SafBookFiles.extensions, signal)
                    signal.throwIfCanceled()
                    val snapshot = JSONObject()
                        .put("time", System.currentTimeMillis())
                        .put("files", JSONArray(files.map { JSONObject(it) }))
                    synchronized(snapshotLock) {
                        if (!signal.isCanceled && uri in readableTrees(this)) {
                            snapshots(this).edit().putString(uri.toString(), snapshot.toString()).commit()
                        }
                    }
                } catch (_: OperationCanceledException) {
                    break
                } catch (e: Exception) {
                    Log.w("BookScanJob", "Could not scan a registered folder", e)
                }
            }
            Handler(Looper.getMainLooper()).post {
                if (activeScan === signal) {
                    activeScan = null
                    jobFinished(params, false)
                }
            }
        }, "background-book-scan").start()
        return true
    }

    override fun onStopJob(params: JobParameters): Boolean {
        activeScan?.cancel()
        activeScan = null
        return true
    }

    companion object {
        private const val JOB_ID = 42421
        private val interval = TimeUnit.MINUTES.toMillis(15)
        private val snapshotLock = Any()

        private fun snapshots(context: Context) =
            context.getSharedPreferences("background_book_scan", Context.MODE_PRIVATE)

        private fun readableTrees(context: Context): List<Uri> =
            context.contentResolver.persistedUriPermissions
                .filter { it.isReadPermission && DocumentsContract.isTreeUri(it.uri) }
                .map { it.uri }

        fun updateSchedule(context: Context) {
            val scheduler = context.getSystemService(JobScheduler::class.java)
            if (readableTrees(context).isEmpty()) {
                scheduler.cancel(JOB_ID)
            } else if (scheduler.getPendingJob(JOB_ID) == null) {
                val job = JobInfo.Builder(JOB_ID, ComponentName(context, BookScanJob::class.java))
                    .setPeriodic(interval)
                    .setPersisted(true)
                    .setRequiresBatteryNotLow(true)
                    .build()
                if (scheduler.schedule(job) != JobScheduler.RESULT_SUCCESS) {
                    Log.w("BookScanJob", "Could not schedule background book scanning")
                }
            }
        }

        fun removeSnapshot(context: Context, uri: Uri) {
            synchronized(snapshotLock) {
                snapshots(context).edit().remove(uri.toString()).apply()
            }
        }

        fun readSnapshot(context: Context, uri: Uri, extensions: Set<String>): List<Map<String, Any>>? {
            if (!SafBookFiles.extensions.containsAll(extensions) || uri !in readableTrees(context)) {
                return null
            }

            return synchronized(snapshotLock) {
                val prefs = snapshots(context)
                val saved = prefs.getString(uri.toString(), null) ?: return@synchronized null
                prefs.edit().remove(uri.toString()).apply()
                try {
                    val snapshot = JSONObject(saved)
                    val age = System.currentTimeMillis() - snapshot.getLong("time")
                    if (age !in 0..interval) return@synchronized null
                    val files = snapshot.getJSONArray("files")
                    (0 until files.length()).mapNotNull { index ->
                        val file = files.getJSONObject(index)
                        if (file.getString("extension") !in extensions) return@mapNotNull null
                        file.keys().asSequence().associateWith { key -> file.get(key) }
                    }
                } catch (_: org.json.JSONException) {
                    null
                }
            }
        }
    }
}
