import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:reading_sanctuary_app/core/account_preferences.dart';
import '../../../shared/models/book.dart';
import '../models/classified_book.dart';

/// Persists in-place references to books stored in original device folders or SD cards
/// without copying or duplicating the physical book files.
class LocalDeviceBooksService {
  LocalDeviceBooksService({Future<AccountPreferences> Function()? preferences})
      : _preferences = preferences ?? AccountPreferences.getInstance;

  final Future<AccountPreferences> Function() _preferences;
  late final _accountStore = _preferences();
  static const String _storageKey = 'sanctuary_local_device_books_v1';
  static const String _checksumKey = 'sanctuary_local_device_checksums_v1';

  Future<Map<String, String>> _loadChecksums() async {
    try {
      final prefs = await _accountStore;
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
      final prefs = await _accountStore;
      await prefs.setString(_checksumKey, jsonEncode(checksums));
    } catch (_) {}
  }

  Future<List<Book>> getLocalBooks() async {
    try {
      final prefs = await _accountStore;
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
      final prefs = await _accountStore;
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

  Future<String> resolveMediaPath(String path) async =>
      (await _accountStore).resolveMediaPath(path);

  Future<String> _managedRoot()async{
    final support=await getApplicationSupportDirectory();
    final owner=(await _accountStore).accountId??'signed-out';
    if(!RegExp(r'^[a-zA-Z0-9_-]+$').hasMatch(owner))throw StateError('Invalid local account');
    final scope=AccountPreferences.isScoped?'/accounts/$owner':'';
    return Directory('${support.path}$scope/booklynn-books').absolute.path;
  }

  Future<void> removeManagedFiles(String bookId,
      {bool detachReferences = false}) async {
    final all = List<Book>.from(await getAllStoredLocalBooks());
    final index = all.indexWhere((book) => book.id == bookId);
    if (index < 0) return;
    final book = all[index];
    if (book.status == ReadingStatus.deleted) return;
    String? root;
    if (book.files.any((f) => f.storageKey?.startsWith('sha256:') ?? false)) {
      try {
        root = await _managedRoot();
      } catch (_) {
        root = null;
      }
    }
    final remaining = <BookFile>[];
    for (final attachment in book.files) {
      final file = File(await resolveMediaPath(attachment.id));
      if (root == null ||
          !(attachment.storageKey?.startsWith('sha256:') ?? false) ||
          file.parent.absolute.path != root) {
        if (!detachReferences) remaining.add(attachment);
        continue;
      }
      if (!all.any((item) =>
              item.id != bookId &&
              item.files.any((other) => other.id == attachment.id)) &&
          await file.exists()) {
        await file.delete();
      }
    }
    all[index] = book.copyWith(
      files: remaining,
      audioDurationSeconds: book.audioDurationSeconds ??
          book.files.map((file) => file.durationSeconds ?? 0).fold<int>(
              0, (longest, value) => value > longest ? value : longest),
    );
    await _persistAll(all);
  }

  Future<void> recordReadingSession(String bookId) async {
    final book =
        (await getLocalBooks()).where((item) => item.id == bookId).firstOrNull;
    if (book == null) return;
    final now = DateTime.now();
    if (book.completionDate == null && book.status != ReadingStatus.completed) {
      if (book.startDate == null || book.lastOpenedAt == null) {
        await saveLocalBook(
            book.copyWith(startDate: book.startDate ?? now, lastOpenedAt: now));
      }
      return;
    }
    final last = book.rereadSessions.lastOrNull;
    if (last != null &&
        (book.rereadCompletions.lastOrNull?.isBefore(last) ?? true)) return;
    await saveLocalBook(book.copyWith(
      status: ReadingStatus.currentlyReading,
      rereadSessions: [...book.rereadSessions, now],
      lastOpenedAt: now,
    ));
  }

  static Future<void>? _trashPurge;

  Future<void> purgeExpiredTrash(DateTime now) async {
    final running = _trashPurge;
    if (running != null) return running;
    final purge = _purgeExpiredTrash(now);
    _trashPurge = purge;
    try {
      await purge;
    } finally {
      _trashPurge = null;
    }
  }

  Future<void> _purgeExpiredTrash(DateTime now) async {
    final books = await getAllStoredLocalBooks();
    for (final book in books.where((book) => book.isTrashExpired(now))) {
      await deleteLocalBook(book.id, expiredAt: now);
    }
  }

  Future<void> deleteLocalBook(String bookId, {DateTime? expiredAt}) async {
    final all = List<Book>.from(await getAllStoredLocalBooks());
    final removed = all.where((book) => book.id == bookId).firstOrNull;
    if (removed == null ||
        (expiredAt != null && !removed.isTrashExpired(expiredAt))) {
      return;
    }
    all.removeWhere((book) => book.id == bookId);
    // Only managed imports are owned by the app. Linked originals stay in
    // their device folders even after the catalogue entry is purged.
    if (!kIsWeb &&
        removed.files
            .any((file) => file.storageKey?.startsWith('sha256:') ?? false)) {
      final managedRoot = await _managedRoot();
      for (final attachment in removed.files) {
        if (!(attachment.storageKey?.startsWith('sha256:') ?? false)) continue;
        final file = File(await resolveMediaPath(attachment.id));
        if (file.parent.absolute.path == managedRoot &&
            !all.any(
                (book) => book.files.any((item) => item.id == attachment.id)) &&
            await file.exists()) {
          await file.delete();
        }
      }
    }
    await _persistAll(all);
    final checksums = await _loadChecksums();
    checksums.removeWhere((_, id) => id == bookId);
    await _saveChecksums(checksums);
  }

  Future<void> _persistAll(List<Book> books) async {
    final prefs = await _accountStore;
    final payload = jsonEncode(books.map((book) => book.toJson()).toList());
    if (!await prefs.setString(_storageKey, payload)) {
      throw StateError('Could not save the local library.');
    }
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

  static Book _bookFromMap(Map<String, dynamic> map) => Book.fromJson(map);
}
