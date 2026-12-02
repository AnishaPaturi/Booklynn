import '../models/metadata_text.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:reading_sanctuary_app/core/account_preferences.dart';
import '../../core/network/api_client.dart';
import '../../features/book_discovery/services/local_device_books_service.dart';
import '../models/book.dart';
import 'book_repository.dart';

class HttpBookRepository implements BookRepository {
  late final _accountStore = AccountPreferences.getInstance();
  final ApiClient _apiClient;
  final bool localOnly;
  final LocalDeviceBooksService _localDeviceBooksService;
  static const String _storageKey = 'sanctuary_dynamic_books';

  HttpBookRepository({
    required ApiClient apiClient,
    this.localOnly = false,
    LocalDeviceBooksService? localDeviceBooksService,
  })  : _apiClient = apiClient,
        _localDeviceBooksService =
            localDeviceBooksService ?? LocalDeviceBooksService();

  @override
  Future<List<Book>> getBooks() async {
    await _localDeviceBooksService.purgeExpiredTrash(DateTime.now());
    final cachedBooks = await _loadFromCache();
    final localBooks = await _localDeviceBooksService.getLocalBooks();

    if (localOnly) {
      return _mergeWithLocalBooks(
        cachedBooks
            .where((book) => book.status != ReadingStatus.deleted)
            .toList(),
        localBooks,
      );
    }

    try {
      final response = await _apiClient.get(
        '/books',
        timeout: const Duration(seconds: 5),
      );
      if (response is List) {
        final rawItems = response.whereType<Map<String, dynamic>>().toList();
        final serverBooks = <Book>[];

        const batchSize = 8;
        for (var i = 0; i < rawItems.length; i += batchSize) {
          final batch = rawItems.sublist(
            i,
            (i + batchSize) > rawItems.length ? rawItems.length : i + batchSize,
          );
          final enriched = await Future.wait(batch.map(_hydrateServerBook));
          serverBooks.addAll(enriched);
        }

        // Preserve any locally cached deleted books when saving library books
        final cachedDeleted = cachedBooks
            .where((b) => b.status == ReadingStatus.deleted)
            .toList();
        await _saveToCache([...serverBooks, ...cachedDeleted]);
        return _mergeWithLocalBooks(serverBooks, localBooks);
      }
    } catch (_) {
      // Offline / guest fallback: continue to return cached + local books
    }

    final cachedActive =
        cachedBooks.where((b) => b.status != ReadingStatus.deleted).toList();
    return _mergeWithLocalBooks(cachedActive, localBooks);
  }

  List<Book> _mergeWithLocalBooks(List<Book> primary, List<Book> localBooks) {
    if (localBooks.isEmpty) return primary;
    final seenIds = primary.map((b) => b.id).toSet();
    return [
      ...primary,
      for (final lb in localBooks)
        if (!seenIds.contains(lb.id)) lb,
    ];
  }

