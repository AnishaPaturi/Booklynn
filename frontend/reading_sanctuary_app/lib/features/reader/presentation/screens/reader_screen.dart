import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import '../../../text_to_speech/presentation/screens/reading_assistant_screen.dart';
import 'package:flutter/services.dart';
import 'package:flutter_epub_viewer/flutter_epub_viewer.dart'
    show EpubSearchResult;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';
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
import '../../data/models/reader_annotations.dart';
import '../../data/models/reader_chapter.dart';
import '../../data/models/reader_document.dart';
import '../../data/models/reader_position.dart';
import '../../data/models/reader_settings.dart';
import '../../data/services/dictionary_service.dart';
import '../../domain/enums/reader_file_type.dart';
import '../../domain/services/reader_navigation_history.dart';
import '../providers/reader_provider.dart';
import '../providers/reader_settings_provider.dart';
import '../providers/reading_progress_provider.dart';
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
import '../widgets/reader_toolbar.dart';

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
  final _readerOrientation = ValueNotifier<String>('Automatic');

  Future<void> _setReaderOrientation(String value) async {
    if (!mounted) return;
    final orientations = switch (value) {
      'Portrait' => [
          DeviceOrientation.portraitUp,
          DeviceOrientation.portraitDown
        ],
      'Landscape' => [
          DeviceOrientation.landscapeLeft,
          DeviceOrientation.landscapeRight
        ],
      _ => <DeviceOrientation>[],
    };
    await SystemChrome.setPreferredOrientations(orientations);
    if (mounted) _readerOrientation.value = value;
  }

  bool _sessionClosed = false;

  Timer? _bookProgressDebounce;
  double? _pendingBookProgress;
  ReaderTextSelectionState? _activeSelection;
  List<ReaderChapter> _chapters = const [];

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
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(activityTrackingServiceProvider).startSession(
            activityType: ActivityType.READING,
            bookId: widget.bookId,
            bookFileId: widget.fileId,
          );
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!mounted) return;

    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.detached) {
      _bookProgressDebounce?.cancel();
      _flushBookProgress();
      ref.read(readerPositionServiceProvider).flushPending();
      ref.read(activityTrackingServiceProvider).closeSession();
    } else if (state == AppLifecycleState.resumed) {
      ref.read(activityTrackingServiceProvider).startSession(
            activityType: ActivityType.READING,
            bookId: widget.bookId,
            bookFileId: widget.fileId,
          );
    }
  }

  Future<void> _teardownSessionAndSave() async {
    if (_sessionClosed) return;
    _sessionClosed = true;

    _bookProgressDebounce?.cancel();
    await _flushBookProgress();

    await ref.read(readerPositionServiceProvider).flushPending();
    try {
      final progressParams = ReadingProgressParams(
        bookFileId: widget.fileId,
        format: widget.fileFormat,
      );
      await ref
          .read(readingProgressNotifierProvider(progressParams).notifier)
          .saveImmediately();
    } catch (_) {}
    await ref.read(activityTrackingServiceProvider).closeSession();
  }

  @override
  void dispose() {
    if (!kIsWeb &&
        defaultTargetPlatform == TargetPlatform.android &&
        _readerOrientation.value != 'Automatic') {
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

  void _onPositionChanged(ReaderPosition position) {
    _pendingHistoryPosition = position;
    _historyDebounce?.cancel();
    _historyDebounce =
        Timer(const Duration(milliseconds: 650), _saveHistoryPosition);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;

      ref.read(readerCurrentPositionProvider.notifier).state = position;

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
          bookFileId: widget.fileId,
          format: 'EPUB',
        );

        ref
            .read(readingProgressNotifierProvider(params).notifier)
            .updateEpubPosition(
              chapterHref: null,
              cfi: position.locationValue,
              progressPercentage: position.progressPercentage,
              pageNumber: position.pageNumber,
              totalPages: position.totalPages,
            );

        _scheduleBookProgressUpdate(
          position.progressPercentage / 100.0,
        );
      } else if (position.locationType == 'PDF_PAGE') {
        final params = ReadingProgressParams(
          bookFileId: widget.fileId,
          format: 'PDF',
        );

        if (position.pageNumber != null && position.totalPages != null) {
          ref
              .read(readingProgressNotifierProvider(params).notifier)
              .updatePdfPage(
                page: position.pageNumber!,
                totalPages: position.totalPages!,
              );
        }

        _scheduleBookProgressUpdate(
          position.progressPercentage / 100.0,
        );
      }
    });
  }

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
      await ref
          .read(booksProvider.notifier)
          .setProgress(widget.bookId, progress);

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
    if (!identical(_activeSelection, selection)) return;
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
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              setState(() {
                _activeSelection = null;
              });
              _epubKey.currentState?.clearSelection();
              _pdfKey.currentState?.clearSelection();
            },
            child: Container(color: Colors.transparent),
          ),
        ),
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
                onSaveQuote: () async {
                  final selText = selection.selectedText;
                  final pageNum = selection.pageNumber;
                  final startLoc = selection.startLocation;
                  final endLoc = selection.endLocation;
                  final rects = selection.rectangles;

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
                      .addQuote(
                        selectedText: selText,
                        pageNumber: pageNum,
                        locationData: locationData,
                      );

                  try {
                    ref.read(quotesHighlightsProvider.notifier).addItem(
                          text: selText,
                          source: widget.bookTitle,
                          chapter:
                              pageNum != null ? 'Page $pageNum' : 'Passage',
                          isQuote: true,
                        );
                  } catch (_) {}

                  setState(() {
                    _activeSelection = null;
                  });
                  _epubKey.currentState?.clearSelection();
                  _pdfKey.currentState?.clearSelection();

                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Saved to Quotes'),
                        duration: Duration(seconds: 2),
                      ),
                    );
                  }
                },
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
                  final res =
                      await DictionaryService().translateInInstalledApp(text);
                  if (!res.launched && mounted) {
                    DictionaryLookupSheet.show(
                      context,
                      selectedText: text,
                      bookTitle: widget.bookTitle,
                    );
                  }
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

  void _openSettingsPanel() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Consumer(
        builder: (context, ref, _) {
          final settings = ref.watch(readerSettingsProvider);
          final notifier = ref.read(readerSettingsProvider.notifier);
          final isEpub = widget.fileFormat.toLowerCase() == 'epub';
          return ReaderSettingsPanel(
            settings: settings,
            onThemeChanged: notifier.updateTheme,
            onFontChanged: widget.fileFormat.toLowerCase() == 'epub'
                ? notifier.updateFont
                : null,
            onCustomFontChanged: widget.fileFormat.toLowerCase() != 'pdf'
                ? notifier.updateCustomFontFamily
                : null,
            onWritingSystemChanged: widget.fileFormat.toLowerCase() != 'pdf'
                ? notifier.updateWritingSystem
                : null,
            onBoldChanged: notifier.updateBold,
            onAlignmentChanged: notifier.updateTextAlign,
            onParagraphSpacingChanged:
                isEpub ? notifier.updateParagraphSpacing : null,
            onParagraphIndentChanged:
                isEpub ? notifier.updateParagraphIndent : null,
            onHyphenationChanged: isEpub ? notifier.updateHyphenation : null,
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
                if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android)
                  ValueListenableBuilder<String>(
                    valueListenable: _readerOrientation,
                    builder: (_, mode, __) => DropdownButtonFormField<String>(
                      initialValue: mode,
                      decoration: const InputDecoration(
                          labelText: 'Screen orientation'),
                      items: const [
                        DropdownMenuItem(
                            value: 'Automatic', child: Text('Automatic')),
                        DropdownMenuItem(
                            value: 'Portrait', child: Text('Portrait')),
                        DropdownMenuItem(
                            value: 'Landscape', child: Text('Landscape')),
                      ],
                      onChanged: (value) {
                        if (value != null) _setReaderOrientation(value);
                      },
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

  @override
  Widget build(BuildContext context) {
    final progressParams = ReadingProgressParams(
      bookFileId: widget.fileId,
      format: widget.fileFormat,
    );
    ref.watch(readingProgressNotifierProvider(progressParams));

    final docAsync = ref.watch(readerDocumentProvider(_args));
    final currentPosition = ref.watch(readerCurrentPositionProvider);
    final settings = ref.watch(readerSettingsProvider);
    final bookmarksAsync = ref.watch(readerBookmarksProvider(widget.bookId));
    final annotationsAsync =
        ref.watch(bookFileAnnotationsProvider(_annotationParams));

    final bookmarks = bookmarksAsync.value ?? [];
    final annotations = annotationsAsync.value ?? [];

    final isCurrentBookmarked = bookmarks.any((b) =>
        b.locationValue == currentPosition?.locationValue ||
        (b.pageNumber != null && b.pageNumber == currentPosition?.pageNumber));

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
            }
            if (!_sessionClosed) {
              _sessionClosed = true;
              ref.read(readerPositionServiceProvider).flushPending();
              ref.read(activityTrackingServiceProvider).closeSession();
              try {
                final progressParams = ReadingProgressParams(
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
          child: Scaffold(
            key: _scaffoldKey,
            backgroundColor: ClayColors.background,
            appBar: PreferredSize(
              preferredSize: const Size.fromHeight(kToolbarHeight),
              child: PointerInterceptor(
                intercepting: fileType == ReaderFileType.epub,
                child: ReaderToolbar(
                  title: doc.bookTitle,
                  format: doc.fileFormat,
                  isBookmarked: isCurrentBookmarked,
                  onOpenTableOfContents: () =>
                      _scaffoldKey.currentState?.openDrawer(),
                  onBack: () async {
                    final navigator = Navigator.of(context);
                    await _teardownSessionAndSave();
                    if (mounted) {
                      ref.invalidate(booksProvider);
                      ref.invalidate(homeReadingProgressProvider);
                      navigator.maybePop();
                    }
                  },
                  onToggleBookmark: () => _handleToggleBookmark(bookmarks),
                  onSearch: () =>
                      setState(() => _isSearchOpen = !_isSearchOpen),
                  onOpenSettings: _openSettingsPanel,
                  onOpenAnnotations: () =>
                      _scaffoldKey.currentState?.openEndDrawer(),
                  onAskPage: !kIsWeb &&
                          defaultTargetPlatform == TargetPlatform.android &&
                          fileType == ReaderFileType.pdf
                      ? () async {
                          try {
                            final result =
                                await _pdfKey.currentState?.currentPageText();
                            if (!context.mounted) return;
                            if (result == null) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                    content: Text(
                                        'This page has no readable text.')),
                              );
                              return;
                            }
                            await Navigator.of(context)
                                .push(MaterialPageRoute<void>(
                              builder: (_) => ReadingAssistantScreen(
                                title: doc.bookTitle,
                                location: 'PDF page ${result.page}',
                                excerpt: result.text,
                                loadDocumentText: () async =>
                                    await _pdfKey.currentState
                                        ?.documentText(limit: 96000) ??
                                    (text: '', truncated: false),
                              ),
                            ));
                          } catch (_) {
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                    content: Text(
                                        'Unable to read text from this PDF page.')),
                              );
                            }
                          }
                        }
                      : null,
                  onListenTts: () {
                    final page = !kIsWeb &&
                            defaultTargetPlatform == TargetPlatform.android &&
                            fileType == ReaderFileType.pdf
                        ? currentPosition?.pageNumber ??
                            doc.initialPosition?.pageNumber ??
                            1
                        : null;
                    final start = page == null ? '' : '&page=$page';
                    context.push(
                      '/listen/${widget.bookId}/${widget.fileId}?mode=tts&title=${Uri.encodeComponent(doc.bookTitle)}&format=${doc.fileFormat}$start',
                    );
                  },
                ),
              ),
            ),
            drawer: ReaderSidebar(
              chapters: _chapters,
              bookmarks: bookmarks,
              currentPage: currentPosition?.pageNumber,
              onSelectChapter: (chapter) {
                if (chapter.pageNumber != null &&
                    _pdfKey.currentState != null) {
                  _pdfKey.currentState!.goToPage(chapter.pageNumber!);
                } else if (chapter.href != null &&
                    _epubKey.currentState != null) {
                  _epubKey.currentState!.toCfi(chapter.href!);
                }
              },
              onSelectBookmark: (b) {
                if (b.pageNumber != null && _pdfKey.currentState != null) {
                  _pdfKey.currentState!.goToPage(b.pageNumber!);
                } else if ((b.locationType == 'EPUB_CFI' ||
                        b.locationValue.contains('epubcfi') ||
                        b.locationValue.contains('/6/')) &&
                    _epubKey.currentState != null) {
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
                    if (b.pageNumber != null && _pdfKey.currentState != null) {
                      _pdfKey.currentState!.goToPage(b.pageNumber!);
                    } else if ((b.locationType == 'EPUB_CFI' ||
                            b.locationValue.contains('epubcfi') ||
                            b.locationValue.contains('/6/')) &&
                        _epubKey.currentState != null) {
                      _epubKey.currentState!.toCfi(b.locationValue);
                    }
                  },
                ),
              ),
            ),
            body: Stack(
              children: [
                _buildReaderBody(fileType, doc, settings, annotations),
                Positioned.fill(
                  child: IgnorePointer(
                    child: ValueListenableBuilder<double>(
                      valueListenable: _screenDim,
                      builder: (_, dim, __) => ColoredBox(
                          color: Colors.black.withValues(alpha: dim)),
                    ),
                  ),
                ),
                if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android)
                  Positioned(
                    left: 0,
                    top: 0,
                    bottom: 0,
                    width: 18,
                    child: GestureDetector(
                      behavior: HitTestBehavior.translucent,
                      onVerticalDragUpdate: (details) {
                        _screenDim.value =
                            (_screenDim.value + details.delta.dy / 280)
                                .clamp(0, .85);
                      },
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
                if (_activeSelection != null)
                  _buildFloatingAnnotationToolbarOverlay(fileType),
              ],
            ),
            bottomNavigationBar: PointerInterceptor(
              intercepting: fileType == ReaderFileType.epub,
              child: ReaderBottomBar(
                currentPage: fileType == ReaderFileType.epub
                    ? null
                    : currentPosition?.pageNumber,
                totalPages: fileType == ReaderFileType.epub
                    ? null
                    : currentPosition?.totalPages,
                progressPercentage: currentPosition?.progressPercentage ?? 0.0,
                onSeek: fileType == ReaderFileType.epub
                    ? (percentage) {
                        _epubKey.currentState?.toProgressPercentage(percentage);
                      }
                    : null,
                onShowThumbnails: fileType == ReaderFileType.pdf
                    ? () => _pdfKey.currentState?.showPageThumbnails()
                    : null,
                onPageSelected: (page) {
                  if (fileType == ReaderFileType.pdf &&
                      _pdfKey.currentState != null) {
                    _pdfKey.currentState!.goToPage(page);
                  }
                },
                onPrevious: () {
                  if (fileType == ReaderFileType.epub) {
                    _epubKey.currentState?.prev();
                  } else if (fileType == ReaderFileType.pdf) {
                    final page = currentPosition?.pageNumber;
                    if (page != null) {
                      _pdfKey.currentState?.goToPage(page - 1);
                    }
                  }
                },
                onNext: () {
                  if (fileType == ReaderFileType.epub) {
                    _epubKey.currentState?.next();
                  } else if (fileType == ReaderFileType.pdf) {
                    final page = currentPosition?.pageNumber;
                    if (page != null) {
                      _pdfKey.currentState?.goToPage(page + 1);
                    }
                  }
                },
              ),
            ),
          ),
        );
      },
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
          initialPosition: doc.initialPosition,
          settings: settings,
          annotations: annotations,
          onPositionChanged: _onPositionChanged,
          onChaptersLoaded: (chapters) {
            if (mounted) setState(() => _chapters = chapters);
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
          onChaptersLoaded: (chapters) {
            if (mounted) setState(() => _chapters = chapters);
          },
          onAnnotationTap: (annotation) {
            _scaffoldKey.currentState?.openEndDrawer();
          },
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
      case ReaderFileType.docx:
        return DocxReaderView(
          key: _docxKey,
          fileBytes: doc.fileBytes,
          initialPosition: doc.initialPosition,
          settings: settings,
          onPositionChanged: _onPositionChanged,
        );
    }
  }
}
