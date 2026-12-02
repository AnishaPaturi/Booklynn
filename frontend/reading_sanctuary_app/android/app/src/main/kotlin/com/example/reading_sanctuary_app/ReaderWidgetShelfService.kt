package com.example.reading_sanctuary_app

import android.content.Context
import android.content.Intent
import android.graphics.BitmapFactory
import android.net.Uri
import android.util.Base64
import android.widget.RemoteViews
import android.widget.RemoteViewsService
import org.json.JSONArray
import org.json.JSONObject
import java.io.File

internal object ReaderWidgetCatalog {
    fun books(context: Context, owner: String?): List<JSONObject> {
        if (owner == null || owner != BooklynnWidgetData.accountId(context)) return emptyList()
        val prefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
        val prefix = "flutter.booklynn.account.$owner."
        val records = linkedMapOf<String, JSONObject>()
        fun addLibrary(key: String) {
            val stored = runCatching { JSONArray(prefs.getString(prefix + key, "[]")) }
                .getOrElse { JSONArray() }
            for (index in 0 until stored.length()) {
                val book = stored.optJSONObject(index) ?: continue
                val status = book.optString("status").replace("_", "").lowercase()
                if (status in setOf("completed", "dnf", "deleted") ||
                    !book.isNull("deletedAt")) continue
                val files = book.optJSONArray("files") ?: continue
                val current = status == "currentlyreading" || !book.isNull("lastOpenedAt")
                val cover = listOf("customCoverUrl", "coverImageUrl", "coverUrl").firstNotNullOfOrNull {
                    if (book.isNull(it)) null else book.optString(it).takeIf(String::isNotBlank)
                }
                for (fileIndex in 0 until files.length()) {
                    val file = files.optJSONObject(fileIndex) ?: continue
                    val format = file.optString("format").uppercase()
                    if (format != "PDF" && format != "EPUB") continue
                    val id = file.optString("id")
                    val path = sequenceOf(id, file.optString("storageKey")).firstOrNull(::readable) ?: continue
                    val position = position(context, owner, id)
                    val started = current || position.optInt("pageNumber") > 1 ||
                        position.optDouble("progressPercentage", 0.0) > 0
                    records[id] = JSONObject().put("id", id).put("path", path)
                        .put("format", format).put("title", book.optString("title"))
                        .put("cover", cover).put("current", started)
                        .put("opened", book.optString("lastOpenedAt"))
                }
            }
        }
        addLibrary("sanctuary_dynamic_books")
        addLibrary("sanctuary_local_device_books_v1")
        val catalog = BooklynnWidgetData.list(context, "pdf_catalog")
        for (index in 0 until catalog.length()) {
            val entry = catalog.optJSONObject(index) ?: continue
            val id = entry.optString("id", entry.optString("path"))
            records[id]?.put("current", true)
        }
        val available = records.values.sortedByDescending { it.optString("opened") }
        return available.filter { it.optBoolean("current") }.ifEmpty { available }
    }

    private fun readable(path: String): Boolean =
        path.startsWith("content://") || (path.startsWith("/") && File(path).isFile)

    fun position(context: Context, owner: String, id: String): JSONObject = runCatching {
        val prefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
        JSONObject(prefs.getString(BooklynnWidgetData.readerPositionKey(owner, id), "{}") ?: "{}")
    }.getOrDefault(JSONObject())
}

class ReaderWidgetShelfService : RemoteViewsService() {
    override fun onGetViewFactory(intent: Intent): RemoteViewsFactory = object : RemoteViewsFactory {
        private var items = emptyList<JSONObject>()
        private var owner: String? = null
        override fun onCreate() {}
        override fun onDestroy() { items = emptyList() }
        override fun onDataSetChanged() {
            owner = BooklynnWidgetData.accountId(applicationContext)
            items = ReaderWidgetCatalog.books(applicationContext, owner)
        }
        override fun getCount() = items.size
        override fun getViewTypeCount() = 1
        override fun getItemId(position: Int) = position.toLong()
        override fun hasStableIds() = false
        override fun getLoadingView(): RemoteViews? = null

        override fun getViewAt(position: Int): RemoteViews? {
            if (owner != BooklynnWidgetData.accountId(applicationContext)) return null
            val entry = items.getOrNull(position) ?: return null
            val title = entry.optString("title")
            val format = entry.optString("format")
            return RemoteViews(packageName, R.layout.widget_reader_book).apply {
                setTextViewText(R.id.widget_reader_title, "$title · $format")
                setContentDescription(R.id.widget_reader_book, "Read $title, $format")
                val cover = entry.optString("cover")
                val image = runCatching {
                    val options = BitmapFactory.Options().apply { inSampleSize = 4 }
                    when {
                        cover.startsWith("data:image/") && cover.length <= 8_000_000 -> {
                            val bytes = Base64.decode(cover.substringAfter(','), Base64.DEFAULT)
                            BitmapFactory.decodeByteArray(bytes, 0, bytes.size, options)
                        }
                        cover.startsWith("/") -> BitmapFactory.decodeFile(cover, options)
                        cover.startsWith("content://") -> contentResolver.openInputStream(Uri.parse(cover))
                            ?.use { BitmapFactory.decodeStream(it, null, options) }
                        else -> null
                    }
                }.getOrNull()
                if (image != null) setImageViewBitmap(R.id.widget_reader_cover, image)
                setOnClickFillInIntent(R.id.widget_reader_book,
                    Intent().putExtra("reader_file_id", entry.optString("id")).putExtra("reader_owner", owner))
            }
        }
    }
}
