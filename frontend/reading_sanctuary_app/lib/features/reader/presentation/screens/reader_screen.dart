import '../../../../core/network/network_providers.dart';
import '../../../reading_activity/activity_store.dart';
import '../../../text_to_speech/data/services/reading_assistant_client.dart';
import 'dart:async';
import '../../application/canonical_sync_service.dart';
import '../../application/chapter_identity.dart';
import '../../application/edition_chapter_alignment.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';
import '../../../text_to_speech/presentation/screens/reading_assistant_screen.dart';
import '../../../bookshelf/presentation/providers/bookshelf_provider.dart';
import '../../../../core/preferences/reading_environment.dart';
import '../../../../core/preferences/reading_environment_sheet.dart';
import '../../../../shared/models/book.dart';
import '../../../text_to_speech/presentation/providers/tts_provider.dart'
    show ttsServiceProvider;
import '../../data/services/reader_platform_service.dart';
import '../../data/services/system_font_service.dart';
import '../providers/open_books_provider.dart';
import 'package:flutter/services.dart';
import 'package:flutter_epub_viewer/flutter_epub_viewer.dart'
    show EpubSearchResult;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';
import '../../../../core/services/ios_widget_service.dart';
import '../../../../core/widgets/clay_components.dart';
import '../../../analytics/application/analytics_providers.dart';
import '../../../analytics/data/models/activity_session.dart';
import '../../../annotations/domain/book_annotation.dart';
import '../../../annotations/presentation/screens/book_annotations_panel.dart';
import '../../../annotations/presentation/widgets/add_note_dialog.dart';
import '../../../annotations/presentation/widgets/annotation_context_menu.dart';
import '../../../annotations/presentation/widgets/highlight_color_picker.dart';
import '../../../annotations/providers/annotation_providers.dart';
import '../../../home/presentation/providers/home_reading_progress_provider.dart';
import '../../../authentication/presentation/providers/auth_provider.dart';
import '../../../tracker/application/quotes_highlights_provider.dart';
import 'package:reading_sanctuary_app/shared/services/providers.dart';
import 'package:reading_sanctuary_app/shared/services/http_book_repository.dart';
import '../../data/models/reader_annotations.dart';
import '../../data/models/reader_chapter.dart';
import '../../data/models/reader_document.dart';
import '../../data/models/reader_position.dart';
import '../../data/models/reader_settings.dart';
import '../../domain/enums/reader_file_type.dart';
import '../../domain/services/reader_navigation_history.dart';
import '../providers/reader_provider.dart';
import '../providers/reader_settings_provider.dart';
import '../providers/reading_progress_provider.dart';
import '../../application/reader_music_service.dart';
import '../../../narration/application/narration_controller.dart';
import '../../../narration/presentation/widgets/narration_sheet.dart';
import '../widgets/booklynn_reader_chrome.dart';
import '../widgets/reader_music_sheet.dart';
import '../widgets/dictionary_lookup_sheet.dart';
import '../widgets/docx_reader_view.dart';
import '../widgets/epub_reader_view.dart';
import '../widgets/pdf_reader_view.dart';
import '../widgets/reader_bottom_bar.dart';
import '../widgets/reader_error.dart';
import '../widgets/reader_loading.dart';
import '../widgets/reader_search_bar.dart';
import '../widgets/reader_settings_panel.dart';
import '../widgets/reader_sidebar.dart';

final _readingHistoryProvider =
    Provider.family<ReaderNavigationHistory, (String?, String, String)>(
  (ref, document) => ReaderNavigationHistory(),
);

class ReaderTextSelectionState {
  final String selectedText;
  final String startLocation;
  final String endLocation;
  final int? pageNumber;
  final List<NormalizedRect> rectangles;
  final Rect? targetRect;

  const ReaderTextSelectionState({
    required this.selectedText,
    required this.startLocation,
    required this.endLocation,
    this.pageNumber,
    this.rectangles = const [],
    this.targetRect,
  });
}

enum _ReaderOrientation {
  portrait('Portrait', Icons.stay_current_portrait_rounded,
      [DeviceOrientation.portraitUp]),
  landscapeLeft('Landscape left', Icons.stay_current_landscape_rounded,
      [DeviceOrientation.landscapeLeft]),
  automatic('Automatic', Icons.screen_rotation_rounded, []),
  landscapeRight('Landscape right', Icons.stay_current_landscape_rounded,
      [DeviceOrientation.landscapeRight]),
  portraitDown('Upside-down portrait', Icons.stay_current_portrait_rounded,
      [DeviceOrientation.portraitDown]);

  const _ReaderOrientation(this.label, this.icon, this.orientations);

  final String label;
  final IconData icon;
  final List<DeviceOrientation> orientations;
}

class ReaderScreen extends ConsumerStatefulWidget {
  final String bookId;
  final String fileId;
  final String bookTitle;
  final String fileFormat;

  const ReaderScreen({
    super.key,
    required this.bookId,
    required this.fileId,
    this.bookTitle = 'Book Reader',
    this.fileFormat = 'PDF',
  });

  @override
  ConsumerState<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends ConsumerState<ReaderScreen>
    with WidgetsBindingObserver {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  final GlobalKey<PdfReaderViewState> _pdfKey = GlobalKey<PdfReaderViewState>();
  final GlobalKey<EpubReaderViewState> _epubKey =
      GlobalKey<EpubReaderViewState>();
  final _docxKey = GlobalKey<DocxReaderViewState>();
  late final ReaderNavigationHistory _navigationHistory;
  Timer? _historyDebounce;
  ReaderPosition? _pendingHistoryPosition;

  final _screenDim = ValueNotifier<double>(0);
  final _readerOrientation = ValueNotifier(_ReaderOrientation.automatic);
  final ValueNotifier<double?> _brightnessHud = ValueNotifier<double?>(null);
  double _nativeBrightness = 0.8;
  Timer? _brightnessHudTimer;
  Timer? _keepScreenOnTimer;
  bool _appliedFullScreen = false;
  Timer? _fullScreenTapTimer;
  int? _fullScreenTapPointer;
  Offset? _fullScreenTapOrigin;
  Duration? _fullScreenTapStart;

  void _cancelFullScreenTap() {
    _fullScreenTapTimer?.cancel();
    _fullScreenTapTimer = null;
    _fullScreenTapPointer = null;
  }

  void _onReaderPointerDown(PointerDownEvent event) {
    final settings = ref.read(bookReaderSettingsProvider(widget.bookId));
    if ((!settings.fullScreenMode &&
            settings.activeTouchScheme != ReaderTouchFlipScheme.disabled) ||
        event.buttons != kPrimaryButton ||
        _activeSelection != null ||
        _isSearchOpen) {
      _cancelFullScreenTap();
      return;
    }
    if (_fullScreenTapPointer != null || _fullScreenTapTimer != null) {
      _cancelFullScreenTap();
      return;
    }
    _fullScreenTapPointer = event.pointer;
    _fullScreenTapOrigin = event.position;
    _fullScreenTapStart = event.timeStamp;
  }

  void _onReaderPointerMove(PointerMoveEvent event) {
    if (_fullScreenTapPointer == event.pointer &&
        (event.position - _fullScreenTapOrigin!).distance > kTouchSlop / 2) {
      _cancelFullScreenTap();
    }
  }

  void _onReaderPointerUp(PointerUpEvent event) {
    if (_fullScreenTapPointer != event.pointer) return;
    _fullScreenTapPointer = null;
    if (event.timeStamp - _fullScreenTapStart! > kDoubleTapTimeout ||
        (event.position - _fullScreenTapOrigin!).distance > kTouchSlop / 2) {
      return;
    }
    _fullScreenTapTimer = Timer(kDoubleTapTimeout, () {
      _fullScreenTapTimer = null;
      if (!mounted || _activeSelection != null || _isSearchOpen) return;
      final provider = bookReaderSettingsProvider(widget.bookId);
      final settings = ref.read(provider);
      if (!settings.fullScreenMode &&
          settings.activeTouchScheme != ReaderTouchFlipScheme.disabled) {
        return;
      }
      ref
          .read(provider.notifier)
          .updateFullScreenMode(!settings.fullScreenMode);
    });
  }

  bool _showFullScreenFooter = true;
  bool _showOrientationTray = false;
  bool _appliedKeepScreenOn = false;
  bool _appliedVolumeFlip = false;

  bool get _supportsOrientationPicker =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  Future<void> _setReaderOrientation(_ReaderOrientation value) async {
    if (!mounted) return;
    _readerOrientation.value = value;
    await SystemChrome.setPreferredOrientations(value.orientations);
  }

  Future<void> _openOrientationPicker() async {
    final current = _readerOrientation.value;
    final selected = await showModalBottomSheet<_ReaderOrientation>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      builder: (sheetContext) => SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Screen orientation',
                  style: Theme.of(sheetContext).textTheme.titleLarge),
              const SizedBox(height: 12),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final mode in _ReaderOrientation.values)
                    ChoiceChip(
                      avatar: RotatedBox(
                        quarterTurns: mode == _ReaderOrientation.portraitDown
                            ? 2
                            : mode == _ReaderOrientation.landscapeRight
                                ? 2
                                : 0,
                        child: Icon(mode.icon, size: 18),
                      ),
                      label: Text(mode.label),
                      selected: current == mode,
                      onSelected: (_) => Navigator.of(sheetContext).pop(mode),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (selected != null && mounted) await _setReaderOrientation(selected);
  }

  bool _sessionClosed = false;

  Timer? _bookProgressDebounce;
  double? _pendingBookProgress;
  ReaderTextSelectionState? _activeSelection;
  List<ReaderChapter> _chapters = const [];
  bool _canonicalPdfRestoreAttempted = false;
  bool _canonicalEpubRestoreAttempted = false;
  DateTime? _explicitNavigationUntil;

  void _markExplicitNavigation() {
    _explicitNavigationUntil = DateTime.now().add(const Duration(seconds: 3));
  }

  bool _consumeExplicitNavigation() {
    final until = _explicitNavigationUntil;
    _explicitNavigationUntil = null;
    return until != null && DateTime.now().isBefore(until);
  }

  Future<void> _restoreCanonicalEpubChapter() async {
    if (!mounted || _canonicalEpubRestoreAttempted || _chapters.isEmpty) return;
    final initial = _latestReaderPosition;
    if (initial == null || initial.locationType != 'EPUB_CFI') return;
    _canonicalEpubRestoreAttempted = true;
    final owner = ref.read(authNotifierProvider).user?.id;
    if (owner == null) return;
    try {
      final canonical = await CanonicalSyncService(
        apiClient: ref.read(apiClientProvider).boundToCurrentSession(),
      ).load(widget.bookId, localFirst: true);
      if (!mounted || ref.read(authNotifierProvider).user?.id != owner ||
          !identical(initial, _latestReaderPosition)) return;
      if (canonical.lastActiveMode == SyncReadingMode.epub ||
          (ChapterIdentity.key(canonical.chapterId ?? '') ?? canonical.textAnchor) == null) return;
      final entries = <ReaderChapter>[];
      void collect(List<ReaderChapter> nodes) {
        for (final node in nodes) {
          if (node.href != null && node.href!.isNotEmpty) entries.add(node);
          collect(node.subchapters);
        }
      }
      collect(_chapters);
      final titles = entries.map((chapter) => chapter.title);
      final target = ChapterIdentity.uniqueMatch((ChapterIdentity.key(canonical.chapterId ?? '') ?? canonical.textAnchor)!, titles);
      final currentTitle = _epubChapterTitle(initial.chapterHref);
      if (target == null || currentTitle == null) return;
      final current = ChapterIdentity.uniqueMatch(currentTitle, titles);
      if (current == null || target < current) return;
      final href = entries[target].href!;
      final fraction = canonical.chapterFraction;
      final sameChapter = target == current;
      if (sameChapter && (fraction == null || initial.chapterFraction == null ||
          fraction <= initial.chapterFraction!)) return;
      final uniqueSpine = entries.where((entry) =>
          entry.href?.split('#').first == href.split('#').first).length == 1;
      final cfi = fraction != null && uniqueSpine
          ? await _epubKey.currentState?.chapterTargetCfi(href, fraction)
          : null;
      if (!mounted || ref.read(authNotifierProvider).user?.id != owner ||
          !identical(initial, _latestReaderPosition)) return;
      if (sameChapter && cfi == null) return;
      await _epubKey.currentState?.toCfi(cfi ?? href);
    } catch (error) {
      debugPrint('Canonical EPUB restoration skipped: $error');
    }
  }

