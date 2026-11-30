import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb;
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_epub_viewer/flutter_epub_viewer.dart';

import 'epub_local_source_stub.dart'
    if (dart.library.io) 'epub_local_source_io.dart';

import '../../../../core/widgets/clay_components.dart';
import '../../../annotations/domain/annotation_type.dart';
import '../../../annotations/domain/book_annotation.dart';
import '../../data/models/reader_chapter.dart';
import '../../data/models/reader_position.dart';
import '../../data/models/reader_settings.dart';
import '../../data/services/system_font_service.dart';

class EpubReaderView extends StatefulWidget {
  final Uint8List fileBytes;
  final String? localFilePath;
  final ReaderPosition? initialPosition;
  final ReaderSettings settings;
  final List<BookAnnotation> annotations;

  final ValueChanged<ReaderPosition> onPositionChanged;
  final ValueChanged<List<ReaderChapter>>? onChaptersLoaded;

  final void Function(
    String text,
    String startLocation,
    String endLocation, [
    Rect? targetRect,
  ])? onTextSelected;

  final ValueChanged<BookAnnotation>? onAnnotationTap;

  const EpubReaderView({
    super.key,
    required this.fileBytes,
    this.localFilePath,
    this.initialPosition,
    required this.settings,
    this.annotations = const [],
    required this.onPositionChanged,
    this.onChaptersLoaded,
    this.onTextSelected,
    this.onAnnotationTap,
  });

  @override
  EpubReaderViewState createState() => EpubReaderViewState();
}

class EpubReaderViewState extends State<EpubReaderView> {
  late EpubController _controller;
  Timer? _loadTimer;
  bool _loadFailed = false;
  bool _ignoreSavedPosition = false;
  int _attempt = 0;
  final _renderedAnnotations = <(String, bool), (Color, double)>{};

  bool _isEpubLoaded = false;
  bool _locationsReady = false;
  bool _isDisposed = false;

  double _lastProgress = 0.0;
  CustomFontEntry? _customFont;
  EpubSpread? _appliedSpread;

  EpubSpread _spreadFor(Orientation orientation) =>
      widget.settings.twoPageLandscape &&
              widget.settings.pageLayout == Axis.horizontal &&
              orientation == Orientation.landscape
          ? EpubSpread.always
          : EpubSpread.none;

  void _applySpread() {
    if (!_isEpubLoaded) return;
    final spread = _spreadFor(MediaQuery.orientationOf(context));
    if (_appliedSpread == spread) return;
    _appliedSpread = spread;
    unawaited(_controller.setSpread(spread: spread));
  }

  Future<void> _loadCustomFont() async {
    final family = widget.settings.customFontFamily;
    _customFont = null;
    if (family == null) return;
    final entries = await SystemFontService().getCustomFonts();
    if (!mounted || widget.settings.customFontFamily != family) return;
    final match = entries.where((entry) => entry.family == family).firstOrNull;
    if (match == null) return;
    setState(() => _customFont = match);
    if (_isEpubLoaded) await _controller.updateTheme(theme: _getTheme());
  }

  @override
  void initState() {
    super.initState();

    _controller = EpubController();
    _watchLoad();
    unawaited(_loadCustomFont());

    _lastProgress = widget.initialPosition?.progressPercentage ?? 0.0;
  }

  String? get _savedCfi {
    final position = widget.initialPosition;
    final cfi = position?.locationValue.trim();
    return position?.locationType == 'EPUB_CFI' &&
            cfi != null &&
            cfi.startsWith('epubcfi(') &&
            cfi.endsWith(')')
        ? cfi
        : null;
  }

  void _watchLoad() {
    _loadTimer?.cancel();
    _loadTimer = Timer(const Duration(seconds: 25), () {
      if (mounted && !_isEpubLoaded) setState(() => _loadFailed = true);
    });
  }

  void _retry({bool fromBeginning = false}) {
    setState(() {
      _attempt++;
      _renderedAnnotations.clear();
      _controller = EpubController();
      _ignoreSavedPosition = fromBeginning;
      _loadFailed = false;
      _isEpubLoaded = false;
      _locationsReady = false;
    });
    _watchLoad();
  }

  bool get isLoaded => _isEpubLoaded;