  Future<Book> _hydrateServerBook(Map<String, dynamic> item) async {
    final bookId = item['id']?.toString() ?? '';
    ReadingStatus status = ReadingStatus.wantToRead;
    double progress = 0.0;
    int totalPages =
        int.tryParse((item['totalPages'] ?? item['pages']).toString()) ?? 0;
    int currentPage = 0;
    DateTime? dnfDate;
    String? dnfReason;
    String? dnfNotes;
    DateTime? lastReadAt = item['lastReadAt'] != null
        ? DateTime.tryParse(item['lastReadAt'].toString())
        : null;

    List<BookFile> files = [];
    if (item['files'] is List) {
      files = (item['files'] as List)
          .whereType<Map<String, dynamic>>()
          .map((json) => BookFile.fromJson(json))
          .where((file) => file.id.trim().isNotEmpty)
          .toList();
    }

    final readingFuture = _apiClient
        .get('/books/$bookId/reading', timeout: const Duration(seconds: 2))
        .then<dynamic>((v) => v)
        .catchError((_) => null);

    final filesFuture = (files.isEmpty && bookId.isNotEmpty)
        ? _apiClient
            .get('/books/$bookId/files', timeout: const Duration(seconds: 10))
            .then<dynamic>((v) => v)
            .catchError((_) => null)
        : Future<dynamic>.value(null);

    final responses = await Future.wait([readingFuture, filesFuture]);
    final readingRes = responses[0];
    final filesResponse = responses[1];

    if (readingRes is Map<String, dynamic>) {
      final statusStr = readingRes['status']?.toString();
      if (statusStr != null) {
        status = _mapReadingStatus(statusStr);
      }
      if (readingRes['progressPercentage'] is num) {
        progress =
            ((readingRes['progressPercentage'] as num) / 100.0).clamp(0.0, 1.0);
      }
      if (readingRes['totalPages'] is int) {
        totalPages = readingRes['totalPages'] as int;
      }
      if (readingRes['currentPage'] is int) {
        currentPage = readingRes['currentPage'] as int;
      }
      if (readingRes['dnfAt'] != null) {
        dnfDate = DateTime.tryParse(readingRes['dnfAt'].toString());
      } else if (readingRes['dnfDate'] != null) {
        dnfDate = DateTime.tryParse(readingRes['dnfDate'].toString());
      }
      dnfReason = readingRes['dnfReason']?.toString();
      dnfNotes = readingRes['dnfNotes']?.toString();
      if (readingRes['lastReadAt'] != null) {
        lastReadAt = DateTime.tryParse(readingRes['lastReadAt'].toString()) ??
            lastReadAt;
      }
    }

    if (files.isEmpty && filesResponse is List) {
      files = filesResponse
          .whereType<Map<String, dynamic>>()
          .map((json) => BookFile.fromJson(json))
          .where((file) => file.id.trim().isNotEmpty)
          .toList();
    }

    final colorList = _generateCoverColors(bookId);
    final bool hasCover = item['hasCover'] == true ||
        (item['coverStorageKey'] != null &&
            item['coverStorageKey'].toString().isNotEmpty);
    final DateTime? coverUpdatedAt = item['coverUpdatedAt'] != null
        ? DateTime.tryParse(item['coverUpdatedAt'].toString())
        : (item['cover_updated_at'] != null
            ? DateTime.tryParse(item['cover_updated_at'].toString())
            : null);
    final String? coverUrl = item['coverUrl']?.toString() ??
        item['coverImageUrl']?.toString() ??
        (hasCover ? '/api/v1/books/$bookId/cover' : null);

    return Book(
      id: bookId,
      title: item['title']?.toString() ?? 'Untitled',
      author: item['publisher']?.toString() ?? 'Community Author',
      genre: item['language']?.toString() ?? 'Fiction',
      description: readableMetadata(item['description']?.toString() ?? ''),
      status: status,
      progress: progress > 0
          ? progress
          : (currentPage > 0 ? (currentPage / totalPages) : 0.0),
      pages: totalPages,
      formats: const [BookFormat.ebook, BookFormat.audiobook],
      files: files,
      addedAt: DateTime.tryParse(item['createdAt']?.toString() ?? '') ??
          DateTime.now(),
      lastOpenedAt: lastReadAt,
      modifiedAt: item['updatedAt'] != null
          ? DateTime.tryParse(item['updatedAt'].toString())
          : null,
      coverColors: colorList,
      hasCover: hasCover,
      coverUpdatedAt: coverUpdatedAt,
      coverImageUrl: coverUrl,
      dnfDate: dnfDate,
      dnfReason: dnfReason,
      dnfNotes: dnfNotes,
      series: item['series']?.toString(),
      rating:
          item['rating'] != null ? (item['rating'] as num).toDouble() : null,
      ratingOutOf100: item['ratingOutOf100'] is num
          ? (item['ratingOutOf100'] as num).toInt()
          : null,
      spiceRating: item['spiceRating'] is num
          ? (item['spiceRating'] as num).toInt()
          : null,
      mood: item['mood']?.toString(),
      recommendation: item['recommendation']?.toString(),
      purchasePrice: item['purchasePrice'] is num
          ? (item['purchasePrice'] as num).toDouble()
          : null,
      currency: item['currency']?.toString() ?? 'INR',
      acquisitionMethod: item['acquisitionMethod']?.toString(),
      purchaseDate: item['purchaseDate'] != null
          ? DateTime.tryParse(item['purchaseDate'].toString())
          : null,
      startDate: item['startedAt'] != null
          ? DateTime.tryParse(item['startedAt'].toString())
          : null,
      completionDate: item['completedAt'] != null
          ? DateTime.tryParse(item['completedAt'].toString())
          : null,
      publisher: item['publisher']?.toString(),
      isbn: item['isbn']?.toString(),
      tropes: item['tropes'] is List
          ? (item['tropes'] as List).map((t) => t.toString()).toList()
          : (item['tropes'] is String && (item['tropes'] as String).isNotEmpty
              ? (item['tropes'] as String)
                  .split(',')
                  .map((t) => t.trim())
                  .toList()
              : const []),
    );
  }

