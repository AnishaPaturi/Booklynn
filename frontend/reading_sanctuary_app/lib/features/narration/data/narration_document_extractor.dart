import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html;
import 'package:pdfrx/pdfrx.dart';
import 'package:xml/xml.dart';

import '../../reader/data/models/reader_document.dart';
import '../domain/narration_models.dart';

class NarrationExtractionException implements Exception {
  final String message;
  const NarrationExtractionException(this.message);
  @override
  String toString() => message;
}

/// Extracts the complete readable document in original reading order.
/// Page numbers, chapter boundaries and stable anchors are preserved.
class NarrationDocumentExtractor {
  Future<ExtractedNarrationDocument> extract({
    required ReaderDocument document,
    bool skipHeadersFooters = true,
    bool skipFootnotes = false,
    bool skipReferences = false,
  }) async {
    final format = document.fileFormat.trim().toUpperCase();
    final documentId =
        'nar-${_fnv1a('${document.bookId}:${document.fileId}:$format')}';
    late List<ExtractedNarrationChapter> chapters;
    var pagesWithoutText = const <int>[];
    String? warning;
    if (format == 'PDF') {
      final pdf = await _extractPdf(
        document,
        skipHeadersFooters: skipHeadersFooters,
        skipFootnotes: skipFootnotes,
        skipReferences: skipReferences,
      );
      chapters = pdf.chapters;
      pagesWithoutText = pdf.pagesWithoutText;
      warning = pdf.warning;
    } else if (format == 'EPUB') {
      chapters = _extractEpub(document);
    } else if (format == 'TXT') {
      chapters = _extractTxt(document);
    } else if (format == 'DOCX') {
      chapters = _extractDocx(document);
    } else {
      throw const NarrationExtractionException(
          'Narration supports PDF, EPUB, TXT and DOCX documents.');
    }
    if (chapters.isEmpty) {
      throw const NarrationExtractionException(
          'No readable text was found in this document.');
    }
    return ExtractedNarrationDocument(
      documentId: documentId,
      bookId: document.bookId,
      fileId: document.fileId,
      title: document.bookTitle,
      format: format,
      chapters: chapters,
      pagesWithoutText: pagesWithoutText,
      warning: warning,
    );
  }

  Future<_PdfExtraction> _extractPdf(
    ReaderDocument document, {
    required bool skipHeadersFooters,
    required bool skipFootnotes,
    required bool skipReferences,
  }) async {
    await pdfrxFlutterInitialize();
    PdfDocument? pdf;
    try {
      pdf = await PdfDocument.openData(document.fileBytes);
    } catch (error) {
      throw NarrationExtractionException(
          'This PDF could not be opened. The file may be corrupted or password protected.');
    }
    try {
      final pageCount = pdf.pages.length;
      if (pageCount == 0) {
        throw const NarrationExtractionException('This PDF has no pages.');
      }
      final rawPages = <String>[];
      for (var i = 0; i < pageCount; i++) {
        String text;
        try {
          text = (await pdf.pages[i].loadText())?.fullText ?? '';
        } catch (_) {
          text = '';
        }
        rawPages.add(text.replaceAll('\r\n', '\n').replaceAll('\r', '\n'));
      }
      final engine = _HeaderFooterDetector(rawPages);
      final hasTextPages = rawPages.where((t) => t.trim().isNotEmpty).length;
      if (hasTextPages == 0) {
        throw NarrationExtractionException(
            'This PDF has no text layer ($pageCount scanned page${pageCount == 1 ? '' : 's'}). '
            'Whole-document OCR is not available yet. Use Scan and listen for a photo or screenshot of a page.');
      }
      final pagesWithoutText = <int>[];
      final chapters = <ExtractedNarrationChapter>[];
      var referenceStarted = false;
      for (var i = 0; i < pageCount; i++) {
        var text = rawPages[i];
        if (text.trim().isEmpty) {
          pagesWithoutText.add(i + 1);
          continue;
        }
        if (skipHeadersFooters) {
          text = engine.stripRepeated(text, i);
        }
        if (skipFootnotes) {
          text = _stripFootnotes(text);
        }
        if (skipReferences) {
          if (referenceStarted) {
            if (!_isHeadingPageStart(text)) continue;
            referenceStarted = false;
          }
          final heading = _referencesHeadingStart(text);
          if (heading != null && i >= (pageCount * 0.75).floor()) {
            text = text.substring(0, heading).trim();
            referenceStarted = true;
          }
        }
        text = _cleanText(text);
        if (text.trim().isEmpty) {
          pagesWithoutText.add(i + 1);
          continue;
        }
        chapters.add(ExtractedNarrationChapter(
          chapterIndex: chapters.length,
          chapterId: 'pdf-page-${i + 1}',
          title: 'Page ${i + 1}',
          pageNumber: i + 1,
          epubAnchor: 'page=${i + 1}',
          text: text,
        ));
      }
      String? warning;
      if (pagesWithoutText.isNotEmpty) {
        final sample = pagesWithoutText.take(8).join(', ');
        warning =
            '${pagesWithoutText.length} PDF page${pagesWithoutText.length == 1 ? '' : 's'} '
            '($sample${pagesWithoutText.length > 8 ? ', …' : ''}) have no text layer and were skipped. '
            'Use Scan and listen for those pages.';
      }
      return _PdfExtraction(chapters, pagesWithoutText, warning);
    } finally {
      await pdf.dispose();
    }
  }