  bool get locationsReady => _locationsReady;

  // ---------------------------------------------------------
  // NAVIGATION
  // ---------------------------------------------------------

  Future<void> next() async {
    if (!_isEpubLoaded || _isDisposed) return;

    try {
      _controller.next();
    } catch (error, stackTrace) {
      debugPrint('EPUB next navigation failed: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  Future<void> prev() async {
    if (!_isEpubLoaded || _isDisposed) return;

    try {
      _controller.prev();
    } catch (error, stackTrace) {
      debugPrint('EPUB previous navigation failed: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  Future<void> toProgressPercentage(double percentage) async {
    if (!_isEpubLoaded || _isDisposed) {
      debugPrint('EPUB seek ignored: reader not loaded.');
      return;
    }

    if (!_locationsReady) {
      debugPrint(
        'EPUB seek ignored: location generation is not complete.',
      );
      return;
    }

    final safePercentage = percentage.clamp(0.0, 100.0) / 100.0;

    debugPrint(
      'EPUB seek requested: ${(safePercentage * 100).toStringAsFixed(1)}%',
    );

    try {
      _controller.toProgressPercentage(safePercentage);
    } catch (error, stackTrace) {
      debugPrint('EPUB seek failed: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  Future<void> toCfi(String cfi) async {
    if (!_isEpubLoaded || _isDisposed || cfi.isEmpty) return;

    try {
      _controller.display(cfi: cfi);
    } catch (error) {
      debugPrint('EPUB CFI navigation failed: $error');
    }
  }

  Future<List<EpubSearchResult>> search(String query) async {
    if (!_isEpubLoaded || _isDisposed || query.trim().isEmpty) return [];
    try {
      return await _controller.search(query: query.trim());
    } catch (e) {
      debugPrint('EPUB search failed: $e');
      return [];
    }
  }

  void jumpToSearchResult(EpubSearchResult result) {
    if (!_isEpubLoaded || _isDisposed) return;
    try {
      _controller.display(cfi: result.cfi);
    } catch (e) {
      debugPrint('EPUB jump to search result failed: $e');
    }
  }

  ReaderChapter _convertEpubChapter(EpubChapter ch) {
    return ReaderChapter(
      title: ch.title.trim().isNotEmpty ? ch.title.trim() : 'Chapter',
      href: ch.href,
      subchapters: ch.subitems.map(_convertEpubChapter).toList(),
    );
  }

  // ---------------------------------------------------------
  // SELECTION
  // ---------------------------------------------------------

  Future<void> clearSelection() async {
    if (!_isEpubLoaded || _isDisposed) return;

    try {
      _controller.clearSelection();
    } catch (error) {
      debugPrint('EPUB selection clearing failed: $error');
    }
  }

  // ---------------------------------------------------------
  // ANNOTATIONS
  // ---------------------------------------------------------

  // ---------------------------------------------------------
  // PROGRESS
  // ---------------------------------------------------------

  void _emitPosition(EpubLocation location) {
    if (_isDisposed) return;

    if (_locationsReady) {
      _lastProgress = (location.progress * 100).clamp(0.0, 100.0);
    }

    widget.onPositionChanged(
      ReaderPosition(
        locationType: 'EPUB_CFI',
        locationValue: location.startCfi,
        pageNumber: location.chapterPage,
        totalPages: location.chapterTotalPages,
        progressPercentage: _lastProgress,
      ),
    );
  }

  Future<void> _onLocationsLoaded() async {
    if (_isDisposed) return;

    _locationsReady = true;

    debugPrint('EPUB locations generated successfully.');

    try {
      final location = await _controller.getCurrentLocation();

      if (!_isDisposed) {
        _emitPosition(location);
      }
    } catch (error) {
      debugPrint('Could not retrieve initial EPUB location: $error');
    }
  }

  // ---------------------------------------------------------
  // RESTORE HIGHLIGHTS
  // ---------------------------------------------------------

  void _syncAnnotations() {
    if (!_isEpubLoaded || _isDisposed) return;

    final desired = <(String, bool), (Color, double)>{};
    for (final annotation in widget.annotations) {
      final cfi = annotation.epubCfi;
      if (cfi == null || cfi.isEmpty || annotation.isDeletedLocally) continue;
      final underline = annotation.type == AnnotationType.highlight &&
          annotation.locationData['style'] == 'underline';
      final key = (cfi, underline);
      switch (annotation.type) {
        case AnnotationType.highlight:
          desired[key] = underline
              ? (Colors.transparent, 0)
              : (annotation.displayColor, .38);
        case AnnotationType.quote:
          desired.putIfAbsent(
              key,
              () => (
                    annotation.color != null
                        ? annotation.displayColor
                        : ClayColors.softLilac,
                    .45
                  ));
        case AnnotationType.note:
          desired.putIfAbsent(key, () => (ClayColors.amber, .30));
      }
    }

    for (final key in _renderedAnnotations.keys.toList()) {
      if (_renderedAnnotations[key] == desired[key]) continue;
      try {
        if (key.$2) {
          _controller.removeUnderline(cfi: key.$1);
        } else {
          _controller.removeHighlight(cfi: key.$1);
        }
        _renderedAnnotations.remove(key);
      } catch (error) {
        debugPrint('Could not remove EPUB annotation: $error');
      }
    }

    for (final entry in desired.entries) {
      final (cfi, underline) = entry.key;
      if (_renderedAnnotations.containsKey(entry.key)) continue;
      try {
        if (underline) {
          _controller.addUnderline(cfi: cfi);
        } else {
          final (color, opacity) = entry.value;
          _controller.addHighlight(cfi: cfi, color: color, opacity: opacity);
        }
        _renderedAnnotations[entry.key] = entry.value;
      } catch (error) {
        debugPrint('Could not render EPUB annotation: $error');
      }
    }
  }

  // ---------------------------------------------------------
  // THEME & STYLES (Overflow & Selection Fixes)
  // ---------------------------------------------------------

  EpubTheme _getTheme() {
    String cssColor(Color color) =>
        '#${(color.toARGB32() & 0xffffff).toRadixString(16).padLeft(6, '0')}';
    final theme = widget.settings.themeMode;
    final ws = widget.settings.writingSystem;
    final cssDirection = switch (ws) {
      ReaderWritingSystem.ltr => 'ltr',
      ReaderWritingSystem.rtl => 'rtl',
      _ => null,
    };
    final cssWritingMode =
        ws == ReaderWritingSystem.verticalRl ? 'vertical-rl' : 'horizontal-tb';

    final font = _customFont;
    final isOtf = font?.fileName.toLowerCase().endsWith('.otf') ?? false;
    final customCss = <String, dynamic>{
      if (font != null)
        '@font-face': {
          'font-family': jsonEncode(font.family),
          'src':
              'url(data:font/${isOtf ? 'otf' : 'ttf'};base64,${font.base64Data})',
          'font-display': 'swap',
        },
      'html': {
        'max-width': '100% !important',
        if (widget.settings.pageLayout == Axis.vertical &&
            ws != ReaderWritingSystem.verticalRl)
          'overflow-x': 'hidden !important',
        'box-sizing': 'border-box !important',
        'user-select': 'text !important',
        '-webkit-user-select': 'text !important',
        if (cssDirection != null) 'direction': '$cssDirection !important',
        'writing-mode': '$cssWritingMode !important',
        if (ws == ReaderWritingSystem.verticalRl)
          'text-orientation': 'mixed !important',
      },
      'body': {
        'background-color': cssColor(theme.backgroundColor),
        'color': cssColor(theme.textColor),
        'max-width': '100% !important',
        if (widget.settings.pageLayout == Axis.vertical &&
            ws != ReaderWritingSystem.verticalRl)
          'overflow-x': 'hidden !important',
        'box-sizing': 'border-box !important',
        'user-select': 'text !important',
        '-webkit-user-select': 'text !important',
        'line-height': '${widget.settings.lineSpacing} !important',
        'padding':
            '16px ${widget.settings.effectiveHorizontalPadding}px !important',
        if (cssDirection != null) 'direction': '$cssDirection !important',
        if (ws == ReaderWritingSystem.auto)
          'unicode-bidi': 'plaintext !important',
      },
      'body, p, li, blockquote, h1, h2, h3, h4, h5, h6, span': {
        'color': '${cssColor(theme.textColor)} !important',
      },
      'body *': {
        'user-select': 'text !important',
        '-webkit-user-select': 'text !important',
      },
      'body, p, li, blockquote': {
        'font-family':
            '${widget.settings.effectiveCssFontFamily ?? 'revert'} !important',
        'font-weight': '${widget.settings.effectiveFontWeightValue} !important',
      },
      'p, li, blockquote': {
        'text-align':
            '${widget.settings.originalAlignment ? 'revert' : widget.settings.textAlign.name} !important',
      },
      'p': {
        'margin-bottom': widget.settings.paragraphSpacing == 0
            ? 'revert !important'
            : '${widget.settings.paragraphSpacing}px !important',
        'text-indent': widget.settings.paragraphIndent == 0
            ? 'revert !important'
            : '${widget.settings.paragraphIndent}px !important',
        'hyphens': widget.settings.hyphenation
            ? 'auto !important'
            : 'revert !important',
        'line-height': '${widget.settings.lineSpacing} !important',
      },
      'img, svg, video, table': {
        'max-width': '100% !important',
        'height': 'auto !important',
      },
    };

    return EpubTheme.custom(
      backgroundDecoration:
          BoxDecoration(color: widget.settings.themeMode.backgroundColor),
      foregroundColor: widget.settings.themeMode.textColor,
      customCss: customCss,
    );
  }

  // ---------------------------------------------------------
  // WIDGET LIFECYCLE
  // ---------------------------------------------------------

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _applySpread();
  }

  @override
  void didUpdateWidget(covariant EpubReaderView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.settings.customFontFamily !=
        oldWidget.settings.customFontFamily) {
      unawaited(_loadCustomFont());
    }
    if (_isEpubLoaded &&
        (widget.settings.themeMode != oldWidget.settings.themeMode ||
            widget.settings.margin != oldWidget.settings.margin ||
            widget.settings.pageMarginsEnabled !=
                oldWidget.settings.pageMarginsEnabled ||
            widget.settings.lineSpacing != oldWidget.settings.lineSpacing ||
            widget.settings.font != oldWidget.settings.font ||
            widget.settings.customFontFamily !=
                oldWidget.settings.customFontFamily ||
            widget.settings.bold != oldWidget.settings.bold ||
            widget.settings.fontWeight != oldWidget.settings.fontWeight ||
            widget.settings.textAlign != oldWidget.settings.textAlign ||
            widget.settings.originalAlignment !=
                oldWidget.settings.originalAlignment ||
            widget.settings.paragraphSpacing !=
                oldWidget.settings.paragraphSpacing ||
            widget.settings.paragraphIndent !=
                oldWidget.settings.paragraphIndent ||
            widget.settings.hyphenation != oldWidget.settings.hyphenation ||
            widget.settings.writingSystem != oldWidget.settings.writingSystem ||
            widget.settings.pageLayout != oldWidget.settings.pageLayout)) {
      unawaited(_controller.updateTheme(theme: _getTheme()));
    }
    if (_isEpubLoaded &&
        widget.settings.pageLayout != oldWidget.settings.pageLayout) {
      unawaited(_controller.setFlow(
          flow: widget.settings.pageLayout == Axis.horizontal
              ? EpubFlow.paginated
              : EpubFlow.scrolled));
    }
    if (_isEpubLoaded &&
        widget.settings.fontSize != oldWidget.settings.fontSize) {
      unawaited(_controller.setFontSize(fontSize: widget.settings.fontSize));
    }

    _applySpread();

    if (_isEpubLoaded && widget.annotations != oldWidget.annotations) {
      _syncAnnotations();
    }
  }

  @override
  void dispose() {
    _loadTimer?.cancel();
    _isDisposed = true;
    super.dispose();
  }

  // ---------------------------------------------------------
  // BUILD
  // ---------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final flow = widget.settings.pageLayout == Axis.horizontal
        ? EpubFlow.paginated
        : EpubFlow.scrolled;

    final attempt = _attempt;
    if (_loadFailed) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Could not open this EPUB.',
                  textAlign: TextAlign.center),
              TextButton(onPressed: () => _retry(), child: const Text('Retry')),
              if (_savedCfi != null)
                TextButton(
                  onPressed: () => _retry(fromBeginning: true),
                  child: const Text('Open from beginning'),
                ),
            ],
          ),
        ),
      );
    }

    final localSource = openLocalEpub(widget.localFilePath);

    return Stack(
      fit: StackFit.expand,
      children: [
        EpubViewer(
          key: ValueKey(attempt),
          epubController: _controller,
          epubSource: localSource ?? EpubSource.fromData(widget.fileBytes),
          initialCfi: _ignoreSavedPosition ? null : _savedCfi,
          useLocalServer: attempt.isEven,

          displaySettings: EpubDisplaySettings(
            fontSize: widget.settings.fontSize.round(),
            flow: flow,
            spread: _spreadFor(MediaQuery.orientationOf(context)),

            // Snap must not disable vertical scrolling.
            snap: flow == EpubFlow.paginated,

            theme: _getTheme(),
          ),

          // ---------------------------------------------------
          // LOADING
          // ---------------------------------------------------

          onEpubLoaded: () {
            if (_isDisposed || attempt != _attempt || _loadFailed) return;
            _loadTimer?.cancel();
            if (!_isEpubLoaded) setState(() => _isEpubLoaded = true);

            debugPrint('EPUB successfully loaded.');

            _appliedSpread = null;
            _applySpread();
            unawaited(_controller.updateTheme(theme: _getTheme()));
            _syncAnnotations();
          },

          onLoadError: (error) {
            if (_isDisposed || attempt != _attempt) return;
            _loadTimer?.cancel();
            debugPrint('EPUB loading error: ${error.message}');
            setState(() => _loadFailed = true);
          },

          onChaptersLoaded: (rawChapters) {
            if (_isDisposed) return;
            final chapters = rawChapters.map(_convertEpubChapter).toList();
            widget.onChaptersLoaded?.call(chapters);
          },

          onLocationLoaded: _onLocationsLoaded,

          // ---------------------------------------------------
          // PAGE NAVIGATION / PROGRESS
          // ---------------------------------------------------

          onRelocated: (location) {
            _emitPosition(location);
          },

          // ---------------------------------------------------
          // TEXT SELECTION
          // ---------------------------------------------------

          // Android needs its native selection handles and action mode to
          // establish a range before the reader can receive its EPUB CFI.
          suppressNativeContextMenu:
              kIsWeb || defaultTargetPlatform != TargetPlatform.android,

          selectionContextMenu:
              !kIsWeb && defaultTargetPlatform == TargetPlatform.android
                  ? EpubContextMenu(
                      hideDefaultSystemItems: true,
                      items: [
                        EpubContextMenuItem(
                          id: 1,
                          title: 'Annotate',
                          action: () => _controller.webViewController
                              ?.callMethod('checkSelectionAfterLongPress'),
                        ),
                      ],
                    )
                  : null,

          onTextSelected: (selection) {
            final selectedText = selection.selectedText.trim();
            final cfiRange = selection.selectionCfi;

            if (selectedText.isEmpty || cfiRange.isEmpty) {
              return;
            }

            widget.onTextSelected?.call(
              selectedText,
              cfiRange,
              cfiRange,
              null,
            );
          },

          // ---------------------------------------------------
          // SELECTION LIFECYCLE
          // ---------------------------------------------------

          onSelectionChanging: () {
            debugPrint('EPUB selection is changing.');
          },

          onDeselection: () => widget.onTextSelected?.call('', '', '', null),

          // Clear selection when navigating to another page.
          clearSelectionOnPageChange: true,

          // ---------------------------------------------------
          // ANNOTATION CLICK
          // ---------------------------------------------------

          onAnnotationClicked: (cfi, rect) {
            final match = widget.annotations.where(
              (annotation) => annotation.epubCfi == cfi,
            );

            if (match.isNotEmpty) {
              widget.onAnnotationTap?.call(match.first);
            }
          },
        ),
        if (!_isEpubLoaded)
          ColoredBox(
            color: widget.settings.themeMode.backgroundColor,
            child: const Center(
                child: CircularProgressIndicator(
                    color: ClayColors.royalLilac,
                    semanticsLabel: 'Opening EPUB')),
          ),
      ],
    );
  }
}
