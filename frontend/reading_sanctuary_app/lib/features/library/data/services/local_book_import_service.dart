import '../../../../shared/models/metadata_text.dart';
import 'dart:ui' as ui;
import 'package:pdfrx/pdfrx.dart';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:archive/archive_io.dart';
import 'package:xml/xml.dart';
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import '../../../../core/network/api_config.dart';
import '../../../../shared/models/book.dart';
import '../../../audiobook/services/audiobook_metadata_service.dart';
import '../../../book_discovery/services/local_device_books_service.dart';
import '../models/book_metadata.dart';
import '../models/reconcile_response.dart';
import '../models/selected_book_file.dart';
import 'book_upload_service.dart';

bool get usesMobileLocalLibrary =>
    !kIsWeb &&
    (Platform.isAndroid || (Platform.isIOS && !ApiConfig.iosCloudLibrary));

bool get usesAndroidLocalLibrary => !kIsWeb && Platform.isAndroid;

class LocalBookImportService implements BookUploadService {
  LocalBookImportService({
    LocalDeviceBooksService? books,
    Future<Directory> Function()? directory,
    this.onImported,
  })  : _books = books ?? LocalDeviceBooksService(),
        _directory = directory ?? getApplicationSupportDirectory;

  final VoidCallback? onImported;
  final LocalDeviceBooksService _books;
  final Future<Directory> Function() _directory;
  final _pending = <String, (File, BookFileFormat, String)>{};

  @override
  void cancelUpload() {}

  @override
  Future<BookMetadata> uploadBook(
    SelectedBookFile file, {
    void Function(int sent, int total)? onProgress,
  }) async {
    checkBookUploadSize(file.name, file.size);
    final format = BookFileFormat.values
        .where((format) => format.extensionName == file.extension.toLowerCase())
        .firstOrNull;
    if (format == null) throw const FormatException('Unsupported book format.');
    final root = Directory('${(await _directory()).path}/booklynn-books');
    await root.create(recursive: true);
    final id = const Uuid().v4();
    final staged = File('${root.path}/$id.${format.extensionName}');
    try {
      final source = file.hasPath && await File(file.path!).exists()
          ? File(file.path!).openRead()
          : file.hasBytes
              ? Stream.value(file.bytes!)
              : file.readStream;
      if (source == null)
        throw const FileSystemException('Cannot read the selected file.');
      var written = 0;
      final digest = _ImportDigest();
      final hasher = sha256.startChunkedConversion(digest);
      final sink = staged.openWrite();
      try {
        await sink.addStream(source.map((chunk) {
          hasher.add(chunk);
          written += chunk.length;
          checkBookUploadSize(file.name, written);
          onProgress?.call(written, file.size);
          return chunk;
        }));
      } finally {
        await sink.close();
      }
      if (written == 0 || (file.size > 0 && written != file.size)) {
        throw const FileSystemException(
            'The selected file could not be copied completely.');
      }
      hasher.close();
      final hash = digest.value.toString();
      final audio = format.isAudio
          ? await _optionalMetadata(
              () => AudiobookMetadataService().readMetadata(staged.path))
          : null;
      final title = file.name
          .substring(0, file.name.length - file.extension.length - 1)
          .replaceAll(RegExp(r'[_]+'), ' ')
          .trim();
      final epub = format == BookFileFormat.epub
          ? await _optionalMetadata(
              () => compute(readLocalEpubMetadata, staged.path))
          : null;
      final pdf = format == BookFileFormat.pdf
          ? await _optionalMetadata(() => _readLocalPdf(staged.path))
          : null;
      _pending[id] = (staged, format, hash);
      return BookMetadata(
        uploadId: id,
        fileName: file.name,
        format: format.label,
        title: audio?.album ?? audio?.title ?? epub?.title ?? title,
        author: audio?.albumArtist ?? audio?.artist ?? epub?.author,
        description: audio?.description ?? epub?.description,
        isbn: epub?.isbn,
        language: epub?.language,
        pages: pdf?.$1 ?? epub?.pages,
        durationSeconds:
            audio?.durationMs == null ? null : audio!.durationMs! ~/ 1000,
        coverBase64: audio?.pictureBytes == null
            ? epub?.coverBase64 ??
                (pdf?.$2 == null ? null : base64Encode(pdf!.$2!))
            : base64Encode(audio!.pictureBytes!),
      );
    } catch (_) {
      if (await staged.exists()) await staged.delete();
      rethrow;
    }
  }