  Future<void> _restoreCanonicalPdfChapter() async {
    if (!mounted || _canonicalPdfRestoreAttempted || _chapters.isEmpty) return;
    _canonicalPdfRestoreAttempted = true;
    final initial = _latestReaderPosition;
    final owner = ref.read(authNotifierProvider).user?.id;
    if (owner == null) return;
    final canonical = await CanonicalSyncService(
      apiClient: ref.read(apiClientProvider).boundToCurrentSession(),
    ).load(widget.bookId, localFirst: true);
    if (!mounted || ref.read(authNotifierProvider).user?.id != owner ||
        !identical(initial, _latestReaderPosition)) return;
    if (canonical.lastActiveMode == SyncReadingMode.pdf ||
        (ChapterIdentity.key(canonical.chapterId ?? '') ?? canonical.textAnchor) == null) return;
    final entries = <ReaderChapter>[];
    void collect(List<ReaderChapter> nodes) {
      for (final node in nodes) {
        if (node.pageNumber != null && node.pageNumber! > 0) entries.add(node);
        collect(node.subchapters);
      }
    }
    collect(_chapters);
    final match = ChapterIdentity.uniqueMatch(
      (ChapterIdentity.key(canonical.chapterId ?? '') ?? canonical.textAnchor)!, entries.map((chapter) => chapter.title));
    if (match == null) return;
    final start = entries[match].pageNumber!;
    final current = _latestReaderPosition?.pageNumber ?? _pdfCurrentPage;
    final total = _latestReaderPosition?.totalPages ?? _pdfPageTotal;
    var page = start;
    final fraction = canonical.chapterFraction;
    if (fraction != null && total != null &&
        entries.where((node) => node.pageNumber == start).length == 1) {
      var end = total + 1;
      for (final node in entries) {
        final next = node.pageNumber!;
        if (next > start && next < end) end = next;
      }
      page = ChapterIdentity.project(fraction, start, end) ?? start;
    }
    if (current == null || page <= current) return;
    if (total != null && page > total) return;
    _pdfKey.currentState?.goToPage(page);
  }

  String? _epubChapterTitle(String? href) {
    if (href == null || href.isEmpty) return null;
    String path(String value) => Uri.tryParse(value)?.path ?? value;
    final matches = <ReaderChapter>[];
    void collect(List<ReaderChapter> nodes) {
      for (final node in nodes) {
        if (node.href != null && path(node.href!) == path(href)) {
          matches.add(node);
        }
        collect(node.subchapters);
      }
    }
    collect(_chapters);
    return matches.length == 1 ? matches.single.title : null;
  }

  double? _pdfChapterFraction(int page, int total) {
    final entries = <(String, int)>[];
    void collect(List<ReaderChapter> nodes) {
      for (final node in nodes) {
        final start = node.pageNumber;
        if (start != null && start > 0 &&
            ChapterIdentity.key(node.title) != null) {
          entries.add((node.title, start));
        }
        collect(node.subchapters);
      }
    }
    collect(_chapters);
    final ranges = EditionChapterAlignment.fromStarts(entries, total + 1);
    for (final range in ranges) {
      if (page >= range.start && page < range.endExclusive) {
        if (ChapterIdentity.uniqueMatch(range.title,
            ranges.map((r) => r.title)) == null) return null;
        final active = _pdfChapterAt(page);
        if (active == null ||
            ChapterIdentity.key(active.$2) != ChapterIdentity.key(range.title)) return null;
        return ChapterIdentity.fraction(page, range.start, range.endExclusive);
      }
    }
    return null;
  }

  (int, String)? _pdfChapterAt(int page) {
    final entries = <ReaderChapter>[];
    void collect(List<ReaderChapter> nodes) {
      for (final node in nodes) {
        if (node.pageNumber != null && node.pageNumber! > 0) {
          entries.add(node);
        }
        collect(node.subchapters);
      }
    }
    collect(_chapters);
    // Preserve outline order for equal destinations.
    int? active;
    for (var i = 0; i < entries.length; i++) {
      final start = entries[i].pageNumber!;
      if (start <= page &&
          (active == null || start > entries[active].pageNumber!)) {
        active = i;
      }
    }
    if (active == null) return null;
    return (active, entries[active].title);
  }
  bool _narrationSheetOpen = false;
  Timer? _narrationFollowTimer;
  ReaderPosition? _latestReaderPosition;
  NarrationScope get _narrationScope =>
      NarrationScope(widget.bookId, widget.fileId);
  bool get _narrationPlaying {
    try {
      return ref.read(narrationControllerProvider(_narrationScope)).playing;
    } catch (_) {
      return false;
    }
  }

  bool _isSearchOpen = false;
  final TextEditingController _searchController = TextEditingController();
  int _searchMatchIndex = 0;
  int _totalSearchMatches = 0;
  bool _isSearching = false;
  List<EpubSearchResult> _epubSearchResults = const [];

  ReaderDocumentArgs get _args => ReaderDocumentArgs(
        bookId: widget.bookId,
        fileId: widget.fileId,
        bookTitle: widget.bookTitle,
        fileFormat: widget.fileFormat,
      );

  BookAnnotationParams get _annotationParams => BookAnnotationParams(
        bookId: widget.bookId,
        bookFileId: widget.fileId,
      );

