import '../../core/services/widget_routes.dart';
import '../bookshelf/presentation/providers/book_size_provider.dart';
import '../audiobook/services/audiobook_artwork_uri.dart';
import '../audiobook/data/repositories/audiobook_repository.dart';
import '../analytics/application/analytics_providers.dart';
import '../authentication/presentation/providers/auth_provider.dart';
import 'package:reading_sanctuary_app/core/account_preferences.dart';
import '../audiobook/presentation/providers/audiobook_provider.dart';
import '../audiobook/presentation/providers/audiobook_providers.dart';
import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import '../../shared/models/book.dart';
import '../audiobook/data/models/audiobook.dart';
import '../audiobook/presentation/providers/audiobook_library_provider.dart';
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/services/ios_widget_service.dart';
import '../../core/services/widget_data_builders.dart';
import '../../core/services/widget_snapshot_service.dart';
import '../../app/theme/app_theme.dart';
import '../bookshelf/application/bookshelf_widget_snapshot.dart';
import '../bookshelf/data/models/decor_catalog.dart';
import '../bookshelf/presentation/providers/bookshelf_provider.dart';
import '../bookshelf/presentation/widgets/figurine_studio_modal.dart';
import '../../core/sync/providers/sync_providers.dart';
import '../../core/widgets/clay_components.dart';
import '../home/presentation/widgets/reader_sidebar.dart';
import '../reader/presentation/providers/reader_provider.dart';
import '../reader/presentation/providers/reader_settings_provider.dart';
import '../../shared/services/http_book_repository.dart';
import '../../shared/services/providers.dart';
import '../reader/data/models/reader_position.dart';
import '../reader/domain/reading_progress.dart';
import '../reader/presentation/providers/reading_progress_provider.dart';
import '../audiobook/presentation/widgets/mini_audio_player.dart';
import '../book_discovery/providers/book_discovery_providers.dart';
import '../book_discovery/services/platform_file_stream_service.dart';
import '../library/data/models/selected_book_file.dart';
import '../library/presentation/providers/book_upload_provider.dart';
import '../library/data/services/local_book_import_service.dart';
import '../home/presentation/providers/home_reading_progress_provider.dart';