  @override
  Future<void> updateStatus(
    String id,
    ReadingStatus status, {
    DateTime? dnfDate,
    String? dnfReason,
    String? dnfNotes,
  }) async {
    final effectiveDnfDate =
        status == ReadingStatus.dnf ? (dnfDate ?? DateTime.now()) : null;
    final books = await _loadFromCache();
    final updated = [
      for (final b in books)
        if (b.id == id)
          b.copyWith(
            status: status,
            progress: status == ReadingStatus.completed ? 1.0 : b.progress,
            lastOpenedAt: DateTime.now(),
            dnfDate: effectiveDnfDate,
            dnfReason: status == ReadingStatus.dnf ? dnfReason : null,
            dnfNotes: status == ReadingStatus.dnf ? dnfNotes : null,
            clearDnf: status != ReadingStatus.dnf,
          )
        else
          b
    ];
    await _saveToCache(updated);

    if (id.startsWith('local_')) {
      final locals = await _localDeviceBooksService.getAllStoredLocalBooks();
      for (final lb in locals) {
        if (lb.id == id) {
          await _localDeviceBooksService.saveLocalBook(
            lb.copyWith(
              status: status,
              progress: status == ReadingStatus.completed ? 1.0 : lb.progress,
              startDate: lb.startDate ??
                  (status == ReadingStatus.currentlyReading ||
                          status == ReadingStatus.completed
                      ? DateTime.now()
                      : null),
              completionDate: lb.completionDate ??
                  (status == ReadingStatus.completed ? DateTime.now() : null),
              lastOpenedAt: DateTime.now(),
              dnfDate: effectiveDnfDate,
              dnfReason: status == ReadingStatus.dnf ? dnfReason : null,
              dnfNotes: status == ReadingStatus.dnf ? dnfNotes : null,
              clearDnf: status != ReadingStatus.dnf,
            ),
          );
          return;
        }
      }
    }

    try {
      final body = <String, dynamic>{
        'status': _statusToBackend(status),
      };
      if (status == ReadingStatus.dnf) {
        if (effectiveDnfDate != null) {
          body['dnfAt'] = effectiveDnfDate.toIso8601String();
        }
        if (dnfReason != null && dnfReason.isNotEmpty) {
          body['dnfReason'] = dnfReason;
        }
        if (dnfNotes != null && dnfNotes.isNotEmpty) {
          body['dnfNotes'] = dnfNotes;
        }
      }
      await _apiClient.patch('/books/$id/reading', body: body);
    } catch (_) {}
  }

  Book _applyProgressUpdate(Book book, double progress) {
    final clamped = progress.clamp(0.0, 1.0).toDouble();
    final nextStatus = book.status == ReadingStatus.wantToRead && clamped > 0
        ? ReadingStatus.currentlyReading
        : (clamped >= 1.0 ? ReadingStatus.completed : book.status);
    return book.copyWith(
      progress: clamped,
      lastOpenedAt: DateTime.now(),
      status: nextStatus,
      startDate: book.startDate ?? (clamped > 0 ? DateTime.now() : null),
      completionDate:
          book.completionDate ?? (clamped >= 1.0 ? DateTime.now() : null),
    );
  }

