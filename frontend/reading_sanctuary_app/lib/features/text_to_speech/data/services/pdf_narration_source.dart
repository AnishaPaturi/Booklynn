import 'package:pdfrx/pdfrx.dart';

import '../../../reader/data/models/reader_document.dart';
import '../../../reader/data/models/reader_chapter.dart';
import '../../domain/services/text_chunk_service.dart';
import '../models/tts_document.dart';

class PdfNarrationSource {
  final ReaderDocument readerDocument;
  final PdfDocument _pdf;
  Future<List<ReaderChapter>>? _chapters;
  bool _closed = false;
  int? _samplePage;
  Future<List<String>>? _pageSamples;

  PdfNarrationSource._(this.readerDocument, this._pdf);

  static Future<PdfNarrationSource> open(ReaderDocument document) async {
    await pdfrxFlutterInitialize();
    final path = document.localFilePath;
    final pdf = path == null
        ? await PdfDocument.openData(document.fileBytes)
        : await PdfDocument.openFile(path);
    return PdfNarrationSource._(document, pdf);
  }

  int get pageCount => _pdf.pages.length;

  Future<TtsDocument> readPage(int page) async {
    if (page < 1 || page > pageCount) {
      throw RangeError.range(page, 1, pageCount, 'page');
    }
    final raw = (await _pdf.pages[page - 1].loadText())?.fullText ?? '';
    final text = raw.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    final parts = TextChunkService()
        .splitText(text)
        .where(TtsDocument.containsReadableText)
        .toList();
    return TtsDocument(
      bookId: readerDocument.bookId,
      bookFileId: readerDocument.fileId,
      format: 'pdf',
      chapter: page,
      title: 'Page $page',
      chunks: [
        for (var i = 0; i < parts.length; i++)
          TtsChunk(index: i, text: parts[i]),
      ],
      hasNextChapter: page < pageCount,
    );
  }

  Future<List<String>> nearbyPageText(int page) {
    if (_samplePage != page) {
      _samplePage = page;
      _pageSamples = _nearbyPageText(page);
    }
    return _pageSamples!;
  }

  Future<List<String>> _nearbyPageText(int page) async {
    final samples = <String>[];
    for (final number in [page - 1, page + 1]) {
      if (_closed || number < 1 || number > pageCount) continue;
      try {
        final text = (await _pdf.pages[number - 1].loadText())?.fullText;
        if (text != null) samples.add(text);
      } catch (_) {
        // A missing neighboring text layer must not interrupt playback.
      }
    }
    return samples;
  }

  Future<List<ReaderChapter>> chapters() => _chapters ??= _loadChapters();

  Future<List<ReaderChapter>> _loadChapters() async {
    final chapters = <ReaderChapter>[];
    void addOutline(List<PdfOutlineNode> nodes) {
      for (final node in nodes) {
        final page = node.dest?.pageNumber;
        if (page != null && page >= 1 && page <= pageCount) {
          chapters.add(ReaderChapter(
            title: node.title.trim().isEmpty ? 'Page $page' : node.title,
            pageNumber: page,
          ));
        }
        addOutline(node.children);
      }
    }

    try {
      addOutline(await _pdf.loadOutline());
    } catch (_) {
      if (_closed) return [];
    }
    if (chapters.isNotEmpty) return chapters;

    final heading = RegExp(
      r'^\s*(chapter\s+(?:\d{1,4}|[ivxlcdm]+|(?:(?:one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve|thirteen|fourteen|fifteen|sixteen|seventeen|eighteen|nineteen|twenty|thirty|forty|fifty|sixty|seventy|eighty|ninety)(?:[- ](?:one|two|three|four|five|six|seven|eight|nine))?)))(?:\s*[:.\u2013\u2014-]\s*[^\d].*)?\s*$',
      caseSensitive: false,
    );
    final byHeading = <String, ReaderChapter>{};
    for (var i = 0; i < pageCount && !_closed; i++) {
      final text = (await _pdf.pages[i].loadText())?.fullText ?? '';
      if (_closed) break;
      for (final line in text.split(RegExp(r'[\r\n]+'))) {
        final match = heading.firstMatch(line);
        if (match == null) continue;
        final title = match[1]!;
        // If a contents entry repeats, prefer the later printed heading.
        byHeading[title.toLowerCase().replaceAll('-', ' ')] =
            ReaderChapter(title: title, pageNumber: i + 1);
      }
    }
    return byHeading.values.toList()
      ..sort((a, b) => a.pageNumber!.compareTo(b.pageNumber!));
  }

  Future<void> close() async {
    _closed = true;
    await _pdf.dispose();
  }
}
