package com.example.reading_sanctuary_app

import android.Manifest
import android.app.Activity
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Color
import android.graphics.pdf.PdfRenderer
import android.os.Bundle
import android.os.ParcelFileDescriptor
import android.widget.Button
import android.widget.LinearLayout
import android.widget.RemoteViews
import android.widget.TextView
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.util.concurrent.Executors

internal object BooklynnWidgetData {
    fun preferences(context: Context) =
        context.getSharedPreferences("booklynn_launcher_widgets", Context.MODE_PRIVATE)

    fun signedIn(context: Context): Boolean =
        !context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            .getString("flutter.sanctuary_auth_token", null).isNullOrBlank()

    fun list(context: Context, key: String): JSONArray = runCatching {
        if (!signedIn(context)) return@runCatching JSONArray()
        JSONArray(preferences(context).getString(key, "[]"))
    }.getOrElse { JSONArray() }

    fun intent(context: Context, activity: Class<*>, id: Int): PendingIntent =
        PendingIntent.getActivity(context, id, Intent(context, activity)
            .putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, id),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)

    fun refresh(context: Context, provider: Class<out AppWidgetProvider>) {
        val component = ComponentName(context, provider)
        val ids = AppWidgetManager.getInstance(context).getAppWidgetIds(component)
        if (ids.isNotEmpty()) {
            context.sendBroadcast(Intent(AppWidgetManager.ACTION_APPWIDGET_UPDATE)
                .setComponent(component)
                .putExtra(AppWidgetManager.EXTRA_APPWIDGET_IDS, ids))
        }
    }
}