  Future<bool> _saveLocalProgress(
      Book Function(Book) updater, String id) async {
    if (!id.startsWith('local_')) return false;
    final locals = await _localDeviceBooksService.getAllStoredLocalBooks();
    for (final lb in locals) {
      if (lb.id == id) {
        await _localDeviceBooksService.saveLocalBook(updater(lb));
        return true;
      }
    }
    return false;
  }

  @override
  Future<void> updateProgress(String id, double progress) async {
    final p = progress.clamp(0.0, 1.0).toDouble();
    final books = await _loadFromCache();
    final updated = [
      for (final b in books)
        if (b.id == id) _applyProgressUpdate(b, p) else b
    ];
    await _saveToCache(updated);

    if (await _saveLocalProgress((lb) => _applyProgressUpdate(lb, p), id)) {
      return;
    }

    try {
      final currentBook = updated.firstWhere((b) => b.id == id);
      await _apiClient.patch('/books/$id/reading', body: {
        'currentPage': currentBook.currentPage,
        'totalPages': currentBook.pages,
        'status': _statusToBackend(currentBook.status),
      });
    } catch (_) {}
  }

  @override
  Future<void> setPage(String id, int page) async {
    Book updateBookPage(Book b) {
      final validPage = page.clamp(0, b.pages);
      final p = b.pages > 0 ? (validPage / b.pages).clamp(0.0, 1.0) : 0.0;
      return _applyProgressUpdate(b, p);
    }

    final books = await _loadFromCache();
    final updated = [
      for (final b in books)
        if (b.id == id) updateBookPage(b) else b
    ];
    await _saveToCache(updated);

    if (await _saveLocalProgress(updateBookPage, id)) {
      return;
    }

    try {
      final currentBook = updated.firstWhere((b) => b.id == id);
      await _apiClient.patch('/books/$id/reading', body: {
        'currentPage': currentBook.currentPage,
        'totalPages': currentBook.pages,
        'status': _statusToBackend(currentBook.status),
      });
    } catch (_) {}
  }

  @override
  Future<void> updateBookDetails(Book book) async {
    final books = await _loadFromCache();
    final updated = [
      for (final b in books)
        if (b.id == book.id) book else b
    ];
    await _saveToCache(updated);

    if (book.id.startsWith('local_')) {
      await _localDeviceBooksService.saveLocalBook(book);
      return;
    }

    try {
      await _apiClient.put('/books/${book.id}', body: {
        'title': book.title,
        'series': book.series,
        'description': book.description,
        'language': book.genre,
        'publisher': book.publisher ?? book.author,
        'isbn': book.isbn,
        'rating': book.rating,
        'ratingOutOf100': book.ratingOutOf100,
        'spiceRating': book.spiceRating,
        'mood': book.mood,
        'recommendation': book.recommendation,
        'purchasePrice': book.purchasePrice,
        'currency': book.currency,
        'acquisitionMethod': book.acquisitionMethod,
        if (book.purchaseDate != null)
          'purchaseDate': book.purchaseDate!.toIso8601String().split('T').first,
        if (book.startDate != null)
          'startedAt': book.startDate!.toIso8601String().split('T').first,
        if (book.completionDate != null)
          'completedAt':
              book.completionDate!.toIso8601String().split('T').first,
        'tropes': book.tropes.join(','),
        'readingStatus': _statusToBackend(book.status),
        'currentPage': book.currentPage,
        'totalPages': book.pages,
      });
    } catch (_) {}
  }

