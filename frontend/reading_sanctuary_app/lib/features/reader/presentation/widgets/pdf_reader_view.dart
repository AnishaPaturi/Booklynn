import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:pdfrx/pdfrx.dart';
import '../../../../core/widgets/clay_components.dart';
import '../../../annotations/domain/annotation_type.dart';
import '../../../annotations/domain/book_annotation.dart';
import '../../data/models/reader_chapter.dart';
import '../../data/models/reader_position.dart';
import '../../data/models/reader_settings.dart';

class PdfReaderView extends StatefulWidget {
  final Uint8List fileBytes;
  final String? localFilePath;
  final VoidCallback? onToggleTheme;
  final VoidCallback? onBookmarkCorner;
  final ReaderPosition? initialPosition;
  final ReaderSettings settings;
  final List<BookAnnotation> annotations;
  final void Function(ReaderPosition position) onPositionChanged;
  final ValueChanged<List<ReaderChapter>>? onChaptersLoaded;
  final void Function(
    String text,
    String startLocation,
    String endLocation,
    int pageNumber,
    List<NormalizedRect> rectangles, [
    Rect? targetRect,
  ])? onTextSelected;
  final ValueChanged<BookAnnotation>? onAnnotationTap;

  const PdfReaderView({
    super.key,
    required this.fileBytes,
    this.localFilePath,
    this.onToggleTheme,
    this.onBookmarkCorner,
    this.initialPosition,
    required this.settings,
    this.annotations = const [],
    required this.onPositionChanged,
    this.onChaptersLoaded,
    this.onTextSelected,
    this.onAnnotationTap,
  });

  @override
  State<PdfReaderView> createState() => PdfReaderViewState();
}

class PdfReaderViewState extends State<PdfReaderView> {
  late final PdfViewerController _controller;
  PdfDocument? _document;
  PdfTextSearcher? _textSearcher;
  String? _pendingSearchQuery;
  int _pageNumber = 1;
  int _pageCount = 0;
  String? _emphasizedAnnotationId;
  final Map<String, List<NormalizedRect>> _resolvedAnnotationRects = {};

  @override
  void initState() {
    super.initState();
    _controller = PdfViewerController();
    _pageNumber = widget.initialPosition?.pageNumber ?? 1;
  }

  @override
  void dispose() {
    _reflowScroll.dispose();
    _textSearcher?.dispose();
    super.dispose();
  }

  PdfTextSearcher? get textSearcher => _textSearcher;

  Future<({String text, bool truncated})> documentText(
      {required int limit}) async {
    final document = _document;
    if (document == null) return (text: '', truncated: false);
    final content = StringBuffer();
    for (final page in document.pages) {
      if (!mounted) return (text: content.toString(), truncated: true);
      final text = (await page.loadText())?.fullText.trim() ?? '';
      if (text.isEmpty) continue;
      if (content.length + text.length + 2 > limit) {
        final remaining = limit - content.length;
        if (remaining > 0)
          content.write(text.substring(0, remaining.clamp(0, text.length)));
        return (text: content.toString(), truncated: true);
      }
      content.writeln(text);
      content.writeln();
    }
    return (text: content.toString(), truncated: false);
  }

  Future<({int page, String text})?> currentPageText() async {
    final document = _document;
    if (document == null || document.pages.isEmpty) return null;
    final page = _pageNumber.clamp(1, document.pages.length);
    final text =
        (await document.pages[page - 1].loadText())?.fullText.trim() ?? '';
    return text.isEmpty ? null : (page: page, text: text);
  }

  bool _reflow = false;
  int? _reflowPage;
  Future<String>? _reflowText;

  Future<String> _readReflowPage(int page) async {
    final document = _document;
    if (document == null || page < 1 || page > document.pages.length) return '';
    return (await document.pages[page - 1].loadText())?.fullText ?? '';
  }

  int? _reflowSpokenPage;
  String? _reflowSentence;
  int _reflowWordStart = 0;
  int _reflowWordEnd = 0;
  int _markRevision = 0;
  int? _spokenPage;
  Future<PdfPageText>? _spokenText;
  List<Rect> _spokenRects = const [];

  Future<void> markSpeech(
      int? number, String text, int start, int end, int offset) async {
    if (!mounted) return;
    _reflowSpokenPage = number;
    _reflowSentence = text;
    _reflowWordStart = start;
    _reflowWordEnd = end;
    if (_reflow) setState(() {});
    final revision = ++_markRevision;
    _spokenRects = const [];
    if (!mounted || !_controller.isReady) return;
    _controller.invalidate();
    if (number == null ||
        number < 1 ||
        number > _controller.pages.length ||
        text.isEmpty) return;
    final page = _controller.pages[number - 1];
    if (_spokenPage != number) {
      _spokenPage = number;
      _spokenText = null;
    }
    try {
      final source = await (_spokenText ??= page.loadStructuredText());
      if (!mounted || revision != _markRevision || !_controller.isReady) return;
      // Keep UTF-16 source indices while matching across line breaks, punctuation and hyphenation.
      final token = RegExp(r'[\p{L}\p{N}]', unicode: true);
      final raw = token.allMatches(source.fullText).toList();
      final spoken = token.allMatches(text).toList();
      if (spoken.isEmpty) return;
      final haystack = raw.map((m) => m[0]!.toLowerCase()).join();
      final needle = spoken.map((m) => m[0]!.toLowerCase()).join();
      int at = -1;
      for (int k = haystack.indexOf(needle);
          k >= 0 && k + spoken.length <= raw.length;
          k = haystack.indexOf(needle, k + 1)) {
        if (at < 0 ||
            (raw[k].start - offset).abs() < (raw[at].start - offset).abs())
          at = k;
      }
      if (at < 0) return;
      final first = end > start ? spoken.indexWhere((m) => m.end > start) : 0;
      final last = end > start
          ? spoken.lastIndexWhere((m) => m.start < end)
          : spoken.length - 1;
      if (first < 0 || last < first) return;
      final selection =
          source.getRangeFromAB(raw[at + first].start, raw[at + last].end - 1);
      _spokenRects = [
        for (final fragment in selection.enumerateFragmentBoundingRects())
          fragment.bounds.toRect(page: page)
      ];
      _controller.invalidate();
    } catch (_) {
      if (revision == _markRevision) _spokenText = null;
    }
  }