  List<ExtractedNarrationChapter> _extractEpub(ReaderDocument document) {
    final Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(document.fileBytes);
    } catch (_) {
      throw const NarrationExtractionException(
          'This EPUB file is damaged and could not be opened.');
    }
    String read(String path) {
      final file = archive.findFile(path);
      if (file == null) return '';
      try {
        return utf8.decode(file.content, allowMalformed: true);
      } catch (_) {
        return '';
      }
    }

    final container = read('META-INF/container.xml');
    if (container.isEmpty) {
      throw const NarrationExtractionException(
          'This EPUB has no package document.');
    }
    final containerDoc = XmlDocument.parse(container);
    final opfPath = containerDoc.descendants
        .whereType<XmlElement>()
        .where((e) => e.name.local == 'rootfile')
        .map((e) => e.getAttribute('full-path'))
        .whereType<String>()
        .firstOrNull;
    if (opfPath == null) {
      throw const NarrationExtractionException(
          'This EPUB has no package document.');
    }
    final opfText = read(opfPath);
    if (opfText.isEmpty) {
      throw const NarrationExtractionException(
          'This EPUB package document is missing.');
    }
    final opf = XmlDocument.parse(opfText);
    Iterable<XmlElement> elements(XmlDocument doc, String tag) =>
        doc.descendants
            .whereType<XmlElement>()
            .where((e) => e.name.local == tag);

