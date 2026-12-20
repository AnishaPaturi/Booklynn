import '../../features/audiobook/data/models/audio_position.dart';
import '../../features/reader/data/reading_progress_repository.dart';
import '../../features/audiobook/data/repositories/audiobook_repository.dart';
import '../../features/book_discovery/models/discovered_file.dart';
import '../../features/book_discovery/services/file_checksum_service.dart';
import '../../features/book_discovery/services/platform_file_stream_service.dart';
import 'dart:async';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import '../../features/library/data/models/book_metadata.dart';
import '../../features/library/data/models/reconcile_response.dart';
import '../../features/library/data/services/book_upload_service.dart';
import '../models/metadata_text.dart';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:reading_sanctuary_app/core/account_preferences.dart';
import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';
import '../../core/network/dns_retry.dart';
import '../../features/book_discovery/services/local_device_books_service.dart';
import '../models/book.dart';
import 'book_repository.dart';

class HttpBookRepository implements BookRepository {
  late final _accountStore = _preferences();
  final Future<AccountPreferences> Function() _preferences;
  final ApiClient _apiClient;
  final bool localOnly;
  final bool syncLocalImports;
  final bool cloudMetadata;
  final bool metadataOnlyImports;
  List<Book> _sessionBooks = const [];
  final LocalDeviceBooksService _localDeviceBooksService;
  final Future<List<Book>> Function()? legacyAudioBooks;
  final Future<List<Book>> Function()? deletedLegacyAudioBooks;
  static const String _storageKey = 'sanctuary_dynamic_books';
  static const _cloudAttachmentKey = 'booklynn_cloud_attachments_v1';
  static const _trashActionsKey = 'booklynn_cloud_trash_actions_v1';
  static const _retirementsKey = 'booklynn_pending_file_retirements_v1';
  static bool _retired(ReadingStatus status) =>
      status == ReadingStatus.completed || status == ReadingStatus.dnf;
  static final _activeUploads = <String, Future<String>>{};

  Future<String> syncLocalLibrary() async {
    final token = _apiClient.tokenProvider();
    if (!syncLocalImports || token == null || token.isEmpty) {
      return 'Sign in to sync your device library.';
    }
    while (_activeUploads[token] != null) {
      await _activeUploads[token];
    }
    if (_apiClient.tokenProvider() != token) {
      return 'Sync stopped because the account changed.';
    }
    return _uploadLocalAttachments(null, token);
  }

  HttpBookRepository({
    required ApiClient apiClient,
    this.localOnly = false,
    this.syncLocalImports = false,
    this.cloudMetadata = false,
    this.metadataOnlyImports = false,
    this.legacyAudioBooks,
    this.deletedLegacyAudioBooks,
    LocalDeviceBooksService? localDeviceBooksService,
    Future<AccountPreferences> Function()? preferences,
  })  : _apiClient = apiClient,
        _preferences = preferences ?? AccountPreferences.getInstance,
        _localDeviceBooksService =
            localDeviceBooksService ?? LocalDeviceBooksService();

  @override
  Future<List<Book>> getBooks() async {
    await _localDeviceBooksService.purgeExpiredTrash(DateTime.now());
    final cachedBooks = await _loadFromCache();
    final localBooks = await _localDeviceBooksService.getLocalBooks();

    final token = syncLocalImports ? _apiClient.tokenProvider() : null;
    if (syncLocalImports && token != null && token.isNotEmpty) {
      unawaited(_uploadLocalAttachments(localBooks, token));
    }
    if (localOnly && (!syncLocalImports || token == null || token.isEmpty)) {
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
        timeout: const Duration(seconds: 20),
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
        var refreshedLocals = localBooks;
        if (syncLocalImports &&
            token != null &&
            _apiClient.tokenProvider() == token) {
          final prefs = await _accountStore;
          final links = _cloudLinks(prefs);
          final remoteById = {for (final book in serverBooks) book.id: book};
          final storedLocals =
              await _localDeviceBooksService.getAllStoredLocalBooks();
          for (final local in storedLocals) {
            final remoteId = links[local.id] ??
                local.files
                    .map((file) => links[file.id])
                    .whereType<String>()
                    .firstOrNull;
            final remote = remoteById[remoteId];
            if (remoteId == null) continue;
            if ((prefs.getStringList(_trashActionsKey) ?? <String>[])
                .any((entry) => entry.endsWith(':$remoteId'))) continue;
            if (remote == null || local.status == ReadingStatus.deleted) {
              try {
                final state = await _apiClient.get(
                    '/books/$remoteId/deletion-state',
                    timeout: const Duration(seconds: 3));
                if (_apiClient.tokenProvider() != token) break;
                final fresh =
                    (await _localDeviceBooksService.getAllStoredLocalBooks())
                        .where((book) => book.id == local.id)
                        .firstOrNull;
                if (fresh == null ||
                    fresh.status != local.status ||
                    fresh.deletedAt != local.deletedAt ||
                    (prefs.getStringList(_trashActionsKey) ?? <String>[])
                        .any((entry) => entry.endsWith(':$remoteId'))) continue;
                if (state is Map && state['state'] == 'purged') {
                  // Only an explicit account-scoped permanent deletion confirms removal.
                  // Missing or inaccessible remote records never trigger local deletion.
                  await _localDeviceBooksService.deleteLocalBook(local.id);
                } else if (state is Map &&
                    state['state'] == 'trash' &&
                    local.status != ReadingStatus.deleted) {
                  final date = DateTime.tryParse(state['deletedAt'].toString());
                  if (date != null) {
                    await _localDeviceBooksService.saveLocalBook(fresh.copyWith(
                      status: ReadingStatus.deleted,
                      previousStatus: fresh.status,
                      deletedAt: date,
                    ));
                  }
                } else if (state is Map &&
                    state['state'] == 'active' &&
                    remote != null) {
                  await _localDeviceBooksService.saveLocalBook(fresh.copyWith(
                    status: remote.status,
                    clearDeletedMetadata: true,
                  ));
                }
              } catch (_) {
                // Keep the local copy when deletion cannot be confirmed.
              }
              continue;
            }
            if (!metadataOnlyImports && _retired(remote.status) &&
                remote.files.isEmpty &&
                local.files.every((file) => links.containsKey(file.id)) &&
                !(local.files.isEmpty && local.status == remote.status)) {
              await _localDeviceBooksService.saveLocalBook(local.copyWith(
                status: remote.status,
                progress: remote.progress,
                coverImageUrl:
                    local.effectiveCoverUrl ?? remote.effectiveCoverUrl,
                audioDurationSeconds: remote.audioDurationSeconds,
                startDate: remote.startDate ?? local.startDate,
                completionDate: remote.completionDate ?? local.completionDate,
                dnfDate: remote.dnfDate,
                dnfReason: remote.dnfReason,
                dnfNotes: remote.dnfNotes,
                clearDnf: remote.status != ReadingStatus.dnf,
              ));
              await _localDeviceBooksService.removeManagedFiles(local.id,
                  detachReferences: true);
              for (final file in local.files) {
                links.remove(file.id);
              }
              links[local.id] = remoteId;
              await prefs.setString(_cloudAttachmentKey, jsonEncode(links));
              continue;
            }
            if (_shouldAdoptRemoteMetadata(local, remote)) {
              await _localDeviceBooksService.saveLocalBook(
                _mergeLinkedEditions(local, remote)
                    .copyWith(files: local.files),
              );
            }
          }
          refreshedLocals = await _localDeviceBooksService.getLocalBooks();
        }
        return await _mergeWithLocalBooks(serverBooks, refreshedLocals);
      }
    } catch (_) {
      // Offline / guest fallback: continue to return cached + local books
    }