  @override
  Future<void> addBook(Book book) async {
    if (localOnly) {
      await _localDeviceBooksService.saveLocalBook(
        book.copyWith(
            id: book.id.startsWith('local_') ? book.id : 'local_${book.id}'),
      );
      return;
    }
    final books = await _loadFromCache();
    final updated = [
      book.copyWith(status: book.status, addedAt: DateTime.now()),
      ...books.where((b) => b.id != book.id),
    ];
    await _saveToCache(updated);

    try {
      final res = await _apiClient.post('/books', body: {
        'title': book.title.trim(),
        'description': book.description.trim(),
        'language': book.genre,
        'publisher': book.author,
      });

      if (res is Map<String, dynamic> && res['id'] != null) {
        final serverId = res['id'].toString();
        await _apiClient.patch('/books/$serverId/reading', body: {
          'status': _statusToBackend(book.status),
          'currentPage': book.currentPage,
          'totalPages': book.pages,
        });
      }
    } catch (_) {}
  }

  @override
  Future<List<Book>> getDeletedBooks() async {
    final now = DateTime.now();
    await _localDeviceBooksService.purgeExpiredTrash(now);
    if (localOnly) {
      final locals = await _localDeviceBooksService.getAllStoredLocalBooks();
      final cached = await _loadFromCache();
      final retained =
          cached.where((book) => !book.isTrashExpired(now)).toList();
      if (retained.length != cached.length) await _saveToCache(retained);
      return _mergeWithLocalBooks(retained, locals)
          .where((book) => book.status == ReadingStatus.deleted)
          .toList();
    }
    try {
      final response = await _apiClient.get(
        '/books/deleted',
        timeout: const Duration(seconds: 5),
      );
      if (response is List) {
        final deletedBooks = <Book>[];
        for (final item in response) {
          if (item is Map<String, dynamic>) {
            final bookId = item['id']?.toString() ?? '';
            final prevStatusStr = item['previousReadingStatus']?.toString();
            final previousStatus =
                prevStatusStr != null ? _mapReadingStatus(prevStatusStr) : null;
            final deletedAt = item['deletedAt'] != null
                ? DateTime.tryParse(item['deletedAt'].toString())
                : null;

            double progress = 0.0;
            int totalPages = int.tryParse(
                    (item['totalPages'] ?? item['pages']).toString()) ??
                0;
            int currentPage = 0;
            DateTime? dnfDate;
            String? dnfReason;
            String? dnfNotes;

            try {
              final readingRes = await _apiClient.get(
                '/books/$bookId/reading',
                timeout: const Duration(seconds: 2),
              );
              if (readingRes is Map<String, dynamic>) {
                if (readingRes['progressPercentage'] is num) {
                  progress = ((readingRes['progressPercentage'] as num) / 100.0)
                      .clamp(0.0, 1.0);
                }
                if (readingRes['totalPages'] is int) {
                  totalPages = readingRes['totalPages'] as int;
                }
                if (readingRes['currentPage'] is int) {
                  currentPage = readingRes['currentPage'] as int;
                }
                if (readingRes['dnfAt'] != null) {
                  dnfDate = DateTime.tryParse(readingRes['dnfAt'].toString());
                } else if (readingRes['dnfDate'] != null) {
                  dnfDate = DateTime.tryParse(readingRes['dnfDate'].toString());
                }
                dnfReason = readingRes['dnfReason']?.toString();
                dnfNotes = readingRes['dnfNotes']?.toString();
              }
            } catch (_) {}

            List<BookFile> files = [];
            if (item['files'] is List) {
              files = (item['files'] as List)
                  .whereType<Map<String, dynamic>>()
                  .map((json) => BookFile.fromJson(json))
                  .where((file) => file.id.trim().isNotEmpty)
                  .toList();
            }

            if (files.isEmpty && bookId.isNotEmpty) {
              try {
                final filesResponse = await _apiClient.get(
                  '/books/$bookId/files',
                  timeout: const Duration(seconds: 5),
                );
                if (filesResponse is List) {
                  files = filesResponse
                      .whereType<Map<String, dynamic>>()
                      .map((json) => BookFile.fromJson(json))
                      .where((file) => file.id.trim().isNotEmpty)
                      .toList();
                }
              } catch (_) {}
            }

            final colorList = _generateCoverColors(bookId);
            final bool hasCover = item['hasCover'] == true ||
                (item['coverStorageKey'] != null &&
                    item['coverStorageKey'].toString().isNotEmpty);
            final DateTime? coverUpdatedAt = item['coverUpdatedAt'] != null
                ? DateTime.tryParse(item['coverUpdatedAt'].toString())
                : (item['cover_updated_at'] != null
                    ? DateTime.tryParse(item['cover_updated_at'].toString())
                    : null);
            final String? coverUrl = item['coverUrl']?.toString() ??
                item['coverImageUrl']?.toString() ??
                (hasCover ? '/api/v1/books/$bookId/cover' : null);

            deletedBooks.add(Book(
              id: bookId,
              title: item['title']?.toString() ?? 'Untitled',
              author: item['publisher']?.toString() ?? 'Community Author',
              genre: item['language']?.toString() ?? 'Fiction',
              description:
                  readableMetadata(item['description']?.toString() ?? ''),
              status: ReadingStatus.deleted,
              previousStatus: previousStatus,
              deletedAt: deletedAt,
              progress: progress > 0
                  ? progress
                  : (currentPage > 0 ? (currentPage / totalPages) : 0.0),
              pages: totalPages,
              formats: const [BookFormat.ebook, BookFormat.audiobook],
              files: files,
              addedAt: DateTime.tryParse(item['createdAt']?.toString() ?? '') ??
                  DateTime.now(),
              coverColors: colorList,
              hasCover: hasCover,
              coverUpdatedAt: coverUpdatedAt,
              coverImageUrl: coverUrl,
              dnfDate: dnfDate,
              dnfReason: dnfReason,
              dnfNotes: dnfNotes,
            ));
          }
        }
        final cached = await _loadFromCache();
        final nonDeleted =
            cached.where((b) => b.status != ReadingStatus.deleted).toList();
        await _saveToCache([...nonDeleted, ...deletedBooks]);
        return deletedBooks;
      }
    } catch (_) {}

    final cached = await _loadFromCache();
    return cached.where((b) => b.status == ReadingStatus.deleted).toList();
  }