  // A failure to scan title/cover information must not prevent reading a
  // successfully copied file. The reader validates the document when opened.
  static Future<T?> _optionalMetadata<T>(Future<T?> Function() read) async {
    try {
      return await read().timeout(const Duration(seconds: 20));
    } catch (error) {
      debugPrint('Local book metadata unavailable: ${error.runtimeType}');
      return null;
    }
  }

  Future<void> discard(String id) async {
    final staged = _pending.remove(id)?.$1;
    if (staged != null && await staged.exists()) await staged.delete();
  }

  Future<List<Book>> matchingBooks(BookMetadata metadata) async =>
      (await _books.getAllStoredLocalBooks())
          .where((book) => matchesMetadata(book, metadata))
          .toList();

  static bool matchesMetadata(Book book, BookMetadata metadata) {
    final identity =
        bookEditionIdentity(metadata.title ?? '', metadata.author ?? '');
    final incoming = editionIsbn(metadata.isbn);
    final existing = editionIsbn(book.isbn);
    if (incoming != null &&
        existing != null &&
        incoming != existing &&
        book.files.any((f) =>
            f.format.label.toUpperCase() == metadata.format?.toUpperCase()))
      return false;
    return book.deletedAt == null &&
        identity != null &&
        book.status != ReadingStatus.deleted &&
        bookEditionIdentity(book.title, book.author) == identity;
  }

  @override
  Future<Book> confirmBook({
    required String uploadId,
    required BookMetadata metadata,
    required String readingStatus,
    String? existingBookId,
    bool notifyImported = true,
  }) async {
    final pending = _pending[uploadId];
    if (pending == null) throw StateError('Select the book file again.');
    final (file, format, hash) = pending;
    final title = (metadata.title ?? '').trim();
    final author = (metadata.author ?? '').trim();
    final stored = await _books.getAllStoredLocalBooks();
    for (final book in stored) {
      if (book.files.any((item) => item.storageKey == 'sha256:$hash')) {
        if (book.status != ReadingStatus.deleted) {
          final matching = book.files.where(
              (item) => item.storageKey == 'sha256:$hash').first;
          // A matching fingerprint is sufficient to repair a missing copy.
          // Keep the book identity and all reading metadata unchanged.
          final resolved = await _books.resolveMediaPath(matching.id);
          if (!matching.id.startsWith('content://') &&
              !await File(resolved).exists()) {
            // Restore a managed attachment at its original resolved location
            // so saved audio timestamps and EPUB positions keep their file ID.
            final root = Directory('${(await _directory()).path}/booklynn-books')
                .absolute.path;
            final target = File(resolved).absolute;
            var replacement = matching.copyWith(id: file.path);
            if (target.parent.path == root) {
              await file.rename(target.path);
              replacement = matching;
            }
            final repaired = book.copyWith(files: [
              for (final item in book.files)
                if (item.id == matching.id) replacement else item,
            ]);
            await _books.saveLocalBook(repaired);
            _pending.remove(uploadId);
            if (notifyImported) onImported?.call();
            return repaired;
          }
          await discard(uploadId);
          return book;
        }
        throw StateError('This file is in Trash. Restore it to read it.');
      }
    }
    final matches = stored
        .where((book) =>
            book.status != ReadingStatus.deleted &&
            (existingBookId == book.id ||
                (existingBookId == null && matchesMetadata(book, metadata))))
        .toList();
    if (matches.length > 1) {
      throw StateError(
          'Several books match. Use Library import to select the entry.');
    }
    if (existingBookId != null &&
        (matches.isEmpty || !matchesMetadata(matches.single, metadata))) {
      throw StateError('The selected edition changed. Select the book again.');
    }
    final existing = matches.length == 1 ? matches.single : null;
    if (!format.isAudio &&
        (existing?.files.any((item) => item.format == format) ?? false)) {
      throw StateError('${format.label} is already attached to this book.');
    }
    final attachment = BookFile(
      id: file.path,
      format: format,
      fileName: metadata.fileName ?? file.uri.pathSegments.last,
      fileSize: await file.length(),
      storageKey: 'sha256:$hash',
      durationSeconds: metadata.durationSeconds,
    );
    final bookFormat = format.isAudio ? BookFormat.audiobook : BookFormat.ebook;
    final cover = metadata.coverBase64;
    final book = existing?.copyWith(
          isbn: existing.isbn ?? metadata.isbn,
          audioDurationSeconds: metadata.durationSeconds,
          files: [...existing.files, attachment],
          pages: format == BookFileFormat.pdf || existing.pages <= 0
              ? metadata.pages
              : null,
          formats: {...existing.formats, bookFormat}.toList(),
          coverImageUrl: existing.effectiveCoverUrl ??
              (cover == null ? null : 'data:image/*;base64,$cover'),
        ) ??
        Book(
          id: 'local_$uploadId',
          title: title.isEmpty ? 'Untitled Book' : title,
          author: author,
          genre: metadata.genre ?? '',
          description: metadata.description ?? '',
          isbn: metadata.isbn,
          status: Book.fromJson({'readingStatus': readingStatus}).status,
          progress: 0,
          pages: metadata.pages ?? 0,
          formats: [bookFormat],
          addedAt: DateTime.now(),
          coverColors: const [Color(0xFF6C5CE7), Color(0xFF472B7A)],
          coverImageUrl: cover == null ? null : 'data:image/*;base64,$cover',
          files: [attachment],
          audioDurationSeconds: metadata.durationSeconds,
        );
    await _books.saveLocalBook(book);
    _pending.remove(uploadId);
    if (notifyImported) onImported?.call();
    return book;
  }