    final manifest = <String, String>{};
    String? navHref;
    for (final item in elements(opf, 'item')) {
      final id = item.getAttribute('id');
      final href = item.getAttribute('href');
      if (id == null || href == null) continue;
      manifest[id] = href;
      if ((item.getAttribute('properties') ?? '').contains('nav')) {
        navHref = href;
      }
    }
    final spine = elements(opf, 'itemref').toList();
    if (spine.isEmpty) {
      throw const NarrationExtractionException('This EPUB has no chapters.');
    }
    final tocTitles = _epubTocTitles(archive, opfPath, read, navHref);
    final chapters = <ExtractedNarrationChapter>[];
    var spinePosition = 0;
    for (final item in spine) {
      final indexInSpine = spinePosition++;
      if (item.getAttribute('linear') == 'no') continue;
      final idRef = item.getAttribute('idref');
      final href = idRef == null ? null : manifest[idRef];
      if (href == null) continue;
      final resolved = Uri(path: opfPath).resolve(href);
      if (resolved.hasScheme || resolved.hasAuthority) continue;
      final path = resolved.pathSegments.join('/');
      final extension = narrationExtension(path);
      if (!const {'html', 'xhtml', 'htm', 'xml'}.contains(extension)) continue;
      final raw = read(path);
      if (raw.trim().isEmpty) continue;
      final parsed = html.parse(raw);
      final body = parsed.body;
      if (body == null) continue;
      for (final element in body.querySelectorAll(
          'script, style, svg, nav, [hidden], [aria-hidden="true"]')) {
        element.remove();
      }
      final text = _htmlBlockText(body);
      if (!_hasReadableText(text)) continue;
      var title = body.querySelector('h1, h2, h3')?.text.trim();
      if (title == null || title.isEmpty) {
        title = tocTitles[path] ??
            tocTitles[resolved.path] ??
            'Chapter ${chapters.length + 1}';
      }
      final normalized = _cleanText(text);
      final bodyWithTitle = normalized.startsWith(title)
          ? normalized
          : '${title.trim()}\n\n$normalized';
      final cfi = 'epubcfi(/6/${(indexInSpine + 1) * 2}!/4/2/1:0)';
      chapters.add(ExtractedNarrationChapter(
        chapterIndex: chapters.length,
        chapterId: 'epub-spine-${indexInSpine + 1}',
        title: title.trim().isEmpty
            ? 'Chapter ${chapters.length + 1}'
            : title.trim(),
        epubAnchor: cfi,
        text: bodyWithTitle,
      ));
    }
    if (chapters.isEmpty) {
      throw const NarrationExtractionException(
          'This EPUB has no readable chapters.');
    }
    return chapters;
  }

  Map<String, String> _epubTocTitles(
    Archive archive,
    String opfPath,
    String Function(String) read,
    String? navHref,
  ) {
    final titles = <String, String>{};
    String resolve(String href) {
      final resolved = Uri(path: opfPath).resolve(href);
      return resolved.pathSegments.join('/');
    }

    if (navHref != null) {
      final navPath = resolve(navHref);
      final navText = read(navPath);
      if (navText.isNotEmpty) {
        final nav = html.parse(navText);
        for (final link in nav.querySelectorAll('nav a[href], a[href]')) {
          final text = link.text.trim();
          final href = link.attributes['href'];
          if (text.isEmpty || href == null) continue;
          final target = resolve(
              Uri(path: navPath).resolve(href.split('#').first).toString());
          titles[target] = text;
        }
      }
    }
    if (titles.isEmpty) {
      final ncxPath = resolve('toc.ncx');
      final ncxText = read(ncxPath);
      if (ncxText.isNotEmpty) {
        try {
          final ncx = XmlDocument.parse(ncxText);
          for (final point in ncx.descendants
              .whereType<XmlElement>()
              .where((e) => e.name.local == 'navPoint')) {
            final label = point.descendants
                .whereType<XmlElement>()
                .where((e) => e.name.local == 'text')
                .map((e) => e.innerText.trim())
                .firstWhere((t) => t.isNotEmpty, orElse: () => '');
            final src = point.descendants
                .whereType<XmlElement>()
                .where((e) => e.name.local == 'content')
                .map((e) => e.getAttribute('src'))
                .whereType<String>()
                .firstOrNull;
            if (label.isEmpty || src == null) continue;
            final target = resolve(
                Uri(path: ncxPath).resolve(src.split('#').first).toString());
            titles[target] = label;
          }
        } catch (_) {}
      }
    }
    return titles;
  }

  List<ExtractedNarrationChapter> _extractTxt(ReaderDocument document) {
    var text = utf8.decode(document.fileBytes, allowMalformed: true);
    text = text.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    text = _cleanText(text);
    if (!_hasReadableText(text)) {
      throw const NarrationExtractionException(
          'This text document has no readable content.');
    }
    return [
      ExtractedNarrationChapter(
        chapterIndex: 0,
        chapterId: 'txt-1',
        title: document.bookTitle,
        pageNumber: 1,
        text: text,
      )
    ];
  }

  List<ExtractedNarrationChapter> _extractDocx(ReaderDocument document) {
    final Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(document.fileBytes);
    } catch (_) {
      throw const NarrationExtractionException(
          'This DOCX file is damaged and could not be opened.');
    }
    final file = archive.findFile('word/document.xml');
    if (file == null) {
      throw const NarrationExtractionException(
          'This DOCX file has no readable content.');
    }
    final xmlText = utf8.decode(file.content, allowMalformed: true);
    final doc = XmlDocument.parse(xmlText);
    final paragraphs = <String>[];
    for (final p in doc.descendants
        .whereType<XmlElement>()
        .where((e) => e.name.local == 'p')) {
      final text = p.descendants
          .whereType<XmlElement>()
          .where((e) => e.name.local == 't')
          .map((e) => e.innerText)
          .join();
      if (text.trim().isNotEmpty) paragraphs.add(text.trim());
    }
    final text = _cleanText(paragraphs.join('\n\n'));
    if (!_hasReadableText(text)) {
      throw const NarrationExtractionException(
          'This DOCX file has no readable content.');
    }
    return [
      ExtractedNarrationChapter(
        chapterIndex: 0,
        chapterId: 'docx-1',
        title: document.bookTitle,
        pageNumber: 1,
        text: text,
      )
    ];
  }

  static String _htmlBlockText(dom.Node node) {
    const blockTags = {
      'p',
      'div',
      'li',
      'blockquote',
      'h1',
      'h2',
      'h3',
      'h4',
      'h5',
      'h6',
      'tr',
      'section',
      'article',
      'header',
      'footer',
      'pre',
      'table',
    };
    String walk(dom.Node n) {
      if (n is dom.Text) {
        return n.text.replaceAll(RegExp(r'\s+'), ' ');
      }
      if (n is! dom.Element) return '';
      final tag = n.localName?.toLowerCase() ?? '';
      if (const {'script', 'style', 'svg', 'nav', 'head'}.contains(tag)) {
        return '';
      }
      if (tag == 'br') return '\n';
      final inner = n.nodes.map(walk).join();
      if (blockTags.contains(tag)) {
        return '\n\n$inner\n\n';
      }
      return inner;
    }

    return walk(node);
  }

  static String _cleanText(String input) {
    final lines = input
        .replaceAll('\u00a0', ' ')
        .replaceAll('\r\n', '\n')
        .split('\n')
        .map((line) => line.replaceAll(RegExp(r'[ \t]+'), ' ').trim())
        .toList();
    final buffer = StringBuffer();
    var blank = false;
    for (final line in lines) {
      if (line.isEmpty) {
        if (!blank && buffer.isNotEmpty) buffer.write('\n\n');
        blank = true;
      } else {
        if (buffer.isNotEmpty && !blank) buffer.write('\n');
        buffer.write(line);
        blank = false;
      }
    }
    return buffer.toString().trim();
  }

  static bool _hasReadableText(String text) =>
      RegExp(r'[A-Za-z0-9\u00C0-\u024F\u0900-\u097F]').hasMatch(text);

  static String narrationExtension(String path) {
    final clean = path.split('?').first;
    final dot = clean.lastIndexOf('.');
    return dot < 0 ? '' : clean.substring(dot + 1).toLowerCase();
  }

  static String _stripFootnotes(String text) {
    final lines = text.split('\n');
    final kept = <String>[];
    for (final line in lines) {
      if (RegExp(r'^\s*(?:\[\d+\]|\d+[.)])\s+\S').hasMatch(line)) continue;
      kept.add(line);
    }
    return kept.join('\n');
  }

  static bool _isHeadingPageStart(String text) {
    final first = text
        .split('\n')
        .firstWhere((l) => l.trim().isNotEmpty, orElse: () => '');
    return RegExp(r'^\s*(chapter|part|section|unit)\b', caseSensitive: false)
        .hasMatch(first);
  }

  static int? _referencesHeadingStart(String text) {
    final match = RegExp(
            r'(?:^|\n)\s*(references|bibliography|works cited)\s*(?:\n|$)',
            caseSensitive: false)
        .firstMatch(text);
    return match?.start;
  }

  static String _fnv1a(String value) {
    // FNV-1a 64 using two 32-bit limbs; safe for dart2js and native Dart.
    // 64-bit literals cannot compile to JavaScript numbers exactly.
    var hi = 0xcbf29ce4;
    var lo = 0x84222325;
    for (final unit in utf8.encode(value)) {
      lo ^= unit;
      // Prime 0x00000100000001b3 = (256 << 32) + 435.
      final lowProduct = lo * 435;
      final carry = lowProduct ~/ 0x100000000;
      hi = (hi * 435 + carry + lo * 256) & 0xffffffff;
      lo = lowProduct & 0xffffffff;
    }
    return hi.toRadixString(16).padLeft(8, '0') +
        lo.toRadixString(16).padLeft(8, '0');
  }
}