  @override
  Future<void> moveToDeleted(String id) async {
    if (id.startsWith('local_')) {
      final locals = await _localDeviceBooksService.getAllStoredLocalBooks();
      for (final lb in locals) {
        if (lb.id == id) {
          if (lb.status == ReadingStatus.deleted) return;
          await _localDeviceBooksService.saveLocalBook(
            lb.copyWith(
              status: ReadingStatus.deleted,
              previousStatus: lb.status,
              deletedAt: DateTime.now(),
            ),
          );
          return;
        }
      }
    }
    if (!localOnly) {
      try {
        await _apiClient.delete('/books/$id');
      } catch (_) {}
    }
    final cached = await _loadFromCache();
    final updated = [
      for (final b in cached)
        if (b.id == id && b.status != ReadingStatus.deleted)
          b.copyWith(
            status: ReadingStatus.deleted,
            previousStatus: b.status,
            deletedAt: DateTime.now(),
          )
        else
          b
    ];
    await _saveToCache(updated);
  }

  @override
  Future<void> restoreBook(String id) async {
    if (id.startsWith('local_')) {
      final locals = await _localDeviceBooksService.getAllStoredLocalBooks();
      for (final lb in locals) {
        if (lb.id == id) {
          if (lb.isTrashExpired(DateTime.now())) {
            await _localDeviceBooksService.deleteLocalBook(id);
            throw StateError('The 30-day restore window has ended.');
          }
          if (lb.status != ReadingStatus.deleted) return;
          await _localDeviceBooksService.saveLocalBook(
            lb.copyWith(
              status: (lb.previousStatus != null &&
                      lb.previousStatus != ReadingStatus.deleted)
                  ? lb.previousStatus!
                  : ReadingStatus.wantToRead,
              clearDeletedMetadata: true,
            ),
          );
          return;
        }
      }
    }
    if (!localOnly) {
      try {
        await _apiClient.post('/books/$id/restore');
      } catch (_) {}
    }
    final cached = await _loadFromCache();
    if (localOnly &&
        cached.any(
            (book) => book.id == id && book.isTrashExpired(DateTime.now()))) {
      await permanentlyDeleteBook(id);
      throw StateError('The 30-day restore window has ended.');
    }
    final updated = [
      for (final b in cached)
        if (b.id == id)
          b.copyWith(
            status: (b.previousStatus != null &&
                    b.previousStatus != ReadingStatus.deleted)
                ? b.previousStatus!
                : ReadingStatus.wantToRead,
            clearDeletedMetadata: true,
          )
        else
          b
    ];
    await _saveToCache(updated);
  }

