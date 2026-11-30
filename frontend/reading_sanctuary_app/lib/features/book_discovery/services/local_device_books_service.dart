import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../shared/models/book.dart';
import '../models/classified_book.dart';

/// Persists in-place references to books stored in original device folders or SD cards
/// without copying or duplicating the physical book files.
class LocalDeviceBooksService {
  static const String _storageKey = 'sanctuary_local_device_books_v1';
  static const String _checksumKey = 'sanctuary_local_device_checksums_v1';

  Future<Map<String, String>> _loadChecksums() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_checksumKey);
      if (raw == null || raw.isEmpty) return {};
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return {};
      return decoded.map((k, v) => MapEntry(k.toString(), v.toString()));
    } catch (_) {
      return {};
    }
  }

  Future<void> _saveChecksums(Map<String, String> checksums) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_checksumKey, jsonEncode(checksums));
    } catch (_) {}
  }

  Future<List<Book>> getLocalBooks() async {
    try {
      final prefs = await SharedPreferences.getInstance()
          .timeout(const Duration(milliseconds: 500));
      final raw = prefs.getString(_storageKey);
      if (raw == null || raw.isEmpty) return <Book>[];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return <Book>[];
      return decoded
          .whereType<Map>()
          .map((m) => _bookFromMap(Map<String, dynamic>.from(m)))
          .where((b) => b.status != ReadingStatus.deleted)
          .toList();
    } catch (_) {
      return <Book>[];
    }
  }

  Future<List<Book>> getAllStoredLocalBooks() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey);
      if (raw == null || raw.isEmpty) return <Book>[];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return <Book>[];
      return decoded
          .whereType<Map>()
          .map((m) => _bookFromMap(Map<String, dynamic>.from(m)))
          .toList();
    } catch (_) {
      return <Book>[];
    }
  }

  Future<Book> linkDiscoveredBook(ClassifiedBook item) async {
    final existing = await getAllStoredLocalBooks();
    final checksums = await _loadChecksums();
    final path = item.file.pathOrUri;
    final checksum = item.checksum;
    final matchedIdByChecksum =
        checksum.isNotEmpty ? checksums[checksum] : null;

    for (final book in existing) {
      final matchesPath =
          book.files.any((f) => f.storageKey == path || f.id == path);
      final matchesChecksum =
          matchedIdByChecksum != null && book.id == matchedIdByChecksum;
      if (matchesPath || matchesChecksum) {
        if (book.status == ReadingStatus.deleted) {
          final restored = book.copyWith(status: ReadingStatus.wantToRead);
          await saveLocalBook(restored);
          return restored;
        }
        return book;
      }
    }

    final ext = item.file.extension.toLowerCase();
    final format = _mapFileFormat(ext);
    final cleanTitle = _cleanTitle(item.file.name, ext);
    final bookId = 'local_${item.file.id}';
    final isAudio = format.isAudio;

    final book = Book(
      id: bookId,
      title: cleanTitle,
      author: 'Local File',
      genre: isAudio ? 'Audiobook' : 'Local Library',
      description: 'Linked directly from device storage: $path',
      status: ReadingStatus.wantToRead,
      progress: 0.0,
      pages: 0,
      formats: [isAudio ? BookFormat.audiobook : BookFormat.ebook],
      addedAt: item.file.lastModified,
      coverColors: const [Color(0xFF6C5CE7), Color(0xFF472B7A)],
      files: [
        BookFile(
          id: path,
          format: format,
          fileName: item.file.name,
          fileSize: item.file.sizeBytes,
          storageKey: path,
        ),
      ],
    );

    await saveLocalBook(book);
    if (checksum.isNotEmpty) {
      checksums[checksum] = bookId;
      await _saveChecksums(checksums);
    }
    return book;
  }

  Future<int> linkDiscoveredBooks(List<ClassifiedBook> items) async {
    var linked = 0;
    for (final item in items) {
      if (item.hasError) continue;
      await linkDiscoveredBook(item);
      linked++;
    }
    return linked;
  }

  Future<void> saveLocalBook(Book book) async {
    final all = List<Book>.from(await getAllStoredLocalBooks());
    final idx = all.indexWhere((b) => b.id == book.id);
    if (idx >= 0) {
      all[idx] = book;
    } else {
      all.insert(0, book);
    }
    await _persistAll(all);
  }

  Future<void> deleteLocalBook(String bookId) async {
    final all = List<Book>.from(await getAllStoredLocalBooks());
    all.removeWhere((b) => b.id == bookId);
    await _persistAll(all);
    final checksums = await _loadChecksums();
    checksums.removeWhere((_, id) => id == bookId);
    await _saveChecksums(checksums);
  }

  Future<void> _persistAll(List<Book> books) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final payload = jsonEncode(books.map(_bookToMap).toList());
      await prefs.setString(_storageKey, payload);
    } catch (_) {}
  }

  static BookFileFormat _mapFileFormat(String ext) {
    return switch (ext) {
      'pdf' => BookFileFormat.pdf,
      'epub' => BookFileFormat.epub,
      'txt' => BookFileFormat.txt,
      'docx' => BookFileFormat.docx,
      'mp3' => BookFileFormat.mp3,
      'm4b' => BookFileFormat.m4b,
      'm4a' => BookFileFormat.m4a,
      _ => BookFileFormat.epub,
    };
  }

  static String _cleanTitle(String fileName, String ext) {
    final suffix = '.$ext';
    var base = fileName.toLowerCase().endsWith(suffix)
        ? fileName.substring(0, fileName.length - suffix.length)
        : fileName;
    base = base.replaceAll(RegExp(r'[_\-]+'), ' ').trim();
    return base.isEmpty ? fileName : base;
  }

  static Map<String, dynamic> _bookToMap(Book b) => {
        'id': b.id,
        'title': b.title,
        'author': b.author,
        'genre': b.genre,
        'description': b.description,
        'status': b.status.name,
        'progress': b.progress,
        'pages': b.pages,
        'formats': b.formats.map((f) => f.name).toList(),
        'addedAt': b.addedAt.toIso8601String(),
        'coverColors': b.coverColors.map((c) => c.toARGB32()).toList(),
        'series': b.series,
        'rating': b.rating,
        'lastOpenedAt': b.lastOpenedAt?.toIso8601String(),
        'files': b.files.map((f) => f.toJson()).toList(),
      };

  static Book _bookFromMap(Map<String, dynamic> m) {
    final statusName = m['status']?.toString() ?? 'wantToRead';
    final status = ReadingStatus.values.firstWhere(
      (s) => s.name == statusName,
      orElse: () => ReadingStatus.wantToRead,
    );
    final formatNames = (m['formats'] as List?)?.map((e) => e.toString()).toList() ?? const ['ebook'];
    final formats = formatNames
        .map((n) => BookFormat.values.firstWhere((f) => f.name == n, orElse: () => BookFormat.ebook))
        .toList();
    final colorsRaw = (m['coverColors'] as List?)?.whereType<num>().map((n) => Color(n.toInt())).toList();
    final filesRaw = (m['files'] as List?)
            ?.whereType<Map>()
            .map((f) => BookFile.fromJson(Map<String, dynamic>.from(f)))
            .toList() ??
        const <BookFile>[];

    return Book(
      id: m['id']?.toString() ?? '',
      title: m['title']?.toString() ?? 'Local Book',
      author: m['author']?.toString() ?? 'Local File',
      genre: m['genre']?.toString() ?? 'Local Library',
      description: m['description']?.toString() ?? '',
      status: status,
      progress: (m['progress'] as num?)?.toDouble() ?? 0.0,
      pages: (m['pages'] as num?)?.toInt() ?? 0,
      formats: formats,
      addedAt: DateTime.tryParse(m['addedAt']?.toString() ?? '') ?? DateTime.now(),
      coverColors: (colorsRaw != null && colorsRaw.isNotEmpty)
          ? colorsRaw
          : const [Color(0xFF6C5CE7), Color(0xFF472B7A)],
      series: m['series']?.toString(),
      rating: (m['rating'] as num?)?.toDouble(),
      lastOpenedAt: m['lastOpenedAt'] != null ? DateTime.tryParse(m['lastOpenedAt'].toString()) : null,
      files: filesRaw,
    );
  }
}