  @override
  void initState() {
    super.initState();
    final account = ref.read(authNotifierProvider).user?.id;
    _navigationHistory = ref
        .read(_readingHistoryProvider((account, widget.bookId, widget.fileId)));
    WidgetsBinding.instance.addObserver(this);
    unawaited(SystemFontService().loadRegisteredCustomFonts());
    ReaderPlatformService.listenVolumeKeys(
        (forward) => _flipPage(forward: forward));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (ref.read(bookRepositoryProvider)
          case final HttpBookRepository repository
          when widget.bookId.startsWith('local_')) {
        unawaited(repository.recordLocalReadingSession(widget.bookId).then((_) {
          if (mounted) ref.invalidate(booksProvider);
        }));
      }
      ref.read(openDocumentsProvider.notifier).registerOpen(
            bookId: widget.bookId,
            fileId: widget.fileId,
            bookTitle: widget.bookTitle,
            fileFormat: widget.fileFormat,
          );
      unawaited(_initNarrationSession());
      if (!_narrationPlaying) {
        ref.read(activityTrackingServiceProvider).startSession(
              activityType: ActivityType.READING,
              bookId: widget.bookId,
              bookFileId: widget.fileId,
            );
      }
    });
  }

  Future<void> _initNarrationSession() async {
    try {
      final doc = ref.read(readerDocumentProvider(_args)).valueOrNull;
      if (doc == null || !mounted) return;
      await _configureNarration(doc);
      final pos = ref.read(readerCurrentPositionProvider);
      if (pos != null) _latestReaderPosition = pos;
      final unit =
          ref.read(narrationControllerProvider(_narrationScope)).currentUnit;
      if (unit == null || !_narrationPlaying) return;
      await Future<void>.delayed(const Duration(milliseconds: 400));
      if (!mounted || !_narrationPlaying) return;
      final session = ref.read(narrationControllerProvider(_narrationScope));
      if (session.followEnabled)
        await ref
            .read(narrationControllerProvider(_narrationScope).notifier)
            .resumeFollowing();
    } catch (_) {}
  }

  Future<void> _configureNarration(ReaderDocument doc) async {
    final controller =
        ref.read(narrationControllerProvider(_narrationScope).notifier);

    final pos = _latestReaderPosition ??
        ref.read(readerCurrentPositionProvider) ??
        doc.initialPosition;
    final book = ref
        .read(booksProvider)
        .valueOrNull
        ?.where((b) =>
            b.id == widget.bookId || b.files.any((f) => f.id == widget.fileId))
        .firstOrNull;
    await controller.configure(
      artwork: book?.effectiveCoverUrl,
      title: doc.bookTitle,
      format: doc.fileFormat,
      document: doc,
      host: NarrationHost(
        onHighlight: (highlight) {
          if (!mounted) return;
          final text = highlight?.text ?? '';
          final length = highlight?.speechText.length ?? 0;
          int mapOffset(int offset) => length == 0
              ? 0
              : (offset * text.length / length).round().clamp(0, text.length);
          final start = mapOffset(highlight?.wordStart ?? 0);
          final end = mapOffset(highlight?.wordEnd ?? 0);
          _pdfKey.currentState?.markSpeech(highlight?.pageNumber, text, start,
              end, highlight?.sourceOffset ?? 0);
          _epubKey.currentState?.markSpeech(highlight?.epubAnchor, text, start,
              end, highlight?.sourceOffset ?? 0);
        },
        goToPdfPage: (page) async {
          _pdfKey.currentState?.goToPage(page);
        },
        goToEpubCfi: (cfi) async {
          await _epubKey.currentState?.toCfi(cfi);
        },
        currentPdfPage: () =>
            ref.read(readerCurrentPositionProvider)?.pageNumber,
        currentEpubCfi: () =>
            ref.read(readerCurrentPositionProvider)?.locationValue,
      ),
      initialPage: pos?.pageNumber,
      initialCfi: pos?.locationType == 'EPUB_CFI' ? pos?.locationValue : null,
    );
  }

  Future<void> _openNarrationSheet(
    ReaderFileType fileType,
    ReaderDocument doc,
    ReaderPosition? currentPosition,
  ) async {
    _latestReaderPosition = currentPosition;
    await _configureNarration(doc);
    if (!mounted) return;
    setState(() => _narrationSheetOpen = true);
    try {
      await NarrationSheet.show(context, scope: _narrationScope);
    } finally {
      if (mounted) setState(() => _narrationSheetOpen = false);
    }
  }

  Future<void> _openNarrationControls(
    ReaderFileType fileType,
    ReaderDocument doc,
  ) async {
    await _openNarrationSheet(fileType, doc, _latestReaderPosition);
  }

  Widget _speaker(ReaderFileType type, ReaderPosition? position) {
    return IconButton.filledTonal(
      tooltip: _narrationPlaying ? 'Stop narration' : 'Read aloud',
      icon: Icon(
          _narrationPlaying ? Icons.stop_rounded : Icons.volume_up_rounded),
      onPressed: () {
        final doc = ref.read(readerDocumentProvider(_args)).valueOrNull;
        if (doc != null) {
          _openNarrationSheet(type, doc, position);
        }
      },
    );
  }

  Widget _buildNarrationOverlay(
    ReaderFileType fileType,
    ReaderDocument doc,
    bool fullScreen,
  ) {
    final scope = _narrationScope;
    return Consumer(
      builder: (context, ref, _) {
        final state = ref.watch(narrationControllerProvider(scope));
        if (!state.hasSession || _narrationSheetOpen) {
          return const SizedBox.shrink();
        }
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            NarrationCaption(scope: scope),
            const SizedBox(height: 6),
            NarrationCompactBar(
              scope: scope,
              onExpand: () => _openNarrationControls(fileType, doc),
            ),
          ],
        );
      },
    );
  }

  void _scheduleNarrationFollowCheck(ReaderPosition position) {
    _narrationFollowTimer?.cancel();
    if (!_narrationPlaying) return;
    _narrationFollowTimer = Timer(const Duration(milliseconds: 2500), () {
      if (!mounted || !_narrationPlaying) return;
      try {
        final controller =
            ref.read(narrationControllerProvider(_narrationScope).notifier);
        controller.notifyUserNavigation(
          pageNumber:
              position.locationType == 'PDF_PAGE' ? position.pageNumber : null,
          cfi: position.locationType == 'EPUB_CFI'
              ? position.locationValue
              : null,
        );
      } catch (_) {}
    });
  }

  void _flipPage({required bool forward}) {
    if (!mounted) return;
    if (_pdfKey.currentState != null) {
      if (forward) {
        _pdfKey.currentState!.nextPage();
      } else {
        _pdfKey.currentState!.prevPage();
      }
    } else if (_epubKey.currentState != null) {
      if (forward) {
        _epubKey.currentState!.next();
      } else {
        _epubKey.currentState!.prev();
      }
    } else if (_docxKey.currentState != null) {
      _docxKey.currentState!.pageStep(forward: forward);
    }
  }

  void _syncSystemModeWithSettings(ReaderSettings settings) {
    if (settings.fullScreenMode != _appliedFullScreen) {
      _cancelFullScreenTap();
      _appliedFullScreen = settings.fullScreenMode;
      _showFullScreenFooter = true;
      _showOrientationTray = false;
      unawaited(
          ReaderPlatformService.setImmersiveReader(settings.fullScreenMode));
    }
    if (settings.volumeButtonsFlip != _appliedVolumeFlip) {
      _appliedVolumeFlip = settings.volumeButtonsFlip;
      unawaited(ReaderPlatformService.setVolumeFlipEnabled(
          settings.volumeButtonsFlip));
    }
    if (settings.keepScreenOn != _appliedKeepScreenOn) {
      _appliedKeepScreenOn = settings.keepScreenOn;
      _keepScreenOnTimer?.cancel();
      unawaited(ReaderPlatformService.setKeepScreenOn(settings.keepScreenOn));
      if (settings.keepScreenOn) {
        _keepScreenOnTimer = Timer(const Duration(minutes: 10), () {
          if (mounted) {
            _appliedKeepScreenOn = false;
            unawaited(ReaderPlatformService.setKeepScreenOn(false));
          }
        });
      }
    }
  }

  Future<void> _resumeFromWidgetPosition() async {
    if (kIsWeb) return;
    final isAndroid = defaultTargetPlatform == TargetPlatform.android;
    final isIos = defaultTargetPlatform == TargetPlatform.iOS;
    if (!isAndroid && !isIos) return;
    if (isAndroid && !widget.bookId.startsWith('local_')) return;
    final repo = ref.read(readerRepositoryProvider);
    final position =
        await repo.getPosition(bookId: widget.bookId, fileId: widget.fileId);
    if (!mounted || position == null) return;
    final current = ref.read(readerCurrentPositionProvider);
    final changed = position.pageNumber != current?.pageNumber ||
        position.locationValue != current?.locationValue;
    if (position.locationType == 'PDF_PAGE' &&
        position.pageNumber != null &&
        position.pageNumber != current?.pageNumber) {
      _pdfKey.currentState?.goToPage(position.pageNumber!);
    } else if (position.locationType == 'EPUB_WIDGET_ANCHOR') {
      if (isIos && position.spineIndex == null) {
        if (position.progressPercentage > 0) {
          await _epubKey.currentState
              ?.toProgressPercentage(position.progressPercentage);
        }
      } else {
        await _epubKey.currentState?.restoreWidgetPosition(position);
      }
    }
    if (changed && mounted) {
      ref.read(readerCurrentPositionProvider.notifier).state = position;
      if (position.locationType == 'PDF_PAGE' &&
          position.pageNumber != null &&
          position.totalPages != null) {
        final params = ReadingProgressParams(
          bookId: widget.bookId,
          bookFileId: widget.fileId,
          format: 'PDF',
        );
        ref
            .read(readingProgressNotifierProvider(params).notifier)
            .updatePdfPage(
              page: position.pageNumber!,
              totalPages: position.totalPages!,
              chapterIndex: _pdfChapterAt(position.pageNumber!)?.$1,
              chapterAnchor: _pdfChapterAt(position.pageNumber!)?.$2,
              chapterFraction: _pdfChapterFraction(position.pageNumber!, position.totalPages!),
            );
        _scheduleBookProgressUpdate(position.progressPercentage / 100.0);
      } else if (position.progressPercentage > 0) {
        _scheduleBookProgressUpdate(position.progressPercentage / 100.0);
      }
      ref.invalidate(homeReadingProgressProvider);
      ref.invalidate(booksProvider);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!mounted) return;

    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.detached) {
      _bookProgressDebounce?.cancel();
      _flushBookProgress();
      _flushIosWidgetSync();
      ref.read(readerPositionServiceProvider).flushPending();
      if (!_narrationPlaying) {
        ref.read(activityTrackingServiceProvider).closeSession();
      }
    } else if (state == AppLifecycleState.resumed) {
      unawaited(_resumeFromWidgetPosition());
      if (!_narrationPlaying) {
        ref.read(activityTrackingServiceProvider).startSession(
              activityType: ActivityType.READING,
              bookId: widget.bookId,
              bookFileId: widget.fileId,
            );
      }
    }
  }

  Future<void> _teardownSessionAndSave() async {
    if (_sessionClosed) return;
    _sessionClosed = true;

    _bookProgressDebounce?.cancel();
    await _flushBookProgress();
    await _flushIosWidgetSync();

    await ref.read(readerPositionServiceProvider).flushPending();
    try {
      final progressParams = ReadingProgressParams(
        bookId: widget.bookId,
        bookFileId: widget.fileId,
        format: widget.fileFormat,
      );
      await ref
          .read(readingProgressNotifierProvider(progressParams).notifier)
          .saveImmediately();
    } catch (_) {}
    if (!_narrationPlaying) {
      await ref.read(activityTrackingServiceProvider).closeSession();
    }
  }

  @override
  void dispose() {
    _narrationFollowTimer?.cancel();
    try {
      ref
          .read(narrationControllerProvider(_narrationScope).notifier)
          .detachHost();
    } catch (_) {}
    _iosWidgetSyncTimer?.cancel();
    _readingActivityTimer?.cancel();
    _cancelFullScreenTap();
    ReaderPlatformService.clearVolumeKeyListener();
    unawaited(ReaderPlatformService.setVolumeFlipEnabled(false));
    unawaited(ReaderPlatformService.setKeepScreenOn(false));
    unawaited(ReaderPlatformService.setScreenBrightness(-1.0));
    if (_appliedFullScreen) {
      unawaited(ReaderPlatformService.setImmersiveReader(false));
    }
    _keepScreenOnTimer?.cancel();
    _brightnessHudTimer?.cancel();
    _brightnessHud.dispose();
    if (!kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS) &&
        _readerOrientation.value != _ReaderOrientation.automatic) {
      unawaited(SystemChrome.setPreferredOrientations([]));
    }
    _readerOrientation.dispose();
    _screenDim.dispose();
    _historyDebounce?.cancel();
    _saveHistoryPosition();
    _bookProgressDebounce?.cancel();
    _searchController.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _onSearchQueryChanged(String query) {
    final pdfReader = _pdfKey.currentState;

    if (pdfReader != null) {
      pdfReader.startSearch(query);

      final searcher = pdfReader.textSearcher;

      if (!mounted) return;

      setState(() {
        _isSearching = searcher?.isSearching ?? false;
        _totalSearchMatches = searcher?.matches.length ?? 0;
        _searchMatchIndex = searcher?.currentIndex ?? 0;
      });

      return;
    } else if (_epubKey.currentState != null) {
      if (query.trim().isEmpty) {
        setState(() {
          _epubSearchResults = const [];
          _totalSearchMatches = 0;
          _searchMatchIndex = 0;
          _isSearching = false;
        });
      } else {
        setState(() => _isSearching = true);
        _epubKey.currentState!.search(query).then((results) {
          if (!mounted) return;
          setState(() {
            _epubSearchResults = results;
            _totalSearchMatches = results.length;
            _searchMatchIndex = 0;
            _isSearching = false;
          });
          if (results.isNotEmpty && _epubKey.currentState != null) {
            _epubKey.currentState!.jumpToSearchResult(results.first);
          }
        });
      }
    }
  }

  void _onNextSearchMatch() {
    final pdfReader = _pdfKey.currentState;
    final searcher = pdfReader?.textSearcher;

    if (pdfReader != null && searcher != null) {
      pdfReader.nextSearchMatch();

      if (!mounted) return;

      setState(() {
        _searchMatchIndex = searcher.currentIndex ?? 0;
        _totalSearchMatches = searcher.matches.length;
      });

      return;
    } else if (_epubSearchResults.isNotEmpty) {
      final nextIdx = (_searchMatchIndex + 1) % _epubSearchResults.length;
      setState(() => _searchMatchIndex = nextIdx);
      _epubKey.currentState?.jumpToSearchResult(_epubSearchResults[nextIdx]);
    }
  }

  void _onPrevSearchMatch() {
    final pdfReader = _pdfKey.currentState;
    final searcher = pdfReader?.textSearcher;

    if (pdfReader != null && searcher != null) {
      pdfReader.prevSearchMatch();

      if (!mounted) return;

      setState(() {
        _searchMatchIndex = searcher.currentIndex ?? 0;
        _totalSearchMatches = searcher.matches.length;
      });

      return;
    } else if (_epubSearchResults.isNotEmpty) {
      final prevIdx = (_searchMatchIndex - 1 + _epubSearchResults.length) %
          _epubSearchResults.length;
      setState(() => _searchMatchIndex = prevIdx);
      _epubKey.currentState?.jumpToSearchResult(_epubSearchResults[prevIdx]);
    }
  }

  void _closeSearch() {
    _searchController.clear();
    _pdfKey.currentState?.clearSearch();
    setState(() {
      _isSearchOpen = false;
      _totalSearchMatches = 0;
      _searchMatchIndex = 0;
      _isSearching = false;
      _epubSearchResults = const [];
    });
  }

  void _saveHistoryPosition() {
    final position = _pendingHistoryPosition;
    if (position == null) return;
    _navigationHistory.record(position);
    _pendingHistoryPosition = null;
  }

  Future<void> _openReadingHistory() async {
    _saveHistoryPosition();
    final positions = _navigationHistory.recent;
    final position = await showModalBottomSheet<ReaderPosition>(
      context: context,
      builder: (context) => PointerInterceptor(
        intercepting: _epubKey.currentState != null,
        child: SafeArea(
          child: Column(
            children: [
              const ListTile(title: Text('Reading History')),
              Expanded(
                child: positions.isEmpty
                    ? const Center(child: Text('No reading positions yet'))
                    : ListView.builder(
                        itemCount: positions.length,
                        itemBuilder: (context, index) {
                          final position = positions[index];
                          final progress =
                              '${position.progressPercentage.toStringAsFixed(1)}%';
                          final page = position.pageNumber;
                          return ListTile(
                            leading: const Icon(Icons.history_rounded),
                            title: Text(page == null
                                ? progress
                                : position.locationType == 'EPUB_CFI'
                                    ? 'Chapter page $page'
                                    : 'Page $page'),
                            subtitle: page == null ? null : Text(progress),
                            trailing: index == 0 ? const Text('Latest') : null,
                            onTap: () => Navigator.of(context).pop(position),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted || position == null) return;
    if (position.locationType == 'EPUB_CFI') {
      _epubKey.currentState?.toCfi(position.locationValue);
    } else if (position.locationType == 'DOCX_ANCHOR') {
      _docxKey.currentState?.jumpToPosition(position);
    } else if (position.pageNumber case final page?) {
      _pdfKey.currentState?.goToPage(page);
    }
  }

  Timer? _readingActivityTimer;
  String? _readingActivityLocation;

  void _trackVisibleLocation(ReaderPosition position) {
    if (position.locationType != 'PDF_PAGE' &&
        position.locationType != 'EPUB_CFI') return;
    final isPdf = position.locationType == 'PDF_PAGE';
    final location =
        isPdf ? position.pageNumber?.toString() : position.locationValue;
    if (location == null ||
        location.isEmpty ||
        location.length > 512 ||
        (isPdf && (position.pageNumber ?? 0) < 1) ||
        location == _readingActivityLocation) return;
    final store = ref.read(readingActivityProvider);
    if (store == null) return;
    _readingActivityLocation = location;
    _readingActivityTimer?.cancel();
    final route = ModalRoute.of(context);
    final locationOpened = DateTime.now();
    var visibleSince = locationOpened;
    _readingActivityTimer =
        Timer.periodic(const Duration(seconds: 5), (_) async {
      if (!mounted) return;
      final now = DateTime.now();
      final drawer = _scaffoldKey.currentState;
      final active =
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed &&
              (route?.isCurrent ?? false) &&
              drawer?.isDrawerOpen != true &&
              drawer?.isEndDrawerOpen != true &&
              identical(ref.read(readingActivityProvider), store);
      final elapsed = now.difference(visibleSince);
      final from = visibleSince;
      visibleSince = now;
      // Do not continue crediting an unattended open page indefinitely.
      if (now.difference(locationOpened) > const Duration(minutes: 5)) return;
      if (!active ||
          elapsed < const Duration(milliseconds: 4500) ||
          elapsed > const Duration(seconds: 8)) return;
      try {
        await store.page(
            book: widget.bookId,
            file: widget.fileId,
            title: widget.bookTitle,
            format: isPdf ? 'PDF' : 'EPUB',
            location: location,
            observed: now);
        if (!_narrationPlaying) {
          await store.time(
              book: widget.bookId,
              title: widget.bookTitle,
              audio: false,
              from: from,
              to: now);
        }
      } catch (error) {
        debugPrint('Could not persist reading activity: ${error.runtimeType}');
      }
    });
  }

  Timer? _iosWidgetSyncTimer;
  int? _lastIosCachedPage;
  ReaderPosition? _pendingIosWidgetPosition;

  void _scheduleIosWidgetSync(ReaderPosition position) {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.iOS) return;
    if (position.locationType != 'PDF_PAGE' &&
        position.locationType != 'EPUB_CFI') return;
    _pendingIosWidgetPosition = position;
    _iosWidgetSyncTimer?.cancel();
    if (_lastIosCachedPage == null) {
      unawaited(_flushIosWidgetSync());
      return;
    }
    _iosWidgetSyncTimer = Timer(const Duration(milliseconds: 600), () {
      unawaited(_flushIosWidgetSync());
    });
  }

  Future<void> _flushIosWidgetSync() async {
    _iosWidgetSyncTimer?.cancel();
    final position = _pendingIosWidgetPosition;
    if (position == null || !mounted) return;
    _pendingIosWidgetPosition = null;
    final owner = ref.read(authNotifierProvider).user?.id;
    if (owner == null) return;
    final isPdf = position.locationType == 'PDF_PAGE';
    final format = isPdf ? 'PDF' : 'EPUB';
    final doc = ref.read(readerDocumentProvider(_args)).valueOrNull;
    final book = ref
        .read(booksProvider)
        .valueOrNull
        ?.where((b) => b.id == widget.bookId)
        .firstOrNull;
    String snippet = (position.textAnchor ?? '').trim();
    var page = position.pageNumber ?? 1;
    if (isPdf) {
      final pdfPage = await _pdfKey.currentState?.currentPageText();
      if (!mounted) return;
      if (pdfPage != null && pdfPage.text.isNotEmpty) {
        page = pdfPage.page;
        snippet = pdfPage.text;
      }
    } else if (snippet.isEmpty && position.progressPercentage > 0) {
      snippet =
          'Reading ${widget.bookTitle} (${position.progressPercentage.toStringAsFixed(0)}%)';
    }
    if (snippet.length > 1200) {
      snippet = snippet.substring(0, 1200);
    }
    final shouldCachePages =
        _lastIosCachedPage == null || (page - _lastIosCachedPage!).abs() >= 10;
    if (shouldCachePages && (doc?.localFilePath?.isNotEmpty ?? false)) {
      _lastIosCachedPage = page;
    }
    final totalPages = position.totalPages ??
        ((book != null && book.pages > 0) ? book.pages : null);
    if (!mounted || ref.read(authNotifierProvider).user?.id != owner) return;
    final widgetApi = ref.read(apiClientProvider).boundToCurrentSession();

    await IOSWidgetService.updateReader(
      publishCloudSnapshot: (snapshot) async {
        if (!mounted || ref.read(authNotifierProvider).user?.id != owner) {
          return;
        }

        final preferences = await widgetApi.get('/widgets/reader/preferences');

        if (!mounted ||
            ref.read(authNotifierProvider).user?.id != owner ||
            preferences['enabled'] != true) {
          return;
        }

        await widgetApi.put(
          '/widgets/reader/snapshot',
          body: {
            ...snapshot,
            'darkTheme': _effectiveSettings(
              ref.read(bookReaderSettingsProvider(widget.bookId)),
            ).themeMode.isDark,
          },
        );
      },
      accountId: owner,
      title: widget.bookTitle,
      text: snippet,
      page: page < 1 ? 1 : page,
      bookId: widget.bookId,
      fileId: widget.fileId,
      format: format,
      totalPages: totalPages,
      progressPercentage: position.progressPercentage,
      coverPath: book?.effectiveCoverUrl,
      localFilePath: doc?.localFilePath,
      authToken: ref.read(authTokenProvider),
      cachePages: shouldCachePages,
    );
  }

  void _onPositionChanged(ReaderPosition position) {
    final explicitNavigation = _consumeExplicitNavigation();
    _latestReaderPosition = position;
    if (position.locationType == 'EPUB_CFI') {
      unawaited(_restoreCanonicalEpubChapter());
    }
    _scheduleNarrationFollowCheck(position);
    _trackVisibleLocation(position);
    _scheduleIosWidgetSync(position);
    _pendingHistoryPosition = position;
    _historyDebounce?.cancel();
    _historyDebounce =
        Timer(const Duration(milliseconds: 650), _saveHistoryPosition);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;

      ref.read(readerCurrentPositionProvider.notifier).state = position;
      ref.read(openDocumentsProvider.notifier).updateProgress(
            bookId: widget.bookId,
            fileId: widget.fileId,
            progressPercentage: position.progressPercentage,
          );

      ref.read(readerPositionServiceProvider).onPositionChanged(
            bookId: widget.bookId,
            fileId: widget.fileId,
            position: position,
          );

      ref.read(activityTrackingServiceProvider).updateProgress(
            currentLocation: position.locationValue,
            currentPage: position.pageNumber,
          );

      if (position.locationType == 'EPUB_CFI') {
        final params = ReadingProgressParams(
          bookId: widget.bookId,
          bookFileId: widget.fileId,
          format: 'EPUB',
        );

        ref
            .read(readingProgressNotifierProvider(params).notifier)
            .updateEpubPosition(
              intentionalBackward: explicitNavigation,
              chapterHref: position.chapterHref,
              chapterAnchor: _epubChapterTitle(position.chapterHref),
              chapterFraction: _epubChapterTitle(position.chapterHref) == null
                  ? null : position.chapterFraction,
              // Spine position is edition-local, not a matched chapter.
              chapterIndex: position.spineIndex,
              cfi: position.locationValue,
              progressPercentage: position.progressPercentage,
              pageNumber: position.pageNumber,
              totalPages: position.totalPages,
            );

        _scheduleBookProgressUpdate(
          position.progressPercentage / 100.0,
        );
      } else if (position.locationType == 'PDF_PAGE') {
        _pdfPageTotal = position.totalPages;
        _pdfCurrentPage = position.pageNumber;
        final params = ReadingProgressParams(
          bookId: widget.bookId,
          bookFileId: widget.fileId,
          format: 'PDF',
        );

        if (position.pageNumber != null && position.totalPages != null) {
          ref
              .read(readingProgressNotifierProvider(params).notifier)
              .updatePdfPage(
                intentionalBackward: explicitNavigation,
                page: position.pageNumber!,
                totalPages: position.totalPages!,
                chapterIndex: _pdfChapterAt(position.pageNumber!)?.$1,
                chapterAnchor: _pdfChapterAt(position.pageNumber!)?.$2,
              chapterFraction: _pdfChapterFraction(position.pageNumber!, position.totalPages!),
              );
        }

        _scheduleBookProgressUpdate(
          position.progressPercentage / 100.0,
        );
      }
    });
  }

  int? _pdfPageTotal;
  int? _pdfCurrentPage;

  void _scheduleBookProgressUpdate(double progress) {
    _pendingBookProgress = progress.clamp(0.0, 1.0);

    _bookProgressDebounce?.cancel();

    _bookProgressDebounce = Timer(
      const Duration(seconds: 2),
      _flushBookProgress,
    );
  }

  Future<void> _flushBookProgress() async {
    _bookProgressDebounce?.cancel();

    final progress = _pendingBookProgress;

    if (progress == null || !mounted) return;

    _pendingBookProgress = null;

    try {
      final total = _pdfPageTotal;
      final page = _pdfCurrentPage;
      final repository = ref.read(bookRepositoryProvider);
      if (page != null && total != null && repository is HttpBookRepository) {
        await repository.recordPdfPage(widget.bookId, page, total);
        if (mounted) ref.invalidate(booksProvider);
      } else {
        await ref
            .read(booksProvider.notifier)
            .setProgress(widget.bookId, progress);
      }

      ref.invalidate(homeReadingProgressProvider);
    } catch (error, stackTrace) {
      debugPrint('Book progress update failed: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  Future<void> _handleToggleBookmark(
      List<ReaderBookmark> existingBookmarks) async {
    final currentPos = ref.read(readerCurrentPositionProvider);
    final repo = ref.read(readerRepositoryProvider);

    final isAlreadyBookmarked = existingBookmarks.any((b) =>
        b.locationValue == currentPos?.locationValue ||
        (b.pageNumber != null && b.pageNumber == currentPos?.pageNumber));

    if (isAlreadyBookmarked) {
      final existing = existingBookmarks.firstWhere((b) =>
          b.locationValue == currentPos?.locationValue ||
          (b.pageNumber != null && b.pageNumber == currentPos?.pageNumber));
      await repo.deleteBookmark(bookId: widget.bookId, bookmarkId: existing.id);
    } else {
      await repo.createBookmark(
        bookId: widget.bookId,
        bookFileId: widget.fileId,
        locationType: currentPos?.locationType ?? 'PDF_PAGE',
        locationValue: currentPos?.locationValue ?? 'page=1',
        pageNumber: currentPos?.pageNumber,
        label: currentPos?.pageNumber != null
            ? 'Page ${currentPos!.pageNumber}'
            : 'Bookmark',
      );
    }
    ref.invalidate(readerBookmarksProvider(widget.bookId));
  }

  void _handleTextSelected({
    required String selectedText,
    required String startLocation,
    required String endLocation,
    int? pageNumber,
    List<NormalizedRect> rectangles = const [],
    Rect? targetRect,
  }) {
    if (selectedText.trim().isEmpty) {
      if (_activeSelection != null) {
        setState(() {
          _activeSelection = null;
        });
      }
      return;
    }
    setState(() {
      _activeSelection = ReaderTextSelectionState(
        selectedText: selectedText,
        startLocation: startLocation,
        endLocation: endLocation,
        pageNumber: pageNumber,
        rectangles: rectangles,
        targetRect: targetRect,
      );
    });
  }

  Future<void> _savePassageMark(
    ReaderTextSelectionState selection,
    HighlightColorOption color, {
    required bool underline,
    required bool epub,
  }) async {
    final location = <String, dynamic>{
      'startLocation': selection.startLocation,
      'endLocation': selection.endLocation,
      if (epub) 'cfi': selection.startLocation,
      if (underline) 'style': 'underline',
      if (selection.rectangles.isNotEmpty)
        'rectangles':
            selection.rectangles.map((rect) => rect.toJson()).toList(),
    };
    setState(() => _activeSelection = null);
    _epubKey.currentState?.clearSelection();
    _pdfKey.currentState?.clearSelection();
    await ref
        .read(bookFileAnnotationsProvider(_annotationParams).notifier)
        .addHighlight(
          selectedText: selection.selectedText,
          pageNumber: selection.pageNumber,
          color: color.hex,
          locationData: location,
        );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(
          underline ? 'Underlined passage' : 'Highlighted in ${color.name}'),
      duration: const Duration(seconds: 2),
    ));
  }

  Widget _buildFloatingAnnotationToolbarOverlay([ReaderFileType? fileType]) {
    final selection = _activeSelection;
    if (selection == null) return const SizedBox.shrink();

    final mediaQuery = MediaQuery.of(context);
    final screenSize = mediaQuery.size;
    final padding = mediaQuery.padding;

    final toolbarWidth = (screenSize.width - 32).clamp(0.0, 350.0);
    const double toolbarHeight = 175.0;

    double left;
    double top;

    if (selection.targetRect != null && selection.targetRect != Rect.zero) {
      final target = selection.targetRect!;
      left = (target.center.dx - (toolbarWidth / 2))
          .clamp(16.0, screenSize.width - toolbarWidth - 16.0);

      final spaceAbove = target.top - padding.top;
      if (spaceAbove >= toolbarHeight + 16.0) {
        top = target.top - toolbarHeight - 12.0;
      } else {
        top = target.bottom + 12.0;
        if (top + toolbarHeight > screenSize.height - padding.bottom - 16.0) {
          top = (screenSize.height - toolbarHeight) / 2;
        }
      }
    } else {
      left = (screenSize.width - toolbarWidth) / 2;
      top = padding.top + 70.0;
    }

    return Stack(
      children: [
        Positioned(
          left: left,
          top: top,
          width: toolbarWidth,
          child: PointerInterceptor(
            intercepting: fileType == null || fileType == ReaderFileType.epub,
            child: Material(
              color: Colors.transparent,
              child: AnnotationContextMenu(
                selectedText: selection.selectedText,
                pageNumber: selection.pageNumber,
                onHighlight: (color) => _savePassageMark(selection, color,
                    underline: false, epub: fileType == ReaderFileType.epub),
                onUnderline: (color) => _savePassageMark(selection, color,
                    underline: true, epub: fileType == ReaderFileType.epub),
                onAddNote: () async {
                  final selText = selection.selectedText;
                  final pageNum = selection.pageNumber;
                  final startLoc = selection.startLocation;
                  final endLoc = selection.endLocation;
                  final rects = selection.rectangles;

                  setState(() {
                    _activeSelection = null;
                  });

                  final note = await AddNoteDialog.show(
                    context,
                    selectedText: selText,
                    pageNumber: pageNum,
                  );

                  if (note != null && note.trim().isNotEmpty && mounted) {
                    final locationData = <String, dynamic>{
                      'startLocation': startLoc,
                      'endLocation': endLoc,
                      if (rects.isNotEmpty)
                        'rectangles': rects.map((r) => r.toJson()).toList(),
                    };
                    if (startLoc.contains('/6/') ||
                        startLoc.contains('epubcfi') ||
                        startLoc.contains(':')) {
                      locationData['cfi'] = startLoc;
                    }

                    await ref
                        .read(bookFileAnnotationsProvider(_annotationParams)
                            .notifier)
                        .addNote(
                          noteText: note.trim(),
                          selectedText: selText,
                          pageNumber: pageNum,
                          locationData: locationData,
                        );

                    _epubKey.currentState?.clearSelection();
                    _pdfKey.currentState?.clearSelection();

                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Note attached to passage'),
                          duration: Duration(seconds: 2),
                        ),
                      );
                    }
                  } else {
                    _epubKey.currentState?.clearSelection();
                    _pdfKey.currentState?.clearSelection();
                  }
                },
                onSaveQuote: () => _saveQuoteWithColor(
                  selection,
                  HighlightColors.defaultColor,
                ),
                onSaveQuoteWithColor: (color) =>
                    _saveQuoteWithColor(selection, color),
                onDefine: () {
                  final text = selection.selectedText;
                  setState(() {
                    _activeSelection = null;
                  });
                  _epubKey.currentState?.clearSelection();
                  _pdfKey.currentState?.clearSelection();
                  DictionaryLookupSheet.show(
                    context,
                    selectedText: text,
                    bookTitle: widget.bookTitle,
                  );
                },
                onTranslate: () async {
                  final text = selection.selectedText;
                  setState(() {
                    _activeSelection = null;
                  });
                  _epubKey.currentState?.clearSelection();
                  _pdfKey.currentState?.clearSelection();
                  await _translateSelection(text);
                },
                onCopy: () {
                  Clipboard.setData(
                      ClipboardData(text: selection.selectedText));
                  setState(() {
                    _activeSelection = null;
                  });
                  _epubKey.currentState?.clearSelection();
                  _pdfKey.currentState?.clearSelection();
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Passage copied to clipboard'),
                      duration: Duration(seconds: 2),
                    ),
                  );
                },
                onDismiss: () {
                  setState(() {
                    _activeSelection = null;
                  });
                  _epubKey.currentState?.clearSelection();
                  _pdfKey.currentState?.clearSelection();
                },
              ),
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _saveQuoteWithColor(
    ReaderTextSelectionState selection,
    HighlightColorOption colorOption,
  ) async {
    final selText = selection.selectedText;
    final pageNum = selection.pageNumber;
    final startLoc = selection.startLocation;
    final endLoc = selection.endLocation;
    final rects = selection.rectangles;

    final locationData = <String, dynamic>{
      'startLocation': startLoc,
      'endLocation': endLoc,
      if (rects.isNotEmpty) 'rectangles': rects.map((r) => r.toJson()).toList(),
    };
    if (startLoc.contains('/6/') ||
        startLoc.contains('epubcfi') ||
        startLoc.contains(':')) {
      locationData['cfi'] = startLoc;
    }

    await ref
        .read(bookFileAnnotationsProvider(_annotationParams).notifier)
        .addQuote(
          selectedText: selText,
          pageNumber: pageNum,
          color: colorOption.hex,
          locationData: locationData,
        );

    try {
      ref.read(quotesHighlightsProvider.notifier).addItem(
            text: selText,
            source: widget.bookTitle,
            chapter: pageNum != null ? 'Page $pageNum' : 'Passage',
            isQuote: true,
          );
    } catch (_) {}

    if (mounted) {
      setState(() => _activeSelection = null);
    }
    _epubKey.currentState?.clearSelection();
    _pdfKey.currentState?.clearSelection();

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Saved to Quotes (${colorOption.name})'),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  Future<String> _translateToEnglishHybrid(String text) async {
    final language = await ref
        .read(ttsServiceProvider)
        .identifySpeechLanguage(text, minimumLength: 1);
    if (language == 'en') return text;

    final client = ReadingAssistantClient();
    try {
      return await client.answer(
        title: 'Selected passage',
        excerpt: text,
        history: const [],
        question:
            'Translate the excerpt into English. If it is already in English, reproduce it unchanged. Return only the passage.',
      );
    } catch (_) {
      final uri = Uri.https('translate.googleapis.com', '/translate_a/single', {
        'client': 'gtx',
        'sl': 'auto',
        'tl': 'en',
        'dt': 't',
        'q': text,
      });
      final res = await http.get(uri).timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        if (decoded is List && decoded.length > 2 && decoded[2] == 'en') {
          return text;
        }
        if (decoded is List && decoded.isNotEmpty && decoded.first is List) {
          final translated = (decoded.first as List)
              .whereType<List>()
              .map(
                  (part) => part.isNotEmpty ? part.first?.toString() ?? '' : '')
              .join();
          if (translated.trim().isNotEmpty) return translated.trim();
        }
      }
      rethrow;
    } finally {
      client.close();
    }
  }

  Future<void> _translateSelection(String text) async {
    final translated = _translateToEnglishHybrid(text);
    await showDialog<void>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Translate to English'),
        content: FutureBuilder<String>(
          future: translated,
          builder: (_, result) {
            if (result.hasError) {
              return const Text(
                  'Offline translation is unavailable. You can open Google Translate below.');
            }
            if (!result.hasData) {
              return const SizedBox(
                  height: 48,
                  child: Center(child: CircularProgressIndicator()));
            }
            return SingleChildScrollView(child: SelectableText(result.data!));
          },
        ),
        actions: [
          TextButton(
            onPressed: () {
              final uri = Uri.https('translate.google.com', '/', {
                'sl': 'auto',
                'tl': 'en',
                'text': text,
                'op': 'translate',
              });
              unawaited(launchUrl(uri, mode: LaunchMode.externalApplication));
            },
            child: const Text('Google Translate'),
          ),
          TextButton(
              onPressed: () => Navigator.pop(dialog),
              child: const Text('Close')),
        ],
      ),
    );
  }

  Future<void> _handleResetProgress() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reset Reading Progress?'),
        content: const Text(
          'This will clear your saved reading position for this book file and return to the beginning.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Reset Progress'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      Navigator.of(context).pop(); // Close settings panel
      await ref.read(readerRepositoryProvider).resetPosition(
            bookId: widget.bookId,
            fileId: widget.fileId,
          );
      if (_pdfKey.currentState != null) {
        _pdfKey.currentState!.goToPage(1);
      }
      ref.read(readerCurrentPositionProvider.notifier).state =
          const ReaderPosition(
        locationType: 'PDF_PAGE',
        locationValue: 'page=1',
        pageNumber: 1,
        progressPercentage: 0.0,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('Reading progress reset to the beginning.')),
        );
      }
    }
  }

  ReaderSettings _effectiveSettings(ReaderSettings savedSettings) {
    final effectiveTheme = savedSettings.hasThemeOverride
        ? savedSettings.themeMode
        : ReaderThemeMode.light;
    return savedSettings.copyWith(themeMode: effectiveTheme);
  }

  void _openSettingsPanel() {
    final books = ref.read(booksProvider).valueOrNull ?? const <Book>[];
    final currentBook = books.where((b) => b.id == widget.bookId).firstOrNull;
    final sampleText = _docxKey.currentState?.sampleText;
    final detectedLanguage = SystemFontService.detectDocumentLanguage(
      metadataLanguage: currentBook?.genre,
      sampleText: sampleText,
    );

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Consumer(
        builder: (context, ref, _) {
          final settings = _effectiveSettings(
            ref.watch(bookReaderSettingsProvider(widget.bookId)),
          );
          final notifier =
              ref.read(bookReaderSettingsProvider(widget.bookId).notifier);
          final isEpub = widget.fileFormat.toLowerCase() == 'epub';
          final isPdf = widget.fileFormat.toLowerCase() == 'pdf';
          return ReaderSettingsPanel(
            settings: settings,
            detectedLanguage: detectedLanguage,
            onToggleEpubDayNight: () => notifier.setThemeMode(
              settings.themeMode == ReaderThemeMode.light
                  ? ReaderThemeMode.nightContrast
                  : ReaderThemeMode.light,
            ),
            onReadingPreset: isPdf
                ? null
                : (largeContrast) =>
                    notifier.applyReadingPreset(largeContrast: largeContrast),
            onFontChanged: isPdf ? null : notifier.updateFont,
            onCustomFontChanged: isPdf ? null : notifier.updateCustomFontFamily,
            onWritingSystemChanged: isPdf ? null : notifier.updateWritingSystem,
            onBoldChanged: notifier.updateBold,
            onFontWeightChanged: isPdf ? null : notifier.updateFontWeight,
            onAlignmentChanged: notifier.updateTextAlign,
            onTextAlignmentChanged: isPdf ? null : notifier.updateTextAlignment,
            onParagraphSpacingChanged:
                isPdf ? null : notifier.updateParagraphSpacing,
            onParagraphIndentChanged:
                isPdf ? null : notifier.updateParagraphIndent,
            onHyphenationChanged: isEpub ? notifier.updateHyphenation : null,
            onPageMarginsEnabledChanged: notifier.updatePageMarginsEnabled,
            onTwoPageLandscapeChanged: notifier.updateTwoPageLandscape,
            onFlipAnimationChanged: notifier.updateFlipAnimation,
            onVolumeButtonsFlipChanged: notifier.updateVolumeButtonsFlip,
            onHorizontalIndicatorChanged: notifier.updateHorizontalIndicator,
            onHorizontalTouchSchemeChanged:
                notifier.updateHorizontalTouchScheme,
            onVerticalIndicatorChanged: notifier.updateVerticalIndicator,
            onVerticalTouchSchemeChanged: notifier.updateVerticalTouchScheme,
            onFullScreenChanged: notifier.updateFullScreenMode,
            onKeepScreenOnChanged: notifier.updateKeepScreenOn,
            onOpenTranslator: () {
              _translateSelection(widget.bookTitle);
            },
            onOpenDictionary: () {
              DictionaryLookupSheet.show(
                this.context,
                selectedText: widget.bookTitle,
                bookTitle: widget.bookTitle,
              );
            },
            onOpenWebSearch: () {
              final uri = Uri.https(
                  'www.google.com', '/search', {'q': widget.bookTitle});
              unawaited(launchUrl(uri, mode: LaunchMode.externalApplication));
            },
            onFontSizeChanged: notifier.updateFontSize,
            onLineSpacingChanged: notifier.updateLineSpacing,
            onMarginChanged: notifier.updateMargin,
            onPageLayoutChanged: notifier.updatePageLayout,
            onResetProgress: _handleResetProgress,
            displayControls: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ValueListenableBuilder<double>(
                  valueListenable: _screenDim,
                  builder: (_, dim, __) => Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Reader brightness'),
                      Slider(
                        min: 0.15,
                        max: 1,
                        divisions: 17,
                        value: 1 - dim,
                        label: '${((1 - dim) * 100).round()}%',
                        onChanged: (brightness) =>
                            _screenDim.value = 1 - brightness,
                      ),
                      if (dim > 0)
                        TextButton(
                            onPressed: () => _screenDim.value = 0,
                            child: const Text('Use device brightness')),
                    ],
                  ),
                ),
                if (_pdfKey.currentState != null)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.wrap_text),
                    title: const Text('Switch PDF text reflow'),
                    onTap: () {
                      Navigator.of(ctx).pop();
                      _pdfKey.currentState?.toggleReflow();
                    },
                  ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.mic_outlined),
                  title: const Text('Record a voice note'),
                  onTap: () {
                    final position = _latestReaderPosition;
                    Navigator.of(ctx).pop();
                    context.push(Uri(path: '/voice-recorder', queryParameters: {
                      'bookId': widget.bookId,
                      if (position != null) ...{
                        'locationType': position.locationType,
                        'locationValue': position.locationValue,
                        if (position.pageNumber != null)
                          'page': position.pageNumber.toString(),
                      },
                    }).toString());
                  },
                ),
                if (_supportsOrientationPicker)
                  ValueListenableBuilder<_ReaderOrientation>(
                    valueListenable: _readerOrientation,
                    builder: (_, mode, __) => ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.screen_rotation_rounded),
                      title: const Text('Screen orientation'),
                      subtitle: Text(mode.label),
                      onTap: _openOrientationPicker,
                    ),
                  ),
              ],
            ),
            onOpenHistory: () {
              Navigator.of(ctx).pop();
              _openReadingHistory();
            },
          );
        },
      ),
    );
  }

  Future<void> _handleOverflowAction(String action, ReaderDocument doc) async {
    switch (action) {
      case 'environment':
        await ReadingEnvironmentSheet.show(context);
      case 'theme':
        _toggleEpubDayNight();
      case 'fullscreen':
        ref
            .read(bookReaderSettingsProvider(widget.bookId).notifier)
            .updateFullScreenMode(true);
      case 'windows':
        await _openWindowsSwitcher();
      case 'review':
        if (mounted) {
          context.push('/book/${Uri.encodeComponent(widget.bookId)}');
        }
      case 'share':
        await _shareCurrentBook(doc);
      case 'add_to':
        await _openAddToCollectionsSheet();
      case 'trash':
        await _moveCurrentBookToTrash();
      case 'about':
        await _showAboutDialog(doc);
    }
  }

  Future<void> _openWindowsSwitcher() async {
    final openDocs = ref.read(openDocumentsProvider);
    final isAndroid =
        !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: const Text(
                'Open Books & Windows',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
              trailing: isAndroid
                  ? TextButton.icon(
                      onPressed: () {
                        Navigator.of(ctx).pop();
                        unawaited(ReaderPlatformService.openBookInNewWindow(
                          bookId: widget.bookId,
                          fileId: widget.fileId,
                          bookTitle: widget.bookTitle,
                          fileFormat: widget.fileFormat,
                        ));
                      },
                      icon: const Icon(Icons.open_in_new_rounded, size: 18),
                      label: const Text('New Window'),
                    )
                  : null,
            ),
            if (openDocs.isEmpty)
              const Padding(
                padding: EdgeInsets.all(20),
                child: Text('Only this document is open.'),
              )
            else
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: openDocs.length,
                  itemBuilder: (_, index) {
                    final item = openDocs[index];
                    final isCurrent = item.bookId == widget.bookId &&
                        item.fileId == widget.fileId;
                    return ListTile(
                      leading: Icon(
                        isCurrent
                            ? Icons.menu_book_rounded
                            : Icons.auto_stories_outlined,
                        color: isCurrent ? ClayColors.deepPurple : null,
                      ),
                      title: Text(item.bookTitle),
                      subtitle: Text(
                          '${item.fileFormat.toUpperCase()} · ${item.progressPercentage.toStringAsFixed(1)}%'),
                      trailing: isCurrent
                          ? const Chip(label: Text('Active'))
                          : IconButton(
                              icon: const Icon(Icons.close_rounded, size: 18),
                              onPressed: () {
                                ref
                                    .read(openDocumentsProvider.notifier)
                                    .closeDocument(
                                      bookId: item.bookId,
                                      fileId: item.fileId,
                                    );
                                Navigator.of(ctx).pop();
                              },
                            ),
                      onTap: isCurrent
                          ? () => Navigator.of(ctx).pop()
                          : () {
                              Navigator.of(ctx).pop();
                              context.pushReplacement(
                                '/reader/${item.bookId}/${item.fileId}?title=${Uri.encodeComponent(item.bookTitle)}&format=${Uri.encodeComponent(item.fileFormat)}',
                              );
                            },
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _shareCurrentBook(ReaderDocument doc) async {
    final ext = doc.fileFormat.toLowerCase();
    final safeBase =
        doc.bookTitle.trim().isEmpty ? 'book' : doc.bookTitle.trim();
    final shared = await ReaderPlatformService.shareBookFile(
      filePath: doc.localFilePath,
      bytes: doc.fileBytes,
      fileName: '$safeBase.$ext',
      title: doc.bookTitle,
    );
    if (!shared && mounted) {
      await Clipboard.setData(
        ClipboardData(text: 'Reading "${doc.bookTitle}" in Booklynn'),
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Book details copied ready to share')),
        );
      }
    }
  }

  Future<void> _openAddToCollectionsSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => Consumer(
        builder: (context, ref, _) {
          final books = ref.watch(booksProvider).valueOrNull ?? const <Book>[];
          final book = books.where((b) => b.id == widget.bookId).firstOrNull;
          final shelves = ref.watch(bookshelfListProvider);
          final isFavorite = (book?.rating ?? 0) >= 4.0;

          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Add to...',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 8),
                  if (book != null) ...[
                    SwitchListTile(
                      secondary: Icon(
                        isFavorite
                            ? Icons.favorite_rounded
                            : Icons.favorite_border_rounded,
                        color: ClayColors.coral,
                      ),
                      title: const Text('Favorites'),
                      value: isFavorite,
                      onChanged: (fav) async {
                        await ref
                            .read(booksProvider.notifier)
                            .updateBookDetails(
                              book.copyWith(rating: fav ? 5.0 : 3.0),
                            );
                      },
                    ),
                    Wrap(
                      spacing: 8,
                      children: [
                        ChoiceChip(
                          label: const Text('To Read'),
                          selected: book.status == ReadingStatus.wantToRead ||
                              book.status == ReadingStatus.toRead,
                          onSelected: (_) => ref
                              .read(booksProvider.notifier)
                              .setStatus(book.id, ReadingStatus.wantToRead),
                        ),
                        ChoiceChip(
                          label: const Text('Currently Reading'),
                          selected:
                              book.status == ReadingStatus.currentlyReading,
                          onSelected: (_) => ref
                              .read(booksProvider.notifier)
                              .setStatus(
                                  book.id, ReadingStatus.currentlyReading),
                        ),
                        ChoiceChip(
                          label: const Text('Have Read'),
                          selected: book.status == ReadingStatus.completed,
                          onSelected: (_) => ref
                              .read(booksProvider.notifier)
                              .setStatus(book.id, ReadingStatus.completed),
                        ),
                      ],
                    ),
                    const Divider(height: 20),
                  ],
                  const Text(
                    'Collections / Bookshelves',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  if (shelves.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 12),
                      child: Text('No custom collections yet.'),
                    )
                  else
                    Flexible(
                      child: ListView(
                        shrinkWrap: true,
                        children: [
                          for (final shelf in shelves)
                            CheckboxListTile(
                              title: Text(shelf.name),
                              value: shelf.bookIds.contains(widget.bookId),
                              onChanged: (checked) async {
                                final notifier = ref.read(
                                    bookshelfListNotifierProvider.notifier);
                                if (checked == true) {
                                  await notifier.addBookToShelf(
                                      shelf.id, widget.bookId);
                                } else {
                                  await notifier.removeBookFromShelf(
                                      shelf.id, widget.bookId);
                                }
                              },
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _moveCurrentBookToTrash() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Move to Trash?'),
        content: Text(
          'Move "${widget.bookTitle}" to Trash? You can restore it later from Deleted Books.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Move to Trash'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await ref.read(booksProvider.notifier).moveToDeleted(widget.bookId);
    if (mounted) {
      Navigator.of(context).maybePop();
    }
  }

  Future<void> _showAboutDialog(ReaderDocument doc) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(doc.bookTitle),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Format: ${doc.fileFormat.toUpperCase()}'),
            const SizedBox(height: 8),
            const Text(
              'Booklynn includes all reader tools free: TTS with background playback, Dictionary & Google lookup, Library view, My Fonts (.ttf/.otf import), Quote Colors, and Quotes collection.',
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final env = ref.watch(readingEnvironmentProvider);
    final isMusicPlaying =
        ref.watch(readerMusicProvider.select((s) => s.isPlaying));
    final showOrnaments = env.visualMode != ReaderVisualMode.distractionFree &&
        env.preset != ReadingEnvironmentPreset.distractionFree;

    final progressParams = ReadingProgressParams(
      bookId: widget.bookId,
      bookFileId: widget.fileId,
      format: widget.fileFormat,
    );
    ref.watch(
        readingProgressNotifierProvider(progressParams).select((_) => null));

    final docAsync = ref.watch(readerDocumentProvider(_args));
    final currentPosition = ref.watch(readerCurrentPositionProvider);
    final savedSettings = ref.watch(bookReaderSettingsProvider(widget.bookId));
    final settings = _effectiveSettings(savedSettings);
    final bookmarksAsync = ref.watch(readerBookmarksProvider(widget.bookId));
    final annotationsAsync =
        ref.watch(bookFileAnnotationsProvider(_annotationParams));

    final bookmarks = bookmarksAsync.value ?? [];
    final annotations = annotationsAsync.value ?? [];

    final isCurrentBookmarked = bookmarks.any((b) =>
        b.locationValue == currentPosition?.locationValue ||
        (b.pageNumber != null && b.pageNumber == currentPosition?.pageNumber));

    _syncSystemModeWithSettings(settings);

    return docAsync.when(
      loading: () => Scaffold(
        body: ReaderLoadingView(title: widget.bookTitle),
      ),
      error: (e, _) => Scaffold(
        body: ReaderErrorView(
          message: e.toString(),
          onRetry: () => ref.invalidate(readerDocumentProvider(_args)),
        ),
      ),
      data: (doc) {
        final fileType = ReaderFileType.fromFormat(doc.fileFormat);

        return PopScope(
          canPop: true,
          onPopInvokedWithResult: (didPop, result) {
            _bookProgressDebounce?.cancel();
            if (mounted) {
              _flushBookProgress();
              unawaited(_flushIosWidgetSync());
            }
            if (!_sessionClosed) {
              _sessionClosed = true;
              ref.read(readerPositionServiceProvider).flushPending();
              if (!_narrationPlaying) {
                ref.read(activityTrackingServiceProvider).closeSession();
              }
              try {
                final progressParams = ReadingProgressParams(
                  bookId: widget.bookId,
                  bookFileId: widget.fileId,
                  format: widget.fileFormat,
                );
                ref
                    .read(readingProgressNotifierProvider(progressParams)
                        .notifier)
                    .saveImmediately();
              } catch (_) {}
            }
            ref.invalidate(booksProvider);
            ref.invalidate(homeReadingProgressProvider);
          },
          child: BooklynnClayCanvas(
            showOrnaments: !settings.fullScreenMode && showOrnaments,
            child: Scaffold(
              key: _scaffoldKey,
              backgroundColor: settings.fullScreenMode
                  ? settings.themeMode.backgroundColor
                  : Colors.transparent,
              drawer: ReaderSidebar(
                chapters: _chapters,
                bookmarks: bookmarks,
                currentPage: currentPosition?.pageNumber,
                onSelectChapter: (chapter) {
                  if (chapter.pageNumber != null &&
                      _pdfKey.currentState != null) {
                    _markExplicitNavigation();
                    _pdfKey.currentState!.goToPage(chapter.pageNumber!);
                  } else if (chapter.href != null &&
                      _epubKey.currentState != null) {
                    _markExplicitNavigation();
                    _epubKey.currentState!.toCfi(chapter.href!);
                  } else if (chapter.href != null) {
                    _docxKey.currentState?.goToChapter(chapter.href!);
                  }
                },
                onSelectBookmark: (b) {
                  if (b.pageNumber != null && _pdfKey.currentState != null) {
                    _markExplicitNavigation();
                    _pdfKey.currentState!.goToPage(b.pageNumber!);
                  } else if ((b.locationType == 'EPUB_CFI' ||
                          b.locationValue.contains('epubcfi') ||
                          b.locationValue.contains('/6/')) &&
                      _epubKey.currentState != null) {
                    _markExplicitNavigation();
                    _epubKey.currentState!.toCfi(b.locationValue);
                  }
                },
                onDeleteBookmark: (b) async {
                  await ref.read(readerRepositoryProvider).deleteBookmark(
                        bookId: widget.bookId,
                        bookmarkId: b.id,
                      );
                  ref.invalidate(readerBookmarksProvider(widget.bookId));
                },
              ),
              endDrawer: Drawer(
                width: 380,
                child: PointerInterceptor(
                  intercepting: fileType == ReaderFileType.epub,
                  child: BookAnnotationsPanel(
                    bookId: widget.bookId,
                    bookFileId: widget.fileId,
                    bookTitle: widget.bookTitle,
                    currentPage: currentPosition?.pageNumber,
                    onSelectAnnotation: (annotation) {
                      Navigator.of(context).pop();
                      if (annotation.pageNumber != null &&
                          _pdfKey.currentState != null) {
                        _pdfKey.currentState!.jumpToAnnotation(annotation);
                      } else if (annotation.epubCfi != null &&
                          _epubKey.currentState != null) {
                        _epubKey.currentState!.toCfi(annotation.epubCfi!);
                      }
                    },
                    onSelectBookmark: (b) {
                      Navigator.of(context).pop();
                      if (b.pageNumber != null &&
                          _pdfKey.currentState != null) {
                        _markExplicitNavigation();
                    _pdfKey.currentState!.goToPage(b.pageNumber!);
                      } else if ((b.locationType == 'EPUB_CFI' ||
                              b.locationValue.contains('epubcfi') ||
                              b.locationValue.contains('/6/')) &&
                          _epubKey.currentState != null) {
                        _markExplicitNavigation();
                    _epubKey.currentState!.toCfi(b.locationValue);
                      }
                    },
                  ),
                ),
              ),
              body: Stack(
                fit: StackFit.expand,
                children: [
                  Positioned.fill(
                    child: BooklynnReaderShell(
                      fullScreen: settings.fullScreenMode,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (!settings.fullScreenMode) ...[
                            PointerInterceptor(
                              intercepting: fileType == ReaderFileType.epub,
                              child: BooklynnReaderHeader(
                                isBookmarked: isCurrentBookmarked,
                                isMusicPlaying: isMusicPlaying,
                                onToggleBookmark: () =>
                                    _handleToggleBookmark(bookmarks),
                                onOpenMusic: () =>
                                    ReaderMusicSheet.show(context),
                                onOpenSettings: _openSettingsPanel,
                                onOpenTableOfContents: () =>
                                    _scaffoldKey.currentState?.openDrawer(),
                                onOpenAnnotations: () =>
                                    _scaffoldKey.currentState?.openEndDrawer(),
                                onSearch: () => setState(
                                    () => _isSearchOpen = !_isSearchOpen),
                                onListenTts: () => _openNarrationSheet(
                                    fileType, doc, currentPosition),
                                onAskPage: !kIsWeb &&
                                        (defaultTargetPlatform ==
                                                TargetPlatform.android ||
                                            defaultTargetPlatform ==
                                                TargetPlatform.iOS) &&
                                        fileType == ReaderFileType.pdf
                                    ? () => _askAboutPdfPage(doc)
                                    : null,
                                onOverflowSelected: (action) =>
                                    _handleOverflowAction(action, doc),
                              ),
                            ),
                            const SizedBox(height: 12),
                            PointerInterceptor(
                              intercepting: fileType == ReaderFileType.epub,
                              child: Row(children: [
                                Expanded(
                                    child: BooklynnBookTitlePill(
                                        title: doc.bookTitle,
                                        onBack: _exitReader)),
                                _speaker(fileType,
                                    currentPosition ?? doc.initialPosition),
                              ]),
                            ),
                            const SizedBox(height: 14),
                          ],
                          Expanded(
                            child: Listener(
                              behavior: HitTestBehavior.translucent,
                              onPointerDown: fileType == ReaderFileType.epub
                                  ? null
                                  : _onReaderPointerDown,
                              onPointerMove: _onReaderPointerMove,
                              onPointerUp: _onReaderPointerUp,
                              onPointerCancel: (_) => _cancelFullScreenTap(),
                              child: BooklynnInsetReadingWell(
                                fullScreen: settings.fullScreenMode,
                                themeMode: settings.themeMode,
                                child: _buildReaderBody(
                                    fileType, doc, settings, annotations),
                              ),
                            ),
                          ),
                          if (!settings.fullScreenMode) ...[
                            const SizedBox(height: 14),
                            PointerInterceptor(
                              intercepting: fileType == ReaderFileType.epub,
                              child: BooklynnReaderFooter(
                                format: doc.fileFormat,
                                currentPage: currentPosition?.pageNumber,
                                totalPages: currentPosition?.totalPages,
                                pageLabel: currentPosition?.pageLabel,
                                progressPercentage:
                                    currentPosition?.progressPercentage ?? 0.0,
                                indicator: settings.activeIndicator,
                                onPrevious: () => _flipPage(forward: false),
                                onNext: () => _flipPage(forward: true),
                                onTapProgress: () => _openProgressScrubber(
                                  fileType,
                                  settings,
                                  currentPosition,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  Positioned.fill(
                    child: IgnorePointer(
                      child: ValueListenableBuilder<double>(
                        valueListenable: _screenDim,
                        builder: (_, dim, __) => ColoredBox(
                            color: Colors.black.withValues(alpha: dim)),
                      ),
                    ),
                  ),
                  if (fileType != ReaderFileType.epub)
                    Positioned(
                      left: 0,
                      top: 48,
                      bottom: 48,
                      width: 30,
                      child: GestureDetector(
                        behavior: HitTestBehavior.translucent,
                        onVerticalDragUpdate: (details) {
                          final delta = details.delta.dy / 260;
                          _nativeBrightness =
                              (_nativeBrightness - delta).clamp(0.05, 1.0);
                          _screenDim.value =
                              (_screenDim.value + delta).clamp(0.0, 0.85);
                          unawaited(ReaderPlatformService.setScreenBrightness(
                              _nativeBrightness));
                          _brightnessHud.value = _nativeBrightness;
                          _brightnessHudTimer?.cancel();
                          _brightnessHudTimer =
                              Timer(const Duration(milliseconds: 900), () {
                            if (mounted) _brightnessHud.value = null;
                          });
                        },
                      ),
                    ),
                  ValueListenableBuilder<double?>(
                    valueListenable: _brightnessHud,
                    builder: (_, level, __) {
                      if (level == null) return const SizedBox.shrink();
                      return Positioned(
                        left: 24,
                        top: 72,
                        child: IgnorePointer(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 8),
                            decoration: BoxDecoration(
                              color: Colors.black87,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.brightness_6_rounded,
                                    color: Colors.white, size: 16),
                                const SizedBox(width: 6),
                                Text(
                                  '${(level * 100).round()}%',
                                  style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 12),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                  if (settings.fullScreenMode)
                    Positioned(
                      left: _showFullScreenFooter || _showOrientationTray
                          ? 0
                          : null,
                      right: 0,
                      bottom: 0,
                      child: PointerInterceptor(
                        intercepting: fileType == ReaderFileType.epub,
                        child: _buildFullScreenFooter(
                          settings,
                          currentPosition,
                          fileType,
                        ),
                      ),
                    ),
                  if (_isSearchOpen)
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      child: PointerInterceptor(
                        intercepting: fileType == ReaderFileType.epub,
                        child: ReaderSearchBar(
                          controller: _searchController,
                          onQueryChanged: _onSearchQueryChanged,
                          onNextMatch: _onNextSearchMatch,
                          onPrevMatch: _onPrevSearchMatch,
                          onClose: _closeSearch,
                          currentMatchIndex: _searchMatchIndex,
                          totalMatches: _totalSearchMatches,
                          isSearching: _isSearching,
                        ),
                      ),
                    ),
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: settings.fullScreenMode ? 78 : 92,
                    child: _buildNarrationOverlay(
                        fileType, doc, settings.fullScreenMode),
                  ),
                  if (_activeSelection != null)
                    _buildFloatingAnnotationToolbarOverlay(fileType),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildFullScreenFooter(
    ReaderSettings settings,
    ReaderPosition? position,
    ReaderFileType fileType,
  ) {
    final foreground = settings.themeMode.textColor;
    final page = position?.pageNumber;
    final total = position?.totalPages;
    final progress = fileType == ReaderFileType.epub
        ? '${(position?.progressPercentage ?? 0).toStringAsFixed(1)}%'
        : position?.pageLabel ??
            (page != null && total != null && total > 0
                ? '$page of $total'
                : '${(position?.progressPercentage ?? 0).toStringAsFixed(1)}%');
    void showControls() => ref
        .read(bookReaderSettingsProvider(widget.bookId).notifier)
        .updateFullScreenMode(false);

    return SafeArea(
      top: false,
      child: Align(
        alignment: Alignment.bottomRight,
        child: Material(
          color: settings.themeMode.backgroundColor.withValues(alpha: 0.94),
          child: !_showFullScreenFooter
              ? IconButton(
                  tooltip: 'Show reading progress',
                  color: foreground.withValues(alpha: 0.7),
                  onPressed: () => setState(() => _showFullScreenFooter = true),
                  icon: const Icon(Icons.keyboard_arrow_up_rounded),
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_showOrientationTray) _buildOrientationTray(foreground),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: LinearProgressIndicator(
                          value: ((position?.progressPercentage ?? 0.0) / 100.0)
                              .clamp(0.0, 1.0),
                          minHeight: 5,
                          backgroundColor: foreground.withValues(alpha: 0.18),
                          color: ClayColors.royalLilac,
                        ),
                      ),
                    ),
                    Row(
                      children: [
                        TextButton(
                          onPressed: _openReadingHistory,
                          style:
                              TextButton.styleFrom(foregroundColor: foreground),
                          child: const Text('History'),
                        ),
                        _speaker(fileType, position),
                        IconButton(
                          tooltip: 'Reading Music',
                          color: foreground,
                          onPressed: () => ReaderMusicSheet.show(context),
                          icon: Icon(
                            ref.watch(readerMusicProvider
                                    .select((s) => s.isPlaying))
                                ? Icons.music_note_rounded
                                : Icons.library_music_outlined,
                          ),
                        ),
                        Expanded(
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => _openProgressScrubber(
                              fileType,
                              settings,
                              position,
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              child: Text(
                                progress,
                                textAlign: TextAlign.center,
                                style: TextStyle(color: foreground),
                              ),
                            ),
                          ),
                        ),
                        if (_supportsOrientationPicker)
                          IconButton(
                            tooltip: _showOrientationTray
                                ? 'Close orientation controls'
                                : 'Screen orientation',
                            color: foreground,
                            isSelected: _showOrientationTray,
                            onPressed: () => setState(
                              () =>
                                  _showOrientationTray = !_showOrientationTray,
                            ),
                            icon: const Icon(Icons.screen_rotation_rounded),
                            selectedIcon: const Icon(Icons.close_rounded),
                          ),
                        IconButton(
                          tooltip: 'Hide reading progress',
                          color: foreground,
                          onPressed: () => setState(() {
                            _showFullScreenFooter = false;
                            _showOrientationTray = false;
                          }),
                          icon: const Icon(Icons.keyboard_arrow_down_rounded),
                        ),
                        IconButton(
                          tooltip: 'Exit full screen',
                          color: foreground,
                          onPressed: showControls,
                          icon: const Icon(Icons.fullscreen_exit_rounded),
                        ),
                      ],
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _buildOrientationTray(Color foreground) {
    return ValueListenableBuilder<_ReaderOrientation>(
      valueListenable: _readerOrientation,
      builder: (context, selected, _) => Row(
        children: [
          for (final mode in _ReaderOrientation.values)
            Expanded(
              child: IconButton(
                tooltip: mode.label,
                isSelected: mode == selected,
                color: foreground.withValues(alpha: mode == selected ? 1 : .7),
                style: mode == selected
                    ? IconButton.styleFrom(
                        backgroundColor: foreground.withValues(alpha: .15),
                      )
                    : null,
                onPressed: () => unawaited(_setReaderOrientation(mode)),
                icon: RotatedBox(
                  quarterTurns: mode == _ReaderOrientation.portraitDown ||
                          mode == _ReaderOrientation.landscapeRight
                      ? 2
                      : 0,
                  child: Icon(mode.icon),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _exitReader() async {
    final navigator = Navigator.of(context);
    await _teardownSessionAndSave();
    unawaited(ref.read(readerMusicProvider.notifier).stop());
    if (mounted) {
      ref.invalidate(booksProvider);
      ref.invalidate(homeReadingProgressProvider);
      navigator.maybePop();
    }
  }

  Future<void> _askAboutPdfPage(ReaderDocument doc) async {
    try {
      final result = await _pdfKey.currentState?.currentPageText();
      if (!mounted) return;
      if (result == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('This page has no readable text.')),
        );
        return;
      }
      await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => ReadingAssistantScreen(
          title: doc.bookTitle,
          location: 'PDF page ${result.page}',
          excerpt: result.text,
          loadDocumentText: () async =>
              await _pdfKey.currentState?.documentText(limit: 96000) ??
              (text: '', truncated: false),
        ),
      ));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('Unable to read text from this PDF page.')),
        );
      }
    }
  }

  Future<void> _openProgressScrubber(
    ReaderFileType fileType,
    ReaderSettings settings,
    ReaderPosition? currentPosition,
  ) async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => PointerInterceptor(
        intercepting: fileType == ReaderFileType.epub,
        child: ReaderBottomBar(
          pageLabel: currentPosition?.pageLabel,
          currentPage: fileType == ReaderFileType.epub
              ? null
              : currentPosition?.pageNumber,
          totalPages: fileType == ReaderFileType.epub
              ? null
              : currentPosition?.totalPages,
          progressPercentage: currentPosition?.progressPercentage ?? 0.0,
          indicator: settings.activeIndicator == ReaderPageIndicator.disabled
              ? ReaderPageIndicator.percentage
              : settings.activeIndicator,
          onChooseOrientation: _supportsOrientationPicker
              ? () {
                  Navigator.of(sheetCtx).pop();
                  _openOrientationPicker();
                }
              : null,
          onSeek: fileType == ReaderFileType.epub
              ? (percentage) {
                  _epubKey.currentState?.toProgressPercentage(percentage);
                }
              : (fileType == ReaderFileType.docx ||
                      fileType == ReaderFileType.txt)
                  ? (percentage) {
                      _docxKey.currentState?.toProgressPercentage(percentage);
                    }
                  : null,
          onShowThumbnails: fileType == ReaderFileType.pdf
              ? () {
                  Navigator.of(sheetCtx).pop();
                  _pdfKey.currentState?.showPageThumbnails();
                }
              : null,
          onPageSelected: (page) {
            if (fileType == ReaderFileType.pdf &&
                _pdfKey.currentState != null) {
              _pdfKey.currentState!.goToPage(page);
            }
          },
          onPrevious: () => _flipPage(forward: false),
          onNext: () => _flipPage(forward: true),
        ),
      ),
    );
  }

  void _toggleReaderFullScreen() {
    if (!mounted || _activeSelection != null || _isSearchOpen) return;
    final provider = bookReaderSettingsProvider(widget.bookId);
    ref
        .read(provider.notifier)
        .updateFullScreenMode(!ref.read(provider).fullScreenMode);
  }

  final _lastThemeGesture = Stopwatch();

  void _toggleEpubDayNight() {
    if (!mounted || _activeSelection != null || _isSearchOpen) return;
    final provider = bookReaderSettingsProvider(widget.bookId);
    // The EPUB bridge and Flutter may report the same double tap.
    _cancelFullScreenTap();
    if (_lastThemeGesture.isRunning &&
        _lastThemeGesture.elapsed < kDoubleTapTimeout) return;
    _lastThemeGesture
      ..reset()
      ..start();
    final effective = _effectiveSettings(ref.read(provider));
    ref.read(provider.notifier).setThemeMode(
          effective.themeMode.isDark
              ? ReaderThemeMode.light
              : ReaderThemeMode.nightContrast,
        );
  }

  void _bookmarkReaderCorner() {
    _cancelFullScreenTap();
    if (_activeSelection != null || _isSearchOpen) return;
    _handleToggleBookmark(
      ref.read(readerBookmarksProvider(widget.bookId)).value ?? [],
    );
  }

  Widget _buildReaderBody(
    ReaderFileType type,
    ReaderDocument doc,
    ReaderSettings settings,
    List<BookAnnotation> annotations,
  ) {
    switch (type) {
      case ReaderFileType.pdf:
        return PdfReaderView(
          key: _pdfKey,
          fileBytes: doc.fileBytes,
          localFilePath: doc.localFilePath,
          onToggleTheme: _toggleEpubDayNight,
          onBookmarkCorner: _bookmarkReaderCorner,
          initialPosition: doc.initialPosition,
          settings: settings,
          annotations: annotations,
          onPositionChanged: _onPositionChanged,
          onChaptersLoaded: (chapters) {
            if (mounted) {
              setState(() => _chapters = chapters);
              unawaited(_restoreCanonicalPdfChapter());
            }
          },
          onAnnotationTap: (a) {
            _pdfKey.currentState?.jumpToAnnotation(a);
            _scaffoldKey.currentState?.openEndDrawer();
          },
          onTextSelected: (text, start, end, page, rects, [targetRect]) {
            _handleTextSelected(
              selectedText: text,
              startLocation: start,
              endLocation: end,
              pageNumber: page,
              rectangles: rects,
              targetRect: targetRect,
            );
          },
        );
      case ReaderFileType.epub:
        return EpubReaderView(
          key: _epubKey,
          fileBytes: doc.fileBytes,
          localFilePath: doc.localFilePath,
          initialPosition: doc.initialPosition,
          settings: settings,
          annotations: annotations,
          onPositionChanged: _onPositionChanged,
          onPageTap: _toggleReaderFullScreen,
          onPageDoubleTap: _toggleEpubDayNight,
          onChaptersLoaded: (chapters) {
            if (mounted) {
              setState(() => _chapters = chapters);
              unawaited(_restoreCanonicalEpubChapter());
            }
          },
          onAnnotationTap: (_) => _scaffoldKey.currentState?.openEndDrawer(),
          onTextSelected: (text, start, end, [targetRect]) {
            _handleTextSelected(
              selectedText: text,
              startLocation: start,
              endLocation: end,
              pageNumber: null,
              rectangles: const [],
              targetRect: targetRect,
            );
          },
        );
      case ReaderFileType.txt:
      case ReaderFileType.docx:
        return DocxReaderView(
          key: _docxKey,
          plainText: type == ReaderFileType.txt,
          onToggleTheme: _toggleEpubDayNight,
          onPageTap: _toggleReaderFullScreen,
          onBookmarkCorner: _bookmarkReaderCorner,
          onChaptersLoaded: (chapters) {
            if (mounted) setState(() => _chapters = chapters);
          },
          fileBytes: doc.fileBytes,
          initialPosition: doc.initialPosition,
          settings: settings,
          onPositionChanged: _onPositionChanged,
        );
    }
  }
}