class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key, required this.location, required this.child});
  final String location;
  final Widget child;

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell>
    with WidgetsBindingObserver {
  static const _pagesWithMenu = {
    '/home',
    '/dashboard',
    '/library',
    '/bookshelves',
    '/audiobooks',
    '/discover',
    '/reading',
    '/favorites',
    '/profile',
    '/settings',
    '/journal',
  };
  static const _pagesWithMobileBar = {
    '/home',
    '/dashboard',
    '/library',
    '/bookshelves',
    '/audiobooks',
    '/discover',
    '/reading',
    '/favorites',
    '/profile',
    '/settings',
    '/library/discover',
    '/audiobooks/settings',
    '/audiobooks/history',
    '/audiobooks/bookmarks',
    '/voice-recorder',
  };

  final _navigationScaffold = GlobalKey<ScaffoldState>();
  static const _widgets = MethodChannel('booklynn/launcher_widgets');

  bool _openingExternalFile = false;

  Future<void> _openExternalFiles() async {
    if (!mounted || _openingExternalFile) return;
    _openingExternalFile = true;
    try {
      while (mounted) {
        final file = await _widgets.invokeMapMethod<String, dynamic>(
          'takeExternalFile',
        );
        if (!mounted || file == null) return;
        final importer = ref.read(bookUploadServiceProvider);
        if (importer is! LocalBookImportService) return;
        final account = ref.read(authNotifierProvider).user?.id;
        final path = file['path'] as String;
        final extension = file['extension'] as String;
        final size = (file['size'] as num).toInt();
        final isContent = path.startsWith('content://');
        String? uploadId;
        try {
          final metadata = await importer.uploadBook(SelectedBookFile(
            name: file['name'] as String,
            extension: extension,
            size: size,
            path: isContent ? null : path,
            readStream: isContent
                ? PlatformFileStreamService()
                    .streamAndroidContentUri(path, size)
                : null,
          ));
          uploadId = metadata.uploadId!;
          if (!mounted || ref.read(authNotifierProvider).user?.id != account) {
            return;
          }
          final book = await importer.confirmBook(
            uploadId: uploadId,
            metadata: metadata,
            readingStatus: 'wantToRead',
          );
          if (!mounted || ref.read(authNotifierProvider).user?.id != account) {
            return;
          }
          ref.invalidate(booksProvider);
          final attachment = book.files.firstWhere(
            (item) => item.format.extensionName == extension,
          );
          if (attachment.format.isAudio) {
            unawaited(context.pushNamed<void>('listen', pathParameters: {
              'bookId': book.id,
              'fileId': attachment.id,
            }));
          } else {
            final route = Uri(
              pathSegments: ['', 'reader', book.id, attachment.id],
              queryParameters: {
                'title': book.title,
                'format': attachment.format.label
              },
            );
            unawaited(context.push<void>(route.toString()));
          }
        } finally {
          if (uploadId != null) await importer.discard(uploadId);
        }
      }
    } catch (error) {
      if (mounted) {
        final message =
            error is PlatformException ? error.message : error.toString();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(message ?? 'Could not open this attachment.')),
        );
      }
    } finally {
      _openingExternalFile = false;
    }
  }

  Future<void> _openWidgetTarget() async {
    try {
      final route = await _widgets.invokeMethod<String>('takeRoute');
      if (!mounted || route == null || !isAllowedWidgetRoute(route)) return;
      var targetRoute = route;
      final parsed = Uri.tryParse(route);
      if (parsed != null &&
          parsed.path == '/voice-recorder' &&
          (parsed.queryParameters['dictate'] == '1' ||
              parsed.queryParameters['dictate'] == 'true')) {
        targetRoute = parsed.replace(queryParameters: {
          ...parsed.queryParameters,
          'ts': DateTime.now().microsecondsSinceEpoch.toString(),
        }).toString();
      }
      if (targetRoute.startsWith('/audiobooks/') ||
          targetRoute.startsWith('/listen/') ||
          targetRoute.startsWith('/reader/') ||
          targetRoute.startsWith('/book/')) {
        unawaited(context.push(targetRoute));
      } else {
        context.go(targetRoute);
      }
    } on PlatformException catch (_) {}
  }

  final Set<String> _cachedEpubWidgetKeys = {};
  final Set<String> _cachedPdfWidgetKeys = {};
  bool _syncingWidgetPositions = false;
  Timer? _bookshelfSnapshotTimer;
  final _lastShelfPaths = <(String, String), String>{};
  Timer? _shelfRetry;
  int _shelfFailures = 0;
  bool _publishingBookshelves = false;
  bool _bookshelfRepublishQueued = false;

  Future<void> _syncWidgetReaderPositionsToApp() async {
    if (!mounted ||
        _syncingWidgetPositions ||
        kIsWeb ||
        defaultTargetPlatform != TargetPlatform.iOS ||
        !ref.read(authNotifierProvider).isAuthenticated) {
      return;
    }
    final owner = ref.read(authNotifierProvider).user?.id;
    bool active() =>
        mounted &&
        owner != null &&
        ref.read(authNotifierProvider).user?.id == owner;
    if (!active()) return;
    _syncingWidgetPositions = true;
    try {
      final widgetPositions =
          await IOSWidgetService.getAllWidgetReaderPositions();
      if (!active() || widgetPositions.isEmpty) return;
      final books = ref.read(booksProvider).valueOrNull;
      if (books == null || books.isEmpty) return;
      final prefs = await AccountPreferences.getInstance();
      if (!mounted) return;

      final readerRepo = ref.read(readerRepositoryProvider);
      final progressRepo = ref.read(readingProgressRepositoryProvider);
      final bookRepo = ref.read(bookRepositoryProvider);
      var anyUpdated = false;

      for (final entry in widgetPositions.entries) {
        if (!active()) return;
        final fileId = entry.key;
        final widgetPos = entry.value;
        final page = (widgetPos['page'] as num?)?.toInt();
        if (page == null || page < 1) continue;
        final widgetUpdatedMs =
            (widgetPos['updatedAtMs'] as num?)?.toInt() ?? 0;
        final localTs = int.tryParse(
                prefs.getString('sanctuary_reader_pos_${fileId}_ts') ?? '') ??
            0;
        if (widgetUpdatedMs <= localTs) continue;

        Book? ownerBook;
        BookFile? ownerFile;
        for (final book in books) {
          for (final file in book.files) {
            if (file.id == fileId) {
              ownerBook = book;
              ownerFile = file;
              break;
            }
          }
          if (ownerFile != null) break;
        }
        if (ownerBook == null || ownerFile == null) continue;

        final ownerBookId = ownerFile.ownerBookId ?? ownerBook.id;
        final totalPages = (widgetPos['totalPages'] as num?)?.toInt() ??
            (ownerBook.pages > 0 ? ownerBook.pages : null);
        final format =
            (widgetPos['format'] as String? ?? ownerFile.format.label)
                .toUpperCase();
        final progress = (widgetPos['progress'] as num?)?.toDouble() ??
            (totalPages != null && totalPages > 0
                ? (page * 100.0 / totalPages).clamp(0.0, 100.0).toDouble()
                : 0.0);
        final spineIndex = (widgetPos['spineIndex'] as num?)?.toInt();
        final textAnchor = widgetPos['textAnchor'] as String?;

        final rp = ReaderPosition(
          locationType: format == 'EPUB' ? 'EPUB_WIDGET_ANCHOR' : 'PDF_PAGE',
          locationValue: format == 'EPUB' ? 'widget:${page - 1}' : 'page=$page',
          pageNumber: page,
          totalPages: totalPages,
          spineIndex: spineIndex,
          textAnchor: textAnchor,
          progressPercentage: progress,
        );
        await readerRepo.savePosition(
          bookId: ownerBookId,
          fileId: fileId,
          position: rp,
        );
        if (!active()) return;
        if (widgetUpdatedMs > 0) {
          await prefs.setString(
            'sanctuary_reader_pos_${fileId}_ts',
            widgetUpdatedMs.toString(),
          );
        }

        final updatedAt = widgetUpdatedMs > 0
            ? DateTime.fromMillisecondsSinceEpoch(widgetUpdatedMs)
            : DateTime.now();
        if (!active()) return;
        await progressRepo.saveProgress(
          fileId,
          ReadingProgress(
            bookFileId: fileId,
            format: format,
            currentPage: page,
            totalPages: totalPages,
            progressPercentage: progress,
            lastOpenedAt: updatedAt,
            updatedAt: updatedAt,
          ),
          syncRemote: !ownerBookId.startsWith('local_'),
        );

        if (!active()) return;
        if (format == 'PDF' &&
            totalPages != null &&
            totalPages > 0 &&
            bookRepo is HttpBookRepository) {
          await bookRepo.recordPdfPage(ownerBookId, page, totalPages);
        } else if (progress > 0) {
          await bookRepo.updateProgress(
            ownerBookId,
            (progress / 100.0).clamp(0.0, 1.0),
          );
        }
        anyUpdated = true;
      }

      if (anyUpdated && mounted) {
        ref.invalidate(homeReadingProgressProvider);
        ref.invalidate(booksProvider);
      }
    } catch (e) {
      debugPrint('Could not sync widget reader positions: $e');
    } finally {
      _syncingWidgetPositions = false;
    }
  }

  int _catalogGeneration = 0;
  Future<void> _publishWidgetCatalog() async {
    if (!mounted || !nativeWidgetsEnabled) return;
    final widgetAccountId = ref.read(authNotifierProvider).user?.id;
    if (widgetAccountId == null || widgetAccountId.isEmpty) return;
    final generation = ++_catalogGeneration;
    final books = ref.read(booksProvider).asData?.value;
    if (books == null) return;
    final audiobooks = ref.read(visibleLocalAudiobooksProvider);
    final attached = ref.read(attachedLibraryAudioProvider);
    final playback = ref.read(audiobookProvider);
    final currentlyPlaying = playback.currentTrack?.bookId;
    final standalonePlayback = ref.read(audiobookPlaybackServiceProvider);
    final standaloneBookId = standalonePlayback.currentBook?.id;
    final standalonePlaying = standalonePlayback.player?.playing == true;
    final audiobookDs = ref.read(audiobookLocalDatasourceProvider);
    final readingProgress = ref.read(homeProgressByFileIdProvider);
    final downloadManager = ref.read(downloadManagerProvider);
    final authToken = ref.read(authTokenProvider);
    final isIos = !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;
    final widgetPositions = isIos
        ? await IOSWidgetService.getAllWidgetReaderPositions()
        : const <String, Map<String, dynamic>>{};
    final prefs = await AccountPreferences.getInstance();
    if (!mounted) return;
    bool hasAudioProgress(BookFile file) {
      try {
        final stored = prefs.getString(localAudioPositionKey(file.id));
        if (stored == null) return false;
        final progress = jsonDecode(stored) as Map;
        return progress['isCompleted'] != true &&
            ((progress['positionMs'] as num?) ?? 0) > 0;
      } catch (_) {
        return false;
      }
    }

    Future<String?> widgetCover(String? cover) async {
      final resolved = isIos ? IOSWidgetService.resolveCoverUrl(cover) : cover;
      final uri = await audiobookArtworkUri(resolved);
      return uri?.scheme == 'file' ? uri!.toFilePath() : uri?.toString();
    }

    // Widget eligibility matches the app's Currently Reading shelf exactly:
    // only status==currentlyReading, valid PDF/EPUB attachments, not deleted.
    // The complete eligible catalogue is published; widgets paginate it.
    final widgetBooks = CurrentlyReadingFilter.eligibleBooks(books);
    final widgetDarkTheme = ref.read(themeProvider) == AppThemeChoice.dark;

    final pdfEntries = <Map<String, dynamic>>[];
    final activeEpubCacheKeys = <String>{};
    for (final book in widgetBooks) {
      for (final file in book.files) {
        if (file.format != BookFileFormat.pdf &&
            file.format != BookFileFormat.epub) continue;
        final isAndroidLocal = file.id.startsWith('/') ||
            file.id.startsWith('content://') ||
            (file.storageKey?.startsWith('content://') ?? false);
        if (!isIos && !isAndroidLocal) continue;
        final ownerBookId = file.ownerBookId ?? book.id;
        final localPath = file.id.startsWith('/')
            ? file.id
            : (downloadManager.getLocalFilePath(file.id) ??
                ((file.storageKey?.startsWith('/') ?? false)
                    ? file.storageKey
                    : null));
        final progress = readingProgress[file.id];
        final progressUpdatedMs =
            progress?.updatedAt?.millisecondsSinceEpoch ?? 0;
        final widgetPos = widgetPositions[file.id];
        final widgetUpdatedMs =
            (widgetPos?['updatedAtMs'] as num?)?.toInt() ?? 0;
        final widgetPage = (widgetPos?['page'] as num?)?.toInt();
        final widgetTotal = (widgetPos?['totalPages'] as num?)?.toInt();

        var resolvedPage = progress?.currentPage ??
            (book.pages > 0 && book.progress > 0
                ? (book.progress * book.pages).round().clamp(1, book.pages)
                : 1);
        if (resolvedPage < 1) resolvedPage = 1;
        var resolvedTotal = progress?.totalPages ?? book.pages;
        var resolvedUpdatedMs = progressUpdatedMs;

        if (widgetPage != null &&
            widgetPage >= 1 &&
            widgetUpdatedMs >= progressUpdatedMs) {
          resolvedPage = widgetPage;
          if (widgetTotal != null && widgetTotal > 0) {
            resolvedTotal = widgetTotal;
          }
          resolvedUpdatedMs = widgetUpdatedMs;
        }

        if (isIos &&
            file.format == BookFileFormat.epub &&
            localPath != null &&
            localPath.isNotEmpty) {
          final cacheKey = '${file.id}:$localPath';
          activeEpubCacheKeys.add(cacheKey);
          if (_cachedEpubWidgetKeys.add(cacheKey)) {
            IOSWidgetService.ensureEpubWidgetPagesCached(
              accountId: widgetAccountId,
              percentage: progress?.progressPercentage,
              fileId: file.id,
              localFilePath: localPath,
              currentPage: resolvedPage,
            );
          }
        }
        if (isIos &&
            file.format == BookFileFormat.pdf &&
            localPath != null &&
            localPath.isNotEmpty) {
          final cacheKey = '${file.id}:$localPath';
          activeEpubCacheKeys.add(cacheKey);
          if (_cachedPdfWidgetKeys.add(cacheKey)) {
            try {
              await _widgets.invokeMethod<void>('cacheReaderPages', {
                'accountId': widgetAccountId,
                'fileId': file.id,
                'localFilePath': localPath,
                'currentPage': resolvedPage,
                'format': 'PDF',
              });
            } on MissingPluginException {
              // Native bridge unavailable in test hosts.
            } on PlatformException {
              _cachedPdfWidgetKeys.remove(cacheKey);
            }
          }
        }

        final route = Uri(
          pathSegments: ['', 'reader', ownerBookId, file.id],
          queryParameters: {
            'title': book.title,
            'format': file.format.label,
          },
        ).toString();
        final downloaded = localPath != null && localPath.isNotEmpty;
        pdfEntries.add({
          'id': file.id,
          'fileId': file.id,
          'bookId': ownerBookId,
          'path': localPath ?? file.id,
          if (localPath != null && localPath.isNotEmpty) 'localPath': localPath,
          'downloaded': downloaded,
          'title': book.title,
          'format': file.format.label,
          'route': route,
          'page': resolvedPage,
          if (progress != null) 'overallProgress': progress.progressPercentage,
          'totalPages': resolvedTotal,
          if (resolvedUpdatedMs > 0) 'updatedAtMs': resolvedUpdatedMs,
          if (isIos) 'cover': (await widgetCover(book.effectiveCoverUrl)) ?? '',
        });
      }
    }
    pdfEntries.sort((a, b) => ((b['updatedAtMs'] as int?) ?? 0)
        .compareTo((a['updatedAtMs'] as int?) ?? 0));
    // If a book leaves Currently Reading its native cache is evicted; allow a
    // future re-entry to enqueue extraction again.
    _cachedEpubWidgetKeys.retainWhere(activeEpubCacheKeys.contains);
    _cachedPdfWidgetKeys.retainWhere(activeEpubCacheKeys.contains);

    final listeningEntries = <Map<String, dynamic>>[];

    final activeStandalone = <Audiobook>[
      for (final book in audiobooks)
        if (book.status == AudiobookStatus.current ||
            book.id == standaloneBookId)
          book,
    ]..sort((a, b) {
        final aCurrent = a.id == standaloneBookId ? 0 : 1;
        final bCurrent = b.id == standaloneBookId ? 0 : 1;
        if (aCurrent != bCurrent) return aCurrent.compareTo(bCurrent);
        final aProg =
            audiobookDs.getProgress(a.id)?.lastListenedAt ?? a.dateAdded;
        final bProg =
            audiobookDs.getProgress(b.id)?.lastListenedAt ?? b.dateAdded;
        return bProg.compareTo(aProg);
      });

    for (final book in activeStandalone) {
      final isLive = book.id == standaloneBookId;
      final saved = audiobookDs.getProgress(book.id);
      final posMs = isLive
          ? (standalonePlayback.player?.position.inMilliseconds ??
              saved?.positionMs ??
              0)
          : (saved?.positionMs ?? 0);
      final durMs = isLive
          ? (standalonePlayback.player?.duration?.inMilliseconds ??
              book.totalDurationMs)
          : (saved?.totalDurationMs ?? book.totalDurationMs);
      listeningEntries.add({
        'id': book.id,
        'title': book.title,
        'author': book.author,
        'cover': await widgetCover(book.coverPath),
        'route': '/audiobooks/${Uri.encodeComponent(book.id)}/player',
        'isPlaying': isLive && standalonePlaying,
        'positionMs': posMs,
        'durationMs': durMs,
      });
    }

    final activeAttached = <MapEntry<Book, BookFile>>[];
    for (final book in attached.values) {
      if (book.status == ReadingStatus.completed ||
          book.status == ReadingStatus.dnf ||
          book.status == ReadingStatus.deleted) {
        continue;
      }
      final audioFiles = book.files.where((f) => f.format.isAudio).toList();
      int rank(BookFile f) {
        if (f.id == playback.currentTrack?.id ||
            f.id == playback.currentTrack?.filePath) return 1 << 53;
        return readingProgress[f.id]?.updatedAt?.millisecondsSinceEpoch ??
            (hasAudioProgress(f) ? 1 : 0);
      }

      final file = audioFiles.isEmpty
          ? null
          : audioFiles.reduce((a, b) => rank(a) >= rank(b) ? a : b);
      if (file == null) continue;
      final fileProgress = readingProgress[file.id];
      final isActive = book.id == currentlyPlaying ||
          (currentlyPlaying != null && file.ownerBookId == currentlyPlaying) ||
          book.status == ReadingStatus.currentlyReading ||
          hasAudioProgress(file) ||
          (fileProgress?.isListeningInProgress ?? false) ||
          book.lastOpenedAt != null ||
          book.progress > 0;
      if (isActive) {
        activeAttached.add(MapEntry(book, file));
      }
    }
    activeAttached.sort((a, b) {
      final aLive = a.key.id == currentlyPlaying ? 0 : 1;
      final bLive = b.key.id == currentlyPlaying ? 0 : 1;
      if (aLive != bLive) return aLive.compareTo(bLive);
      final aStatus = a.key.status == ReadingStatus.currentlyReading ? 0 : 1;
      final bStatus = b.key.status == ReadingStatus.currentlyReading ? 0 : 1;
      if (aStatus != bStatus) return aStatus.compareTo(bStatus);
      final aTime = a.key.lastOpenedAt ?? a.key.addedAt;
      final bTime = b.key.lastOpenedAt ?? b.key.addedAt;
      return bTime.compareTo(aTime);
    });

    for (final entry in activeAttached) {
      final book = entry.key;
      final file = entry.value;
      final isLive = book.id == currentlyPlaying ||
          file.ownerBookId == currentlyPlaying && currentlyPlaying != null;
      final fileProgress = readingProgress[file.id];
      int posMs = isLive
          ? playback.position.inMilliseconds
          : (fileProgress?.audioPositionMs ?? 0);
      int durMs = isLive
          ? playback.duration.inMilliseconds
          : (fileProgress?.audioDurationMs ??
              ((file.durationSeconds ?? 0) * 1000));
      if (!isLive && posMs == 0) {
        try {
          final stored = prefs.getString(localAudioPositionKey(file.id));
          if (stored != null) {
            final map = jsonDecode(stored) as Map;
            posMs = (map['positionMs'] as num?)?.toInt() ?? 0;
            if (durMs == 0) durMs = (map['durationMs'] as num?)?.toInt() ?? 0;
          }
        } catch (_) {}
      }
      final item = {
        'id': book.id,
        'title': book.title,
        'author': book.author,
        'cover': await widgetCover(isLive
            ? playback.currentTrack?.coverUrl ?? book.effectiveCoverUrl
            : book.effectiveCoverUrl),
        'route': Uri(
          path:
              '/listen/${Uri.encodeComponent(file.ownerBookId ?? book.id)}/${Uri.encodeComponent(file.id)}',
          queryParameters: {
            'title': book.title,
            'author': book.author,
            'format': file.format.label,
          },
        ).toString(),
        'isPlaying': isLive && playback.isPlaying,
        'positionMs': posMs,
        'durationMs': durMs,
      };
      if (isLive && playback.isPlaying) {
        listeningEntries.insert(0, item);
      } else {
        listeningEntries.add(item);
      }
    }

    if (!mounted ||
        generation != _catalogGeneration ||
        ref.read(authNotifierProvider).user?.id != widgetAccountId) return;
    try {
      await _widgets.invokeMethod<void>('updateCatalog', {
        'accountId': widgetAccountId,
        if (isIos && authToken != null && authToken.isNotEmpty)
          'authToken': authToken,
        'pdfs': jsonEncode(pdfEntries),
        'listening': jsonEncode(listeningEntries),
      });
    } on PlatformException catch (error) {
      debugPrint('Could not refresh launcher widgets: ${error.code}');
    } on MissingPluginException {
      // Launcher bridge unavailable in non-mobile/test hosts.
    }

    if (!mounted ||
        generation != _catalogGeneration ||
        ref.read(authNotifierProvider).user?.id != widgetAccountId) return;
    if (!kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS)) {
      await WidgetSnapshotService.publish(
        kind: WidgetKinds.reader,
        accountId: widgetAccountId,
        darkTheme: widgetDarkTheme,
        data: {
          'catalogCount': pdfEntries.length,
          'downloadedCount':
              pdfEntries.where((e) => e['downloaded'] == true).length,
          'selectedFileId': ref.read(homeProgressByFileIdProvider).isNotEmpty
              ? (pdfEntries.isNotEmpty ? pdfEntries.first['fileId'] : '')
              : '',
          'availability': pdfEntries.isEmpty ? 'empty' : 'ok',
        },
      );
      if (!mounted ||
          generation != _catalogGeneration ||
          ref.read(authNotifierProvider).user?.id != widgetAccountId) return;
      await WidgetSnapshotService.publish(
        kind: WidgetKinds.shelf,
        accountId: widgetAccountId,
        darkTheme: widgetDarkTheme,
        data: {
          'books': [
            for (final item in listeningEntries)
              {
                'id': item['id'],
                'title': item['title'],
                'author': item['author'],
                if (!isIos) 'cover': item['cover'],
                'route': item['route'],
              },
          ],
          'availability': listeningEntries.isEmpty ? 'empty' : 'ok',
        },
      );
      _scheduleBookshelfSnapshot();
    }
  }

  void _scheduleBookshelfSnapshot() {
    _bookshelfSnapshotTimer?.cancel();
    _bookshelfSnapshotTimer =
        Timer(const Duration(milliseconds: 700), _publishBookshelfWidgets);
  }

  Future<void> _publishBookshelfWidgets() async {
    if (!mounted || kIsWeb) return;
    if (defaultTargetPlatform != TargetPlatform.android &&
        defaultTargetPlatform != TargetPlatform.iOS) return;
    if (_publishingBookshelves) {
      _bookshelfRepublishQueued = true;
      return;
    }
    _publishingBookshelves = true;
    try {
      final signedIn = ref.read(authNotifierProvider).isAuthenticated;
      final accountId = ref.read(authNotifierProvider).user?.id;
      final darkTheme = ref.read(themeProvider) == AppThemeChoice.dark;
      if (!signedIn || accountId == null || accountId.isEmpty) {
        await WidgetSnapshotService.publish(
          kind: WidgetKinds.bookshelf,
          accountId: accountId,
          signedIn: false,
          darkTheme: darkTheme,
          availability: 'signedOut',
          data: const {'shelves': []},
        );
        return;
      }
      final shelves = ref.read(bookshelfListNotifierProvider).asData?.value;
      final allBooks = ref.read(catalogBooksProvider).asData?.value;
      if (shelves == null ||
          allBooks == null ||
          ref.read(booksProvider).isLoading) return;
      final decor = ref.read(shelfDecorProvider);
      final figurines = ref.read(shelfFigurinesProvider);
      var failed = false;
      final shelfPayloads = <Map<String, dynamic>>[];
      for (final shelf in shelves) {
        final shelfIds = shelf.bookIds.toSet();
        final books = allBooks
            .where((book) =>
                book.belongsToShelf(shelfIds) && book.deletedAt == null)
            .toList();
        final scene = ShelfSceneBuilder.build(
          sizes: ref.read(bookSizeProvider),
          shelf: shelf,
          books: books,
          decor: decor,
          figurines: figurines[shelf.id] ?? const <FigurineSpec>[],
        );
        String snapshotPath = '';
        final decorated = scene.decor.isNotEmpty || scene.figurines.isNotEmpty;
        final key = (accountId, shelf.id);
        if (books.isNotEmpty || decorated) {
          try {
            final png = await ShelfSnapshotRenderer.render(scene)
                .timeout(const Duration(seconds: 20));
            if (!mounted ||
                ref.read(authNotifierProvider).user?.id != accountId) return;
            if (png != null && png.isNotEmpty) {
              final fileName =
                  'shelf_${shelf.id.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_')}.png';
              snapshotPath = await WidgetSnapshotService.saveBookshelfImage(
                accountId: accountId,
                fileName: fileName,
                bytes: png,
              );
            }
          } catch (error) {
            debugPrint('Shelf image unavailable: $error');
          }
          if (!mounted || ref.read(authNotifierProvider).user?.id != accountId)
            return;
          if (snapshotPath.isEmpty) {
            failed = true;
            snapshotPath = _lastShelfPaths[key] ?? '';
          } else {
            _lastShelfPaths[key] = snapshotPath;
          }
        } else {
          _lastShelfPaths.remove(key);
        }
        shelfPayloads.add({
          'id': shelf.id,
          'name': shelf.name,
          'bookCount': books.length,
          'snapshot': snapshotPath,
          'decorated': decorated,
          'isSmart': false,
          'layoutStyle': shelf.layoutStyle,
          'layout': scene.toLayoutJson(),
        });
      }
      if (!mounted || ref.read(authNotifierProvider).user?.id != accountId) {
        return;
      }
      _shelfRetry?.cancel();
      if (!failed) {
        _shelfFailures = 0;
      } else if (_shelfFailures < 3) {
        _shelfRetry = Timer(Duration(seconds: 3 << _shelfFailures++),
            _scheduleBookshelfSnapshot);
      }
      final catalog = BookshelfWidgetCatalog.build(
        shelves: shelfPayloads,
        signedIn: true,
      );
      await WidgetSnapshotService.publish(
        kind: WidgetKinds.bookshelf,
        accountId: accountId,
        darkTheme: darkTheme,
        availability: shelfPayloads.isEmpty ? 'empty' : 'ok',
        data: catalog,
      );
    } catch (error) {
      debugPrint('Bookshelf widget snapshot: $error');
    } finally {
      _publishingBookshelves = false;
      if (_bookshelfRepublishQueued) {
        _bookshelfRepublishQueued = false;
        _scheduleBookshelfSnapshot();
      }
    }
  }

  String? _recordedVisit;
  String? _pendingVisit;

  Future<void> _recordDailyVisit() async {
    if (!mounted) return;
    final account = ref.read(authNotifierProvider).user?.id;
    if (account == null) return;
    final date = DateTime.now().toIso8601String().split('T').first;
    final visit = '$account:$date';
    if (_recordedVisit == visit || _pendingVisit == visit) return;

    _pendingVisit = visit;
    try {
      final streak =
          await ref.read(analyticsRepositoryProvider).markTodayComplete();
      if (!mounted || ref.read(authNotifierProvider).user?.id != account)
        return;
      if (streak.isTodayComplete) {
        _recordedVisit = visit;
        ref.invalidate(readingStreakProvider);
        ref.invalidate(dailyActivityProvider);
      }
      if (!kIsWeb &&
          defaultTargetPlatform == TargetPlatform.iOS &&
          (streak.isTodayComplete || streak.currentStreakDays > 0)) {
        unawaited(IOSWidgetService.updateStreak(
          streak: streak.currentStreakDays,
          checkedInToday: streak.isTodayComplete,
          activeDates: streak.activeDatesThisYear,
          frozenDates: streak.frozenDays,
          accountId: account,
        ));
      }
    } catch (_) {
      // A later foreground visit can retry when the service is available.
    } finally {
      if (_pendingVisit == visit) _pendingVisit = null;
    }
  }

  Timer? _folderTimer;
  Timer? _libraryRefreshTimer;
  bool _reviewingFolders = false;

  bool get _canImportFolderBooks =>
      mounted &&
      !_openingExternalFile &&
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed &&
      const {'/home', '/dashboard', '/library'}.contains(widget.location) &&
      ModalRoute.of(context)?.isCurrent != false;

  Future<void> _reviewFolders({bool useBackgroundSnapshot = false}) async {
    if (_reviewingFolders || !_canImportFolderBooks) return;
    _reviewingFolders = true;
    try {
      await ref.read(folderImportJobProvider)(
        useBackgroundSnapshot: useBackgroundSnapshot,
      );
    } finally {
      _reviewingFolders = false;
    }
  }

  @override
  void didUpdateWidget(covariant AppShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (usesMobileLocalLibrary &&
        oldWidget.location != widget.location &&
        widget.location == '/library') {
      WidgetsBinding.instance.addPostFrameCallback((_) => _reviewFolders());
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance
        .addPostFrameCallback((_) => unawaited(_recordDailyVisit()));
    _libraryRefreshTimer = Timer.periodic(const Duration(seconds: 45), (_) {
      if (mounted &&
          nativeWidgetsEnabled &&
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed &&
          ref.read(authNotifierProvider).isAuthenticated) {
        ref.invalidate(dailyActivityProvider);
        ref.invalidate(readingStreakProvider);
        unawaited(_publishWidgetCatalog());
      }
      if (mounted &&
          const {
            '/home',
            '/dashboard',
            '/library',
            '/audiobooks',
            '/bookshelves'
          }.contains(widget.location) &&
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed &&
          ref.read(authNotifierProvider).isAuthenticated) {
        ref.invalidate(booksProvider);
      }
    });
    if (nativeWidgetsEnabled) {
      _widgets.setMethodCallHandler((call) async {
        if (call.method == 'widgetRouteAvailable') await _openWidgetTarget();
        if (usesMobileLocalLibrary && call.method == 'externalFileAvailable') await _openExternalFiles();
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (usesMobileLocalLibrary) unawaited(_openExternalFiles());
        unawaited(_openWidgetTarget());
        _scheduleBookshelfSnapshot();
        unawaited(_syncWidgetReaderPositionsToApp()
            .then((_) => _publishWidgetCatalog()));
      });
    }
    if (usesMobileLocalLibrary) {
      WidgetsBinding.instance.addPostFrameCallback(
          (_) => _reviewFolders(useBackgroundSnapshot: true));
      _folderTimer = Timer.periodic(const Duration(minutes: 1), (_) {
        unawaited(_reviewFolders());
      });
    }
  }

  @override
  void dispose() {
    if (nativeWidgetsEnabled) _widgets.setMethodCallHandler(null);
    _folderTimer?.cancel();
    _libraryRefreshTimer?.cancel();
    _shelfRetry?.cancel();
    _bookshelfSnapshotTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_recordDailyVisit());
      if (ref.read(authNotifierProvider).isAuthenticated) {
        ref.invalidate(booksProvider);
        if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
          ref.invalidate(readingStreakProvider);
          unawaited(ref
              .read(analyticsRepositoryProvider)
              .getStreaks()
              .then<void>((_) {}, onError: (_, __) {}));
        }
      }
      ref.invalidate(deletedBooksProvider);
      ref.invalidate(audiobookLibraryProvider);
      if (usesMobileLocalLibrary) {
        unawaited(_reviewFolders(useBackgroundSnapshot: true));
      }
      if (nativeWidgetsEnabled) {
        unawaited(_openWidgetTarget());
        _scheduleBookshelfSnapshot();
        unawaited(_syncWidgetReaderPositionsToApp()
            .then((_) => _publishWidgetCatalog()));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (ref
        .watch(authNotifierProvider.select((state) => state.isAuthenticated))) {
      ref.listen(syncEngineProvider.select((engine) => engine.libraryRevision),
          (previous, current) {
        if (previous != null && current > previous)
          ref.invalidate(booksProvider);
      });
    }
    if (nativeWidgetsEnabled) {
      ref.listen(catalogBooksProvider, (_, __) => _scheduleBookshelfSnapshot());
      ref.listen(
        booksProvider,
        (_, __) => unawaited(
          _syncWidgetReaderPositionsToApp()
              .then((_) => _publishWidgetCatalog()),
        ),
      );
      if (ref.watch(authNotifierProvider.select((a) => a.isAuthenticated))) {
        ref.listen(dailyActivityProvider, (_, __) {});
        ref.listen(readingStreakProvider, (_, __) {});
      }
      ref.listen(authNotifierProvider.select((a) => a.user?.id), (_, next) {
        _catalogGeneration++;
        _cachedPdfWidgetKeys.clear();
        _cachedEpubWidgetKeys.clear();
        _lastShelfPaths.clear();
        _shelfRetry?.cancel();
        _shelfFailures = 0;
        if (next != null) {
          ref.invalidate(booksProvider);
          _scheduleBookshelfSnapshot();
        }
      });
      ref.listen(catalogBooksProvider, (_, __) => _scheduleBookshelfSnapshot());
      ref.listen(visibleLocalAudiobooksProvider,
          (_, __) => unawaited(_publishWidgetCatalog()));
      ref.listen(attachedLibraryAudioProvider,
          (_, __) => unawaited(_publishWidgetCatalog()));
      ref.listen(homeProgressByFileIdProvider,
          (_, __) => unawaited(_publishWidgetCatalog()));
      ref.listen(
        audiobookProvider.select(
          (state) => (state.isPlaying, state.currentTrack?.bookId),
        ),
        (_, __) => unawaited(_publishWidgetCatalog()),
      );
      ref.listen(
          bookshelfListProvider, (_, __) => _scheduleBookshelfSnapshot());
      ref.listen(bookSizeProvider, (_, __) => _scheduleBookshelfSnapshot());
      ref.listen(shelfDecorProvider, (_, __) => _scheduleBookshelfSnapshot());
      ref.listen(
          shelfFigurinesProvider, (_, __) => _scheduleBookshelfSnapshot());
      ref.listen(themeProvider, (_, __) {
        unawaited(_publishWidgetCatalog());
        _scheduleBookshelfSnapshot();
      });
    }
    final location = Uri.parse(widget.location).path;
    final segments = Uri.parse(location).pathSegments;
    final isReaderRoute = segments.length >= 2 && segments.first == 'reader';
    final isAudioPlayer = segments.length == 3 &&
        ((segments.first == 'audiobooks' && segments.last == 'player') ||
         segments.first == 'listen');
    final immersiveReader = isReaderRoute &&
        ref.watch(bookReaderSettingsProvider(segments[1])).fullScreenMode;
    final width = MediaQuery.sizeOf(context).width;
    final isWide = width >= 850;
    final showMenu = !isAudioPlayer && !isReaderRoute &&
        !immersiveReader &&
        !_pagesWithMenu.contains(location);
    // Secondary screens own their back button and page header. Do not
    // insert a second toolbar above their Scaffold.
    final hasHeaderMenu = const {
      '/voice-recorder',
      '/audiobooks/read-aloud',
      '/reading-activity',
      '/calendar',
      '/library/deleted',
      '/notifications',
      '/help',
      '/library/discover',
      '/discover-online',
      '/library/add',
      '/library/add-manual',
      '/library/import',
      '/add-book',
      '/audiobooks/import',
    }.contains(location);
    final showBar = !isAudioPlayer && !isReaderRoute &&
        !immersiveReader &&
        location != '/calendar' &&
        (isWide || !_pagesWithMobileBar.contains(location) || location == '/home' || location == '/dashboard');
    final isGoals = location == '/statistics/goals';
    final activeRoute = isGoals
        ? '/home'
        : switch (segments.firstOrNull) {
            'dashboard' => '/home',
            'bookshelf' => '/bookshelves',
            'book' || 'reader' || 'add-book' => '/library',
            'listen' || 'read-aloud' => '/audiobooks',
            _ => location,
          };
    return Scaffold(
      key: _navigationScaffold,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      drawer: showMenu
          ? Drawer(
              width: 220,
              backgroundColor: Colors.transparent,
              elevation: 0,
              child: ReaderSidebar(
                activeRoute: activeRoute,
                onItemTapped: () =>
                    _navigationScaffold.currentState?.closeDrawer(),
              ),
            )
          : null,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (showMenu && !hasHeaderMenu)
            SafeArea(
              bottom: false,
              child: Align(
                alignment: Alignment.centerLeft,
                child: isGoals
                    ? Padding(
                        padding:
                            const EdgeInsets.only(left: 16, top: 8, bottom: 4),
                        child: ClayCard(
                          color: Theme.of(context).colorScheme.primaryContainer,
                          borderRadius: 16,
                          padding: EdgeInsets.zero,
                          child: IconButton(
                            tooltip: 'Open menu',
                            onPressed: () =>
                                _navigationScaffold.currentState?.openDrawer(),
                            icon: Icon(Icons.menu_rounded,
                                color: Theme.of(context).colorScheme.onPrimaryContainer),
                          ),
                        ),
                      )
                    : IconButton(
                        tooltip: 'Open menu',
                        onPressed: () =>
                            _navigationScaffold.currentState?.openDrawer(),
                        icon: Icon(Icons.menu_rounded,
                            color: Theme.of(context).colorScheme.primary),
                      ),
              ),
            ),
          Expanded(
            key: const ValueKey('route-content'),
            child: widget.child,
          ),
          if (!isAudioPlayer && !immersiveReader && segments.firstOrNull != 'read-aloud')
            const MiniAudioPlayer(),
          if (showBar)
            SafeArea(
              top: false,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 500),
                  child: ClayBottomNav(activeRoute: activeRoute),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
