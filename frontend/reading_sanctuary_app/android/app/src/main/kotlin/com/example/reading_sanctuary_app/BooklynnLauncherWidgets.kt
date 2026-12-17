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
import android.net.Uri
import android.view.View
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
    fun accountId(context: Context): String? {
        val prefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
        if (!prefs.getBoolean("flutter.booklynn_secure_session", false) &&
            prefs.getString("flutter.sanctuary_auth_token", null).isNullOrBlank()) return null
        return runCatching {
            JSONObject(prefs.getString("flutter.sanctuary_auth_user", "") ?: "")
                .optString("id").takeIf { it.matches(Regex("[a-zA-Z0-9_-]+")) }
        }.getOrNull()
    }

    fun preferences(context: Context) = context.getSharedPreferences(
        "booklynn_launcher_widgets_" + (accountId(context) ?: "signed-out"), Context.MODE_PRIVATE)

    fun signedIn(context: Context) = accountId(context) != null

    fun readerPositionKey(owner: String, path: String): String =
        "flutter.booklynn.account.$owner.sanctuary_reader_pos_$path"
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
        private const val ACTION = "booklynn.widget.reader"
        val worker = Executors.newSingleThreadExecutor()

        private fun command(context: Context, id: Int, kind: String, step: Int = 0): PendingIntent {
            val intent = Intent(context, PdfReaderWidgetProvider::class.java)
                .setAction(ACTION)
                .setData(Uri.parse("booklynn://reader-widget/$id/$kind/$step"))
                .putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, id)
                .putExtra("kind", kind).putExtra("step", step)
            return PendingIntent.getBroadcast(context, id, intent, PendingIntent.FLAG_UPDATE_CURRENT or
                if (kind == "select") PendingIntent.FLAG_MUTABLE else PendingIntent.FLAG_IMMUTABLE)
        }

        fun render(context: Context, id: Int, direction: Int = 0) {
            val manager = AppWidgetManager.getInstance(context)
            val owner = BooklynnWidgetData.accountId(context)
            val prefs = BooklynnWidgetData.preferences(context)
            val catalog = ReaderWidgetCatalog.books(context, owner)
            val selected = prefs.getString("pdf_path:$id", null)
            val book = catalog.firstOrNull { it.optString("id") == selected }
            val views = RemoteViews(context.packageName, R.layout.widget_pdf_reader)
            val browsing = book == null || owner == null

            views.setRemoteAdapter(R.id.widget_reader_shelf,
                Intent(context, ReaderWidgetShelfService::class.java)
                    .setData(Uri.parse("booklynn://reader-widget/$id/shelf")))
            views.setPendingIntentTemplate(R.id.widget_reader_shelf, command(context, id, "select"))
            views.setViewVisibility(R.id.widget_reader_shelf, if (browsing && catalog.isNotEmpty()) View.VISIBLE else View.GONE)
            views.setViewVisibility(R.id.widget_reader_empty, if (browsing && catalog.isEmpty()) View.VISIBLE else View.GONE)
            views.setViewVisibility(R.id.widget_reader_navigation, if (browsing) View.GONE else View.VISIBLE)
            views.setViewVisibility(R.id.widget_pdf_image, View.GONE)
            views.setViewVisibility(R.id.widget_epub_text, View.GONE)
            views.setViewVisibility(R.id.widget_pdf_text, View.GONE)
            views.setViewVisibility(R.id.widget_pdf_font_smaller, View.GONE)
            views.setViewVisibility(R.id.widget_pdf_font_larger, View.GONE)
            views.setTextViewText(R.id.widget_choose, when {
                !browsing -> "‹  ${book?.optString("title").orEmpty()}"
                catalog.any { it.optBoolean("current") } -> "Currently reading"
                else -> "Your books"
            })
            views.setOnClickPendingIntent(R.id.widget_choose, command(context, id, "shelf"))

            if (book == null || owner == null) {
                views.setTextViewText(R.id.widget_reader_empty,
                    if (owner == null) "Sign in to Booklynn to see your books."
                    else "Your PDF and EPUB books will appear here after import.")
                manager.updateAppWidget(id, views)
                manager.notifyAppWidgetViewDataChanged(id, R.id.widget_reader_shelf)
                return
            }

            views.setOnClickPendingIntent(R.id.widget_pdf_previous, command(context, id, "turn", -1))
            views.setOnClickPendingIntent(R.id.widget_pdf_next, command(context, id, "turn", 1))
            val fileId = book.optString("id")
            val path = book.optString("path")
            val position = ReaderWidgetCatalog.position(context, owner, fileId)
            var bitmap: Bitmap? = null
            try {
                if (book.optString("format") == "EPUB") {
                    val preview = readEpub(context, path, owner, fileId, position, direction)
                    val image = preview.image
                    bitmap = image
                    if (image != null) {
                        views.setViewVisibility(R.id.widget_pdf_image, View.VISIBLE)
                        views.setContentDescription(R.id.widget_pdf_image, "EPUB illustration")
                        views.setImageViewBitmap(R.id.widget_pdf_image, image)
                    } else {
                        views.setViewVisibility(R.id.widget_epub_text, View.VISIBLE)
                        views.setTextViewText(R.id.widget_epub_text,
                            preview.text.ifBlank { "This illustration cannot be displayed." })
                    }
                    views.setTextViewText(R.id.widget_pdf_status, "EPUB · ${preview.page} / ${preview.total}")
                } else {
                    val descriptor = if (path.startsWith("content://"))
                        context.contentResolver.openFileDescriptor(Uri.parse(path), "r")
                    else ParcelFileDescriptor.open(File(path), ParcelFileDescriptor.MODE_READ_ONLY)
                    checkNotNull(descriptor)
                    descriptor.use {
                        PdfRenderer(it).use { doc ->
                            check(doc.pageCount > 0)
                            val font = prefs.getInt("pdf_font:$id", 16).coerceIn(12, 28)
                            val options = manager.getAppWidgetOptions(id)
                            val widthDp = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 250)
                            val heightDp = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT, 250)
                            var pageNumber = position.optInt("pageNumber", 1).coerceIn(1, doc.pageCount)
                            var text = PdfWidgetText.read(context, path, pageNumber)
                            fun segments(value: String) =
                                PdfWidgetText.segmentStarts(context, value, font, widthDp, heightDp)
                            var starts = segments(text)
                            val cursorKey = "pdf_text:$id:$fileId"
                            val savedOffset = if (prefs.getInt("$cursorKey:page", 0) == pageNumber)
                                prefs.getInt("$cursorKey:offset", 0) else 0
                            var segment = starts.indexOfLast { it <= savedOffset }.coerceAtLeast(0)
                            val requested = segment + direction
                            if (requested in starts.indices) {
                                segment = requested
                            } else if (direction != 0) {
                                val target = pageNumber + direction
                                if (target in 1..doc.pageCount) {
                                    pageNumber = target
                                    text = PdfWidgetText.read(context, path, pageNumber)
                                    starts = segments(text)
                                    segment = if (direction < 0) starts.lastIndex else 0
                                }
                            }
                            if (text.isNotEmpty()) {
                                val start = starts[segment]
                                val end = starts.getOrNull(segment + 1) ?: text.length
                                views.setTextViewText(R.id.widget_pdf_text, text.substring(start, end).trim())
                                views.setTextViewTextSize(R.id.widget_pdf_text, android.util.TypedValue.COMPLEX_UNIT_SP, font.toFloat())
                                views.setViewVisibility(R.id.widget_pdf_text, View.VISIBLE)
                                views.setViewVisibility(R.id.widget_pdf_font_smaller, View.VISIBLE)
                                views.setViewVisibility(R.id.widget_pdf_font_larger, View.VISIBLE)
                                views.setOnClickPendingIntent(R.id.widget_pdf_font_smaller, command(context, id, "font", -1))
                                views.setOnClickPendingIntent(R.id.widget_pdf_font_larger, command(context, id, "font", 1))
                                if (owner == BooklynnWidgetData.accountId(context) && direction != 0) {
                                    prefs.edit().putInt("$cursorKey:page", pageNumber)
                                        .putInt("$cursorKey:offset", start).apply()
                                }
                            } else {
                                doc.openPage(pageNumber - 1).use { page ->
                                    val ratio = (page.height.toDouble() / page.width).coerceIn(0.25, 4.0)
                                    val width = minOf(720, (1000 / ratio).toInt())
                                    val image = Bitmap.createBitmap(width, (width * ratio).toInt(), Bitmap.Config.ARGB_8888)
                                    bitmap = image
                                    image.eraseColor(Color.rgb(249, 246, 232))
                                    page.render(image, null, null, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
                                    views.setViewVisibility(R.id.widget_pdf_image, View.VISIBLE)
                                    views.setContentDescription(R.id.widget_pdf_image, "PDF page image")
                                    views.setImageViewBitmap(R.id.widget_pdf_image, image)
                                }
                                if (direction != 0) prefs.edit().remove("$cursorKey:page").apply()
                            }
                            val label = when {
                                text.isEmpty() -> "$pageNumber / ${doc.pageCount} · Image"
                                starts.size > 1 -> "$pageNumber / ${doc.pageCount} · ${segment + 1}/${starts.size}"
                                else -> "$pageNumber / ${doc.pageCount}"
                            }
                            views.setTextViewText(R.id.widget_pdf_status, label)
                            if (direction != 0 && owner == BooklynnWidgetData.accountId(context)) {
                                val saved = JSONObject().put("locationType", "PDF_PAGE")
                                    .put("locationValue", "page=$pageNumber").put("pageNumber", pageNumber)
                                    .put("totalPages", doc.pageCount)
                                    .put("progressPercentage", pageNumber * 100.0 / doc.pageCount)
                                context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
                                    .edit().putString(BooklynnWidgetData.readerPositionKey(owner, fileId), saved.toString()).apply()
                            }
                        }
                    }
                }
            } catch (_: Exception) {
                views.setViewVisibility(R.id.widget_reader_empty, View.VISIBLE)
                views.setTextViewText(R.id.widget_reader_empty, "Could not open this book. Tap the title to choose another.")
                views.setTextViewText(R.id.widget_pdf_status, "")
            }
            if (owner == BooklynnWidgetData.accountId(context)) manager.updateAppWidget(id, views)
            bitmap?.recycle()
        }

        private data class EpubPreview(val text: String, val image: Bitmap?, val page: Int, val total: Int)

        private fun readEpub(
            context: Context, path: String, owner: String, fileId: String,
            position: JSONObject, direction: Int
        ): EpubPreview {
            val temporary = path.startsWith("content://")
            val file = if (temporary) File.createTempFile("widget-epub-", ".epub", context.cacheDir)
                else File(path)
            try {
                if (temporary) {
                    val stream = checkNotNull(context.contentResolver.openInputStream(Uri.parse(path)))
                    stream.use { input -> file.outputStream().use { input.copyTo(it) } }
                }
                val pages = EpubLauncherText.pages(file)
                check(pages.isNotEmpty())
                val index = epubStart(pages, position)
                val next = (index + direction).coerceIn(pages.indices)
                val page = pages[next]
                if (next != index && owner == BooklynnWidgetData.accountId(context)) {
                    val saved = JSONObject()
                        .put("locationType", "EPUB_WIDGET_ANCHOR")
                        .put("locationValue", "widget:$next")
                        .put("pageNumber", next + 1)
                        .put("totalPages", pages.size)
                        .put("spineIndex", page.section)
                        .put("textAnchor", page.text.trim().take(100))
                        .put("progressPercentage", next * 100.0 / pages.lastIndex.coerceAtLeast(1))
                    context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
                        .edit().putString(BooklynnWidgetData.readerPositionKey(owner, fileId), saved.toString()).apply()
                }
                val preview = page.imagePath?.let { EpubLauncherText.image(file, it) }
                return EpubPreview(page.text, preview, next + 1, pages.size)
            } finally {
                if (temporary) file.delete()
            }
        }

        private fun normalizeEpubAnchor(value: String): String =
            value.lowercase().replace(Regex("[\\s\\p{Z}]+"), " ").trim()

        private fun epubStart(pages: List<EpubLauncherText.Page>, position: JSONObject): Int {
            if (position.optString("locationType") == "EPUB_WIDGET_ANCHOR") {
                return (position.optInt("pageNumber", 1) - 1).coerceIn(pages.indices)
            }
            val cfi = position.optString("locationValue")
            val spineStep = Regex("""^epubcfi\(/\d+/(\d+)""").find(cfi)?.groupValues?.get(1)?.toIntOrNull()
            if (spineStep != null) {
                val chapter = pages.indices.filter { pages[it].section == spineStep / 2 - 1 }
                if (chapter.isNotEmpty()) {
                    val anchor = normalizeEpubAnchor(position.optString("textAnchor"))
                    if (anchor.isNotEmpty()) {
                        val prefix = anchor.take(36)
                        val matched = chapter.firstOrNull { normalizeEpubAnchor(pages[it].text).contains(prefix) }
                            ?: chapter.firstOrNull {
                                val start = normalizeEpubAnchor(pages[it].text).take(24)
                                start.isNotEmpty() && anchor.contains(start)
                            }
                        if (matched != null) return matched
                    }
                    val total = position.optInt("totalPages", 1).coerceAtLeast(1)
                    val page = position.optInt("pageNumber", 1).coerceIn(1, total)
                    return chapter[((page - 1L) * chapter.size / total).toInt()]
                }
            }
            val percent = position.optDouble("progressPercentage", 0.0).coerceIn(0.0, 100.0)
            return (percent * pages.lastIndex / 100).toInt()
        }
    }

    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        val pending = goAsync()
        worker.execute {
            try { ids.forEach { render(context, it) } } finally { pending.finish() }
        }
    }

    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == Intent.ACTION_MY_PACKAGE_REPLACED) {
            val manager = AppWidgetManager.getInstance(context)
            val ids = manager.getAppWidgetIds(ComponentName(context, javaClass))
            onUpdate(context, manager, ids)
            return
        }
        if (intent.action != ACTION) {
            super.onReceive(context, intent)
            return
        }
        val id = intent.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, -1)
        if (id !in AppWidgetManager.getInstance(context).getAppWidgetIds(
                ComponentName(context, PdfReaderWidgetProvider::class.java))) return
        val pending = goAsync()
        worker.execute {
            try {
                val owner = BooklynnWidgetData.accountId(context)
                val prefs = BooklynnWidgetData.preferences(context)
                when (intent.getStringExtra("kind")) {
                    "shelf" -> prefs.edit().remove("pdf_path:$id").apply()
                    "font" -> {
                        if (owner == null) return@execute
                        val nextFont = prefs.getInt("pdf_font:$id", 16) +
                            intent.getIntExtra("step", 0).coerceIn(-1, 1) * 2
                        prefs.edit().putInt("pdf_font:$id", nextFont.coerceIn(12, 28)).apply()
                    }
                    "select" -> {
                        val file = intent.getStringExtra("reader_file_id")
                        if (owner == null || owner != intent.getStringExtra("reader_owner") ||
                            ReaderWidgetCatalog.books(context, owner).none { it.optString("id") == file }) return@execute
                        prefs.edit().putString("pdf_path:$id", file).apply()
                    }
                }
                val direction = if (intent.getStringExtra("kind") == "turn")
                    intent.getIntExtra("step", 0).coerceIn(-1, 1) else 0
                render(context, id, direction)
            } finally {
                pending.finish()
            }
        }
    }

    override fun onAppWidgetOptionsChanged(
        context: Context, manager: AppWidgetManager, id: Int, options: Bundle
    ) {
        worker.execute { render(context, id) }
    }

    override fun onDeleted(context: Context, ids: IntArray) {
        val edit = BooklynnWidgetData.preferences(context).edit()
        ids.forEach { edit.remove("pdf_path:$it").remove("pdf_title:$it").remove("pdf_font:$it") }
        edit.apply()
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
        if (android.os.Build.VERSION.SDK_INT >= 33) {
            onBackInvokedDispatcher.registerOnBackInvokedCallback(
                android.window.OnBackInvokedDispatcher.PRIORITY_DEFAULT
            ) {
                if (active) finishRecording() else finish()
            }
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

class TodayActivityWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        val prefs = BooklynnWidgetData.preferences(context)
        val signedIn = BooklynnWidgetData.signedIn(context)
        val pages = if (signedIn) prefs.getInt("today_pages_read", 0) else 0
        val chapters = if (signedIn) prefs.getInt("today_chapters_listened", 0) else 0
        val readingMin = if (signedIn) prefs.getInt("today_reading_minutes", 0) else 0
        val listeningMin = if (signedIn) prefs.getInt("today_listening_minutes", 0) else 0
        ids.forEach { id ->
            val views = RemoteViews(context.packageName, R.layout.widget_today_activity)
            views.setTextViewText(R.id.widget_today_pages, "$pages pages read")
            views.setTextViewText(R.id.widget_today_chapters, "$chapters chapters listened")
            views.setTextViewText(R.id.widget_today_minutes, "${readingMin}m reading · ${listeningMin}m listening")
            manager.updateAppWidget(id, views)
        }
    }
}

class ReadingGoalsWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        val prefs = BooklynnWidgetData.preferences(context)
        val signedIn = BooklynnWidgetData.signedIn(context)
        val label = prefs.getString("goals_label", "Reading goals") ?: "Reading goals"
        val annualCur = if (signedIn) prefs.getInt("goals_annual_current", 0) else 0
        val annualTarget = if (signedIn) prefs.getInt("goals_annual_target", 0) else 0
        val weeklyCur = if (signedIn) prefs.getInt("goals_weekly_current", 0) else 0
        val weeklyTarget = if (signedIn) prefs.getInt("goals_weekly_target", 0) else 0
        val annualPct = if (annualTarget > 0) ((annualCur * 100) / annualTarget).coerceIn(0, 100) else 0
        val weeklyPct = if (weeklyTarget > 0) ((weeklyCur * 100) / weeklyTarget).coerceIn(0, 100) else 0
        ids.forEach { id ->
            val views = RemoteViews(context.packageName, R.layout.widget_reading_goals)
            views.setTextViewText(R.id.widget_goals_title, label)
            views.setTextViewText(R.id.widget_goals_annual_text, if (annualTarget > 0) "Annual: $annualCur / $annualTarget books" else "Annual goal: Not set")
            views.setProgressBar(R.id.widget_goals_annual_bar, 100, annualPct, false)
            views.setTextViewText(R.id.widget_goals_weekly_text, if (weeklyTarget > 0) "Weekly: $weeklyCur / $weeklyTarget" else "Weekly goal: Not set")
            views.setProgressBar(R.id.widget_goals_weekly_bar, 100, weeklyPct, false)
            manager.updateAppWidget(id, views)
        }
    }
}

class ReadingCalendarWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        val signedIn = BooklynnWidgetData.signedIn(context)
        val activeDates = if (signedIn) ReadingStreakWidgetProvider.dates(context) else emptySet()
        val cal = java.util.Calendar.getInstance()
        val monthName = java.text.SimpleDateFormat("MMMM", java.util.Locale.US).format(cal.time)
        val monthPrefix = java.text.SimpleDateFormat("yyyy-MM", java.util.Locale.US).format(cal.time)
        val monthCount = activeDates.count { it.startsWith(monthPrefix) }
        val df = java.text.SimpleDateFormat("yyyy-MM-dd", java.util.Locale.US)
        val last7 = (0 until 7).map { offset ->
            val c = java.util.Calendar.getInstance()
            c.add(java.util.Calendar.DAY_OF_YEAR, -(6 - offset))
            if (df.format(c.time) in activeDates) "●" else "○"
        }.joinToString("  ")
        ids.forEach { id ->
            val views = RemoteViews(context.packageName, R.layout.widget_reading_calendar)
            views.setTextViewText(R.id.widget_calendar_month, "$monthName reading calendar")
            views.setTextViewText(R.id.widget_calendar_summary, "$monthCount active days this month")
            views.setTextViewText(R.id.widget_calendar_week_strip, "7d: $last7")
            manager.updateAppWidget(id, views)
        }
    }
}