  @override
  Future<void> permanentlyDeleteBook(String id) async {
    if (id.startsWith('local_')) {
      await _localDeviceBooksService.deleteLocalBook(id);
      return;
    }
    if (!localOnly) {
      try {
        await _apiClient.delete('/books/$id/permanent');
      } catch (_) {}
    }
    final cached = await _loadFromCache();
    final updated = cached.where((b) => b.id != id).toList();
    await _saveToCache(updated);
  }

  Future<List<Book>> _loadFromCache() async {
    try {
      final prefs =
          await _accountStore.timeout(const Duration(milliseconds: 500));
      final jsonStr = prefs.getString(_storageKey);
      if (jsonStr != null && jsonStr.isNotEmpty) {
        final decoded = jsonDecode(jsonStr);
        if (decoded is List) {
          final list = decoded
              .map((item) => Book.fromJson(item as Map<String, dynamic>))
              .toList();
          // Filter out legacy sample/placeholder books (IDs starting with 'b' like 'b1'..'b12')
          final cleaned =
              list.where((b) => !RegExp(r'^b\d+$').hasMatch(b.id)).toList();
          if (cleaned.length != list.length) {
            await _saveToCache(cleaned);
          }
          return cleaned;
        }
      }
    } catch (_) {}
    return [];
  }

  Future<void> _saveToCache(List<Book> books) async {
    try {
      final prefs =
          await _accountStore.timeout(const Duration(milliseconds: 100));
      final jsonList = books.map((b) => b.toJson()).toList();
      await prefs.setString(_storageKey, jsonEncode(jsonList));
    } catch (_) {}
  }

  static ReadingStatus _mapReadingStatus(String status) {
    switch (status.toUpperCase()) {
      case 'DELETED':
        return ReadingStatus.deleted;
      case 'CURRENTLY_READING':
        return ReadingStatus.currentlyReading;
      case 'COMPLETED':
        return ReadingStatus.completed;
      case 'ON_HOLD':
        return ReadingStatus.onHold;
      case 'DNF':
        return ReadingStatus.dnf;
      case 'WANT_TO_READ':
      case 'TO_READ':
      default:
        return ReadingStatus.wantToRead;
    }
  }

  static String _statusToBackend(ReadingStatus status) {
    switch (status) {
      case ReadingStatus.deleted:
        return 'DELETED';
      case ReadingStatus.currentlyReading:
        return 'CURRENTLY_READING';
      case ReadingStatus.completed:
        return 'COMPLETED';
      case ReadingStatus.onHold:
        return 'ON_HOLD';
      case ReadingStatus.dnf:
        return 'DNF';
      case ReadingStatus.wantToRead:
      case ReadingStatus.toRead:
        return 'TO_READ';
    }
  }

  static List<Color> _generateCoverColors(String seed) {
    final hash = seed.hashCode.abs();
    final palettes = [
      [const Color(0xFF2B3A55), const Color(0xFF111A2B)],
      [const Color(0xFF7A2E3B), const Color(0xFF3A1219)],
      [const Color(0xFFB5651D), const Color(0xFF5E3210)],
      [const Color(0xFF1F3B4D), const Color(0xFF0B1A24)],
      [const Color(0xFF8C6A5A), const Color(0xFF402E27)],
      [const Color(0xFF2F5D50), const Color(0xFF12302A)],
      [const Color(0xFF5B2A5E), const Color(0xFF22102A)],
    ];
    return palettes[hash % palettes.length];
  }
}