class _PdfExtraction {
  final List<ExtractedNarrationChapter> chapters;
  final List<int> pagesWithoutText;
  final String? warning;
  const _PdfExtraction(this.chapters, this.pagesWithoutText, this.warning);
}

class _HeaderFooterDetector {
  final List<String> pages;
  final Map<String, int> _firstLineCounts = {};
  final Map<String, int> _lastLineCounts = {};
  final Set<String> _repeated = {};

  _HeaderFooterDetector(this.pages) {
    if (pages.length < 3) return;
    for (final page in pages) {
      final lines = page
          .split('\n')
          .map((l) => l.trim())
          .where((l) => l.isNotEmpty)
          .toList();
      if (lines.isEmpty) continue;
      _firstLineCounts.update(_normalize(lines.first), (v) => v + 1,
          ifAbsent: () => 1);
      _lastLineCounts.update(_normalize(lines.last), (v) => v + 1,
          ifAbsent: () => 1);
    }
    final threshold = (pages.length * 0.4).ceil().clamp(2, pages.length);
    for (final entry in _firstLineCounts.entries) {
      if (entry.value >= threshold) _repeated.add(entry.key);
    }
    for (final entry in _lastLineCounts.entries) {
      if (entry.value >= threshold) _repeated.add(entry.key);
    }
  }