    final cachedActive =
        cachedBooks.where((b) => b.status != ReadingStatus.deleted).toList();
    return _mergeWithLocalBooks(cachedActive, localBooks);
  }

  Future<List<Book>> _mergeWithLocalBooks(
      List<Book> primary, List<Book> localBooks) async {
    if (!syncLocalImports && localBooks.isEmpty)
      return groupBookEditions(primary);
    final prefs = await _accountStore;
    final links =
        syncLocalImports ? _cloudLinks(prefs) : const <String, String>{};
    final pending = prefs.getStringList(_retirementsKey) ?? [];
    final remoteWithFiles = {
      for (final book in primary)
        if (book.files.isNotEmpty) book.id,
    };
    final visibleLocal = localBooks
        .where((book) =>
            pending.contains(book.id) ||
            book.files.isNotEmpty ||
            !remoteWithFiles.contains(links[book.id]))
        .toList();
    final localRemoteIds = {for (final book in visibleLocal) links[book.id]};
    final hiddenRemoteIds = {
      for (final entry in prefs.getStringList(_trashActionsKey) ?? <String>[])
        if (!entry.startsWith('restore:')) entry.split(':').last,
    };
    final remoteById = {for (final book in primary) book.id: book};
    final seenIds = remoteById.keys.toSet();
    return groupBookEditions([
      for (final book in primary)
        if (!localRemoteIds.contains(book.id) &&
            !hiddenRemoteIds.contains(book.id))
          book,
      for (final local in visibleLocal)
        if (!seenIds.contains(local.id))
          _mergeLinkedEditions(local, remoteById[links[local.id]]),
    ]);
  }

  bool _shouldAdoptRemoteMetadata(Book local, Book remote) {
    return local.title != remote.title ||
        local.author != remote.author ||
        local.status != remote.status ||
        local.progress != remote.progress ||
        local.rating != remote.rating ||
        local.ratingOutOf100 != remote.ratingOutOf100 ||
        local.spiceRating != remote.spiceRating ||
        local.mood != remote.mood ||
        local.recommendation != remote.recommendation ||
        local.series != remote.series ||
        local.description != remote.description;
  }

  Book _mergeLinkedEditions(Book local, Book? remote) {
    if (remote == null) return local;
    final files = <String, BookFile>{
      for (final file in remote.files)
        if (!local.files.any((candidate) =>
            candidate.format == file.format &&
            candidate.fileName.isNotEmpty &&
            candidate.fileName == file.fileName &&
            candidate.fileSize > 0 &&
            candidate.fileSize == file.fileSize))
          file.id: file.copyWith(ownerBookId: remote.id),
      for (final file in local.files)
        file.id: file.copyWith(ownerBookId: file.ownerBookId ?? local.id),
    };
    final localIsNewer = local.lastOpenedAt != null &&
        (remote.lastOpenedAt == null ||
            local.lastOpenedAt!.isAfter(remote.lastOpenedAt!));
    final useLocalProgress = localIsNewer && !_retired(remote.status);
    return remote.copyWith(
      id: local.id,
      files: files.values.toList(),
      formats: {...local.formats, ...remote.formats}.toList(),
      coverImageUrl: remote.effectiveCoverUrl ?? local.effectiveCoverUrl,
      hasCover: remote.hasCover || local.hasCover,
      coverUpdatedAt: remote.coverUpdatedAt ?? local.coverUpdatedAt,
      pages: remote.pages > 0 ? remote.pages : local.pages,
      progress: remote.status == ReadingStatus.completed
          ? 1.0
          : (useLocalProgress ? local.progress : remote.progress),
      audioDurationSeconds:
          local.audioDurationSeconds ?? remote.audioDurationSeconds,
    );
  }

  Map<String, String> _cloudLinks(AccountPreferences prefs) {
    try {
      return Map<String, String>.from(
          jsonDecode(prefs.getString(_cloudAttachmentKey) ?? '{}') as Map);
    } on Exception {
      return {};
    }
  }

  Future<void> _queueTrashAction(String id, String action,
      [Book? local]) async {
    if (!syncLocalImports) return;
    final prefs = await _accountStore;
    final links = _cloudLinks(prefs);
    final remoteId = id.startsWith('local_')
        ? links[id] ??
            local?.files
                .map((file) => links[file.id])
                .whereType<String>()
                .firstOrNull
        : id;
    if (remoteId == null) return;
    final actions = prefs.getStringList(_trashActionsKey) ?? [];
    await prefs.setStringList(_trashActionsKey, [
      for (final entry in actions)
        if (!entry.endsWith(':$remoteId')) entry,
      '$action:$remoteId',
    ]);
  }

  Future<void> _syncTrash(
      ApiClient client, AccountPreferences prefs, String token) async {
    for (final entry in prefs.getStringList(_trashActionsKey) ?? <String>[]) {
      if (_apiClient.tokenProvider() != token) return;
      final pieces = entry.split(':');
      if (pieces.length != 2) continue;
      final path = '/books/${pieces.last}';
      try {
        switch (pieces.first) {
          case 'trash':
            await client.delete(path);
          case 'restore':
            await client.post('$path/restore');
          case 'purge':
            await client.delete(path);
            await client.delete('$path/permanent');
        }
      } on NotFoundException {
        // The server already removed the record.
      } on ConflictException {
        if (pieces.first != 'restore') continue;
      } catch (_) {
        continue;
      }
      if (_apiClient.tokenProvider() != token) return;
      await prefs.setStringList(_trashActionsKey, [
        for (final current
            in prefs.getStringList(_trashActionsKey) ?? <String>[])
          if (current != entry) current,
      ]);
    }
  }

  Future<String> _uploadLocalAttachments(
          List<Book>? localBooks, String token) =>
      _activeUploads.putIfAbsent(token, () => _runUpload(localBooks, token));

  Future<String> _runUpload(List<Book>? snapshot, String token) async {
    var uploaded = 0;
    String? failure;
    final sizeErrors = <String>{};
    final transport = http.Client();
    try {
      final prefs = await _accountStore;
      final links = _cloudLinks(prefs);
      final client = ApiClient(
          client: transport,
          baseUrl: _apiClient.baseUrl,
          tokenProvider: () =>
              _apiClient.tokenProvider() == token ? token : null);
      await _syncLegacyAudiobookDeletions(client, prefs, links, token);
      await _syncTrash(client, prefs, token);
      final uploads =
          BookUploadService(apiClient: client, httpClient: transport);
      final localBooks = [
        ...snapshot ?? await _localDeviceBooksService.getAllStoredLocalBooks(),
        ...await legacyAudioBooks?.call() ?? const <Book>[],
      ];
      final seenPaths = <String>{};
      final response = await client.get('/books').catchError((_) => null);
      final cloud = response is List
          ? {
              for (final item in response.whereType<Map<String, dynamic>>())
                item['id'].toString(): item,
            }
          : null;
      final fileInventory = <String, List>{};
      for (final book in localBooks) {
        if (book.status == ReadingStatus.deleted) continue;
        if (_apiClient.tokenProvider() != token)
          return 'Sync stopped because the account changed.';
        String? remoteBookId = links[book.id] ??
            book.files
                .map((file) => links[file.id])
                .whereType<String>()
                .firstOrNull;
        if (remoteBookId != null &&
            cloud != null &&
            !cloud.containsKey(remoteBookId)) {
          try {
            final deletion =
                await client.get('/books/$remoteBookId/deletion-state');
            if (deletion is! Map || deletion['state'] != 'unknown') continue;
            links.remove(book.id);
            for (final file in book.files) {
              links.remove(file.id);
            }
            await prefs.setString(_cloudAttachmentKey, jsonEncode(links));
            remoteBookId = null;
          } catch (_) {
            failure ??=
                '${book.title}: Could not verify the existing cloud record.';
            continue;
          }
        }
        if (metadataOnlyImports && remoteBookId == null) {
          try {
            final metadata = <String, dynamic>{
              'title': book.title,
              'publisher': book.publisher ?? book.author,
              'author': book.author,
              'language': book.genre,
              'description': book.description,
              if (book.isbn != null) 'isbn': book.isbn,
              'readingStatus': _statusToBackend(book.status),
              'currentPage': book.currentPage,
              if (book.pages > 0) 'totalPages': book.pages,
              if ((book.audioDurationSeconds ?? 0) > 0)
                'audioDurationSeconds': book.audioDurationSeconds,
            };
            final fingerprint = book.files
                .map((file) => file.storageKey ?? '')
                .where((key) => key.length == 71 && key.startsWith('sha256:') &&
                    !RegExp('[^a-fA-F0-9]').hasMatch(key.substring(7)))
                .firstOrNull;
            final response = fingerprint == null
                ? await client.post('/books', body: metadata)
                : await client.post('/books/local-fingerprints', body: {
                    'sha256': fingerprint.substring(7).toLowerCase(),
                    'book': metadata,
                  });
            if (_apiClient.tokenProvider() != token)
              return 'Sync stopped because the account changed.';
            if (response is! Map || response['id'] == null) {
              failure ??= 'Could not register book metadata.';
              continue;
            }
            remoteBookId = response['id'].toString();
            links[book.id] = remoteBookId;
            await prefs.setString(_cloudAttachmentKey, jsonEncode(links));
            uploaded++;
          } catch (_) {
            failure ??= 'Could not register book metadata.';
          }
        }
        // Native local-first policy: never send attachment or cover bytes.
        if (metadataOnlyImports) {
          final targetId = remoteBookId;
          if (targetId != null && book.status != ReadingStatus.deleted) {
            for (final file in book.files) {
              final key = file.storageKey ?? '';
              if (key.length != 71 || !key.startsWith('sha256:') ||
                  RegExp('[^a-fA-F0-9]').hasMatch(key.substring(7))) continue;
              if (_apiClient.tokenProvider() != token)
                return 'Sync stopped because the account changed.';
              try {
                final response = await client.post('/books/local-fingerprints', body: {
                  'sha256': key.substring(7).toLowerCase(),
                  'existingBookId': targetId,
                });
                if (_apiClient.tokenProvider() != token)
                  return 'Sync stopped because the account changed.';
                if (response is! Map || response['id']?.toString() != targetId) {
                  failure ??= 'Could not link local attachment.';
                }
              } catch (_) {
                failure ??= 'Could not link local attachment.';
              }
            }
          }
          continue;
        }
        final pending = prefs.getStringList(_retirementsKey) ?? [];
        final needsMetadataRecord = remoteBookId == null &&
            (book.files.isEmpty || _retired(book.status)) &&
            book.status != ReadingStatus.deleted;
        if (pending.contains(book.id) || needsMetadataRecord) {
          try {
            if (needsMetadataRecord && !pending.contains(book.id)) {
              await prefs.setStringList(_retirementsKey, [...pending, book.id]);
            }
            if (remoteBookId == null) {
              final response = await client.post('/books', body: {
                'title': book.title,
                'publisher': book.author,
                'language': book.genre,
                'description': book.description,
                if (book.series != null) 'series': book.series,
                if (book.isbn != null) 'isbn': book.isbn,
                'readingStatus': _statusToBackend(book.status),
                'currentPage': book.currentPage,
                if (book.rating != null) 'rating': book.rating,
                if (book.ratingOutOf100 != null)
                  'ratingOutOf100': book.ratingOutOf100,
                if (book.spiceRating != null) 'spiceRating': book.spiceRating,
                if (book.recommendation != null)
                  'recommendation': book.recommendation,
                if (book.mood != null) 'mood': book.mood,
                if (book.tropes.isNotEmpty) 'tropes': book.tropes.join(','),
                if ((book.audioDurationSeconds ?? 0) > 0)
                  'audioDurationSeconds': book.audioDurationSeconds,
                if (book.pages > 0) 'totalPages': book.pages,
                if (book.startDate != null)
                  'startedAt':
                      book.startDate!.toIso8601String().split('T').first,
                if (book.completionDate != null)
                  'completedAt':
                      book.completionDate!.toIso8601String().split('T').first,
              });
              if (response is! Map || response['id'] == null) continue;
              remoteBookId = response['id'].toString();
            }
            if (_apiClient.tokenProvider() != token)
              return 'Sync stopped because the account changed.';
            links[book.id] = remoteBookId;
            await prefs.setString(_cloudAttachmentKey, jsonEncode(links));
            if (book.id.startsWith('local-audio:') &&
                await _hasCloudTextEdition(client, remoteBookId)) {
              continue;
            }
            await _uploadEmbeddedCover(transport, remoteBookId, book, token);
            if (_retired(book.status)) {
              await client.patch('/books/$remoteBookId/reading', body: {
                'status': _statusToBackend(book.status),
                if (book.pages > 0) 'totalPages': book.pages,
                if (book.status == ReadingStatus.completed && book.pages > 0)
                  'currentPage': book.pages,
                if (book.startDate != null)
                  'startedAt':
                      book.startDate!.toIso8601String().split('T').first,
                if (book.status == ReadingStatus.completed &&
                    book.completionDate != null)
                  'completedAt':
                      book.completionDate!.toIso8601String().split('T').first,
                if (book.dnfDate != null)
                  'dnfAt': book.dnfDate!.toUtc().toIso8601String(),
                if (book.dnfReason != null) 'dnfReason': book.dnfReason,
                if (book.dnfNotes != null) 'dnfNotes': book.dnfNotes,
              });
              if (book.id.startsWith('local_') && book.files.isNotEmpty) {
                try {
                  await _localDeviceBooksService.removeManagedFiles(book.id,
                      detachReferences: true);
                } catch (_) {}
              }
            }
            if (_apiClient.tokenProvider() != token)
              return 'Sync stopped because the account changed.';
            await prefs.setStringList(_retirementsKey, [
              for (final id
                  in prefs.getStringList(_retirementsKey) ?? <String>[])
                if (id != book.id) id,
            ]);
            uploaded++;
          } catch (_) {
            continue;
          }
        }
        if (_retired(book.status) || book.status == ReadingStatus.deleted)
          continue;
        for (final attachment in book.files) {
          if (!seenPaths.add(attachment.id)) continue;
          if (_apiClient.tokenProvider() != token)
            return 'Sync stopped because the account changed.';
          final linkedId = links[attachment.id];
          List? listedFiles;
          if (linkedId != null) {
            try {
              final inline = cloud?[linkedId]?['files'];
              if (inline is List) {
                listedFiles = inline;
              } else {
                listedFiles = fileInventory[linkedId];
                if (listedFiles == null) {
                  final response = await client.get('/books/$linkedId/files');
                  if (response is! List) {
                    failure ??=
                        '${book.title}: Could not verify the cloud files.';
                    continue;
                  }
                  listedFiles = fileInventory[linkedId] = response;
                }
              }
            } catch (_) {
              failure ??= '${book.title}: Could not verify the cloud files.';
              continue;
            }
          }
          final linkedFormatIsMissing = listedFiles is List &&
              !listedFiles.whereType<Map<String, dynamic>>().any((file) =>
                  file['format']?.toString().toLowerCase() ==
                      attachment.format.extensionName ||
                  file['fileFormat']?.toString().toLowerCase() ==
                      attachment.format.extensionName);
          if (linkedId != null && !linkedFormatIsMissing) {
            try {
              await _linkFileProgress(client, prefs, linkedId, attachment,
                  files: listedFiles);
            } catch (_) {
              failure ??= '${book.title}: Could not sync file progress.';
            }
            continue;
          }
          try {
            final isDocumentUri = attachment.id.startsWith('content://') ||
                attachment.id.startsWith('ios-folder://');
            final localFile = File(attachment.id);
            if (!isDocumentUri && !await localFile.exists()) {
              failure ??=
                  '${book.title}: Booklynn can no longer read the file.';
              continue;
            }
            final source = DiscoveredFile(
              id: attachment.id,
              name: attachment.fileName,
              pathOrUri: attachment.id,
              extension: attachment.format.extensionName,
              sizeBytes: isDocumentUri
                  ? attachment.fileSize
                  : await localFile.length(),
              lastModified: book.addedAt,
              parentFolderIdentifier: '',
            );
            checkBookUploadSize(attachment.fileName, source.sizeBytes);
            final key = attachment.storageKey;
            final checksum = key != null && key.startsWith('sha256:')
                ? key.substring('sha256:'.length)
                : await FileChecksumService().computeChecksum(source);
            if (checksum == null || checksum.isEmpty) {
              failure ??= '${book.title}: The device could not read the file.';
              continue;
            }
            final existing = await uploads.reconcileUpload(checksum: checksum);
            if (_apiClient.tokenProvider() != token)
              return 'Sync stopped because the account changed.';
            if (existing.status == ReconcileStatus.alreadyConfirmed &&
                (existing.book?.id.isNotEmpty ?? false)) {
              remoteBookId = existing.book!.id;
            } else {
              var uploadId = existing.uploadId;
              if (uploadId == null) {
                uploadId = await retryDnsLookup(() async {
                  if (_apiClient.tokenProvider() != token) {
                    throw const NetworkException(
                        'Sync stopped because the account changed.');
                  }
                  final selected = await PlatformFileStreamService()
                      .createSelectedBookFile(source);
                  return (await uploads.uploadBook(selected)).uploadId;
                });
              }
              if (_apiClient.tokenProvider() != token)
                return 'Sync stopped because the account changed.';
              if (uploadId == null) {
                failure ??=
                    '${book.title}: The server did not issue an upload ID.';
                continue;
              }
              final remote = await uploads.confirmBook(
                uploadId: uploadId,
                metadata: BookMetadata(
                    title: book.title,
                    author: book.author,
                    genre: book.genre,
                    description: book.description,
                    pages: book.pages > 0 ? book.pages : null,
                    checksum: checksum),
                readingStatus: _statusToBackend(book.status),
                existingBookId: remoteBookId,
              );
              if (remote.id.isEmpty) {
                failure ??=
                    '${book.title}: The server did not confirm the book.';
                continue;
              }
              remoteBookId = remote.id;
            }
            final currentBooks = book.id.startsWith('local-audio:')
                ? await legacyAudioBooks?.call() ?? const <Book>[]
                : await _localDeviceBooksService.getAllStoredLocalBooks();
            final latest = currentBooks
                .where((candidate) => candidate.id == book.id)
                .firstOrNull;
            if (_apiClient.tokenProvider() != token)
              return 'Sync stopped because the account changed.';
            if (latest == null || _retired(latest.status)) {
              links[book.id] = remoteBookId;
              await prefs.setString(_cloudAttachmentKey, jsonEncode(links));
              if (latest != null &&
                  (!book.id.startsWith('local-audio:') ||
                      !await _hasCloudTextEdition(client, remoteBookId))) {
                await client.patch('/books/$remoteBookId/reading',
                    body: {'status': _statusToBackend(latest.status)});
              }
              break;
            }
            links[attachment.id] = remoteBookId;
            links[book.id] = remoteBookId;
            await prefs.setString(_cloudAttachmentKey, jsonEncode(links));
            uploaded++;
            if (!book.id.startsWith('local-audio:') ||
                !await _hasCloudTextEdition(client, remoteBookId)) {
              try {
                await _uploadEmbeddedCover(
                    transport, remoteBookId, latest, token);
              } catch (_) {}
              if (latest.status != ReadingStatus.wantToRead ||
                  latest.startDate != null ||
                  latest.currentPage > 0) {
                await client.patch('/books/$remoteBookId/reading', body: {
                  'status': _statusToBackend(latest.status),
                  if (latest.pages > 0) 'totalPages': latest.pages,
                  if (latest.currentPage > 0 &&
                      (latest.pages <= 0 || latest.currentPage <= latest.pages))
                    'currentPage': latest.currentPage,
                  if (latest.startDate != null)
                    'startedAt':
                        latest.startDate!.toIso8601String().split('T').first,
                });
              }
            }
            await _linkFileProgress(client, prefs, remoteBookId, attachment);
          } on ApiException catch (error) {
            final message = isDnsLookupFailure(error)
                ? 'The phone could not find the Booklynn server. Check your internet connection and retry.'
                : error.message;
            debugPrint(
                'Booklynn file sync: HTTP ${error.statusCode}, DNS failure: ${isDnsLookupFailure(error)}');
            if (error is PayloadTooLargeException) {
              sizeErrors.add(message);
            } else {
              failure ??= '${book.title}: $message';
            }
          } catch (error) {
            debugPrint('Booklynn upload failed: ${error.runtimeType}');
            failure ??= '${book.title}: Could not finish syncing this file.';
          }
        }
      }
    } catch (error) {
      debugPrint('Booklynn library sync failed: ${error.runtimeType}');
      failure ??= 'Could not finish library sync. Your local books are safe.';
    } finally {
      transport.close();
      _activeUploads.remove(token);
    }
    if (failure != null || sizeErrors.isNotEmpty) {
      return [
        'Synced $uploaded file(s).',
        ...sizeErrors,
        if (failure != null) failure,
      ].join('\n');
    }
    return uploaded == 0
        ? 'No new library files to sync.'
        : 'Synced $uploaded file(s).';
  }

  Future<void> _linkFileProgress(ApiClient client, AccountPreferences prefs,
      String remoteId, BookFile attachment,
      {List? files}) async {
    if (attachment.format.isAudio) {
      await _syncAudioPosition(client, prefs, remoteId, attachment);
      return;
    }
    final key = cloudProgressFileKey(attachment.id);
    final response = files ?? await client.get('/books/$remoteId/files');
    if (response is! List) return;
    final candidates = response
        .whereType<Map<String, dynamic>>()
        .map(BookFile.fromJson)
        .where((file) => file.format == attachment.format)
        .toList();
    final exact = candidates
        .where((file) => file.fileName == attachment.fileName)
        .toList();
    final match = exact.length == 1
        ? exact.single
        : candidates.length == 1
            ? candidates.single
            : null;
    if (match != null && match.id.isNotEmpty)
      await prefs.setString(key, match.id);
  }

  Future<void> _syncAudioPosition(ApiClient client, AccountPreferences prefs,
      String remoteId, BookFile attachment) async {
    final raw = prefs.getString(localAudioPositionKey(attachment.id));
    if (raw == null) return;
    final local =
        AudioPosition.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    final marker = 'booklynn_synced_audio_position:${attachment.id}';
    if (prefs.getString(marker) == raw) return;
    final files = await client.get('/books/$remoteId/files');
    if (files is! List) return;
    final candidates = files
        .whereType<Map<String, dynamic>>()
        .map(BookFile.fromJson)
        .where((file) => file.format == attachment.format)
        .toList();
    final mapped = prefs.getString(cloudProgressFileKey(attachment.id));
    final exact = candidates
        .where((file) => file.fileName == attachment.fileName)
        .toList();
    final remote = candidates.where((file) => file.id == mapped).firstOrNull ??
        (exact.length == 1
            ? exact.single
            : candidates.length == 1
                ? candidates.single
                : null);
    if (remote == null || remote.id.isEmpty) return;
    final endpoint = '/books/$remoteId/files/${remote.id}/audio-position';
    try {
      final cached = await client.get(endpoint);
      if (cached is Map<String, dynamic> &&
          !local.updatedAt.isAfter(AudioPosition.fromJson(cached).updatedAt)) {
        await prefs.setString(marker, raw);
        return;
      }
    } on NotFoundException {
      // The title has no cloud listening position yet.
    }
    await client.put(endpoint, body: local.toJson()..remove('updatedAt'));
    await prefs.setString(marker, raw);
  }

  String _serverAuthor(Map<String, dynamic> item) {
    final author = item['author']?.toString().trim();
    if (author != null && author.isNotEmpty) return author;
    final publisher = item['publisher']?.toString().trim();
    return publisher == null || publisher.isEmpty
        ? 'Unknown Author'
        : publisher;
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
        .get('/books/$bookId/reading', timeout: const Duration(seconds: 10))
        .then<dynamic>((v) => v)
        .catchError((_) => null);

    final filesFuture = (files.isEmpty && bookId.isNotEmpty)
        ? _apiClient
            .get('/books/$bookId/files', timeout: const Duration(seconds: 15))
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
      author: _serverAuthor(item),
      genre: item['language']?.toString() ?? 'Fiction',
      description: readableMetadata(item['description']?.toString() ?? ''),
      status: status,
      progress: progress > 0
          ? progress
          : (currentPage > 0 ? (currentPage / totalPages) : 0.0),
      pages: totalPages,
      formats: {
        for (final file in files)
          file.format.isAudio ? BookFormat.audiobook : BookFormat.ebook,
      }.toList(),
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
      audioDurationSeconds: (item['audioDurationSeconds'] as num?)?.toInt(),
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
      rereadCompletions:
          readingRes is Map && readingRes['rereadCompletions'] is List
              ? (readingRes['rereadCompletions'] as List)
                  .map((value) => DateTime.tryParse(value.toString()))
                  .whereType<DateTime>()
                  .toList()
              : const [],
      rereadSessions: readingRes is Map && readingRes['rereadSessions'] is List
          ? (readingRes['rereadSessions'] as List)
              .map((value) => DateTime.tryParse(value.toString()))
              .whereType<DateTime>()
              .toList()
          : const [],
      startDate: item['startedAt'] != null
          ? DateTime.tryParse(item['startedAt'].toString())
          : null,
      completionDate: item['completedAt'] != null
          ? DateTime.tryParse(item['completedAt'].toString())
          : null,
      publisher: item['publisher']?.toString(),
      isbn: item['isbn']?.toString(),
      publicationDate:
          DateTime.tryParse(item['publicationDate']?.toString() ?? ''),
      catalogueEditionId: item['catalogueEditionId']?.toString(),
      originalCoverReferenceUrl: item['originalCoverReferenceUrl']?.toString(),
      favorite: item['favorite'] as bool?,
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
              rereadCompletions: status == ReadingStatus.completed &&
                      lb.status != ReadingStatus.completed &&
                      lb.rereadSessions.isNotEmpty
                  ? [...lb.rereadCompletions, DateTime.now()]
                  : null,
              completionDate: lb.completionDate ??
                  (status == ReadingStatus.completed ? DateTime.now() : null),
              lastOpenedAt: DateTime.now(),
              dnfDate: effectiveDnfDate,
              dnfReason: status == ReadingStatus.dnf ? dnfReason : null,
              dnfNotes: status == ReadingStatus.dnf ? dnfNotes : null,
              clearDnf: status != ReadingStatus.dnf,
            ),
          );
          if (_retired(status)) {
            if (syncLocalImports) {
              final prefs = await _accountStore;
              final links = _cloudLinks(prefs);
              final remoteId = links[id] ??
                  lb.files
                      .map((file) => links[file.id])
                      .whereType<String>()
                      .firstOrNull;
              for (final file in lb.files) {
                links.remove(file.id);
              }
              if (remoteId != null) links[id] = remoteId;
              await prefs.setString(_cloudAttachmentKey, jsonEncode(links));
              await prefs.setStringList(
                  _retirementsKey,
                  {
                    ...?prefs.getStringList(_retirementsKey),
                    id,
                  }.toList());
            }
            await _localDeviceBooksService.removeManagedFiles(id,
                detachReferences: true);
          }
          await _patchRemoteReading(
              id,
              lb.copyWith(
                status: status,
                progress: status == ReadingStatus.completed ? 1.0 : lb.progress,
                completionDate: lb.completionDate ??
                    (status == ReadingStatus.completed ? DateTime.now() : null),
                dnfDate: effectiveDnfDate,
                dnfReason: status == ReadingStatus.dnf ? dnfReason : null,
                dnfNotes: status == ReadingStatus.dnf ? dnfNotes : null,
              ));
          return;
        }
      }
    }

    await _patchRemoteReading(
      id,
      updated.where((b) => b.id == id).firstOrNull ??
          Book(
            id: id,
            title: '',
            author: '',
            genre: '',
            description: '',
            status: status,
            progress: status == ReadingStatus.completed ? 1.0 : 0.0,
            pages: 0,
            formats: const [],
            addedAt: DateTime.now(),
            coverColors: const [],
            dnfDate: effectiveDnfDate,
            dnfReason: dnfReason,
            dnfNotes: dnfNotes,
          ),
    );
  }

  Future<void> _syncLegacyAudiobookDeletions(
    ApiClient client,
    AccountPreferences prefs,
    Map<String, String> links,
    String token,
  ) async {
    final deleted = await deletedLegacyAudioBooks?.call() ?? const <Book>[];
    if (deleted.isEmpty) return;
    final actions = List<String>.from(
        prefs.getStringList(_trashActionsKey) ?? const <String>[]);
    var changed = false;
    for (final audio in deleted) {
      if (_apiClient.tokenProvider() != token) return;
      final remoteId = links[audio.id] ??
          audio.files
              .map((file) => links[file.id])
              .whereType<String>()
              .firstOrNull;
      if (remoteId == null) continue;
      if (actions.any((entry) => entry.endsWith(':$remoteId'))) continue;
      try {
        if (await _hasCloudTextEdition(client, remoteId)) continue;
      } on ApiException {
        continue;
      }
      if (_apiClient.tokenProvider() != token) return;
      actions.add('trash:$remoteId');
      changed = true;
    }
    if (changed) {
      await prefs.setStringList(_trashActionsKey, actions);
    }
  }

  Future<bool> _hasCloudTextEdition(ApiClient client, String remoteId) async {
    final files = await client.get('/books/$remoteId/files');
    if (files is! List) return true;
    return files.whereType<Map<String, dynamic>>().any((item) {
      final format =
          (item['format'] ?? item['fileFormat'])?.toString().toLowerCase();
      return format != null &&
          !BookFileFormat.values
              .any((value) => value.isAudio && value.extensionName == format);
    });
  }

  Future<void> _patchRemoteReading(String id, Book book) async {
    final remoteId = await _reviewBookId(id);
    if (remoteId == null || remoteId.isEmpty) return;
    try {
      final body = <String, dynamic>{
        'status': _statusToBackend(book.status),
        if (book.pages > 0) 'totalPages': book.pages,
        if (book.pages > 0)
          'currentPage': book.currentPage.clamp(0, book.pages)
        else if (book.currentPage > 0)
          'currentPage': book.currentPage,
        if (book.startDate != null)
          'startedAt': book.startDate!.toIso8601String().split('T').first,
        if (book.status == ReadingStatus.completed &&
            book.completionDate != null)
          'completedAt':
              book.completionDate!.toIso8601String().split('T').first,
      };
      if (book.status == ReadingStatus.dnf) {
        if (book.dnfDate != null) {
          body['dnfAt'] = book.dnfDate!.toUtc().toIso8601String();
        }
        if (book.dnfReason != null && book.dnfReason!.isNotEmpty) {
          body['dnfReason'] = book.dnfReason;
        }
        if (book.dnfNotes != null && book.dnfNotes!.isNotEmpty) {
          body['dnfNotes'] = book.dnfNotes;
        }
      }
      await _apiClient.patch('/books/$remoteId/reading', body: body);
    } catch (_) {}
  }

  Book _applyProgressUpdate(Book book, double progress) {
    final clamped = progress.clamp(0.0, 1.0).toDouble();
    final nextStatus = book.status == ReadingStatus.wantToRead && clamped > 0
        ? ReadingStatus.currentlyReading
        : book.status;
    return book.copyWith(
      progress: clamped,
      lastOpenedAt: DateTime.now(),
      status: nextStatus,
      startDate: book.startDate ?? (clamped > 0 ? DateTime.now() : null),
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

  Future<void> setFavorite(String id, bool favorite) async {
    if (id.startsWith('local_')) {
      final saved = await _saveLocalProgress(
          (book) => book.copyWith(favorite: favorite), id);
      if (saved) return;
    }
    await _apiClient.patch('/books/${Uri.encodeComponent(id)}/favorite',
        body: {'favorite': favorite});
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

    Book? updatedLocal;
    if (id.startsWith('local_')) {
      final locals = await _localDeviceBooksService.getAllStoredLocalBooks();
      for (final lb in locals) {
        if (lb.id == id) {
          updatedLocal = _applyProgressUpdate(lb, p);
          await _localDeviceBooksService.saveLocalBook(updatedLocal);
          break;
        }
      }
    }
    final target = updatedLocal ?? updated.where((b) => b.id == id).firstOrNull;
    if (target != null) {
      await _patchRemoteReading(id, target);
    }
  }

  Future<void> recordPdfPage(String id, int page, int total) async {
    if (total < 1 || page < 1 || page > total) return;
    Book apply(Book book) =>
        _applyProgressUpdate(book.copyWith(pages: total), page / total);
    final local = await _saveLocalProgress(apply, id);
    if (!local) {
      final cached = await _loadFromCache();
      await _saveToCache([
        for (final book in cached)
          if (book.id == id) apply(book) else book,
      ]);
    }
    final remoteId = await _reviewBookId(id);
    if (remoteId != null) {
      try {
        await _apiClient.patch('/books/$remoteId/reading', body: {
          'currentPage': page,
          'totalPages': total,
        });
      } catch (_) {
        // The verified page count stays available in the device library.
      }
    }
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

    Book? updatedLocal;
    if (id.startsWith('local_')) {
      final locals = await _localDeviceBooksService.getAllStoredLocalBooks();
      for (final lb in locals) {
        if (lb.id == id) {
          updatedLocal = updateBookPage(lb);
          await _localDeviceBooksService.saveLocalBook(updatedLocal);
          break;
        }
      }
    }
    final target = updatedLocal ?? updated.where((b) => b.id == id).firstOrNull;
    if (target != null) {
      await _patchRemoteReading(id, target);
    }
  }

  Future<void> _uploadEmbeddedCover(
      http.Client transport, String id, Book book, String token) async {
    final rawUrl = book.coverImageUrl;
    if (rawUrl == null || rawUrl.isEmpty || rawUrl.startsWith('/api/')) return;
    List<int>? bytes;
    final uri = Uri.tryParse(rawUrl);
    final data = uri?.data;
    if (data != null && data.isBase64) {
      bytes = data.contentAsBytes();
    } else if (!kIsWeb && !rawUrl.startsWith('http')) {
      final file = File(rawUrl);
      if (await file.exists()) {
        final len = await file.length();
        if (len >= 12 && len <= 5 * 1024 * 1024) {
          bytes = await file.readAsBytes();
        }
      }
    }
    if (bytes == null || bytes.length < 12 || bytes.length > 5 * 1024 * 1024) {
      return;
    }
    final mime = switch (bytes) {
      [0xff, 0xd8, 0xff, ...] => 'jpeg',
      [0x89, 0x50, 0x4e, 0x47, ...] => 'png',
      [0x52, 0x49, 0x46, 0x46, ...] => 'webp',
      _ => null,
    };
    if (mime == null || _apiClient.tokenProvider() != token) return;
    final request = http.MultipartRequest(
      'POST',
      Uri.parse('${_apiClient.baseUrl}/books/$id/cover'),
    )..headers['Authorization'] = 'Bearer $token';
    request.files.add(http.MultipartFile.fromBytes('file', bytes,
        filename: 'cover.$mime', contentType: MediaType('image', mime)));
    final response =
        await transport.send(request).timeout(const Duration(seconds: 30));
    await response.stream.drain<void>();
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw StateError('Cover upload failed with HTTP ${response.statusCode}.');
    }
  }

  Future<void> recordLocalReadingSession(String id) async {
    await _localDeviceBooksService.recordReadingSession(id);
    final book = (await _localDeviceBooksService.getLocalBooks())
        .where((item) => item.id == id)
        .firstOrNull;
    final remoteId = await _reviewBookId(id);
    if (book == null || remoteId == null || book.startDate == null) return;
    try {
      await _apiClient.patch('/books/$remoteId/reading', body: {
        'startedAt': book.startDate!.toIso8601String().split('T').first,
        if (book.status == ReadingStatus.currentlyReading &&
            book.rereadSessions.isNotEmpty)
          'status': 'CURRENTLY_READING',
      });
    } catch (_) {
      // The local record remains available offline.
    }
  }

  Future<String?> _reviewBookId(String id) async {
    if (localOnly && !syncLocalImports) return null;
    if (!id.startsWith('local_')) return id;
    return _cloudLinks(await _accountStore)[id];
  }

  Future<Map<String, dynamic>?> getBookReview(String id) async {
    if (localOnly && !syncLocalImports) {
      final saved = (await _accountStore).getString('booklynn_review.$id');
      return saved == null ? null : jsonDecode(saved) as Map<String, dynamic>;
    }
    final remoteId = await _reviewBookId(id);
    if (remoteId == null) return null;
    try {
      final response = await _apiClient.get('/books/$remoteId/review');
      return Map<String, dynamic>.from(response as Map);
    } on ApiException catch (error) {
      if (error.statusCode == 404) return null;
      rethrow;
    }
  }

  Future<void> saveBookReview(String id, Map<String, dynamic> review) async {
    if (localOnly && !syncLocalImports) {
      await (await _accountStore)
          .setString('booklynn_review.$id', jsonEncode(review));
      return;
    }
    var remoteId = await _reviewBookId(id);
    if (remoteId == null) {
      await syncLocalLibrary();
      remoteId = await _reviewBookId(id);
    }
    if (remoteId == null) {
      throw StateError('Sync this book before saving its review.');
    }
    await _apiClient.put('/books/$remoteId/review', body: review);
  }

  @override
  Future<void> updateBookDetails(Book book) async {
    final books = await _loadFromCache();
    final updated = [
      for (final b in books)
        if (b.id == book.id) book else b
    ];
    await _saveToCache(updated);

    final remoteId = await _reviewBookId(book.id);
    if (book.id.startsWith('local_')) {
      final stored = (await _localDeviceBooksService.getAllStoredLocalBooks())
          .where((entry) => entry.id == book.id)
          .firstOrNull;
      await _localDeviceBooksService.saveLocalBook(
        book.copyWith(files: stored?.files ?? const []),
      );
      if (remoteId == null) return;
    }

    if (remoteId == null) return;
    await _apiClient.put('/books/$remoteId', body: {
      'title': book.title,
      'series': book.series,
      'description': book.description,
      'language': book.genre,
      'publisher': book.publisher ?? book.author,
      if (book.publicationDate != null)
        'publicationDate':
            book.publicationDate!.toIso8601String().split('T').first,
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
        'completedAt': book.completionDate!.toIso8601String().split('T').first,
      'tropes': book.tropes.join(','),
      'readingStatus': _statusToBackend(book.status),
      'currentPage': book.currentPage,
      'totalPages': book.pages,
    });
  }

  Future<String> createCloudBook(Book book) async {
    final token = _apiClient.tokenProvider();
    if (token == null || token.isEmpty) {
      throw const UnauthorizedException('Sign in before adding a book.');
    }
    final response = await _apiClient.post('/books', body: {
      'title': book.title.trim(),
      'description': book.description.trim(),
      'language': book.genre,
      'publisher': book.publisher ?? book.author,
      if (book.publisher != null) 'author': book.author,
      if (book.publicationDate != null)
        'publicationDate':
            book.publicationDate!.toIso8601String().split('T').first,
      'isbn': book.isbn,
      if (book.catalogueEditionId != null)
        'catalogueEditionId': book.catalogueEditionId,
      'readingStatus': _statusToBackend(book.status),
      'currentPage': book.currentPage,
      if (book.pages > 0) 'totalPages': book.pages,
      if (book.startDate != null)
        'startedAt': book.startDate!.toIso8601String().split('T').first,
      if (book.completionDate != null)
        'completedAt': book.completionDate!.toIso8601String().split('T').first,
    });
    final id = response is Map ? response['id']?.toString() : null;
    if (id == null || id.isEmpty) {
      throw const ServerException('Booklynn did not confirm the saved book.');
    }
    if (!metadataOnlyImports && book.coverImageUrl != null &&
        _apiClient.tokenProvider() == token) {
      final transport = http.Client();
      try {
        await _uploadEmbeddedCover(transport, id, book, token);
      } catch (error) {
        debugPrint(
            'The book was saved. Cover upload failed: ${error.runtimeType}');
      } finally {
        transport.close();
      }
    }
    return id;
  }

  @override
  Future<void> addBook(Book book) async {
    if (cloudMetadata) {
      await createCloudBook(book);
      return;
    }
    await addBookAndReturn(book);
  }

  Future<Book> addBookAndReturn(Book book) async {
    if (cloudMetadata) {
      final id = await createCloudBook(book);
      return book.copyWith(id: id);
    }
    if (localOnly) {
      final localBook = book.copyWith(
          id: book.id.startsWith('local_') ? book.id : 'local_${book.id}');
      await _localDeviceBooksService.saveLocalBook(localBook);
      return localBook;
    }

    final res = await _apiClient.post('/books', body: {
      'title': book.title.trim(),
      'description': book.description.trim(),
      'language': book.genre,
      'publisher': book.publisher ?? book.author,
      if (book.publisher != null) 'author': book.author,
      if (book.publicationDate != null)
        'publicationDate':
            book.publicationDate!.toIso8601String().split('T').first,
      if (book.isbn != null) 'isbn': book.isbn,
      if (book.catalogueEditionId != null)
        'catalogueEditionId': book.catalogueEditionId,
      'readingStatus': _statusToBackend(book.status),
      'currentPage': book.currentPage,
      if (book.pages > 0) 'totalPages': book.pages,
      if (book.startDate != null)
        'startedAt': book.startDate!.toIso8601String().split('T').first,
      if (book.completionDate != null)
        'completedAt': book.completionDate!.toIso8601String().split('T').first,
    });

    if (res is! Map<String, dynamic> || res['id'] == null) {
      throw const ServerException('Server did not return a book record.');
    }

    final serverId = res['id'].toString();
    await _apiClient.patch('/books/$serverId/reading', body: {
      'status': _statusToBackend(book.status),
      'currentPage': book.currentPage,
      if (book.pages > 0) 'totalPages': book.pages,
      if (book.startDate != null)
        'startedAt': book.startDate!.toIso8601String().split('T').first,
      if (book.status == ReadingStatus.completed && book.completionDate != null)
        'completedAt': book.completionDate!.toIso8601String().split('T').first,
    });

    final createdBook = book.copyWith(id: serverId);
    final books = await _loadFromCache();
    final updated = [
      createdBook.copyWith(addedAt: DateTime.now()),
      ...books.where((b) => b.id != createdBook.id && b.id != book.id),
    ];
    await _saveToCache(updated);
    return createdBook;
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
      return (await _mergeWithLocalBooks(retained, locals))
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
              author: _serverAuthor(item),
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
          await _queueTrashAction(id, 'trash', lb);
          return;
        }
      }
    }
    await _queueTrashAction(id, 'trash');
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
          await _queueTrashAction(id, 'restore', lb);
          return;
        }
      }
    }
    await _queueTrashAction(id, 'restore');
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
      final books = await _localDeviceBooksService.getAllStoredLocalBooks();
      await _queueTrashAction(
          id, 'purge', books.where((book) => book.id == id).firstOrNull);
      await _localDeviceBooksService.deleteLocalBook(id);
      return;
    }
    await _queueTrashAction(id, 'purge');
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
    if (cloudMetadata) return _sessionBooks;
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
    if (cloudMetadata) {
      _sessionBooks = List.unmodifiable(books);
      return;
    }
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
).hasMatch(key))
                .firstOrNull;
            final response = fingerprint == null
                ? await client.post('/books', body: metadata)
                : await client.post('/books/local-fingerprints', body: {
                    'sha256': fingerprint.substring(7).toLowerCase(),
                    'book': metadata,
                  });
            if (_apiClient.tokenProvider() != token)
              return 'Sync stopped because the account changed.';
            if (response is! Map || response['id'] == null) {
              failure ??= 'Could not register book metadata.';
              continue;
            }
            remoteBookId = response['id'].toString();
            links[book.id] = remoteBookId;
            await prefs.setString(_cloudAttachmentKey, jsonEncode(links));
            uploaded++;
          } catch (_) {
            failure ??= 'Could not register book metadata.';
          }
        }
        // Native local-first policy: never send attachment or cover bytes.
        if (metadataOnlyImports) continue;
        final pending = prefs.getStringList(_retirementsKey) ?? [];
        final needsMetadataRecord = remoteBookId == null &&
            (book.files.isEmpty || _retired(book.status)) &&
            book.status != ReadingStatus.deleted;
        if (pending.contains(book.id) || needsMetadataRecord) {
          try {
            if (needsMetadataRecord && !pending.contains(book.id)) {
              await prefs.setStringList(_retirementsKey, [...pending, book.id]);
            }
            if (remoteBookId == null) {
              final response = await client.post('/books', body: {
                'title': book.title,
                'publisher': book.author,
                'language': book.genre,
                'description': book.description,
                if (book.series != null) 'series': book.series,
                if (book.isbn != null) 'isbn': book.isbn,
                'readingStatus': _statusToBackend(book.status),
                'currentPage': book.currentPage,
                if (book.rating != null) 'rating': book.rating,
                if (book.ratingOutOf100 != null)
                  'ratingOutOf100': book.ratingOutOf100,
                if (book.spiceRating != null) 'spiceRating': book.spiceRating,
                if (book.recommendation != null)
                  'recommendation': book.recommendation,
                if (book.mood != null) 'mood': book.mood,
                if (book.tropes.isNotEmpty) 'tropes': book.tropes.join(','),
                if ((book.audioDurationSeconds ?? 0) > 0)
                  'audioDurationSeconds': book.audioDurationSeconds,
                if (book.pages > 0) 'totalPages': book.pages,
                if (book.startDate != null)
                  'startedAt':
                      book.startDate!.toIso8601String().split('T').first,
                if (book.completionDate != null)
                  'completedAt':
                      book.completionDate!.toIso8601String().split('T').first,
              });
              if (response is! Map || response['id'] == null) continue;
              remoteBookId = response['id'].toString();
            }
            if (_apiClient.tokenProvider() != token)
              return 'Sync stopped because the account changed.';
            links[book.id] = remoteBookId;
            await prefs.setString(_cloudAttachmentKey, jsonEncode(links));
            if (book.id.startsWith('local-audio:') &&
                await _hasCloudTextEdition(client, remoteBookId)) {
              continue;
            }
            await _uploadEmbeddedCover(transport, remoteBookId, book, token);
            if (_retired(book.status)) {
              await client.patch('/books/$remoteBookId/reading', body: {
                'status': _statusToBackend(book.status),
                if (book.pages > 0) 'totalPages': book.pages,
                if (book.status == ReadingStatus.completed && book.pages > 0)
                  'currentPage': book.pages,
                if (book.startDate != null)
                  'startedAt':
                      book.startDate!.toIso8601String().split('T').first,
                if (book.status == ReadingStatus.completed &&
                    book.completionDate != null)
                  'completedAt':
                      book.completionDate!.toIso8601String().split('T').first,
                if (book.dnfDate != null)
                  'dnfAt': book.dnfDate!.toUtc().toIso8601String(),
                if (book.dnfReason != null) 'dnfReason': book.dnfReason,
                if (book.dnfNotes != null) 'dnfNotes': book.dnfNotes,
              });
              if (book.id.startsWith('local_') && book.files.isNotEmpty) {
                try {
                  await _localDeviceBooksService.removeManagedFiles(book.id,
                      detachReferences: true);
                } catch (_) {}
              }
            }
            if (_apiClient.tokenProvider() != token)
              return 'Sync stopped because the account changed.';
            await prefs.setStringList(_retirementsKey, [
              for (final id
                  in prefs.getStringList(_retirementsKey) ?? <String>[])
                if (id != book.id) id,
            ]);
            uploaded++;
          } catch (_) {
            continue;
          }
        }
        if (_retired(book.status) || book.status == ReadingStatus.deleted)
          continue;
        for (final attachment in book.files) {
          if (!seenPaths.add(attachment.id)) continue;
          if (_apiClient.tokenProvider() != token)
            return 'Sync stopped because the account changed.';
          final linkedId = links[attachment.id];
          List? listedFiles;
          if (linkedId != null) {
            try {
              final inline = cloud?[linkedId]?['files'];
              if (inline is List) {
                listedFiles = inline;
              } else {
                listedFiles = fileInventory[linkedId];
                if (listedFiles == null) {
                  final response = await client.get('/books/$linkedId/files');
                  if (response is! List) {
                    failure ??=
                        '${book.title}: Could not verify the cloud files.';
                    continue;
                  }
                  listedFiles = fileInventory[linkedId] = response;
                }
              }
            } catch (_) {
              failure ??= '${book.title}: Could not verify the cloud files.';
              continue;
            }
          }
          final linkedFormatIsMissing = listedFiles is List &&
              !listedFiles.whereType<Map<String, dynamic>>().any((file) =>
                  file['format']?.toString().toLowerCase() ==
                      attachment.format.extensionName ||
                  file['fileFormat']?.toString().toLowerCase() ==
                      attachment.format.extensionName);
          if (linkedId != null && !linkedFormatIsMissing) {
            try {
              await _linkFileProgress(client, prefs, linkedId, attachment,
                  files: listedFiles);
            } catch (_) {
              failure ??= '${book.title}: Could not sync file progress.';
            }
            continue;
          }
          try {
            final isDocumentUri = attachment.id.startsWith('content://') ||
                attachment.id.startsWith('ios-folder://');
            final localFile = File(attachment.id);
            if (!isDocumentUri && !await localFile.exists()) {
              failure ??=
                  '${book.title}: Booklynn can no longer read the file.';
              continue;
            }
            final source = DiscoveredFile(
              id: attachment.id,
              name: attachment.fileName,
              pathOrUri: attachment.id,
              extension: attachment.format.extensionName,
              sizeBytes: isDocumentUri
                  ? attachment.fileSize
                  : await localFile.length(),
              lastModified: book.addedAt,
              parentFolderIdentifier: '',
            );
            checkBookUploadSize(attachment.fileName, source.sizeBytes);
            final key = attachment.storageKey;
            final checksum = key != null && key.startsWith('sha256:')
                ? key.substring('sha256:'.length)
                : await FileChecksumService().computeChecksum(source);
            if (checksum == null || checksum.isEmpty) {
              failure ??= '${book.title}: The device could not read the file.';
              continue;
            }
            final existing = await uploads.reconcileUpload(checksum: checksum);
            if (_apiClient.tokenProvider() != token)
              return 'Sync stopped because the account changed.';
            if (existing.status == ReconcileStatus.alreadyConfirmed &&
                (existing.book?.id.isNotEmpty ?? false)) {
              remoteBookId = existing.book!.id;
            } else {
              var uploadId = existing.uploadId;
              if (uploadId == null) {
                uploadId = await retryDnsLookup(() async {
                  if (_apiClient.tokenProvider() != token) {
                    throw const NetworkException(
                        'Sync stopped because the account changed.');
                  }
                  final selected = await PlatformFileStreamService()
                      .createSelectedBookFile(source);
                  return (await uploads.uploadBook(selected)).uploadId;
                });
              }
              if (_apiClient.tokenProvider() != token)
                return 'Sync stopped because the account changed.';
              if (uploadId == null) {
                failure ??=
                    '${book.title}: The server did not issue an upload ID.';
                continue;
              }
              final remote = await uploads.confirmBook(
                uploadId: uploadId,
                metadata: BookMetadata(
                    title: book.title,
                    author: book.author,
                    genre: book.genre,
                    description: book.description,
                    pages: book.pages > 0 ? book.pages : null,
                    checksum: checksum),
                readingStatus: _statusToBackend(book.status),
                existingBookId: remoteBookId,
              );
              if (remote.id.isEmpty) {
                failure ??=
                    '${book.title}: The server did not confirm the book.';
                continue;
              }
              remoteBookId = remote.id;
            }
            final currentBooks = book.id.startsWith('local-audio:')
                ? await legacyAudioBooks?.call() ?? const <Book>[]
                : await _localDeviceBooksService.getAllStoredLocalBooks();
            final latest = currentBooks
                .where((candidate) => candidate.id == book.id)
                .firstOrNull;
            if (_apiClient.tokenProvider() != token)
              return 'Sync stopped because the account changed.';
            if (latest == null || _retired(latest.status)) {
              links[book.id] = remoteBookId;
              await prefs.setString(_cloudAttachmentKey, jsonEncode(links));
              if (latest != null &&
                  (!book.id.startsWith('local-audio:') ||
                      !await _hasCloudTextEdition(client, remoteBookId))) {
                await client.patch('/books/$remoteBookId/reading',
                    body: {'status': _statusToBackend(latest.status)});
              }
              break;
            }
            links[attachment.id] = remoteBookId;
            links[book.id] = remoteBookId;
            await prefs.setString(_cloudAttachmentKey, jsonEncode(links));
            uploaded++;
            if (!book.id.startsWith('local-audio:') ||
                !await _hasCloudTextEdition(client, remoteBookId)) {
              try {
                await _uploadEmbeddedCover(
                    transport, remoteBookId, latest, token);
              } catch (_) {}
              if (latest.status != ReadingStatus.wantToRead ||
                  latest.startDate != null ||
                  latest.currentPage > 0) {
                await client.patch('/books/$remoteBookId/reading', body: {
                  'status': _statusToBackend(latest.status),
                  if (latest.pages > 0) 'totalPages': latest.pages,
                  if (latest.currentPage > 0 &&
                      (latest.pages <= 0 || latest.currentPage <= latest.pages))
                    'currentPage': latest.currentPage,
                  if (latest.startDate != null)
                    'startedAt':
                        latest.startDate!.toIso8601String().split('T').first,
                });
              }
            }
            await _linkFileProgress(client, prefs, remoteBookId, attachment);
          } on ApiException catch (error) {
            final message = isDnsLookupFailure(error)
                ? 'The phone could not find the Booklynn server. Check your internet connection and retry.'
                : error.message;
            debugPrint(
                'Booklynn file sync: HTTP ${error.statusCode}, DNS failure: ${isDnsLookupFailure(error)}');
            if (error is PayloadTooLargeException) {
              sizeErrors.add(message);
            } else {
              failure ??= '${book.title}: $message';
            }
          } catch (error) {
            debugPrint('Booklynn upload failed: ${error.runtimeType}');
            failure ??= '${book.title}: Could not finish syncing this file.';
          }
        }
      }
    } catch (error) {
      debugPrint('Booklynn library sync failed: ${error.runtimeType}');
      failure ??= 'Could not finish library sync. Your local books are safe.';
    } finally {
      transport.close();
      _activeUploads.remove(token);
    }
    if (failure != null || sizeErrors.isNotEmpty) {
      return [
        'Synced $uploaded file(s).',
        ...sizeErrors,
        if (failure != null) failure,
      ].join('\n');
    }
    return uploaded == 0
        ? 'No new library files to sync.'
        : 'Synced $uploaded file(s).';
  }

  Future<void> _linkFileProgress(ApiClient client, AccountPreferences prefs,
      String remoteId, BookFile attachment,
      {List? files}) async {
    if (attachment.format.isAudio) {
      await _syncAudioPosition(client, prefs, remoteId, attachment);
      return;
    }
    final key = cloudProgressFileKey(attachment.id);
    final response = files ?? await client.get('/books/$remoteId/files');
    if (response is! List) return;
    final candidates = response
        .whereType<Map<String, dynamic>>()
        .map(BookFile.fromJson)
        .where((file) => file.format == attachment.format)
        .toList();
    final exact = candidates
        .where((file) => file.fileName == attachment.fileName)
        .toList();
    final match = exact.length == 1
        ? exact.single
        : candidates.length == 1
            ? candidates.single
            : null;
    if (match != null && match.id.isNotEmpty)
      await prefs.setString(key, match.id);
  }

  Future<void> _syncAudioPosition(ApiClient client, AccountPreferences prefs,
      String remoteId, BookFile attachment) async {
    final raw = prefs.getString(localAudioPositionKey(attachment.id));
    if (raw == null) return;
    final local =
        AudioPosition.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    final marker = 'booklynn_synced_audio_position:${attachment.id}';
    if (prefs.getString(marker) == raw) return;
    final files = await client.get('/books/$remoteId/files');
    if (files is! List) return;
    final candidates = files
        .whereType<Map<String, dynamic>>()
        .map(BookFile.fromJson)
        .where((file) => file.format == attachment.format)
        .toList();
    final mapped = prefs.getString(cloudProgressFileKey(attachment.id));
    final exact = candidates
        .where((file) => file.fileName == attachment.fileName)
        .toList();
    final remote = candidates.where((file) => file.id == mapped).firstOrNull ??
        (exact.length == 1
            ? exact.single
            : candidates.length == 1
                ? candidates.single
                : null);
    if (remote == null || remote.id.isEmpty) return;
    final endpoint = '/books/$remoteId/files/${remote.id}/audio-position';
    try {
      final cached = await client.get(endpoint);
      if (cached is Map<String, dynamic> &&
          !local.updatedAt.isAfter(AudioPosition.fromJson(cached).updatedAt)) {
        await prefs.setString(marker, raw);
        return;
      }
    } on NotFoundException {
      // The title has no cloud listening position yet.
    }
    await client.put(endpoint, body: local.toJson()..remove('updatedAt'));
    await prefs.setString(marker, raw);
  }

  String _serverAuthor(Map<String, dynamic> item) {
    final author = item['author']?.toString().trim();
    if (author != null && author.isNotEmpty) return author;
    final publisher = item['publisher']?.toString().trim();
    return publisher == null || publisher.isEmpty
        ? 'Unknown Author'
        : publisher;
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
        .get('/books/$bookId/reading', timeout: const Duration(seconds: 10))
        .then<dynamic>((v) => v)
        .catchError((_) => null);

    final filesFuture = (files.isEmpty && bookId.isNotEmpty)
        ? _apiClient
            .get('/books/$bookId/files', timeout: const Duration(seconds: 15))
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
      author: _serverAuthor(item),
      genre: item['language']?.toString() ?? 'Fiction',
      description: readableMetadata(item['description']?.toString() ?? ''),
      status: status,
      progress: progress > 0
          ? progress
          : (currentPage > 0 ? (currentPage / totalPages) : 0.0),
      pages: totalPages,
      formats: {
        for (final file in files)
          file.format.isAudio ? BookFormat.audiobook : BookFormat.ebook,
      }.toList(),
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
      audioDurationSeconds: (item['audioDurationSeconds'] as num?)?.toInt(),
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
      rereadCompletions:
          readingRes is Map && readingRes['rereadCompletions'] is List
              ? (readingRes['rereadCompletions'] as List)
                  .map((value) => DateTime.tryParse(value.toString()))
                  .whereType<DateTime>()
                  .toList()
              : const [],
      rereadSessions: readingRes is Map && readingRes['rereadSessions'] is List
          ? (readingRes['rereadSessions'] as List)
              .map((value) => DateTime.tryParse(value.toString()))
              .whereType<DateTime>()
              .toList()
          : const [],
      startDate: item['startedAt'] != null
          ? DateTime.tryParse(item['startedAt'].toString())
          : null,
      completionDate: item['completedAt'] != null
          ? DateTime.tryParse(item['completedAt'].toString())
          : null,
      publisher: item['publisher']?.toString(),
      isbn: item['isbn']?.toString(),
      publicationDate:
          DateTime.tryParse(item['publicationDate']?.toString() ?? ''),
      catalogueEditionId: item['catalogueEditionId']?.toString(),
      originalCoverReferenceUrl: item['originalCoverReferenceUrl']?.toString(),
      favorite: item['favorite'] as bool?,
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
              rereadCompletions: status == ReadingStatus.completed &&
                      lb.status != ReadingStatus.completed &&
                      lb.rereadSessions.isNotEmpty
                  ? [...lb.rereadCompletions, DateTime.now()]
                  : null,
              completionDate: lb.completionDate ??
                  (status == ReadingStatus.completed ? DateTime.now() : null),
              lastOpenedAt: DateTime.now(),
              dnfDate: effectiveDnfDate,
              dnfReason: status == ReadingStatus.dnf ? dnfReason : null,
              dnfNotes: status == ReadingStatus.dnf ? dnfNotes : null,
              clearDnf: status != ReadingStatus.dnf,
            ),
          );
          if (_retired(status)) {
            if (syncLocalImports) {
              final prefs = await _accountStore;
              final links = _cloudLinks(prefs);
              final remoteId = links[id] ??
                  lb.files
                      .map((file) => links[file.id])
                      .whereType<String>()
                      .firstOrNull;
              for (final file in lb.files) {
                links.remove(file.id);
              }
              if (remoteId != null) links[id] = remoteId;
              await prefs.setString(_cloudAttachmentKey, jsonEncode(links));
              await prefs.setStringList(
                  _retirementsKey,
                  {
                    ...?prefs.getStringList(_retirementsKey),
                    id,
                  }.toList());
            }
            await _localDeviceBooksService.removeManagedFiles(id,
                detachReferences: true);
          }
          await _patchRemoteReading(
              id,
              lb.copyWith(
                status: status,
                progress: status == ReadingStatus.completed ? 1.0 : lb.progress,
                completionDate: lb.completionDate ??
                    (status == ReadingStatus.completed ? DateTime.now() : null),
                dnfDate: effectiveDnfDate,
                dnfReason: status == ReadingStatus.dnf ? dnfReason : null,
                dnfNotes: status == ReadingStatus.dnf ? dnfNotes : null,
              ));
          return;
        }
      }
    }

    await _patchRemoteReading(
      id,
      updated.where((b) => b.id == id).firstOrNull ??
          Book(
            id: id,
            title: '',
            author: '',
            genre: '',
            description: '',
            status: status,
            progress: status == ReadingStatus.completed ? 1.0 : 0.0,
            pages: 0,
            formats: const [],
            addedAt: DateTime.now(),
            coverColors: const [],
            dnfDate: effectiveDnfDate,
            dnfReason: dnfReason,
            dnfNotes: dnfNotes,
          ),
    );
  }

  Future<void> _syncLegacyAudiobookDeletions(
    ApiClient client,
    AccountPreferences prefs,
    Map<String, String> links,
    String token,
  ) async {
    final deleted = await deletedLegacyAudioBooks?.call() ?? const <Book>[];
    if (deleted.isEmpty) return;
    final actions = List<String>.from(
        prefs.getStringList(_trashActionsKey) ?? const <String>[]);
    var changed = false;
    for (final audio in deleted) {
      if (_apiClient.tokenProvider() != token) return;
      final remoteId = links[audio.id] ??
          audio.files
              .map((file) => links[file.id])
              .whereType<String>()
              .firstOrNull;
      if (remoteId == null) continue;
      if (actions.any((entry) => entry.endsWith(':$remoteId'))) continue;
      try {
        if (await _hasCloudTextEdition(client, remoteId)) continue;
      } on ApiException {
        continue;
      }
      if (_apiClient.tokenProvider() != token) return;
      actions.add('trash:$remoteId');
      changed = true;
    }
    if (changed) {
      await prefs.setStringList(_trashActionsKey, actions);
    }
  }

  Future<bool> _hasCloudTextEdition(ApiClient client, String remoteId) async {
    final files = await client.get('/books/$remoteId/files');
    if (files is! List) return true;
    return files.whereType<Map<String, dynamic>>().any((item) {
      final format =
          (item['format'] ?? item['fileFormat'])?.toString().toLowerCase();
      return format != null &&
          !BookFileFormat.values
              .any((value) => value.isAudio && value.extensionName == format);
    });
  }

  Future<void> _patchRemoteReading(String id, Book book) async {
    final remoteId = await _reviewBookId(id);
    if (remoteId == null || remoteId.isEmpty) return;
    try {
      final body = <String, dynamic>{
        'status': _statusToBackend(book.status),
        if (book.pages > 0) 'totalPages': book.pages,
        if (book.pages > 0)
          'currentPage': book.currentPage.clamp(0, book.pages)
        else if (book.currentPage > 0)
          'currentPage': book.currentPage,
        if (book.startDate != null)
          'startedAt': book.startDate!.toIso8601String().split('T').first,
        if (book.status == ReadingStatus.completed &&
            book.completionDate != null)
          'completedAt':
              book.completionDate!.toIso8601String().split('T').first,
      };
      if (book.status == ReadingStatus.dnf) {
        if (book.dnfDate != null) {
          body['dnfAt'] = book.dnfDate!.toUtc().toIso8601String();
        }
        if (book.dnfReason != null && book.dnfReason!.isNotEmpty) {
          body['dnfReason'] = book.dnfReason;
        }
        if (book.dnfNotes != null && book.dnfNotes!.isNotEmpty) {
          body['dnfNotes'] = book.dnfNotes;
        }
      }
      await _apiClient.patch('/books/$remoteId/reading', body: body);
    } catch (_) {}
  }

  Book _applyProgressUpdate(Book book, double progress) {
    final clamped = progress.clamp(0.0, 1.0).toDouble();
    final nextStatus = book.status == ReadingStatus.wantToRead && clamped > 0
        ? ReadingStatus.currentlyReading
        : book.status;
    return book.copyWith(
      progress: clamped,
      lastOpenedAt: DateTime.now(),
      status: nextStatus,
      startDate: book.startDate ?? (clamped > 0 ? DateTime.now() : null),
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

  Future<void> setFavorite(String id, bool favorite) async {
    if (id.startsWith('local_')) {
      final saved = await _saveLocalProgress(
          (book) => book.copyWith(favorite: favorite), id);
      if (saved) return;
    }
    await _apiClient.patch('/books/${Uri.encodeComponent(id)}/favorite',
        body: {'favorite': favorite});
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

    Book? updatedLocal;
    if (id.startsWith('local_')) {
      final locals = await _localDeviceBooksService.getAllStoredLocalBooks();
      for (final lb in locals) {
        if (lb.id == id) {
          updatedLocal = _applyProgressUpdate(lb, p);
          await _localDeviceBooksService.saveLocalBook(updatedLocal);
          break;
        }
      }
    }
    final target = updatedLocal ?? updated.where((b) => b.id == id).firstOrNull;
    if (target != null) {
      await _patchRemoteReading(id, target);
    }
  }

  Future<void> recordPdfPage(String id, int page, int total) async {
    if (total < 1 || page < 1 || page > total) return;
    Book apply(Book book) =>
        _applyProgressUpdate(book.copyWith(pages: total), page / total);
    final local = await _saveLocalProgress(apply, id);
    if (!local) {
      final cached = await _loadFromCache();
      await _saveToCache([
        for (final book in cached)
          if (book.id == id) apply(book) else book,
      ]);
    }
    final remoteId = await _reviewBookId(id);
    if (remoteId != null) {
      try {
        await _apiClient.patch('/books/$remoteId/reading', body: {
          'currentPage': page,
          'totalPages': total,
        });
      } catch (_) {
        // The verified page count stays available in the device library.
      }
    }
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

    Book? updatedLocal;
    if (id.startsWith('local_')) {
      final locals = await _localDeviceBooksService.getAllStoredLocalBooks();
      for (final lb in locals) {
        if (lb.id == id) {
          updatedLocal = updateBookPage(lb);
          await _localDeviceBooksService.saveLocalBook(updatedLocal);
          break;
        }
      }
    }
    final target = updatedLocal ?? updated.where((b) => b.id == id).firstOrNull;
    if (target != null) {
      await _patchRemoteReading(id, target);
    }
  }

  Future<void> _uploadEmbeddedCover(
      http.Client transport, String id, Book book, String token) async {
    final rawUrl = book.coverImageUrl;
    if (rawUrl == null || rawUrl.isEmpty || rawUrl.startsWith('/api/')) return;
    List<int>? bytes;
    final uri = Uri.tryParse(rawUrl);
    final data = uri?.data;
    if (data != null && data.isBase64) {
      bytes = data.contentAsBytes();
    } else if (!kIsWeb && !rawUrl.startsWith('http')) {
      final file = File(rawUrl);
      if (await file.exists()) {
        final len = await file.length();
        if (len >= 12 && len <= 5 * 1024 * 1024) {
          bytes = await file.readAsBytes();
        }
      }
    }
    if (bytes == null || bytes.length < 12 || bytes.length > 5 * 1024 * 1024) {
      return;
    }
    final mime = switch (bytes) {
      [0xff, 0xd8, 0xff, ...] => 'jpeg',
      [0x89, 0x50, 0x4e, 0x47, ...] => 'png',
      [0x52, 0x49, 0x46, 0x46, ...] => 'webp',
      _ => null,
    };
    if (mime == null || _apiClient.tokenProvider() != token) return;
    final request = http.MultipartRequest(
      'POST',
      Uri.parse('${_apiClient.baseUrl}/books/$id/cover'),
    )..headers['Authorization'] = 'Bearer $token';
    request.files.add(http.MultipartFile.fromBytes('file', bytes,
        filename: 'cover.$mime', contentType: MediaType('image', mime)));
    final response =
        await transport.send(request).timeout(const Duration(seconds: 30));
    await response.stream.drain<void>();
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw StateError('Cover upload failed with HTTP ${response.statusCode}.');
    }
  }

  Future<void> recordLocalReadingSession(String id) async {
    await _localDeviceBooksService.recordReadingSession(id);
    final book = (await _localDeviceBooksService.getLocalBooks())
        .where((item) => item.id == id)
        .firstOrNull;
    final remoteId = await _reviewBookId(id);
    if (book == null || remoteId == null || book.startDate == null) return;
    try {
      await _apiClient.patch('/books/$remoteId/reading', body: {
        'startedAt': book.startDate!.toIso8601String().split('T').first,
        if (book.status == ReadingStatus.currentlyReading &&
            book.rereadSessions.isNotEmpty)
          'status': 'CURRENTLY_READING',
      });
    } catch (_) {
      // The local record remains available offline.
    }
  }

  Future<String?> _reviewBookId(String id) async {
    if (localOnly && !syncLocalImports) return null;
    if (!id.startsWith('local_')) return id;
    return _cloudLinks(await _accountStore)[id];
  }

  Future<Map<String, dynamic>?> getBookReview(String id) async {
    if (localOnly && !syncLocalImports) {
      final saved = (await _accountStore).getString('booklynn_review.$id');
      return saved == null ? null : jsonDecode(saved) as Map<String, dynamic>;
    }
    final remoteId = await _reviewBookId(id);
    if (remoteId == null) return null;
    try {
      final response = await _apiClient.get('/books/$remoteId/review');
      return Map<String, dynamic>.from(response as Map);
    } on ApiException catch (error) {
      if (error.statusCode == 404) return null;
      rethrow;
    }
  }

  Future<void> saveBookReview(String id, Map<String, dynamic> review) async {
    if (localOnly && !syncLocalImports) {
      await (await _accountStore)
          .setString('booklynn_review.$id', jsonEncode(review));
      return;
    }
    var remoteId = await _reviewBookId(id);
    if (remoteId == null) {
      await syncLocalLibrary();
      remoteId = await _reviewBookId(id);
    }
    if (remoteId == null) {
      throw StateError('Sync this book before saving its review.');
    }
    await _apiClient.put('/books/$remoteId/review', body: review);
  }

  @override
  Future<void> updateBookDetails(Book book) async {
    final books = await _loadFromCache();
    final updated = [
      for (final b in books)
        if (b.id == book.id) book else b
    ];
    await _saveToCache(updated);

    final remoteId = await _reviewBookId(book.id);
    if (book.id.startsWith('local_')) {
      final stored = (await _localDeviceBooksService.getAllStoredLocalBooks())
          .where((entry) => entry.id == book.id)
          .firstOrNull;
      await _localDeviceBooksService.saveLocalBook(
        book.copyWith(files: stored?.files ?? const []),
      );
      if (remoteId == null) return;
    }

    if (remoteId == null) return;
    await _apiClient.put('/books/$remoteId', body: {
      'title': book.title,
      'series': book.series,
      'description': book.description,
      'language': book.genre,
      'publisher': book.publisher ?? book.author,
      if (book.publicationDate != null)
        'publicationDate':
            book.publicationDate!.toIso8601String().split('T').first,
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
        'completedAt': book.completionDate!.toIso8601String().split('T').first,
      'tropes': book.tropes.join(','),
      'readingStatus': _statusToBackend(book.status),
      'currentPage': book.currentPage,
      'totalPages': book.pages,
    });
  }

  Future<String> createCloudBook(Book book) async {
    final token = _apiClient.tokenProvider();
    if (token == null || token.isEmpty) {
      throw const UnauthorizedException('Sign in before adding a book.');
    }
    final response = await _apiClient.post('/books', body: {
      'title': book.title.trim(),
      'description': book.description.trim(),
      'language': book.genre,
      'publisher': book.publisher ?? book.author,
      if (book.publisher != null) 'author': book.author,
      if (book.publicationDate != null)
        'publicationDate':
            book.publicationDate!.toIso8601String().split('T').first,
      'isbn': book.isbn,
      if (book.catalogueEditionId != null)
        'catalogueEditionId': book.catalogueEditionId,
      'readingStatus': _statusToBackend(book.status),
      'currentPage': book.currentPage,
      if (book.pages > 0) 'totalPages': book.pages,
      if (book.startDate != null)
        'startedAt': book.startDate!.toIso8601String().split('T').first,
      if (book.completionDate != null)
        'completedAt': book.completionDate!.toIso8601String().split('T').first,
    });
    final id = response is Map ? response['id']?.toString() : null;
    if (id == null || id.isEmpty) {
      throw const ServerException('Booklynn did not confirm the saved book.');
    }
    if (!metadataOnlyImports && book.coverImageUrl != null &&
        _apiClient.tokenProvider() == token) {
      final transport = http.Client();
      try {
        await _uploadEmbeddedCover(transport, id, book, token);
      } catch (error) {
        debugPrint(
            'The book was saved. Cover upload failed: ${error.runtimeType}');
      } finally {
        transport.close();
      }
    }
    return id;
  }

  @override
  Future<void> addBook(Book book) async {
    if (cloudMetadata) {
      await createCloudBook(book);
      return;
    }
    await addBookAndReturn(book);
  }

  Future<Book> addBookAndReturn(Book book) async {
    if (cloudMetadata) {
      final id = await createCloudBook(book);
      return book.copyWith(id: id);
    }
    if (localOnly) {
      final localBook = book.copyWith(
          id: book.id.startsWith('local_') ? book.id : 'local_${book.id}');
      await _localDeviceBooksService.saveLocalBook(localBook);
      return localBook;
    }

    final res = await _apiClient.post('/books', body: {
      'title': book.title.trim(),
      'description': book.description.trim(),
      'language': book.genre,
      'publisher': book.publisher ?? book.author,
      if (book.publisher != null) 'author': book.author,
      if (book.publicationDate != null)
        'publicationDate':
            book.publicationDate!.toIso8601String().split('T').first,
      if (book.isbn != null) 'isbn': book.isbn,
      if (book.catalogueEditionId != null)
        'catalogueEditionId': book.catalogueEditionId,
      'readingStatus': _statusToBackend(book.status),
      'currentPage': book.currentPage,
      if (book.pages > 0) 'totalPages': book.pages,
      if (book.startDate != null)
        'startedAt': book.startDate!.toIso8601String().split('T').first,
      if (book.completionDate != null)
        'completedAt': book.completionDate!.toIso8601String().split('T').first,
    });

    if (res is! Map<String, dynamic> || res['id'] == null) {
      throw const ServerException('Server did not return a book record.');
    }

    final serverId = res['id'].toString();
    await _apiClient.patch('/books/$serverId/reading', body: {
      'status': _statusToBackend(book.status),
      'currentPage': book.currentPage,
      if (book.pages > 0) 'totalPages': book.pages,
      if (book.startDate != null)
        'startedAt': book.startDate!.toIso8601String().split('T').first,
      if (book.status == ReadingStatus.completed && book.completionDate != null)
        'completedAt': book.completionDate!.toIso8601String().split('T').first,
    });

    final createdBook = book.copyWith(id: serverId);
    final books = await _loadFromCache();
    final updated = [
      createdBook.copyWith(addedAt: DateTime.now()),
      ...books.where((b) => b.id != createdBook.id && b.id != book.id),
    ];
    await _saveToCache(updated);
    return createdBook;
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
      return (await _mergeWithLocalBooks(retained, locals))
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
              author: _serverAuthor(item),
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
          await _queueTrashAction(id, 'trash', lb);
          return;
        }
      }
    }
    await _queueTrashAction(id, 'trash');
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
          await _queueTrashAction(id, 'restore', lb);
          return;
        }
      }
    }
    await _queueTrashAction(id, 'restore');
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
      final books = await _localDeviceBooksService.getAllStoredLocalBooks();
      await _queueTrashAction(
          id, 'purge', books.where((book) => book.id == id).firstOrNull);
      await _localDeviceBooksService.deleteLocalBook(id);
      return;
    }
    await _queueTrashAction(id, 'purge');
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
    if (cloudMetadata) return _sessionBooks;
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
    if (cloudMetadata) {
      _sessionBooks = List.unmodifiable(books);
      return;
    }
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
