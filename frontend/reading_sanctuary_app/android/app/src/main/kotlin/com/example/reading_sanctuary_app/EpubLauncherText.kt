package com.example.reading_sanctuary_app

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Color
import android.graphics.drawable.ColorDrawable
import android.text.Html
import android.text.style.ImageSpan
import android.util.Xml
import org.xmlpull.v1.XmlPullParser
import java.io.File
import java.net.URI
import java.util.zip.ZipFile

internal object EpubLauncherText {
    private var cacheKey: Pair<String, Long>? = null
    data class Page(val section: Int, val text: String = "", val imagePath: String? = null)
    private var cache = emptyList<Page>()

    fun pages(file: File): List<Page> {
        val key = file.path to file.lastModified()
        if (cacheKey == key) return cache
        val pages = ZipFile(file).use { zip ->
            var opf = ""
            tags(zip, "META-INF/container.xml") {
                if (name == "rootfile" && opf.isEmpty()) opf = getAttributeValue(null, "full-path").orEmpty()
            }
            val manifest = mutableMapOf<String, String>()
            val spine = mutableListOf<Pair<String, Boolean>>()
            tags(zip, opf) {
                if (name == "item") {
                    val id = getAttributeValue(null, "id")
                    val href = getAttributeValue(null, "href")
                    if (id != null && href != null) manifest[id] = href
                }
                if (name == "itemref") {
                    getAttributeValue(null, "idref")?.let { spine.add(it to (getAttributeValue(null, "linear") != "no")) }
                }
            }
            val base = URI(null, null, "/$opf", null)
            buildList {
                for ((section, item) in spine.withIndex()) {
                    if (size >= maxPages) break
                    val (id, linear) = item
                    if (!linear) continue
                    val path = resolve(base, manifest[id]) ?: continue
                    addSection(zip, path, section)
                }
            }
        }
        cacheKey = key
        cache = pages
        return pages
    }

    private const val maxPages = 30_000

    // EPUB cover documents commonly wrap a raster image in SVG.
    private val svgRaster = Regex("""<image\b[^>]*?\s(?:xlink:)?href\s*=\s*(["'])(.*?)\1[^>]*>""",
        setOf(RegexOption.IGNORE_CASE, RegexOption.DOT_MATCHES_ALL))

    private fun MutableList<Page>.addSection(zip: ZipFile, path: String, section: Int) {
        if (imageEntry(zip, path) != null && path.substringAfterLast('.').lowercase() in rasterTypes) {
            add(Page(section, imagePath = path))
            return
        }
        val body = read(zip, path)
        val html = svgRaster.replace(body) { match ->
            "<img src=" + match.groupValues[1] + match.groupValues[2] + match.groupValues[1] + ">"
        }
        val content = Html.fromHtml(html, Html.FROM_HTML_MODE_LEGACY,
            { ColorDrawable(Color.TRANSPARENT) }, null)
        val base = URI(null, null, "/$path", null)
        val spans = content.getSpans(0, content.length, ImageSpan::class.java)
            .sortedBy { content.getSpanStart(it) }
        var start = 0
        for (span in spans) {
            if (size >= maxPages) return
            val offset = content.getSpanStart(span)
            addText(section, content.subSequence(start, offset).toString())
            val imagePath = resolve(base, span.source)
            if (size < maxPages && imagePath != null && imageEntry(zip, imagePath) != null) {
                add(Page(section, imagePath = imagePath))
            }
            start = content.getSpanEnd(span)
        }
        addText(section, content.subSequence(start, content.length).toString())
    }

    private fun MutableList<Page>.addText(section: Int, text: String) {
        val prose = text.trim()
        var start = 0
        while (start < prose.length && size < maxPages) {
            var end = minOf(start + 480, prose.length)
            if (end < prose.length) {
                val boundary = prose.lastIndexOfAny(charArrayOf(' ', '\n'), end)
                if (boundary > start + 280) end = boundary
            }
            add(Page(section, prose.substring(start, end).trim()))
            start = end
        }
    }

    private val rasterTypes = setOf("png", "jpg", "jpeg", "webp", "gif", "bmp", "avif")

    private fun resolve(base: URI, href: String?): String? = runCatching {
        if (href.isNullOrBlank()) return@runCatching null
        val uri = base.resolve(href.replace(" ", "%20")).normalize()
        if (uri.scheme != null || uri.authority != null) return@runCatching null
        uri.path.removePrefix("/").takeUnless { it.isEmpty() || ".." in it.split('/') }
    }.getOrNull()

    private fun imageEntry(zip: ZipFile, path: String) = zip.getEntry(path)
        ?.takeIf { !it.isDirectory && it.size in 1..16_000_000 }

    fun image(file: File, path: String): Bitmap? = ZipFile(file).use { zip ->
        val entry = imageEntry(zip, path) ?: return@use null
        val options = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        zip.getInputStream(entry).use { BitmapFactory.decodeStream(it, null, options) }
        if (options.outWidth <= 0 || options.outHeight <= 0) return@use null
        var sample = 1
        while (maxOf(options.outWidth, options.outHeight) / sample > 840) sample *= 2
        options.inJustDecodeBounds = false
        options.inSampleSize = sample
        zip.getInputStream(entry).use { BitmapFactory.decodeStream(it, null, options) }
    }

    private fun read(zip: ZipFile, path: String): String {
        val entry = zip.getEntry(path) ?: return ""
        if (entry.size !in 1..2_000_000) return ""
        return zip.getInputStream(entry).bufferedReader().use { reader ->
            val content = StringBuilder()
            val chars = CharArray(4096)
            while (content.length < 2_000_000) {
                val count = reader.read(chars, 0, minOf(chars.size, 2_000_000 - content.length))
                if (count < 0) break
                content.append(chars, 0, count)
            }
            content.toString()
        }
    }

    private inline fun tags(zip: ZipFile, path: String, visit: XmlPullParser.() -> Unit) {
        val xml = read(zip, path)
        if (xml.isBlank()) return
        val parser = Xml.newPullParser()
        parser.setInput(xml.reader())
        while (parser.eventType != XmlPullParser.END_DOCUMENT) {
            if (parser.eventType == XmlPullParser.START_TAG) parser.visit()
            parser.next()
        }
    }
}