  String stripRepeated(String page, int index) {
    if (_repeated.isEmpty) return page;
    final lines = page.split('\n');
    final nonEmpty = lines.where((l) => l.trim().isNotEmpty).toList();
    if (nonEmpty.isEmpty) return page;
    var first = -1;
    var last = -1;
    for (var i = 0; i < lines.length; i++) {
      if (lines[i].trim().isNotEmpty) {
        first = i;
        break;
      }
    }
    for (var i = lines.length - 1; i >= 0; i--) {
      if (lines[i].trim().isNotEmpty) {
        last = i;
        break;
      }
    }
    if (first >= 0 && _repeated.contains(_normalize(lines[first].trim()))) {
      lines[first] = '';
    }
    if (last >= 0 &&
        last != first &&
        _repeated.contains(_normalize(lines[last].trim()))) {
      lines[last] = '';
    }
    // Standalone page numbers are always safe to skip.
    for (var i = 0; i < lines.length; i++) {
      final t = lines[i].trim();
      if (RegExp(r'^(?:page\s+)?\d{1,4}(?:\s*/\s*\d{1,4})?$',
              caseSensitive: false)
          .hasMatch(t)) {
        lines[i] = '';
      }
    }
    return lines.join('\n');
  }

  static String _normalize(String line) => line
      .toLowerCase()
      .replaceAll(RegExp(r'\d+'), '#')
      .replaceAll(RegExp(r'\s+'), ' ');
}