  @override
  Future<ReconcileResponse> reconcileUpload({
    String? uploadId,
    required String checksum,
  }) async {
    for (final book in await _books.getLocalBooks()) {
      if (book.files.any((file) => file.storageKey == 'sha256:$checksum')) {
        return ReconcileResponse(
            status: ReconcileStatus.alreadyConfirmed, book: book);
      }
    }
    return const ReconcileResponse(status: ReconcileStatus.notFound);
  }
}

BookMetadata? readLocalEpubMetadata(String filePath) {
  final input = InputFileStream(filePath);
  try {
    final archive = ZipDecoder().decodeStream(input);
    XmlDocument? readXml(String name) {
      final entry = archive.findFile(name);
      if (entry == null || entry.size > 2 * 1024 * 1024) return null;
      return XmlDocument.parse(utf8.decode(entry.content));
    }

    final container = readXml('META-INF/container.xml');
    final opfPath = container?.descendants
        .whereType<XmlElement>()
        .where((element) => element.name.local == 'rootfile')
        .firstOrNull
        ?.getAttribute('full-path');
    if (opfPath == null) return null;
    final opf = readXml(opfPath);
    String? tag(String name) => opf?.descendants
        .whereType<XmlElement>()
        .where((element) => element.name.local == name)
        .firstOrNull
        ?.innerText
        .trim();
    final elements = opf?.descendants.whereType<XmlElement>().toList() ?? [];
    final coverId = elements
        .where((element) =>
            element.name.local == 'meta' &&
            element.getAttribute('name') == 'cover')
        .firstOrNull
        ?.getAttribute('content');
    final item = elements
        .where((element) =>
            element.name.local == 'item' &&
            ((element.getAttribute('properties') ?? '')
                    .split(' ')
                    .contains('cover-image') ||
                (coverId != null && element.getAttribute('id') == coverId)))
        .firstOrNull;
    final fallbackImage = elements.where((element) {
      final mediaType = element.getAttribute('media-type') ?? '';
      final href = element.getAttribute('href') ?? '';
      return element.name.local == 'item' &&
          const {'image/jpeg', 'image/png', 'image/webp', 'image/gif'}
              .contains(mediaType) &&
          href.split('/').last.toLowerCase().contains('cover');
    }).firstOrNull;
    final href = (item ?? fallbackImage)?.getAttribute('href');
    final cover = href == null
        ? null
        : archive.findFile(
            Uri.decodeComponent(Uri.parse(opfPath).resolve(href).path),
          );
    final navHref = elements
        .where((element) =>
            element.name.local == 'item' &&
            (element.getAttribute('properties') ?? '')
                .split(RegExp(r'\s+'))
                .contains('nav'))
        .firstOrNull
        ?.getAttribute('href');
    XmlDocument? nav;
    if (navHref != null) {
      try {
        nav = readXml(
            Uri.decodeComponent(Uri.parse(opfPath).resolve(navHref).path));
      } on XmlException {
        // A malformed optional navigation file must not discard OPF metadata.
      }
    }
    final pageList = nav?.descendants
        .whereType<XmlElement>()
        .where((element) =>
            element.name.local == 'nav' &&
            element.attributes.any((attribute) =>
                attribute.name.local == 'type' &&
                attribute.value.split(RegExp(r'\s+')).contains('page-list')))
        .firstOrNull;
    var listedPages = pageList?.descendants
            .whereType<XmlElement>()
            .where((element) =>
                element.name.local == 'a' &&
                (element.getAttribute('href') ?? '').isNotEmpty)
            .map((element) => element.getAttribute('href'))
            .toSet()
            .length ??
        0;
    if (listedPages == 0) {
      final ncxHref = elements
          .where((item) =>
              item.name.local == 'item' &&
              item.getAttribute('media-type') == 'application/x-dtbncx+xml')
          .firstOrNull
          ?.getAttribute('href');
      if (ncxHref != null) {
        try {
          final ncx = readXml(
              Uri.decodeComponent(Uri.parse(opfPath).resolve(ncxHref).path));
          final ncxPageList = ncx?.descendants
              .whereType<XmlElement>()
              .where((item) => item.name.local == 'pageList')
              .firstOrNull;
          listedPages = ncxPageList?.descendants
                  .whereType<XmlElement>()
                  .where((item) => item.name.local == 'content')
                  .map((item) => item.getAttribute('src')?.trim() ?? '')
                  .where((target) => target.isNotEmpty)
                  .toSet()
                  .length ??
              0;
        } on FormatException {
          // Optional navigation is malformed.
        } on XmlException {
          // Optional navigation is malformed.
        }
      }
    }
    final declaredPages = elements
        .where((element) =>
            element.name.local == 'meta' &&
            {
              'schema:numberofpages',
              'calibre:pages',
              'totalpagecount',
              'page-count'
            }.contains((element.getAttribute('property') ??
                    element.getAttribute('name'))
                ?.trim()
                .toLowerCase()))
        .map((element) => int.tryParse(
            (element.getAttribute('content') ?? element.innerText).trim()))
        .whereType<int>()
        .where((pages) => pages > 0)
        .firstOrNull;
    return BookMetadata(
        pages: declaredPages ?? (listedPages > 0 ? listedPages : null),
        isbn: elements
            .where((e) => e.name.local == 'identifier')
            .map((e) => e.innerText.trim().replaceFirst(
                RegExp(r'^(?:urn:)?isbn:\s*', caseSensitive: false), ''))
            .where((value) => editionIsbn(value) != null)
            .firstOrNull,
        title: tag('title'),
        author: tag('creator'),
        description: readableMetadata(tag('description') ?? ''),
        language: tag('language'),
        coverBase64: cover == null || cover.size > 4 * 1024 * 1024
            ? null
            : base64Encode(cover.content));
  } catch (_) {
    return null;
  } finally {
    input.closeSync();
  }
}

Future<Uint8List?> renderLocalPdfCover(String path) async =>
    (await _readLocalPdf(path))?.$2;

Future<(int, Uint8List?)?> _readLocalPdf(String path) async {
  try {
    final document = await PdfDocument.openFile(path);
    try {
      final page = document.pages.firstOrNull;
      if (page == null) return null;
      final pages = document.pages.length;
      try {
        final scale = 420 / page.width;
        final rendered =
            await page.render(fullWidth: 420, fullHeight: page.height * scale);
        if (rendered == null) return (pages, null);
        try {
          final image = await rendered.createImage();
          try {
            final data = await image.toByteData(format: ui.ImageByteFormat.png);
            return (
              pages,
              data?.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes)
            );
          } finally {
            image.dispose();
          }
        } finally {
          rendered.dispose();
        }
      } catch (_) {
        return (pages, null);
      }
    } finally {
      await document.dispose();
    }
  } catch (_) {
    return null;
  }
}

class _ImportDigest implements Sink<Digest> {
  late Digest value;

  @override
  void add(Digest data) => value = data;

  @override
  void close() {}
}
