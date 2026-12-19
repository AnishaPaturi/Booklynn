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
    val snapshotKeys = listOf(
        "widget_snapshot_now_playing", "widget_snapshot_shelf", "widget_snapshot_reader",
        "widget_snapshot_streak", "widget_snapshot_voice", "widget_snapshot_today",
        "widget_snapshot_goals", "widget_snapshot_calendar", "widget_snapshot_bookshelf",
    )

    fun accountId(context: Context): String? {
        val prefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
        if (!prefs.getBoolean("flutter.booklynn_secure_session", false) &&
            prefs.getString("flutter.sanctuary_auth_token", null).isNullOrBlank()) return null
        return runCatching {
            JSONObject(prefs.getString("flutter.sanctuary_auth_user", "") ?: "")
                .let { user -> user.optString("userId").ifBlank { user.optString("id") } }
                .takeIf { it != "null" && it.matches(Regex("[a-zA-Z0-9_.-]+")) }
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
                catalog.isNotEmpty() -> "Currently reading · ${catalog.size}"
                else -> "Currently reading"
            })
            views.setOnClickPendingIntent(R.id.widget_choose, command(context, id, "shelf"))

            if (book == null || owner == null) {
                views.setTextViewText(R.id.widget_reader_empty,
                    if (owner == null) "Sign in to Booklynn to see your Currently Reading books."
                    else "Books marked Currently Reading will appear here.")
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
                            val font = prefs.getInt("pdf_font:$id", 14).coerceIn(11, 22)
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
                        val nextFont = prefs.getInt("pdf_font:$id", 14) +
                            intent.getIntExtra("step", 0).coerceIn(-1, 1)
                        prefs.edit().putInt("pdf_font:$id", nextFont.coerceIn(11, 22)).apply()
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

