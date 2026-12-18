package com.example.reading_sanctuary_app

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.graphics.BitmapFactory
import android.util.Base64
import android.widget.RemoteViews
import android.widget.RemoteViewsService
import org.json.JSONArray

open class AudiobookShelfWidgetProvider : AppWidgetProvider() {
    protected open val wide = false
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        ids.forEach { id ->
            val service = Intent(context, AudiobookWidgetListService::class.java)
                .setData(Uri.parse("booklynn://audiobook-widget/$id"))
            val main = Intent(context, LauncherAudioReceiver::class.java)
                .setAction("booklynn.widget.audio").putExtra("command", "toggle")
            val template = PendingIntent.getBroadcast(context, id, main,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_MUTABLE)
            val views = RemoteViews(context.packageName, if (wide) R.layout.widget_audiobook_wide_shelf else R.layout.widget_audiobook_shelf)
            views.setRemoteAdapter(R.id.widget_audiobook_list, service)
            views.setEmptyView(R.id.widget_audiobook_list, R.id.widget_audiobook_empty)
            views.setPendingIntentTemplate(R.id.widget_audiobook_list, template)
            manager.updateAppWidget(id, views)
            manager.notifyAppWidgetViewDataChanged(id, R.id.widget_audiobook_list)
        }
    }
}

class AudiobookWidgetListService : RemoteViewsService() {
    override fun onGetViewFactory(intent: Intent): RemoteViewsFactory = object : RemoteViewsFactory {
        private var books = JSONArray()
        override fun onCreate() {}
        override fun onDestroy() {}
        override fun onDataSetChanged() {
            val snapshotBooks = WidgetSnapshots.payload(applicationContext, "shelf")?.optJSONArray("books")
            books = snapshotBooks ?: BooklynnWidgetData.list(applicationContext, "listening_catalog")
        }
        override fun getCount() = books.length()
        override fun getViewTypeCount() = 1
        override fun getItemId(position: Int) = position.toLong()
        override fun hasStableIds() = false
        override fun getLoadingView(): RemoteViews? = null
        override fun getViewAt(position: Int): RemoteViews? {
            val book = books.optJSONObject(position) ?: return null
            return RemoteViews(packageName, R.layout.widget_audiobook_row).apply {
                val cover = book.optString("cover")
                val thumbnail = runCatching {
                    val options = BitmapFactory.Options().apply { inSampleSize = 4 }
                    if (cover.startsWith("data:image/")) {
                        val bytes = Base64.decode(cover.substringAfter(','), Base64.DEFAULT)
                        BitmapFactory.decodeByteArray(bytes, 0, bytes.size, options)
                    } else if (cover.startsWith("/")) {
                        BitmapFactory.decodeFile(cover, options)
                    } else null
                }.getOrNull()
                if (thumbnail != null) {
                    setImageViewBitmap(R.id.widget_audiobook_cover, thumbnail)
                }
                setTextViewText(R.id.widget_audiobook_title, book.optString("title"))
                val active = LauncherAudioCommands.state(applicationContext)
                val playing = active.optBoolean("playing") &&
                    active.optString("route").substringBefore('?') == book.optString("route").substringBefore('?')
                setContentDescription(R.id.widget_audiobook_row,
                    (if (playing) "Pause " else "Play ") + book.optString("title"))
                if (playing) setTextViewText(R.id.widget_audiobook_title, "❚❚ " + book.optString("title"))
                setOnClickFillInIntent(R.id.widget_audiobook_row, Intent()
                    .putExtra("route", book.optString("route")))
            }
        }
    }
}


class AudiobookWideShelfWidgetProvider : AudiobookShelfWidgetProvider() {
    override val wide = true
}