  Future<({String text, int? next})?> narrationPage(int page) async {
    final document = _document;
    if (document == null || page < 1 || page > document.pages.length)
      return null;
    final text = (await document.pages[page - 1].loadText())?.fullText ?? '';
    return (text: text, next: page < document.pages.length ? page + 1 : null);
  }

  Future<void> showPageThumbnails() async {
    final document = _document;
    if (document == null || document.pages.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Page previews are still loading.')),
      );
      return;
    }

    final selectedPage = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheetContext) => FractionallySizedBox(
        heightFactor: .75,
        child: Column(
          children: [
            Text('Page thumbnails',
                style: Theme.of(sheetContext).textTheme.titleLarge),
            Expanded(
              child: GridView.builder(
                padding: const EdgeInsets.all(16),
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 150,
                  mainAxisExtent: 170,
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                ),
                itemCount: document.pages.length,
                itemBuilder: (context, index) {
                  final page = index + 1;
                  return OutlinedButton(
                    style: page == _pageNumber
                        ? OutlinedButton.styleFrom(
                            side: BorderSide(
                              color: Theme.of(context).colorScheme.primary,
                              width: 2,
                            ),
                          )
                        : null,
                    onPressed: () => Navigator.of(sheetContext).pop(page),
                    child: Column(
                      children: [
                        Expanded(
                          child: ExcludeSemantics(
                            child: PdfPageView(
                              document: document,
                              pageNumber: page,
                              maximumDpi: 72,
                            ),
                          ),
                        ),
                        Text('Page $page'),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
    if (mounted && selectedPage != null) goToPage(selectedPage);
  }

  void startSearch(String query) {
    final cleanQuery = query.trim();

    if (_textSearcher == null) {
      _pendingSearchQuery = cleanQuery;
      return;
    }

    if (cleanQuery.isEmpty) {
      _textSearcher!.resetTextSearch();
      return;
    }

    _textSearcher!.startTextSearch(cleanQuery);
  }

  void nextSearchMatch() {
    _textSearcher?.goToNextMatch();
  }

  void prevSearchMatch() {
    _textSearcher?.goToPrevMatch();
  }

  void clearSearch() {
    _pendingSearchQuery = null;
    _textSearcher?.resetTextSearch();
  }

  Future<void> clearSelection() async {
    try {
      if (_controller.isReady) {
        await _controller.textSelectionDelegate.clearTextSelection();
      }
    } catch (_) {}
  }

  @override
  void didUpdateWidget(covariant PdfReaderView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.settings.pageLayout != oldWidget.settings.pageLayout ||
        widget.settings.twoPageLandscape !=
            oldWidget.settings.twoPageLandscape) {
      final resumePage = _pageNumber;
      final layout = widget.settings.pageLayout;
      final spread = widget.settings.twoPageLandscape;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted ||
            !_controller.isReady ||
            widget.settings.pageLayout != layout ||
            widget.settings.twoPageLandscape != spread) return;
        _controller.goToPage(pageNumber: resumePage, duration: Duration.zero);
      });
    }
    if (widget.annotations != oldWidget.annotations) {
      _resolveMissingAnnotationGeometries();
    }
  }

  void goToPage(int page) {
    final safeTotal = _pageCount > 0 ? _pageCount : page;
    final safePage = page.clamp(1, safeTotal);
    _pageNumber = safePage;

    if (_controller.isReady) {
      _controller.goToPage(
        pageNumber: safePage,
        duration: widget.settings.flipAnimation
            ? const Duration(milliseconds: 220)
            : Duration.zero,
      );
    }
  }

  void nextPage() => goToPage(_pageNumber + 1);
  void prevPage() => goToPage(_pageNumber - 1);

  void jumpToAnnotation(BookAnnotation annotation) {
    if (annotation.pageNumber != null) {
      final targetPage = annotation.pageNumber!;
      goToPage(targetPage);

      setState(() {
        _emphasizedAnnotationId = annotation.id;
      });

      // Scroll into view if coordinates exist or are resolved
      final rects = annotation.normalizedRects.isNotEmpty
          ? annotation.normalizedRects
          : (_resolvedAnnotationRects[annotation.id] ?? const []);

      if (rects.isNotEmpty &&
          _controller.isReady &&
          targetPage <= _controller.pages.length) {
        final pdfPage = _controller.pages[targetPage - 1];
        try {
          final first = rects.first;
          final totalRectInPage = Rect.fromLTRB(
            first.left * pdfPage.width,
            first.top * pdfPage.height,
            (first.left + first.width) * pdfPage.width,
            (first.top + first.height) * pdfPage.height,
          );

          final pdfRect = totalRectInPage.toPdfRect(page: pdfPage);
          final docRect = _controller.calcRectForRectInsidePage(
            pageNumber: targetPage,
            rect: pdfRect,
          );
          _controller.ensureVisible(docRect, margin: 40.0);
        } catch (_) {}
      }

      // Emphasis stays for 2.5 seconds then gently clears
      Future.delayed(const Duration(milliseconds: 2500), () {
        if (mounted && _emphasizedAnnotationId == annotation.id) {
          setState(() {
            _emphasizedAnnotationId = null;
          });
        }
      });
    }
  }

  void _handlePageChanged(int? page) {
    if (page == null || page < 1 || page > _pageCount) return;
    setState(() {
      _pageNumber = page;
    });
    final progress = (page / _pageCount) * 100;
    widget.onPositionChanged(
      ReaderPosition(
        locationType: 'PDF_PAGE',
        locationValue: 'page=$page',
        pageNumber: page,
        totalPages: _pageCount,
        progressPercentage: progress,
      ),
    );
    _resolveMissingAnnotationGeometries();
  }

  void _resolveMissingAnnotationGeometries() {
    if (!_controller.isReady || widget.annotations.isEmpty) return;

    for (final a in widget.annotations) {
      if ((a.type == AnnotationType.highlight ||
              a.type == AnnotationType.quote) &&
          a.normalizedRects.isEmpty &&
          a.pageNumber != null &&
          a.selectedText != null &&
          a.selectedText!.trim().isNotEmpty &&
          !_resolvedAnnotationRects.containsKey(a.id)) {
        _resolveAnnotationGeometry(a);
      }
    }
  }

  Future<void> _resolveAnnotationGeometry(BookAnnotation a) async {
    if (!_controller.isReady || a.pageNumber == null) return;
    final pageNum = a.pageNumber!;
    if (pageNum < 1 || pageNum > _controller.pages.length) return;
    final pdfPage = _controller.pages[pageNum - 1];

    try {
      final structured = await pdfPage.loadStructuredText();
      final cleanFull = structured.fullText.replaceAll('\r\n', '\n');
      final query = a.selectedText!.trim();
      if (query.isEmpty) return;

      final idx = cleanFull.toLowerCase().indexOf(query.toLowerCase());
      if (idx != -1) {
        final range = structured.getRangeFromAB(idx, idx + query.length - 1);
        final rects = <NormalizedRect>[];
        for (final r in range.enumerateFragmentBoundingRects()) {
          final rectInPage = r.bounds.toRect(page: pdfPage);
          rects.add(
            NormalizedRect(
              left: (rectInPage.left / pdfPage.width).clamp(0.0, 1.0),
              top: (rectInPage.top / pdfPage.height).clamp(0.0, 1.0),
              width: (rectInPage.width / pdfPage.width).clamp(0.0, 1.0),
              height: (rectInPage.height / pdfPage.height).clamp(0.0, 1.0),
            ),
          );
        }
        if (rects.isNotEmpty && mounted) {
          setState(() {
            _resolvedAnnotationRects[a.id] = rects;
          });
        }
      }
    } catch (e) {
      debugPrint('Error resolving annotation geometry for ${a.id}: $e');
    }
  }

  Future<List<NormalizedRect>> _extractRectangles({
    required String text,
    required int pageNum,
    required List<PdfPageTextRange> ranges,
    PdfTextSelectionAnchor? a,
    PdfTextSelectionAnchor? b,
  }) async {
    final rectangles = <NormalizedRect>[];
    if (!_controller.isReady ||
        pageNum < 1 ||
        pageNum > _controller.pages.length) {
      return rectangles;
    }
    final pdfPage = _controller.pages[pageNum - 1];

    // Method 1: Extract directly from ranges (most accurate)
    if (ranges.isNotEmpty) {
      try {
        for (final range in ranges) {
          for (final r in range.enumerateFragmentBoundingRects()) {
            final rectInPage = r.bounds.toRect(page: pdfPage);
            rectangles.add(
              NormalizedRect(
                left: (rectInPage.left / pdfPage.width).clamp(0.0, 1.0),
                top: (rectInPage.top / pdfPage.height).clamp(0.0, 1.0),
                width: (rectInPage.width / pdfPage.width).clamp(0.0, 1.0),
                height: (rectInPage.height / pdfPage.height).clamp(0.0, 1.0),
              ),
            );
          }
        }
      } catch (e) {
        debugPrint('Error extracting bounds from ranges: $e');
      }
    }

    // Method 2: Extract from anchors
    if (rectangles.isEmpty && a != null && b != null) {
      try {
        final range = a.page.getRangeFromAB(a.index, b.index);
        for (final r in range.enumerateFragmentBoundingRects()) {
          final rectInPage = r.bounds.toRect(page: pdfPage);
          rectangles.add(
            NormalizedRect(
              left: (rectInPage.left / pdfPage.width).clamp(0.0, 1.0),
              top: (rectInPage.top / pdfPage.height).clamp(0.0, 1.0),
              width: (rectInPage.width / pdfPage.width).clamp(0.0, 1.0),
              height: (rectInPage.height / pdfPage.height).clamp(0.0, 1.0),
            ),
          );
        }
      } catch (e) {
        debugPrint('Error extracting bounds from anchors: $e');
      }
    }

    // Method 3: Fallback by searching page structured text
    if (rectangles.isEmpty) {
      try {
        final structured = await pdfPage.loadStructuredText();
        final cleanFull = structured.fullText.replaceAll('\r\n', '\n');
        final query = text.trim();
        final idx = cleanFull.toLowerCase().indexOf(query.toLowerCase());
        if (idx != -1) {
          final range = structured.getRangeFromAB(idx, idx + query.length - 1);
          for (final r in range.enumerateFragmentBoundingRects()) {
            final rectInPage = r.bounds.toRect(page: pdfPage);
            rectangles.add(
              NormalizedRect(
                left: (rectInPage.left / pdfPage.width).clamp(0.0, 1.0),
                top: (rectInPage.top / pdfPage.height).clamp(0.0, 1.0),
                width: (rectInPage.width / pdfPage.width).clamp(0.0, 1.0),
                height: (rectInPage.height / pdfPage.height).clamp(0.0, 1.0),
              ),
            );
          }
        }
      } catch (e) {
        debugPrint('Error extracting bounds from structured text: $e');
      }
    }

    return rectangles;
  }

  int _selectionSeq = 0;

  Future<void> _handleTextSelectionChange(PdfTextSelection selection) async {
    final seq = ++_selectionSeq;

    if (!selection.hasSelectedText || !selection.isTextSelectionEnabled) {
      if (widget.onTextSelected != null) {
        widget.onTextSelected!('', '', '', _pageNumber, const [], null);
      }
      return;
    }

    try {
      final text = await selection.getSelectedText();
      if (seq != _selectionSeq || !mounted) return;

      if (text.trim().isEmpty) {
        if (widget.onTextSelected != null) {
          widget.onTextSelected!('', '', '', _pageNumber, const [], null);
        }
        return;
      }

      final ranges = await selection.getSelectedTextRanges();
      if (seq != _selectionSeq || !mounted) return;

      final pageNum = ranges.isNotEmpty ? ranges.first.pageNumber : _pageNumber;

      final rectangles = await _extractRectangles(
        text: text.trim(),
        pageNum: pageNum,
        ranges: ranges,
      );
      if (seq != _selectionSeq || !mounted) return;

      Rect? targetRect;
      if (rectangles.isNotEmpty &&
          _controller.isReady &&
          pageNum <= _controller.pages.length) {
        try {
          final pdfPage = _controller.pages[pageNum - 1];
          double minLeft = rectangles.first.left;
          double minTop = rectangles.first.top;
          double maxRight = rectangles.first.left + rectangles.first.width;
          double maxBottom = rectangles.first.top + rectangles.first.height;
          for (final r in rectangles.skip(1)) {
            if (r.left < minLeft) minLeft = r.left;
            if (r.top < minTop) minTop = r.top;
            if (r.left + r.width > maxRight) maxRight = r.left + r.width;
            if (r.top + r.height > maxBottom) maxBottom = r.top + r.height;
          }
          final totalRectInPage = Rect.fromLTRB(
            minLeft * pdfPage.width,
            minTop * pdfPage.height,
            maxRight * pdfPage.width,
            maxBottom * pdfPage.height,
          );
          final pdfRect = totalRectInPage.toPdfRect(page: pdfPage);
          final docRect = _controller.calcRectForRectInsidePage(
            pageNumber: pageNum,
            rect: pdfRect,
          );
          targetRect =
              _controller.doc2local.rectToLocal(context, docRect) ?? docRect;
        } catch (_) {}
      }

      if (widget.onTextSelected != null) {
        widget.onTextSelected!(
          text.trim(),
          'page=$pageNum',
          'page=$pageNum',
          pageNum,
          rectangles,
          targetRect,
        );
      }
    } catch (e) {
      debugPrint('Error handling PDF text selection: $e');
    }
  }

  Future<void> _selectPdfPassage(Offset point) async {
    if (!_controller.isReady) return;
    final pageIndex = _controller.layout.pageLayouts.indexWhere(
      (rect) => rect.contains(point),
    );
    if (pageIndex < 0) return;
    final page = _controller.pages[pageIndex];
    final pageRect = _controller.layout.pageLayouts[pageIndex];
    try {
      final selection = _controller.textSelectionDelegate;
      await selection.selectWord(point);
      if (!mounted || !_controller.isReady || selection.hasSelectedText) return;

      // Text hit testing may allow a press between letters, while selectWord
      // requires the point to fall inside a text fragment.
      final text = await page.loadStructuredText();
      if (!mounted || !_controller.isReady || selection.hasSelectedText) return;
      final pdfPoint = point
          .translate(-pageRect.left, -pageRect.top)
          .toPdfPoint(page: page, scaledPageSize: pageRect.size);
      var maxDistanceSquared = 64.0;
      PdfRect? closest;
      for (final fragment in text.fragments) {
        final distance = fragment.bounds.distanceSquaredTo(pdfPoint);
        if (distance >= maxDistanceSquared) continue;
        maxDistanceSquared = distance;
        closest = fragment.bounds;
      }
      if (closest != null) {
        await selection.selectWord(
          closest.center.toOffsetInDocument(page: page, pageRect: pageRect),
        );
      } else if (text.fullText.trim().isEmpty && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
                'This PDF page has no selectable text. You can still add a page note from Annotations.'),
          ),
        );
      }
    } catch (error) {
      debugPrint('Could not select PDF passage: $error');
    }
  }

  final ScrollController _reflowScroll = ScrollController();
  String? _lastReflowScrollKey;
  DateTime? _manualReflowScroll;

  void _followReflowText(String text, TextStyle style, double width) {
    final sentence = _reflowSentence;
    if (sentence == null ||
        sentence.isEmpty ||
        _reflowSpokenPage != _pageNumber ||
        width <= 0) return;
    final index = text.indexOf(sentence);
    if (index < 0 || text.indexOf(sentence, index + 1) >= 0) return;
    final offset = index + _reflowWordStart.clamp(0, sentence.length - 1);
    final key =
        '$_pageNumber:$offset:$width:${style.fontSize}:${style.height}:${style.fontFamily}:${style.fontWeight}:${widget.settings.paragraphSpacing}';
    if (_lastReflowScrollKey == key) return;
    _lastReflowScrollKey = key;
    final painter = TextPainter(
      text: TextSpan(
          style: style, children: [_formatReflowSpan(_reflowSpan(text))]),
      textDirection: Directionality.of(context),
      textAlign: widget.settings.textAlign,
      textScaler: MediaQuery.textScalerOf(context),
    )..layout(maxWidth: width);
    final y =
        painter.getOffsetForCaret(TextPosition(offset: offset), Rect.zero).dy +
            20;
    painter.dispose();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          !_reflow ||
          !_reflowScroll.hasClients ||
          _lastReflowScrollKey != key ||
          _reflowSentence == null) return;
      if (_manualReflowScroll != null &&
          DateTime.now().difference(_manualReflowScroll!) <
              const Duration(seconds: 8)) return;
      final position = _reflowScroll.position;
      if (y >= position.pixels + 24 &&
          y <= position.pixels + position.viewportDimension - 80) return;
      final target = (y - position.viewportDimension * .3)
          .clamp(0.0, position.maxScrollExtent)
          .toDouble();
      unawaited(_reflowScroll.animateTo(target,
          duration: const Duration(milliseconds: 220), curve: Curves.easeOut));
    });
  }

  // Keep source offsets intact; paragraph gaps are represented by styled
  // existing blank lines rather than inserting characters into the PDF text.
  TextSpan _formatReflowSpan(TextSpan source) {
    final spacing = widget.settings.paragraphSpacing;
    if (spacing <= 0) return source;
    final fontSize = widget.settings.fontSize;
    final children = source.children ?? [source];
    return TextSpan(children: [
      for (final child in children)
        if (child is TextSpan)
          ..._formatReflowRuns(child, spacing, fontSize)
        else
          child,
    ]);
  }

  List<TextSpan> _formatReflowRuns(
      TextSpan span, double spacing, double fontSize) {
    final text = span.text ?? '';
    final result = <TextSpan>[];
    var cursor = 0;
    for (final match in RegExp(r'\n(?=\s*\n)').allMatches(text)) {
      if (match.start > cursor) {
        result.add(TextSpan(
            text: text.substring(cursor, match.start), style: span.style));
      }
      result.add(TextSpan(
          text: match.group(0),
          style: (span.style ?? const TextStyle()).copyWith(
              height: widget.settings.lineSpacing + spacing / fontSize)));
      cursor = match.end;
    }
    if (cursor < text.length) {
      result.add(TextSpan(text: text.substring(cursor), style: span.style));
    }
    return result;
  }

  TextSpan _reflowSpan(String text) {
    final sentence = _reflowSentence;
    if (_reflowSpokenPage != _pageNumber ||
        sentence == null ||
        sentence.isEmpty) return TextSpan(text: text);
    final index = text.indexOf(sentence);
    if (index < 0 || text.indexOf(sentence, index + 1) >= 0) {
      return TextSpan(text: text);
    }
    final valid = _reflowWordStart >= 0 &&
        _reflowWordEnd > _reflowWordStart &&
        _reflowWordEnd <= sentence.length;
    final start = index + (valid ? _reflowWordStart : 0);
    final end = index + (valid ? _reflowWordEnd : sentence.length);
    return TextSpan(children: [
      TextSpan(text: text.substring(0, start)),
      TextSpan(
          text: text.substring(start, end),
          style: const TextStyle(
            backgroundColor: Color(0xFFE6B86A),
            color: Color(0xFF382B25),
          )),
      TextSpan(text: text.substring(end)),
    ]);
  }

  void toggleReflow() {
    if (_document == null) return;
    setState(() {
      _reflow = !_reflow;
      _lastReflowScrollKey = null;
      _manualReflowScroll = null;
      _reflowPage = null;
    });
  }

  Widget _buildReflow() {
    if (_reflowPage != _pageNumber || _reflowText == null) {
      _reflowPage = _pageNumber;
      _reflowText = _readReflowPage(_pageNumber);
    }
    final settings = widget.settings;
    return ColoredBox(
      color: settings.themeMode.backgroundColor,
      child: Column(
        children: [
          Expanded(
            child: FutureBuilder<String>(
              future: _reflowText,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator());
                }
                final text = snapshot.data ?? '';
                if (snapshot.hasError || text.trim().isEmpty) {
                  return Center(
                      child: Text(
                    'No extractable text on this page. Use original PDF view.',
                    style: TextStyle(color: settings.themeMode.textColor),
                    textAlign: TextAlign.center,
                  ));
                }
                final style = TextStyle(
                  color: settings.themeMode.textColor,
                  fontFamily: settings.effectiveFlutterFontFamily,
                  fontSize: settings.fontSize,
                  fontWeight: settings.effectiveFontWeight,
                  height: settings.lineSpacing,
                );
                return LayoutBuilder(builder: (context, constraints) {
                  _followReflowText(
                      text,
                      style,
                      constraints.maxWidth -
                          2 * settings.effectiveHorizontalPadding);
                  return NotificationListener<ScrollUpdateNotification>(
                    onNotification: (notification) {
                      if (notification.dragDetails != null) {
                        _manualReflowScroll = DateTime.now();
                      }
                      return false;
                    },
                    child: SingleChildScrollView(
                      controller: _reflowScroll,
                      key: ValueKey(_pageNumber),
                      padding: EdgeInsets.symmetric(
                        horizontal: settings.effectiveHorizontalPadding,
                        vertical: 20,
                      ),
                      child: SelectableText.rich(
                        _formatReflowSpan(_reflowSpan(text)),
                        textAlign: settings.textAlign,
                        style: style,
                      ),
                    ),
                  );
                });
              },
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              IconButton(
                  tooltip: 'Original PDF',
                  onPressed: toggleReflow,
                  icon: const Icon(Icons.picture_as_pdf_outlined)),
              IconButton(
                  tooltip: 'Previous page',
                  onPressed: _pageNumber > 1 ? prevPage : null,
                  icon: const Icon(Icons.chevron_left)),
              Text('$_pageNumber / $_pageCount',
                  style: TextStyle(color: settings.themeMode.textColor)),
              IconButton(
                  tooltip: 'Next page',
                  onPressed: _pageNumber < _pageCount ? nextPage : null,
                  icon: const Icon(Icons.chevron_right)),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final useLocalFile = !kIsWeb &&
        widget.localFilePath != null &&
        widget.localFilePath!.isNotEmpty &&
        File(widget.localFilePath!).existsSync();

    final isLandscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;
    final useTwoPages = widget.settings.twoPageLandscape && isLandscape;
    final pageGap = widget.settings.pageMarginsEnabled ? 8.0 : 0.0;

    final params = PdfViewerParams(
      margin: pageGap,
      onGeneralTap: (context, controller, details) {
        if (widget.settings.fullScreenMode &&
            details.type == PdfViewerGeneralTapType.tap) {
          return false;
        }
        final isMobile = !kIsWeb &&
            (defaultTargetPlatform == TargetPlatform.android ||
                defaultTargetPlatform == TargetPlatform.iOS);
        if (isMobile && details.type == PdfViewerGeneralTapType.longPress) {
          if (details.tapOn != PdfViewerPart.selectedText) {
            unawaited(_selectPdfPassage(details.documentPosition));
          }
          return true;
        }
        if (isMobile &&
            details.type == PdfViewerGeneralTapType.doubleTap &&
            details.tapOn == PdfViewerPart.nonSelectedText &&
            widget.onToggleTheme == null) {
          unawaited(_selectPdfPassage(details.documentPosition));
          return true;
        }
        final size = controller.viewSize;
        final corner = details.localPosition.dy >= 0 &&
            details.localPosition.dy < 48 &&
            details.localPosition.dx > size.width - 48;
        if (details.type == PdfViewerGeneralTapType.doubleTap &&
            !corner &&
            details.tapOn == PdfViewerPart.background &&
            widget.onToggleTheme != null) {
          widget.onToggleTheme!();
          return true;
        }
        if (details.tapOn != PdfViewerPart.background) return false;
        if (details.type == PdfViewerGeneralTapType.tap &&
            corner &&
            widget.onBookmarkCorner != null) {
          widget.onBookmarkCorner!();
          return true;
        }
        if (details.type == PdfViewerGeneralTapType.tap && !corner) {
          final scheme = widget.settings.activeTouchScheme;
          if (scheme != ReaderTouchFlipScheme.disabled) {
            final dx = details.localPosition.dx;
            final dy = details.localPosition.dy;
            switch (scheme) {
              case ReaderTouchFlipScheme.scheme1:
                if (dx >= size.width * 0.5) {
                  nextPage();
                } else {
                  prevPage();
                }
                return true;
              case ReaderTouchFlipScheme.scheme2:
                if (dy >= size.height * 0.5) {
                  nextPage();
                } else {
                  prevPage();
                }
                return true;
              case ReaderTouchFlipScheme.scheme3:
                nextPage();
                return true;
              case ReaderTouchFlipScheme.disabled:
                break;
            }
          }
        }
        return false;
      },
      layoutPages: (widget.settings.pageLayout == Axis.horizontal ||
              useTwoPages)
          ? (pages, params) {
              if (widget.settings.pageLayout == Axis.horizontal &&
                  !useTwoPages) {
                final height = pages.fold(
                        0.0, (prev, page) => math.max(prev, page.height)) +
                    params.margin * 2;
                final pageLayouts = <Rect>[];
                double x = params.margin;
                for (final page in pages) {
                  pageLayouts.add(
                    Rect.fromLTWH(
                      x,
                      (height - page.height) / 2,
                      page.width,
                      page.height,
                    ),
                  );
                  x += page.width + params.margin;
                }
                return PdfPageLayout(
                    pageLayouts: pageLayouts, documentSize: Size(x, height));
              }

              // Two-page spread in landscape (horizontal or vertical spreads)
              final pageLayouts = <Rect>[];
              if (widget.settings.pageLayout == Axis.horizontal) {
                final maxH = pages.fold(
                        0.0, (prev, page) => math.max(prev, page.height)) +
                    params.margin * 2;
                double x = params.margin;
                for (var i = 0; i < pages.length; i += 2) {
                  final leftPage = pages[i];
                  final rightPage = i + 1 < pages.length ? pages[i + 1] : null;
                  pageLayouts.add(Rect.fromLTWH(
                    x,
                    (maxH - leftPage.height) / 2,
                    leftPage.width,
                    leftPage.height,
                  ));
                  x += leftPage.width + (params.margin * 0.5);
                  if (rightPage != null) {
                    pageLayouts.add(Rect.fromLTWH(
                      x,
                      (maxH - rightPage.height) / 2,
                      rightPage.width,
                      rightPage.height,
                    ));
                    x += rightPage.width + params.margin * 1.5;
                  }
                }
                return PdfPageLayout(
                    pageLayouts: pageLayouts, documentSize: Size(x, maxH));
              } else {
                final maxSpreadW = pages.isEmpty
                    ? 0.0
                    : pages.fold(0.0, (p, e) => math.max(p, e.width)) * 2 +
                        params.margin * 3;
                double y = params.margin;
                for (var i = 0; i < pages.length; i += 2) {
                  final leftPage = pages[i];
                  final rightPage = i + 1 < pages.length ? pages[i + 1] : null;
                  final rowH = rightPage == null
                      ? leftPage.height
                      : math.max(leftPage.height, rightPage.height);
                  final spreadW = leftPage.width +
                      (rightPage?.width ?? 0) +
                      (rightPage != null ? params.margin : 0);
                  final startX = (maxSpreadW - spreadW) / 2;
                  pageLayouts.add(Rect.fromLTWH(
                    startX,
                    y + (rowH - leftPage.height) / 2,
                    leftPage.width,
                    leftPage.height,
                  ));
                  if (rightPage != null) {
                    pageLayouts.add(Rect.fromLTWH(
                      startX + leftPage.width + params.margin,
                      y + (rowH - rightPage.height) / 2,
                      rightPage.width,
                      rightPage.height,
                    ));
                  }
                  y += rowH + params.margin;
                }
                return PdfPageLayout(
                    pageLayouts: pageLayouts,
                    documentSize: Size(maxSpreadW, y));
              }
            }
          : null,
      onPageChanged: _handlePageChanged,
      textSelectionParams: PdfTextSelectionParams(
        enabled: true,
        enableSelectionHandles: !kIsWeb &&
                (defaultTargetPlatform == TargetPlatform.android ||
                    defaultTargetPlatform == TargetPlatform.iOS)
            ? true
            : null,
        onTextSelectionChange: _handleTextSelectionChange,
      ),
      pagePaintCallbacks: [
        (canvas, pageRect, page) {
          final searcher = _textSearcher;
          if (searcher != null) {
            searcher.pageTextMatchPaintCallback(canvas, pageRect, page);
          }
          if (page.pageNumber == _spokenPage && _spokenRects.isNotEmpty) {
            canvas.save();
            canvas.translate(pageRect.left, pageRect.top);
            canvas.scale(
                pageRect.width / page.width, pageRect.height / page.height);
            final ink = Paint()..color = const Color(0x80FFBC36);
            for (final rect in _spokenRects) {
              canvas.drawRect(rect, ink);
            }
            canvas.restore();
          }
          final pageHighlights = widget.annotations.where(
            (a) =>
                a.pageNumber == page.pageNumber &&
                (a.type == AnnotationType.highlight ||
                    a.type == AnnotationType.quote),
          );
          for (final highlight in pageHighlights) {
            final isEmphasized = _emphasizedAnnotationId == highlight.id;
            final isQuote = highlight.type == AnnotationType.quote;
            final hasCustomQuoteColor = isQuote &&
                highlight.color != null &&
                highlight.color!.isNotEmpty;
            final baseColor = (isQuote && !hasCustomQuoteColor)
                ? ClayColors.softLilac
                : highlight.displayColor;
            final paint = Paint()
              ..color = isEmphasized
                  ? baseColor.withValues(alpha: isQuote ? 0.85 : 0.70)
                  : baseColor.withValues(alpha: isQuote ? 0.45 : 0.40)
              ..style = PaintingStyle.fill;

            final borderPaint = isEmphasized
                ? (Paint()
                  ..color = isQuote ? baseColor : ClayColors.deepPurple
                  ..strokeWidth = 2.0
                  ..style = PaintingStyle.stroke)
                : (isQuote
                    ? (Paint()
                      ..color = baseColor.withValues(alpha: 0.85)
                      ..strokeWidth = 1.0
                      ..style = PaintingStyle.stroke)
                    : null);

            final rects = highlight.normalizedRects.isNotEmpty
                ? highlight.normalizedRects
                : (_resolvedAnnotationRects[highlight.id] ?? const []);

            for (final r in rects) {
              final absRect = r.toAbsoluteRect(pageRect);
              if (highlight.locationData['style'] == 'underline') {
                final linePaint = Paint()
                  ..color = baseColor
                  ..strokeWidth = isEmphasized ? 3 : 2
                  ..strokeCap = StrokeCap.round;
                canvas.drawLine(
                    absRect.bottomLeft, absRect.bottomRight, linePaint);
                continue;
              }
              final rrect =
                  RRect.fromRectAndRadius(absRect, const Radius.circular(7));
              canvas.drawRRect(rrect, paint);
              if (borderPaint != null) {
                canvas.drawRRect(rrect, borderPaint);
              }
            }
          }
        },
      ],
      pageOverlaysBuilder: (context, pageRect, page) {
        final notes = widget.annotations
            .where(
              (a) =>
                  a.pageNumber == page.pageNumber &&
                  a.type == AnnotationType.note,
            )
            .toList();
        if (notes.isEmpty) return const [];

        return [
          Positioned(
            right: 12,
            top: 12,
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () {
                  if (notes.isNotEmpty && widget.onAnnotationTap != null) {
                    widget.onAnnotationTap!(notes.first);
                  }
                },
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: ClayColors.deepPurple.withValues(alpha: 0.90),
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: const [
                      BoxShadow(
                        color: Colors.black26,
                        blurRadius: 4,
                        offset: Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.sticky_note_2_rounded,
                          size: 14, color: Colors.white),
                      if (notes.length > 1) ...[
                        const SizedBox(width: 4),
                        Text(
                          '${notes.length}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ];
      },
      customizeContextMenuItems: (params, items) {
        // Native actions (Copy, Select All) are preserved.
        // The floating annotation toolbar is displayed automatically via onTextSelectionChange.
      },
      onViewerReady: (document, controller) {
        _document = document;
        _textSearcher?.dispose();
        _textSearcher = PdfTextSearcher(controller);

        final pendingQuery = _pendingSearchQuery;
        _pendingSearchQuery = null;

        if (pendingQuery != null && pendingQuery.isNotEmpty) {
          _textSearcher!.startTextSearch(pendingQuery);
        }

        WidgetsBinding.instance.addPostFrameCallback((_) async {
          if (!mounted) return;

          final pageCount = document.pages.length;

          setState(() {
            _pageCount = pageCount;
          });

          if (pageCount == 0) return;

          final safePage = _pageNumber.clamp(1, pageCount);

          if (safePage > 1) {
            controller.goToPage(pageNumber: safePage);
          }

          _handlePageChanged(safePage);
          _resolveMissingAnnotationGeometries();

          if (widget.onChaptersLoaded != null) {
            try {
              final outlineNodes = await document.loadOutline();

              if (!mounted || outlineNodes.isEmpty) return;

              ReaderChapter convertNode(PdfOutlineNode node) {
                return ReaderChapter(
                  title: node.title.trim().isNotEmpty
                      ? node.title.trim()
                      : 'Section',
                  pageNumber: node.dest?.pageNumber,
                  subchapters: node.children.map(convertNode).toList(),
                );
              }

              widget.onChaptersLoaded!(
                outlineNodes.map(convertNode).toList(),
              );
            } catch (e) {
              debugPrint('Failed to load PDF outline: $e');
            }
          }
        });
      },
    );

    final viewer = useLocalFile
        ? PdfViewer.file(
            widget.localFilePath!,
            controller: _controller,
            initialPageNumber: widget.initialPosition?.pageNumber ?? 1,
            params: params,
          )
        : PdfViewer.data(
            widget.fileBytes,
            sourceName: 'Booklynn Document',
            controller: _controller,
            initialPageNumber: widget.initialPosition?.pageNumber ?? 1,
            params: params,
          );
    final theme = widget.settings.themeMode;
    final colorFilter = switch (theme) {
      ReaderThemeMode.dark => const ColorFilter.matrix(<double>[
          -1,
          0,
          0,
          0,
          240,
          0,
          -1,
          0,
          0,
          236,
          0,
          0,
          -1,
          0,
          246,
          0,
          0,
          0,
          1,
          0,
        ]),
      ReaderThemeMode.nightContrast => const ColorFilter.matrix(<double>[
          -1,
          0,
          0,
          0,
          255,
          0,
          -1,
          0,
          0,
          255,
          0,
          0,
          -1,
          0,
          255,
          0,
          0,
          0,
          1,
          0,
        ]),
      ReaderThemeMode.twilight => const ColorFilter.matrix(<double>[
          -0.808,
          0,
          0,
          0,
          246,
          0,
          -0.847,
          0,
          0,
          243,
          0,
          0,
          -0.745,
          0,
          252,
          0,
          0,
          0,
          1,
          0,
        ]),
      ReaderThemeMode.console => const ColorFilter.matrix(<double>[
          -0.85,
          0,
          0,
          0,
          185,
          0,
          -0.95,
          0,
          0,
          242,
          0,
          0,
          -0.85,
          0,
          200,
          0,
          0,
          0,
          1,
          0,
        ]),
      ReaderThemeMode.sepia => const ColorFilter.matrix(<double>[
          0.95,
          0,
          0,
          0,
          0,
          0,
          0.89,
          0,
          0,
          0,
          0,
          0,
          0.77,
          0,
          0,
          0,
          0,
          0,
          1,
          0,
        ]),
      ReaderThemeMode.sepiaContrast => const ColorFilter.matrix(<double>[
          0.98,
          0,
          0,
          0,
          0,
          0,
          0.94,
          0,
          0,
          0,
          0,
          0,
          0.84,
          0,
          0,
          0,
          0,
          0,
          1,
          0,
        ]),
      ReaderThemeMode.light =>
        const ColorFilter.mode(Colors.transparent, BlendMode.dst),
    };
    return ColoredBox(
      color: theme.backgroundColor,
      child: Stack(fit: StackFit.expand, children: [
        ExcludeSemantics(
            excluding: _reflow,
            child: ColorFiltered(colorFilter: colorFilter, child: viewer)),
        if (_reflow)
          Positioned.fill(
              child: ColoredBox(
                  color: theme.backgroundColor,
                  child: SafeArea(
                      child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 50),
                          child: _buildReflow())))),
      ]),
    );
  }
}
