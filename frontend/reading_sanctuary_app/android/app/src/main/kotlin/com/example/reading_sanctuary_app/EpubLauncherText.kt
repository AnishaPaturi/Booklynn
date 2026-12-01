package com.example.reading_sanctuary_app

import android.text.Html
import android.util.Xml
import org.xmlpull.v1.XmlPullParser
import java.io.File
import java.net.URI
import java.util.zip.ZipFile

internal object EpubLauncherText {
    private var cacheKey: Pair<String, Long>? = null
    private var cache = emptyList<String>()

    fun pages(file: File): List<String> {
        val key = file.path to file.lastModified()
        if (cacheKey == key) return cache
        val pages = ZipFile(file).use { zip ->
            var opf = ""
            tags(zip, "META-INF/container.xml") {
                if (name == "rootfile" && opf.isEmpty()) opf = getAttributeValue(null, "full-path").orEmpty()
            }
            val manifest = mutableMapOf<String, String>()
            val spine = mutableListOf<String>()
            tags(zip, opf) {
                if (name == "item") {
                    val id = getAttributeValue(null, "id")
                    val href = getAttributeValue(null, "href")
                    if (id != null && href != null) manifest[id] = href
                }
                if (name == "itemref" && getAttributeValue(null, "linear") != "no") {
                    getAttributeValue(null, "idref")?.let { spine.add(it) }
                }
            }
            val base = URI(null, null, "/$opf", null)
            buildList {
                for (id in spine) {
                    val href = manifest[id] ?: continue
                    val path = runCatching { base.resolve(href).path.removePrefix("/") }.getOrNull() ?: continue
                    val prose = Html.fromHtml(read(zip, path), Html.FROM_HTML_MODE_LEGACY).toString().trim()
                    var start = 0
                    while (start < prose.length && size < 30000) {
                        var end = minOf(start + 480, prose.length)
                        if (end < prose.length) {
                            val boundary = prose.lastIndexOfAny(charArrayOf(' ', '\n'), end)
                            if (boundary > start + 280) end = boundary
                        }
                        add(prose.substring(start, end).trim())
                        start = end
                    }
                    if (size >= 30000) break
                }
            }
        }
        cacheKey = key
        cache = pages
        return pages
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
