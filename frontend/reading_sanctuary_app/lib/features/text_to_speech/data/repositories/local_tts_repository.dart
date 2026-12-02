import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
import 'package:html/parser.dart' as html;
import 'package:xml/xml.dart';

import '../../../../core/account_preferences.dart';
import '../../../../shared/models/metadata_text.dart';
import '../../../reader/data/services/reader_file_service.dart';
import '../../domain/services/text_chunk_service.dart';
import '../models/tts_document.dart';
import '../services/narration_import_service.dart';
import 'tts_repository.dart';

bool isLocalNarrationFile(String bookId, String fileId) =>
    bookId.startsWith('local_') ||
    fileId.startsWith('/') ||
    fileId.startsWith('content://') ||
    RegExp(r'^[a-z]:[\\/]', caseSensitive: false).hasMatch(fileId);

String narrationFileExtension(String fileId) {
  final path = fileId.startsWith('content://')
      ? Uri.tryParse(fileId)?.pathSegments.lastOrNull ?? fileId
      : fileId;
  return path.split('.').last.toLowerCase();
}

class LocalTtsRepository extends HttpTtsRepository {
  LocalTtsRepository({required this.files, required super.tokenProvider});

  final ReaderFileService files;

  String _key(String bookId, String fileId, bool pdf) =>
      'tts_position_v1:${pdf ? 'pdf' : 'text'}:$bookId:$fileId';

  @override
  Future<TtsDocument> extractText({
    required String bookId,
    required String fileId,
    int chapter = 1,
  }) async {
    if (!isLocalNarrationFile(bookId, fileId)) {
      return super
          .extractText(bookId: bookId, fileId: fileId, chapter: chapter);
    }

    final bytes = await files.loadFileBytes(bookId: bookId, fileId: fileId);
    return compute(extractLocalNarration, (bookId, fileId, bytes, chapter));
  }

  @override
  Future<TtsPosition?> getPosition({
    required String bookId,
    required String fileId,
    bool pdfPage = false,
  }) async {
    if (!isLocalNarrationFile(bookId, fileId)) {
      return super
          .getPosition(bookId: bookId, fileId: fileId, pdfPage: pdfPage);
    }
    final prefs = await AccountPreferences.getInstance();
    final value = prefs.getString(_key(bookId, fileId, pdfPage));
    if (value == null) return null;
    try {
      return TtsPosition.fromJson(jsonDecode(value) as Map<String, dynamic>);
    } on FormatException {
      return null;
    } on TypeError {
      return null;
    }
  }

  @override
  Future<TtsPosition> savePosition({
    required String bookId,
    required String fileId,
    required TtsPosition position,
  }) async {
    if (!isLocalNarrationFile(bookId, fileId)) {
      return super
          .savePosition(bookId: bookId, fileId: fileId, position: position);
    }
    final prefs = await AccountPreferences.getInstance();
    await prefs.setString(_key(bookId, fileId, position.pageNumber != null),
        jsonEncode(position.toJson()));
    return position;
  }

  @override
  Future<void> resetPosition({
    required String bookId,
    required String fileId,
  }) async {
    if (!isLocalNarrationFile(bookId, fileId)) {
      return super.resetPosition(bookId: bookId, fileId: fileId);
    }
    final prefs = await AccountPreferences.getInstance();
    await prefs.remove(_key(bookId, fileId, false));
    await prefs.remove(_key(bookId, fileId, true));
  }
}

TtsDocument extractLocalNarration((String, String, Uint8List, int) request) {
  final (bookId, fileId, bytes, requestedChapter) = request;
  final extension = narrationFileExtension(fileId);
  String title = 'Document';
  String text;
  int chapter = 1;
  bool hasNext = false;

  if (extension == 'txt') {
    text = NarrationImportService.plainText(bytes);
  } else {
    final archive = ZipDecoder().decodeBytes(bytes);
    String read(String path) {
      final file = archive.findFile(path);
      if (file == null || file.size > 12 * 1024 * 1024) {
        throw const FormatException('This document section could not be read.');
      }
      return utf8.decode(file.content, allowMalformed: true);
    }

    Iterable<XmlElement> elements(String path, String tag) =>
        XmlDocument.parse(read(path))
            .descendants
            .whereType<XmlElement>()
            .where((element) => element.name.local == tag);

    switch (extension) {
      case 'epub':
        final opf = elements('META-INF/container.xml', 'rootfile')
            .firstOrNull
            ?.getAttribute('full-path');
        if (opf == null)
          throw const FormatException('The EPUB has no reading order.');
        final manifest = {
          for (final item in elements(opf, 'item'))
            item.getAttribute('id'): item.getAttribute('href'),
        };
        final spine = elements(opf, 'itemref').toList();
        if (spine.isEmpty)
          throw const FormatException('The EPUB has no chapters.');
        chapter = requestedChapter.clamp(1, spine.length);
        text = '';
        for (; chapter <= spine.length; chapter++) {
          final item = spine[chapter - 1];
          final href = manifest[item.getAttribute('idref')];
          if (href == null) continue;
          final resolved = Uri(path: opf).resolve(href);
          if (resolved.hasScheme || resolved.hasAuthority) continue;
          final path = resolved.pathSegments.join('/');
          if (!const {'html', 'xhtml', 'htm', 'xml'}
              .contains(narrationFileExtension(path))) {
            continue;
          }
          final doc = html.parse(read(path));
          final body = doc.body;
          if (body == null) continue;
          for (final element
              in body.querySelectorAll('script, style, svg, nav, [hidden]')) {
            element.remove();
          }
          text = readableMetadata(body.innerHtml);
          if (TtsDocument.containsReadableText(text)) {
            title = body.querySelector('h1,h2,h3')?.text.trim() ??
                'Chapter $chapter';
            break;
          }
        }
        chapter = chapter.clamp(1, spine.length);
        hasNext = chapter < spine.length;
      case 'docx':
        text = elements('word/document.xml', 'p')
            .map((p) => p.descendants
                .whereType<XmlElement>()
                .where((element) => element.name.local == 't')
                .map((element) => element.innerText)
                .join())
            .join('\n\n');
      default:
        throw const FormatException(
            'Read aloud supports EPUB, PDF, DOCX and TXT books.');
    }
  }

  final chunks = TextChunkService()
      .splitText(text)
      .where(TtsDocument.containsReadableText)
      .toList();
  return TtsDocument(
    bookId: bookId,
    bookFileId: fileId,
    format: extension,
    chapter: chapter,
    title: title,
    chunks: [
      for (var i = 0; i < chunks.length; i++)
        TtsChunk(index: i, text: chunks[i])
    ],
    hasNextChapter: hasNext,
  );
}
