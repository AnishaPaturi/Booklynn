import '../analytics/application/analytics_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../audiobook/presentation/providers/audiobook_provider.dart';
import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import '../../shared/models/book.dart';
import '../audiobook/data/models/audiobook.dart';
import '../audiobook/presentation/providers/audiobook_library_provider.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/sync/providers/sync_providers.dart';
import '../../core/widgets/clay_components.dart';
import '../home/presentation/widgets/reader_sidebar.dart';
import '../reader/presentation/providers/reader_settings_provider.dart';
import '../../shared/services/providers.dart';
import '../audiobook/presentation/widgets/mini_audio_player.dart';
import '../book_discovery/services/folder_import_review.dart';
import '../library/data/services/local_book_import_service.dart';
import '../home/presentation/providers/home_reading_progress_provider.dart';
import '../reader/data/reading_progress_sync_service.dart';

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
    final currentlyPlaying = playback.isPlaying ? playback.currentTrack?.bookId : null;
    final readingProgress = ref.read(homeProgressByFileIdProvider);
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    bool hasAudioProgress(BookFile file) {
      try {
        final stored = prefs.getString('booklynn_audio_position:${file.id}');
        if (stored == null) return false;
        final progress = jsonDecode(stored) as Map;
        return progress['isCompleted'] != true &&
            ((progress['positionMs'] as num?) ?? 0) > 0;
      } catch (_) {
        return false;
      }
    }

    String? widgetCover(String? cover) =>
        cover != null && cover.length < 200000 ? cover : null;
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
                              (progress.progressPercentage > 0 && progress.progressPercentage < 100));
                    })))
              for (final file in book.files)
                if ((file.format == BookFileFormat.pdf || file.format == BookFileFormat.epub) &&
                    file.id.startsWith('/'))
                  {'path': file.id, 'title': book.title, 'format': file.format.label},
        ]),
        'listening': jsonEncode([
          for (final book in audiobooks)
            if (book.status == AudiobookStatus.current)
              {
                'title': book.title,
                'author': book.author,
                'cover': widgetCover(book.coverPath),
                'route': '/audiobooks/${Uri.encodeComponent(book.id)}/player',
              },
          for (final book in attached.values)
            if (book.files.where((file) => file.format.isAudio).firstOrNull
                case final BookFile file)
              if (book.id == currentlyPlaying || hasAudioProgress(file))
                {
                  'title': book.title,
                  'author': book.author,
                  'cover': widgetCover(book.effectiveCoverUrl),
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

  Timer? _folderTimer;
  bool _reviewingFolders = false;

  bool get _canPromptForBooks =>
      mounted &&
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed &&
      const {'/home', '/dashboard', '/library'}.contains(widget.location) &&
      ModalRoute.of(context)?.isCurrent != false;

  Future<void> _reviewFolders({bool useBackgroundSnapshot = false}) async {
    if (_reviewingFolders || !_canPromptForBooks) return;
    _reviewingFolders = true;
    try {
      await reviewFolderImports(context, ref,
          canPrompt: () => _canPromptForBooks,
          useBackgroundSnapshot: useBackgroundSnapshot);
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
    if (usesAndroidLocalLibrary) {
      _widgets.setMethodCallHandler((call) async {
        if (call.method == 'widgetRouteAvailable') await _openWidgetTarget();
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        unawaited(_openWidgetTarget());
        unawaited(_publishWidgetCatalog());
      });
      WidgetsBinding.instance.addPostFrameCallback(
          (_) => _reviewFolders(useBackgroundSnapshot: true));
      _folderTimer = Timer.periodic(const Duration(minutes: 1), (_) {
        unawaited(_reviewFolders());
      });
    }
  }

  @override
  void dispose() {
    if (usesAndroidLocalLibrary) _widgets.setMethodCallHandler(null);
    _folderTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (usesAndroidLocalLibrary) ref.invalidate(readingStreakProvider);
      if (usesAndroidLocalLibrary) ref.invalidate(booksProvider);
      ref.invalidate(deletedBooksProvider);
      ref.invalidate(audiobookLibraryProvider);
      if (usesAndroidLocalLibrary) {
        unawaited(_reviewFolders(useBackgroundSnapshot: true));
      }
      unawaited(ref.read(readingProgressSyncServiceProvider).syncPending());
      unawaited(ref.read(syncEngineProvider.notifier).syncNow());
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(readingProgressSyncServiceProvider);
    if (usesAndroidLocalLibrary) {
      ref.listen(booksProvider, (_, __) => unawaited(_publishWidgetCatalog()));
      ref.listen(homeProgressByFileIdProvider,
          (_, __) => unawaited(_publishWidgetCatalog()));
      ref.listen(audiobookProvider.select((state) => state.isPlaying),
          (_, __) => unawaited(_publishWidgetCatalog()));
      ref.listen(audiobookLibraryProvider,
          (_, __) => unawaited(_publishWidgetCatalog()));
    }
    ref.listen(syncEngineProvider.select((e) => e.libraryRevision),
        (prev, next) {
      if (prev != null && next > prev) {
        ref.invalidate(booksProvider);
      }
    });
    ref.listen(syncEngineProvider.select((e) => e.progressRevision),
        (prev, next) {
      if (prev != null && next > prev) {
        ref.invalidate(homeReadingProgressProvider);
        ref.invalidate(booksProvider);
      }
    });
    final location = widget.location;
    final segments = Uri.parse(location).pathSegments;
    final immersiveReader = segments.length >= 2 &&
        segments.first == 'reader' &&
        ref.watch(bookReaderSettingsProvider(segments[1])).fullScreenMode;
    final width = MediaQuery.sizeOf(context).width;
    final isWide = width >= 850;
    final showMenu = !immersiveReader && !_pagesWithMenu.contains(location);
    final hasHeaderMenu = location == '/voice-recorder';
    final showBar = !immersiveReader &&
        location != '/calendar' &&
        (isWide || !_pagesWithMobileBar.contains(location));
    final activeRoute = switch (segments.firstOrNull) {
      'dashboard' => '/home',
      'bookshelf' => '/bookshelves',
      'book' || 'reader' || 'add-book' => '/library',
      'listen' => '/audiobooks',
      _ => location,
    };
    return Scaffold(
      key: _navigationScaffold,
      backgroundColor: const Color(0xFFF4F0FB),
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
                child: IconButton(
                  tooltip: 'Open menu',
                  onPressed: () =>
                      _navigationScaffold.currentState?.openDrawer(),
                  icon: const Icon(Icons.menu_rounded,
                      color: ClayColors.deepPurple),
                ),
              ),
            ),
          Expanded(child: widget.child),
          if (!immersiveReader) const MiniAudioPlayer(),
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
