package com.example.reading_sanctuary_app

import android.content.Context
import android.graphics.Typeface
import android.net.Uri
import android.text.Layout
import android.text.StaticLayout
import android.text.TextPaint
import android.util.TypedValue
import com.tom_roush.pdfbox.android.PDFBoxResourceLoader
import com.tom_roush.pdfbox.io.MemoryUsageSetting
import com.tom_roush.pdfbox.pdmodel.PDDocument
import com.tom_roush.pdfbox.text.PDFTextStripper
import java.io.File

internal object PdfWidgetText {
    private data class Key(val path: String, val modified: Long, val page: Int)
    private val cache = android.util.LruCache<Key, String>(6)

    fun read(context: Context, path: String, page: Int): String {
        val key = Key(path, File(path).lastModified(), page)
        if (!path.startsWith("content://")) cache.get(key)?.let { return it }
        val text = runCatching {
            PDFBoxResourceLoader.init(context.applicationContext)
            val memory = MemoryUsageSetting.setupMixed(4L * 1024 * 1024)
                .setTempDir(context.cacheDir)
            val document = if (path.startsWith("content://")) {
                context.contentResolver.openInputStream(Uri.parse(path))?.use {
                    PDDocument.load(it, memory)
                }
            } else PDDocument.load(File(path), memory)
            document?.use { pdf ->
                if (!pdf.currentAccessPermission.canExtractContent()) return@use ""
                PDFTextStripper().apply {
                    startPage = page
                    endPage = page
                    sortByPosition = true
                }.getText(pdf)
                    .replace(Regex("[ \\t]*[\\r\\n]+[ \\t]*"), " ")
                    .replace(Regex("[ \\t]{2,}"), " ")
                    .trim()
            }.orEmpty()
        }.getOrDefault("")
        val readable = text.takeIf { it.any(Char::isLetterOrDigit) }.orEmpty()
        if (!path.startsWith("content://")) cache.put(key, readable)
        return readable
    }

    fun segmentStarts(context: Context, text: String, fontSp: Int, widthDp: Int, heightDp: Int): List<Int> {
        val metrics = context.resources.displayMetrics
        val paint = TextPaint().apply {
            textSize = TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_SP, fontSp.toFloat(), metrics)
            typeface = Typeface.SANS_SERIF
        }
        val width = ((widthDp - 46).coerceAtLeast(90) * metrics.density).toInt()
        val height = ((heightDp - 174).coerceAtLeast(44) * metrics.density).toInt()
        val layout = StaticLayout.Builder.obtain(text, 0, text.length, paint, width)
            .setIncludePad(true)
            .setBreakStrategy(Layout.BREAK_STRATEGY_SIMPLE)
            .build()
        return buildList {
            add(0)
            var first = 0
            for (line in 1 until layout.lineCount) {
                if (layout.getLineBottom(line) - layout.getLineTop(first) > height) {
                    add(layout.getLineStart(line))
                    first = line
                }
            }
        }
    }
}
