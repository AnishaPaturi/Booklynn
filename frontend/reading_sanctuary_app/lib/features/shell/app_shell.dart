import '../audiobook/services/audiobook_artwork_uri.dart';
import '../audiobook/data/repositories/audiobook_repository.dart';
import '../analytics/application/analytics_providers.dart';
import '../authentication/presentation/providers/auth_provider.dart';
import 'package:reading_sanctuary_app/core/account_preferences.dart';
import '../audiobook/presentation/providers/audiobook_provider.dart';
import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import '../../shared/models/book.dart';
import '../audiobook/data/models/audiobook.dart';
import '../audiobook/presentation/providers/audiobook_library_provider.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import '../reading_activity/movable_activity_counters.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/widgets/clay_components.dart';
import '../home/presentation/widgets/reader_sidebar.dart';
import '../reader/presentation/providers/reader_settings_provider.dart';
import '../../shared/services/providers.dart';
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
      if (!mounted || route == null) return;
      if (route.startsWith('/audiobooks/') || route.startsWith('/listen/')) {
        context.push(route);
      }
    } on PlatformException catch (_) {}
  }

  Future<void> _publishWidgetCatalog() async {
    if (!mounted || !usesAndroidLocalLibrary) return;
    final books = ref.read(booksProvider).valueOrNull;
    if (books == null) return;
    final audiobooks = ref.read(visibleLocalAudiobooksProvider);
    final attached = ref.read(attachedLibraryAudioProvider);
    final playback = ref.read(audiobookProvider);
    final currentlyPlaying =
        playback.isPlaying ? playback.currentTrack?.bookId : null;
    final readingProgress = ref.read(homeProgressByFileIdProvider);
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
      final uri = await audiobookArtworkUri(cover);
      return uri?.scheme == 'file' ? uri!.toFilePath() : uri?.toString();
    }

    try {
      await _widgets.invokeMethod<void>('updateCatalog', {
        'pdfs': jsonEncode([
          for (final book in books)
            if (book.status != ReadingStatus.completed &&
                book.status != ReadingStatus.dnf &&
                (book.status == ReadingStatus.currentlyReading ||
                    book.lastOpenedAt != null ||
                    book.files.any((file) {
                      final progress = readingProgress[file.id];
                      return progress != null &&
                          ((progress.currentPage ?? 1) > 1 ||
                              (progress.progressPercentage > 0 &&
                                  progress.progressPercentage < 100));
                    })))
              for (final file in book.files)
                if ((file.format == BookFileFormat.pdf ||
                        file.format == BookFileFormat.epub) &&
                    (file.id.startsWith('/') ||
                        file.id.startsWith('content://') ||
                        (file.storageKey?.startsWith('content://') ?? false)))
                  {
                    'id': file.id,
                    'path': file.id,
                    'title': book.title,
                    'format': file.format.label
                  },
        ]),
        'listening': jsonEncode([
          for (final book in audiobooks)
            if (book.status == AudiobookStatus.current)
              {
                'title': book.title,
                'author': book.author,
                'cover': await widgetCover(book.coverPath),
                'route': '/audiobooks/${Uri.encodeComponent(book.id)}/player',
              },
          for (final book in attached.values)
            if (book.files.where((file) => file.format.isAudio).firstOrNull
                case final BookFile file)
              if (book.id == currentlyPlaying || hasAudioProgress(file))
                {
                  'title': book.title,
                  'author': book.author,
                  'cover': await widgetCover(
                      playback.currentTrack?.bookId == book.id
                          ? playback.currentTrack?.coverUrl ??
                              book.effectiveCoverUrl
                          : book.effectiveCoverUrl),
                  'route': Uri(
                    path:
                        '/listen/${Uri.encodeComponent(book.id)}/${Uri.encodeComponent(file.id)}',
                    queryParameters: {
                      'title': book.title,
                      'author': book.author,
                      'format': file.format.label
                    },
                  ).toString(),
                },
        ]),
      });
    } on PlatformException catch (error) {
      debugPrint('Could not refresh launcher widgets: ${error.code}');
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
    if (usesAndroidLocalLibrary &&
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
    if (usesMobileLocalLibrary) {
      _widgets.setMethodCallHandler((call) async {
        if (call.method == 'widgetRouteAvailable') await _openWidgetTarget();
        if (call.method == 'externalFileAvailable') await _openExternalFiles();
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        unawaited(_openExternalFiles());
        if (usesAndroidLocalLibrary) {
          unawaited(_openWidgetTarget());
          unawaited(_publishWidgetCatalog());
        }
      });
    }
    if (usesAndroidLocalLibrary) {
      WidgetsBinding.instance.addPostFrameCallback(
          (_) => _reviewFolders(useBackgroundSnapshot: true));
      _folderTimer = Timer.periodic(const Duration(minutes: 1), (_) {
        unawaited(_reviewFolders());
      });
    }
  }

  @override
  void dispose() {
    if (usesMobileLocalLibrary) _widgets.setMethodCallHandler(null);
    _folderTimer?.cancel();
    _libraryRefreshTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_recordDailyVisit());
      if (ref.read(authNotifierProvider).isAuthenticated)
        ref.invalidate(booksProvider);
      ref.invalidate(deletedBooksProvider);
      ref.invalidate(audiobookLibraryProvider);
      if (usesAndroidLocalLibrary) {
        unawaited(_reviewFolders(useBackgroundSnapshot: true));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (usesAndroidLocalLibrary) {
      ref.listen(booksProvider, (_, __) => unawaited(_publishWidgetCatalog()));
      ref.listen(homeProgressByFileIdProvider,
          (_, __) => unawaited(_publishWidgetCatalog()));
      ref.listen(audiobookProvider.select((state) => state.isPlaying),
          (_, __) => unawaited(_publishWidgetCatalog()));
      ref.listen(audiobookLibraryProvider,
          (_, __) => unawaited(_publishWidgetCatalog()));
    }
    final location = widget.location;
    final segments = Uri.parse(location).pathSegments;
    final isReaderRoute = segments.length >= 2 && segments.first == 'reader';
    final immersiveReader = isReaderRoute &&
        ref.watch(bookReaderSettingsProvider(segments[1])).fullScreenMode;
    final width = MediaQuery.sizeOf(context).width;
    final isWide = width >= 850;
    final showMenu = !isReaderRoute &&
        !immersiveReader &&
        !_pagesWithMenu.contains(location);
    final hasHeaderMenu =
        location == '/voice-recorder' || location == '/audiobooks/read-aloud';
    final showBar = !isReaderRoute &&
        !immersiveReader &&
        location != '/calendar' &&
        (isWide || !_pagesWithMobileBar.contains(location));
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
      backgroundColor: const Color(0xFFF4F0FA),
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
                          color: const Color(0xFFFFF1D1),
                          borderRadius: 16,
                          padding: EdgeInsets.zero,
                          child: IconButton(
                            tooltip: 'Open menu',
                            onPressed: () =>
                                _navigationScaffold.currentState?.openDrawer(),
                            icon: const Icon(Icons.menu_rounded,
                                color: ClayColors.deepPurple),
                          ),
                        ),
                      )
                    : IconButton(
                        tooltip: 'Open menu',
                        onPressed: () =>
                            _navigationScaffold.currentState?.openDrawer(),
                        icon: const Icon(Icons.menu_rounded,
                            color: ClayColors.deepPurple),
                      ),
              ),
            ),
          Expanded(
            key: const ValueKey('route-content'),
            child: Stack(
              fit: StackFit.expand,
              children: [
                widget.child,
                if (!immersiveReader &&
                    MediaQuery.viewInsetsOf(context).bottom == 0 &&
                    !location.startsWith('/reading-activity'))
                  Positioned.fill(
                    bottom: showBar ? 0 : 84,
                    child: const MovableActivityCounters(),
                  ),
              ],
            ),
          ),
          if (!immersiveReader && segments.firstOrNull != 'read-aloud')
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