class PdfReaderWidgetProvider : AppWidgetProvider() {
    companion object {
        const val TURN = "com.example.reading_sanctuary_app.WIDGET_PDF_TURN"
        val worker = Executors.newSingleThreadExecutor()
        private const val positionPrefix = "flutter.sanctuary_reader_pos_"
        fun render(context: Context, id: Int, direction: Int = 0) {
            val manager = AppWidgetManager.getInstance(context)
            val prefs = BooklynnWidgetData.preferences(context)
            val views = RemoteViews(context.packageName, R.layout.widget_pdf_reader)
            views.setOnClickPendingIntent(R.id.widget_choose, BooklynnWidgetData.intent(context, PdfWidgetPickerActivity::class.java, id))
            views.setViewVisibility(R.id.widget_pdf_image, android.view.View.VISIBLE)
            views.setViewVisibility(R.id.widget_epub_text, android.view.View.GONE)
            val path = prefs.getString("pdf_path:$id", null)
            if (path == null) {
                manager.updateAppWidget(id, views)
                return
            }
            val available = BooklynnWidgetData.list(context, "pdf_catalog")
            if ((0 until available.length()).none { available.optJSONObject(it)?.optString("path") == path }) {
                manager.updateAppWidget(id, views)
                return
            }
            listOf(R.id.widget_pdf_previous to -1, R.id.widget_pdf_next to 1).forEach { (view, step) ->
                val intent = Intent(context, PdfReaderWidgetProvider::class.java).setAction(TURN)
                    .putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, id).putExtra("step", step)
                views.setOnClickPendingIntent(view, PendingIntent.getBroadcast(context,
                    id * 2 + if (step > 0) 1 else 0, intent,
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE))
            }
            views.setTextViewText(R.id.widget_choose, prefs.getString("pdf_title:$id", "Change book"))
            if (path.endsWith(".epub", ignoreCase = true)) {
                views.setViewVisibility(R.id.widget_pdf_image, android.view.View.GONE)
                views.setViewVisibility(R.id.widget_epub_text, android.view.View.VISIBLE)
                val pages = runCatching { EpubLauncherText.pages(File(path)) }.getOrDefault(emptyList())
                if (pages.isEmpty()) {
                    views.setTextViewText(R.id.widget_epub_text, "This EPUB has no readable text.")
                } else {
                    val key = "epub_position:$path"
                    val page = (prefs.getInt(key, 0) + direction).coerceIn(pages.indices)
                    if (direction != 0) prefs.edit().putInt(key, page).apply()
                    views.setTextViewText(R.id.widget_epub_text, pages[page])
                    views.setTextViewText(R.id.widget_pdf_status, "${page + 1} / ${pages.size}")
                }
                manager.updateAppWidget(id, views)
                return
            }
            val readerPrefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            val old = runCatching {
                JSONObject(readerPrefs.getString(positionPrefix + path, "{}")).optInt("pageNumber", 1)
            }.getOrDefault(1)
            var bitmap: Bitmap? = null
            try {
                ParcelFileDescriptor.open(File(path), ParcelFileDescriptor.MODE_READ_ONLY).use { descriptor ->
                    PdfRenderer(descriptor).use { doc ->
                        if (doc.pageCount == 0) return
                        val index = (old - 1 + direction).coerceIn(0, doc.pageCount - 1)
                        doc.openPage(index).use { page ->
                            val ratio = (page.height.toDouble() / page.width).coerceIn(0.25, 4.0)
                            val width = minOf(720, (1000 / ratio).toInt())
                            val image = Bitmap.createBitmap(width, (width * ratio).toInt(), Bitmap.Config.ARGB_8888)
                            image.eraseColor(Color.WHITE)
                            page.render(image, null, null, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
                            bitmap = image
                            views.setImageViewBitmap(R.id.widget_pdf_image, image)
                        }
                        val pageNumber = index + 1
                        views.setTextViewText(R.id.widget_pdf_status, "$pageNumber / ${doc.pageCount}")
                        views.setTextViewText(R.id.widget_choose, prefs.getString("pdf_title:$id", "Change book"))
                        if (direction != 0) {
                            val position = JSONObject().put("locationType", "PDF_PAGE")
                                .put("locationValue", "page=$pageNumber").put("pageNumber", pageNumber)
                                .put("totalPages", doc.pageCount)
                                .put("progressPercentage", pageNumber * 100.0 / doc.pageCount)
                            readerPrefs.edit().putString(positionPrefix + path, position.toString()).commit()
                        }

                    }
                }
            } catch (_: Exception) {
                views.setTextViewText(R.id.widget_pdf_status, "Could not open this PDF")
            }
            manager.updateAppWidget(id, views)
            bitmap?.recycle()
        }
    }

    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        val pending = goAsync()
        worker.execute {
            try { ids.forEach { render(context, it) } } finally { pending.finish() }
        }
    }

    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != TURN) {
            super.onReceive(context, intent)
            return
        }
        val id = intent.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, -1)
        val step = intent.getIntExtra("step", 0).coerceIn(-1, 1)
        if (id < 0 || id !in AppWidgetManager.getInstance(context).getAppWidgetIds(
                ComponentName(context, PdfReaderWidgetProvider::class.java))) return
        val pending = goAsync()
        worker.execute {
            try { render(context, id, step) } finally { pending.finish() }
        }
    }

    override fun onDeleted(context: Context, ids: IntArray) {
        val editor = BooklynnWidgetData.preferences(context).edit()
        ids.forEach { editor.remove("pdf_path:$it").remove("pdf_title:$it") }
        editor.apply()
    }
}

class PdfWidgetPickerActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val id = intent.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, -1)
        if (id < 0) { finish(); return }
        val items = BooklynnWidgetData.list(this, "pdf_catalog")
        val books = (0 until items.length()).mapNotNull { items.optJSONObject(it) }
        val dialog = android.app.AlertDialog.Builder(this).setTitle("Choose an in-progress book")
            .setNegativeButton("Cancel") { _, _ -> finish() }.setOnCancelListener { finish() }
        if (books.isEmpty()) {
            dialog.setMessage("Start reading a PDF or EPUB in Booklynn, then choose it here.")
        } else {
            dialog.setItems(books.map { it.optString("title") + " · " + it.optString("format", "PDF") }.toTypedArray()) { _, selected ->
                val book = books[selected]
                BooklynnWidgetData.preferences(this).edit()
                    .putString("pdf_path:$id", book.optString("path"))
                    .putString("pdf_title:$id", book.optString("title")).apply()
                PdfReaderWidgetProvider.worker.execute {
                    PdfReaderWidgetProvider.render(applicationContext, id)
                }
                finish()
            }
        }
        dialog.show()
    }
}

class TranscriptWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        val signedIn = BooklynnWidgetData.signedIn(context)
        val text = if (signedIn)
            BooklynnWidgetData.preferences(context).getString("latest_transcript", "").orEmpty()
        else "Sign in to Booklynn to dictate."
        ids.forEach { id ->
            val views = RemoteViews(context.packageName, R.layout.widget_transcript)
            views.setTextViewText(R.id.widget_transcript_text, text.ifBlank { "Tap the microphone to dictate." })
            views.setOnClickPendingIntent(R.id.widget_mic, BooklynnWidgetData.intent(context, WidgetDictationActivity::class.java, id))
            manager.updateAppWidget(id, views)
        }
    }
}

class WidgetDictationActivity : Activity() {
    private lateinit var recorder: VoiceRecorder
    private lateinit var text: TextView
    private lateinit var stop: Button
    private var active = false
    private var started = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (!BooklynnWidgetData.signedIn(this)) {
            finish()
            return
        }
        title = "Booklynn dictation"
        text = TextView(this).apply { setText("Listening…"); maxLines = 8 }
        stop = Button(this).apply {
            setText("Stop and save")
            isEnabled = false
            setOnClickListener { finishRecording() }
        }
        val layout = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            val padding = (20 * resources.displayMetrics.density).toInt()
            setPadding(padding, padding, padding, padding)
            addView(text)
            addView(stop)
        }
        setContentView(layout)
        recorder = VoiceRecorder(this) { event, value ->
            if (event == "transcript") {
                val data = value as? Map<*, *>
                val transcript = data?.get("text") as? String ?: ""
                text.text = transcript.ifBlank { data?.get("notice") as? String ?: "Listening…" }
                publish(transcript)
            } else if (event == "recordingInterrupted") {
                finishRecording()
            }
        }
        if (checkSelfPermission(Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED) begin()
        else requestPermissions(arrayOf(Manifest.permission.RECORD_AUDIO), 1)
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<String>, results: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, results)
        if (results.firstOrNull() == PackageManager.PERMISSION_GRANTED) begin()
        else showError("Microphone permission is needed to dictate.")
    }

    private fun begin() {
        if (started) return
        started = true
        recorder.start(callback { _ ->
            active = true
            stop.isEnabled = true
        })
    }

    @Suppress("DEPRECATION")
    override fun onBackPressed() {
        if (active) finishRecording() else super.onBackPressed()
    }

    override fun onStop() {
        super.onStop()
        if (active) finishRecording()
    }

    override fun onDestroy() {
        if (::recorder.isInitialized) recorder.close()
        super.onDestroy()
    }

    private fun finishRecording() {
        if (!active) return
        active = false
        stop.isEnabled = false
        recorder.stop(callback { value ->
            val data = value as? Map<*, *> ?: return@callback
            val transcript = data["text"] as? String ?: ""
            val path = data["path"] as? String ?: return@callback
            val date = java.time.Instant.now().toString()
            val prefs = BooklynnWidgetData.preferences(this)
            val rows = BooklynnWidgetData.list(this, "widget_recordings").put(
                JSONObject().put("path", path).put("text", transcript).put("date", date)
            )
            prefs.edit().putString("widget_recordings", rows.toString()).commit()
            publish(transcript)
            finish()
        })
    }

    private fun publish(value: String) {
        BooklynnWidgetData.preferences(this).edit()
            .putString("latest_transcript", value.takeLast(1200)).apply()
        BooklynnWidgetData.refresh(this, TranscriptWidgetProvider::class.java)
    }

    private fun showError(message: String?) {
        text.text = message ?: "Could not start dictation."
        stop.setText("Close")
        stop.isEnabled = true
        stop.setOnClickListener { finish() }
    }

    private fun callback(onSuccess: (Any?) -> Unit) = object : MethodChannel.Result {
        override fun success(result: Any?) = onSuccess(result)
        override fun error(code: String, message: String?, details: Any?) = showError(message)
        override fun notImplemented() = showError(null)
    }
}
