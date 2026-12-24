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
  final VoidCallback? onPageTap;
  final VoidCallback? onPageDoubleTap;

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
    this.onPageTap,
    this.onPageDoubleTap,
  });

  @override
  EpubReaderViewState createState() => EpubReaderViewState();
}

class EpubReaderViewState extends State<EpubReaderView> {
  late EpubController _controller;
  late EpubSource _source;
  ReaderPosition? _lastEmittedPosition;
  bool _restoringWidgetPosition = false;
  int _positionRevision = 0;
  Timer? _loadTimer;
  bool _loadFailed = false;
  bool _ignoreSavedPosition = false;
  int _attempt = 0;
  final _renderedAnnotations = <(String, bool), (Color, double)>{};

  bool _isEpubLoaded = false;
  bool _locationsReady = false;
  bool _isDisposed = false;

  double _lastProgress = 0.0;
  double? _pendingWidgetProgress;
  String? _currentCfi;
  String? _layoutResumeCfi;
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
    if (_isEpubLoaded) await _applyReaderStyle();
  }

  @override
  void initState() {
    super.initState();

    _controller = EpubController();
    _source = _bookSource();
    _watchLoad();
    unawaited(_loadCustomFont());

    _lastProgress = widget.initialPosition?.progressPercentage ?? 0.0;
  }

  EpubSource _bookSource() =>
      openLocalEpub(widget.localFilePath) ??
      EpubSource.fromData(widget.fileBytes);

  bool get _continuousVerticalScroll =>
      widget.settings.pageLayout == Axis.vertical &&
      widget.settings.writingSystem != ReaderWritingSystem.verticalRl;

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

  void _retry({bool fromBeginning = false, String? resumeCfi}) {
    setState(() {
      _attempt++;
      _layoutRevision++;
      _reflowing = false;
      _renderedAnnotations.clear();
      _lastEmittedPosition = null;
      _restoringWidgetPosition = false;
      _positionRevision++;
      _controller = EpubController();
      _ignoreSavedPosition = fromBeginning;
      _layoutResumeCfi = fromBeginning ? null : resumeCfi ?? _layoutResumeCfi;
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

  Future<String?> chapterTargetCfi(String href, double fraction) async {
    if (!_isEpubLoaded || _isDisposed || href.contains('#')) return null;
    try {
      final raw = await _controller.webViewController?.callAsync(
        'booklynnChapterTarget', [href, fraction],
      ).timeout(const Duration(milliseconds: 500));
      return raw is String && raw.startsWith('epubcfi(') ? raw : null;
    } catch (_) {
      return null;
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

  Future<void> showNarrationHighlight(String? sentence, int start, int end) async {
    if (_isDisposed || !_isEpubLoaded) return;
    try {
      await _controller.webViewController?.callMethod(
        _narrationHighlightScript, [sentence ?? '', start, end]);
    } catch (_) {}
  }

  static const _narrationHighlightScript = r"""(function(sentence, start, end) {
    if (typeof rendition === 'undefined' || !rendition) return;
    const matches = [];
    for (const contents of rendition.getContents()) {
      const doc = contents.document;
      const win = doc.defaultView;
      if (!win?.CSS?.highlights || !win.Highlight) continue;
      win.CSS.highlights.delete('booklynn-spoken');
      if (!sentence || !doc.body) continue;
      const walker = doc.createTreeWalker(doc.body, 4);
      while (walker.nextNode()) {
        const node = walker.currentNode;
        const index = node.textContent.indexOf(sentence);
        if (index < 0) continue;
        matches.push({doc, win, node, index});
        if (node.textContent.indexOf(sentence, index + 1) >= 0) return;
      }
    }
    if (matches.length !== 1) return;
    const {doc, win, node, index} = matches[0];
    let style = doc.getElementById('booklynn-spoken-style');
    if (!style) {
      style = doc.createElement('style');
      style.id = 'booklynn-spoken-style';
      style.textContent = '::highlight(booklynn-spoken) { background-color: #E6B86A; color: #382B25; }';
      doc.head.appendChild(style);
    }
    const range = doc.createRange();
    const valid = start >= 0 && end > start && end <= sentence.length;
    range.setStart(node, index + (valid ? start : 0));
    range.setEnd(node, index + (valid ? end : sentence.length));
    win.CSS.highlights.set('booklynn-spoken', new win.Highlight(range));
  })""";

  Future<void> _installPageGestures() async {
    final bridge = _controller.webViewController;
    if (bridge == null) return;
    bridge.addHandler('booklynnPageGesture', (args) {
      if (!mounted || _isDisposed) return null;
      if (args.firstOrNull == 'double') {
        widget.onPageDoubleTap?.call();
      } else {
        widget.onPageTap?.call();
      }
      return null;
    });
    final script = '$_pageGestureScript($_continuousVerticalScroll)';
    try {
      if (kIsWeb) {
        await bridge.callMethod('eval', [script]);
      } else {
        await bridge
            .callMethod(_pageGestureScript, [_continuousVerticalScroll]);
      }
    } catch (error) {
      debugPrint('Could not install EPUB page gestures: $error');
    }
  }

  static const _pageGestureScript = r"""(function (continuousScroll) {
    if (typeof rendition === 'undefined' || !rendition || rendition.booklynnGestures) return;
    rendition.booklynnGestures = true;
    let timer;
    let lastTap;
    if (continuousScroll) {
      const manager = rendition.manager;
      if (manager?.container && manager.settings) {
        // The continuous manager compensates for chapter views it prepends
        // and trims. Let that compensation be the only scroll anchor.
        manager.container.style.overflowAnchor = 'none';
        manager.container.style.overscrollBehaviorY = 'contain';
        manager.container.style.touchAction = 'pan-y pinch-zoom';
        manager.settings.offset = Math.max(500, Math.min(1400, manager.container.clientHeight * 1.5));
        manager.settings.afterScrolledTimeout = 120;
        manager.container.addEventListener('scroll', () => {
          clearTimeout(timer);
          timer = null;
          lastTap = null;
        }, { passive: true });
      }
    }
    let speechRevision = 0, activeDoc, loading, loadingSection;
    const indexes = new WeakMap();
    const letters = /[\p{L}\p{N}]/gu;
    function clearSpeech() {
      activeDoc?.defaultView?.CSS?.highlights?.delete('booklynn-speech');
      activeDoc?.querySelectorAll('[data-booklynn-speech]').forEach(n=>n.remove());
    }
    window.booklynnSpeech = async function(section,text,start,end,offset) {
      const revision=++speechRevision;
      clearSpeech();
      if(!text || section<0) return;
      const find=()=>rendition.getContents().find(c=>c.sectionIndex===section);
      if(!find()){
        if(!loading || loadingSection!==section){
          loadingSection=section;
          loading=rendition.display(section);
        }
        const pending=loading;
        try {await pending;} finally {if(loading===pending) loading=null;}
      }
      if(revision!==speechRevision) return;
      const content=find(), doc=content?.document;
      if(!doc?.body) return;
      activeDoc=doc;
      let index=indexes.get(doc);
      if(!index){
        const walker=doc.createTreeWalker(doc.body,4);
        const chars=[], points=[];
        let absolute=0;
        for(let n=walker.nextNode();n;n=walker.nextNode()){
          if(n.parentElement?.closest('script,style,nav,svg,[hidden],[aria-hidden="true"]')) continue;
          for(const m of n.data.matchAll(letters)){
            const value=m[0].toLowerCase();
            chars.push(value);
            for(let k=0;k<value.length;k++) points.push([n,m.index,m[0].length,absolute+m.index]);
          }
          absolute+=n.length;
        }
        index={source:chars.join(''),points};
        indexes.set(doc,index);
      }
      const clean=s=>(s.match(letters)||[]).join('').toLowerCase();
      const key=clean(text);
      if(!key) return;
      let at=-1;
      for(let i=index.source.indexOf(key);i>=0;i=index.source.indexOf(key,i+1)){
        if(at<0 || Math.abs(index.points[i][3]-offset)<Math.abs(index.points[at][3]-offset)) at=i;
      }
      if(at<0) return;
      const a=index.points[at+(end>start?clean(text.slice(0,start)).length:0)];
      const b=index.points[at+(end>start?clean(text.slice(0,end)).length:key.length)-1];
      if(!a || !b) return;
      const range=doc.createRange();
      range.setStart(a[0],a[1]); range.setEnd(b[0],b[1]+b[2]);
      const win=doc.defaultView;
      const rect=range.getClientRects()[0], frame=win.frameElement?.getBoundingClientRect();
      if(rect && frame && (frame.left+rect.left<0 || frame.left+rect.left>=innerWidth ||
         frame.top+rect.top<0 || frame.top+rect.top>=innerHeight)){
        const cursor=range.cloneRange();cursor.collapse(true);
        await rendition.display(content.cfiFromRange(cursor));
        if(revision!==speechRevision) return;
      }
      if(win.CSS?.highlights && win.Highlight){
        if(!doc.getElementById('booklynn-speech-style')){
          const style=doc.createElement('style');
          style.id='booklynn-speech-style';
          style.textContent='::highlight(booklynn-speech){background-color:rgba(255,184,45,.6)}';
          doc.head.append(style);
        }
        win.CSS.highlights.set('booklynn-speech',new win.Highlight(range));
      } else {
        for(const r of range.getClientRects()){
          const box=doc.createElement('span');
          box.setAttribute('data-booklynn-speech','');
          Object.assign(box.style,{position:'absolute',pointerEvents:'none',background:'rgba(255,184,45,.42)',
            left:(r.left+win.scrollX)+'px',top:(r.top+win.scrollY)+'px',width:r.width+'px',height:r.height+'px'});
          doc.body.append(box);
        }
      }
    };
    window.booklynnChapterTarget = function(href, fraction) {
      try {
        if (!Number.isFinite(fraction) || fraction < 0 || fraction >= 1 || href.includes('#')) return null;
        const section = rendition.book.spine.get(href);
        const locations = rendition.book.locations;
        if (!section || !locations.length()) return null;
        const count = locations.length();
        const spineAt = i => new ePub.CFI(locations.cfiFromLocation(i)).spinePos;
        const lower = target => {
          let lo = 0, hi = count;
          while (lo < hi) {
            const mid = Math.floor((lo + hi) / 2);
            if (spineAt(mid) < target) lo = mid + 1; else hi = mid;
          }
          return lo;
        };
        const start = lower(section.index), end = lower(section.index + 1);
        if (start >= end || spineAt(start) !== section.index) return null;
        return locations.cfiFromLocation(start + Math.floor(fraction * (end - start)));
      } catch (_) { return null; }
    };
    window.booklynnMetrics = async function(cfi) {
      const loc = await rendition.currentLocation();
      const locations = rendition.book.locations;
      const count = locations.length();
      if (!count || loc?.start?.cfi !== cfi) return null;
      const index = locations.locationFromCfi(cfi);
      if (index < 0 || index >= count) return null;
      const end = loc.atEnd === true && loc.end.index === rendition.book.spine.last().index;
      // Locate the contiguous generated text locations in this spine item.
      let fraction = '';
      try {
        const spine = loc.start.index;
        const component = cfi => new ePub.CFI(cfi).spinePos;
        const boundary = target => {
          let lo = 0, hi = count;
          while (lo < hi) {
            const mid = Math.floor((lo + hi) / 2);
            if (component(locations.cfiFromLocation(mid)) < target) lo = mid + 1;
            else hi = mid;
          }
          return lo;
        };
        const lo = boundary(spine), hi = boundary(spine + 1);
        if (component(cfi) === spine && index >= lo && index < hi)
          fraction = (index - lo) / (hi - lo);
      } catch (_) {}
      return [index, count, end, loc.start.index, encodeURIComponent(loc.start.href || ''), fraction].join('|');
    };
    window.booklynnTextAnchor = function (cfi) {
      const range = rendition.getRange(cfi);
      const doc = range?.startContainer.ownerDocument;
      if (!doc?.body || !doc.body.contains(range.startContainer)) return null;
      const tail = doc.createRange();
      tail.selectNodeContents(doc.body);
      tail.setStart(range.startContainer, range.startOffset);
      return tail.toString().replace(/\s+/g, ' ').trim().slice(0, 110);
    };
    window.booklynnRestoreAnchor = async function (section, snippet) {
      await rendition.display(section);
      if (!snippet) return;
      const contents = rendition.getContents().find(item => item.sectionIndex === section)
        ?? rendition.getContents()[0];
      const doc = contents?.document;
      if (!doc?.body) return;
      const words = snippet.trim().toLowerCase().split(/\s+/).slice(0, 7);
      const walker = doc.createTreeWalker(doc.body, 4);
      const tokens = [];
      for (let node = walker.nextNode(); node; node = walker.nextNode()) {
        for (const match of node.data.matchAll(/\S+/g)) {
          tokens.push({ word: match[0].toLowerCase(), node, offset: match.index });
        }
      }
      for (let count = words.length; count >= Math.min(2, words.length); count--) {
        const match = tokens.findIndex((token, index) =>
          words.slice(0, count).every((word, i) => tokens[index + i]?.word === word));
        if (match < 0) continue;
        const range = doc.createRange();
        range.setStart(tokens[match].node, tokens[match].offset);
        range.collapse(true);
        await rendition.display(contents.cfiFromRange(range));
        return;
      }
    };
    function send(gesture) {
      const bridge = window.flutter_inappwebview || window.parent?.flutter_inappwebview;
      bridge?.callHandler('booklynnPageGesture', gesture);
    }
    function attachDocument(doc) {
      if (!doc || doc.booklynnGestures) return;
      doc.booklynnGestures = true;
      if (continuousScroll && doc.documentElement) {
        doc.documentElement.style.touchAction = 'pan-y pinch-zoom';
      }
      // Disable browser double-tap zoom while retaining pan and pinch.
      if (!continuousScroll && doc.documentElement) {
        doc.documentElement.style.touchAction = 'manipulation';
      }
      let origin;
      doc.addEventListener('pointerdown', (event) => {
        origin = event.isPrimary && event.button === 0
          ? { x: event.clientX, y: event.clientY, time: Date.now() } : null;
      }, { passive: true });
      doc.addEventListener('pointercancel', () => { origin = null; });
      doc.addEventListener('pointermove', (event) => {
        if (origin && Math.hypot(event.clientX - origin.x, event.clientY - origin.y) > 12) {
          origin = null;
        }
      }, { passive: true });
      doc.addEventListener('pointerup', (event) => {
        const start = origin;
        origin = null;
        if (!start || Date.now() - start.time > 380 ||
            Math.hypot(event.clientX - start.x, event.clientY - start.y) > 12 ||
            event.target.closest?.('a, button, input, select, textarea, audio, video, [role=button]') ||
            doc.getSelection()?.isCollapsed === false) return;
        if (timer && lastTap && lastTap.doc === doc &&
            Math.hypot(event.clientX - lastTap.x, event.clientY - lastTap.y) < 30) {
          clearTimeout(timer);
          timer = null;
          const caret = doc.caretRangeFromPoint?.(event.clientX, event.clientY);
          const position = !caret ? doc.caretPositionFromPoint?.(event.clientX, event.clientY) : null;
          const textNode = caret?.startContainer ?? position?.offsetNode;
          let overText = false;
          if (textNode?.nodeType === 3 && textNode.length) {
            const offset = Math.min(caret?.startOffset ?? position?.offset ?? 0, textNode.length - 1);
            const character = doc.createRange();
            character.setStart(textNode, offset);
            character.setEnd(textNode, offset + 1);
            const rect = character.getBoundingClientRect();
            overText = character.toString().trim() &&
              event.clientX >= rect.left - 1 && event.clientX <= rect.right + 1 &&
              event.clientY >= rect.top && event.clientY <= rect.bottom;
          }
          if (!overText) send('double');
          return;
        }
        clearTimeout(timer);
        lastTap = { doc, x: event.clientX, y: event.clientY };
        timer = setTimeout(() => {
          timer = null;
          if (doc.getSelection()?.isCollapsed !== false) {
            send('single');
          }
        }, 295);
      }, { passive: true });
    }
    const attach = contents => attachDocument(contents.document);
    rendition.hooks.content.register(attach);
    rendition.getContents().forEach(attach);
    attachDocument(document);
  })""";

  Future<void> markSpeech(
      String? anchor, String text, int start, int end, int offset) async {
    if (!_isEpubLoaded || _isDisposed) return;
    final match = RegExp(r'/6/(\d+)').firstMatch(anchor ?? '');
    final section = match == null ? -1 : int.parse(match[1]!) ~/ 2 - 1;
    try {
      await _controller.webViewController?.callAsync('booklynnSpeech', [
        section,
        text,
        start,
        end,
        offset
      ]).timeout(const Duration(seconds: 4));
    } catch (_) {}
  }

  Future<void> restoreWidgetPosition(ReaderPosition position) async {
    final section = position.spineIndex;
    final bridge = _controller.webViewController;
    if (!_isEpubLoaded || _isDisposed || section == null || bridge == null)
      return;
    _restoringWidgetPosition = true;
    _positionRevision++;
    try {
      await bridge.callAsync('booklynnRestoreAnchor', [
        section,
        position.textAnchor ?? '',
      ]).timeout(const Duration(seconds: 5));
    } catch (error) {
      debugPrint('Could not restore launcher EPUB position: $error');
    } finally {
      _restoringWidgetPosition = false;
    }
    if (!_isDisposed && mounted) {
      try {
        _emitPosition(await _controller.getCurrentLocation());
      } catch (_) {}
    }
  }

  int _layoutRevision = 0;
  bool _reflowing = false;
  Future<void> _applyReaderStyle() async {
    final generation = ++_layoutRevision;
    final attempt = _attempt;
    final anchor = _currentCfi ?? _savedCfi;
    _reflowing = true;
    _positionRevision++;
    try {
      await _controller.updateTheme(theme: _getTheme());
      if (_isDisposed || generation != _layoutRevision || attempt != _attempt)
        return;
      await _controller.setFontSize(fontSize: widget.settings.fontSize);
      await Future<void>.delayed(const Duration(milliseconds: 120));
      if (_isDisposed || generation != _layoutRevision || attempt != _attempt)
        return;
      if (anchor != null && !_restoringWidgetPosition) await toCfi(anchor);
      await Future<void>.delayed(const Duration(milliseconds: 160));
    } catch (error) {
      debugPrint('EPUB reflow: $error');
    } finally {
      if (generation == _layoutRevision) _reflowing = false;
    }
    if (!_isDisposed && generation == _layoutRevision && attempt == _attempt) {
      try {
        await _emitPosition(await _controller.getCurrentLocation());
      } catch (_) {}
    }
  }

  Future<void> _emitPosition(EpubLocation location) async {
    if (_isDisposed || _restoringWidgetPosition) return;

    if (_reflowing ||
        !_locationsReady ||
        !location.startCfi.startsWith('epubcfi(')) return;
    final revision = ++_positionRevision;
    int? ordinal, count, spine;
    String? chapterHref;
    double? chapterFraction;
    var atEnd = false;
    try {
      final raw = await _controller.webViewController?.callAsync(
          'booklynnMetrics',
          [location.startCfi]).timeout(const Duration(milliseconds: 500));
      if (raw is String) {
        final values = raw.split('|');
        if (values.length >= 4 && values.length <= 6) {
          ordinal = int.tryParse(values[0]);
          count = int.tryParse(values[1]);
          atEnd = values[2] == 'true';
          spine = int.tryParse(values[3]);
          if (values.length >= 5 && values[4].isNotEmpty) {
            chapterHref = Uri.decodeComponent(values[4]);
          }
          if (values.length == 6) chapterFraction = double.tryParse(values[5]);
        }
      }
    } catch (_) {}
    if (_isDisposed ||
        revision != _positionRevision ||
        _reflowing ||
        _restoringWidgetPosition) return;
    final fraction = ordinal != null && count != null && count > 1
        ? ordinal / (count - 1)
        : location.progress;
    if (!fraction.isFinite ||
        fraction < 0 ||
        fraction > 1 ||
        (ordinal == null && fraction == 1 && !atEnd)) return;
    _currentCfi = location.startCfi;
    _lastProgress =
        atEnd ? 100.0 : (fraction * 100).clamp(0.0, 99.4).toDouble();

    final position = ReaderPosition(
      locationType: 'EPUB_CFI',
      locationValue: location.startCfi,
      spineIndex: spine,
      chapterHref: chapterHref,
      chapterFraction: chapterFraction,
      pageNumber: atEnd ? count : (ordinal == null ? null : ordinal + 1),
      totalPages: count,
      pageLabel: location.printedPage != null && location.printedPage != 'NaN'
          ? 'Page ${location.printedPage}'
          : location.chapterPage != null && location.chapterTotalPages != null
              ? 'Chapter page ${location.chapterPage} of ${location.chapterTotalPages}'
              : null,
      progressPercentage: _lastProgress,
    );
    final last = _lastEmittedPosition;
    if (last?.locationValue == position.locationValue &&
        last?.pageLabel == position.pageLabel &&
        last?.progressPercentage == position.progressPercentage) return;

    String? anchor;
    if (!kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS)) {
      try {
        final result = await _controller.webViewController?.callMethod(
            'booklynnTextAnchor', [
          position.locationValue
        ]).timeout(const Duration(milliseconds: 350));
        if (result is String && result.isNotEmpty) anchor = result;
      } catch (_) {}
    }
    if (_isDisposed || revision != _positionRevision) return;
    _lastEmittedPosition = position;
    widget.onPositionChanged(position.copyWith(textAnchor: anchor));
  }

  Future<void> _onLocationsLoaded() async {
    if (_isDisposed) return;

    _locationsReady = true;

    debugPrint('EPUB locations generated successfully.');

    final pendingWidgetProgress = _pendingWidgetProgress;
    if (pendingWidgetProgress != null && pendingWidgetProgress > 0) {
      _pendingWidgetProgress = null;
      _restoringWidgetPosition = true;
      try {
        await toProgressPercentage(pendingWidgetProgress);
        await Future<void>.delayed(const Duration(milliseconds: 250));
      } finally {
        _restoringWidgetPosition = false;
      }
    }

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
        'background': '${cssColor(theme.backgroundColor)} !important',
        'max-width': '100% !important',
        if (widget.settings.pageLayout == Axis.vertical &&
            ws != ReaderWritingSystem.verticalRl)
          'overflow-x': 'clip !important',
        'box-sizing': 'border-box !important',
        'user-select': 'text !important',
        '-webkit-user-select': 'text !important',
        if (cssDirection != null) 'direction': '$cssDirection !important',
        'writing-mode': '$cssWritingMode !important',
        if (ws == ReaderWritingSystem.verticalRl)
          'text-orientation': 'mixed !important',
      },
      'body': {
        'background': '${cssColor(theme.backgroundColor)} !important',
        'color': cssColor(theme.textColor),
        'max-width': '100% !important',
        if (widget.settings.pageLayout == Axis.vertical &&
            ws != ReaderWritingSystem.verticalRl)
          'overflow-x': 'clip !important',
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
      'body *': {
        'color': '${cssColor(theme.textColor)} !important',
        'background-color': 'transparent !important',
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
            : 'none !important',
        '-webkit-hyphens': widget.settings.hyphenation
            ? 'auto !important'
            : 'none !important',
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
    if (widget.localFilePath != oldWidget.localFilePath ||
        (widget.localFilePath == null &&
            !identical(widget.fileBytes, oldWidget.fileBytes))) {
      _source = _bookSource();
      _retry();
      return;
    }
    if (widget.settings.customFontFamily !=
        oldWidget.settings.customFontFamily) {
      unawaited(_loadCustomFont());
    }
    if (_isEpubLoaded &&
        (widget.settings.fontSize != oldWidget.settings.fontSize ||
            widget.settings.themeMode != oldWidget.settings.themeMode ||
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
      if (widget.settings.pageLayout == oldWidget.settings.pageLayout)
        unawaited(_applyReaderStyle());
    }
    if (_isEpubLoaded &&
        widget.settings.pageLayout != oldWidget.settings.pageLayout) {
      // Rebuild the rendition so its scroll manager and snap settings match.
      _retry(resumeCfi: _currentCfi);
      return;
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
    final widgetResume = !_ignoreSavedPosition &&
            _layoutResumeCfi == null &&
            widget.initialPosition?.locationType == 'EPUB_WIDGET_ANCHOR'
        ? widget.initialPosition
        : null;
    if (!_isEpubLoaded && widgetResume != null) {
      _restoringWidgetPosition = true;
      if (widgetResume.spineIndex == null &&
          widgetResume.progressPercentage > 0) {
        _pendingWidgetProgress = widgetResume.progressPercentage;
      }
    }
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

    return GestureDetector(
      key: const Key('epub-reader-gesture'),
      behavior: HitTestBehavior.translucent,
      // The embedded document owns double taps to preserve text selection.
      child: Stack(
        fit: StackFit.expand,
        children: [
          EpubViewer(
            key: ValueKey(attempt),
            epubController: _controller,
            epubSource: _source,
            initialCfi:
                _ignoreSavedPosition ? null : _layoutResumeCfi ?? _savedCfi,
            useLocalServer: attempt.isEven,

            displaySettings: EpubDisplaySettings(
              fontSize: widget.settings.fontSize.round(),
              flow: flow,
              manager: EpubManager.continuous,
              spread: _spreadFor(MediaQuery.orientationOf(context)),

              // Snap must not disable vertical scrolling.
              snap: flow == EpubFlow.paginated,

              // On Android the plugin installs a touchmove handler that cancels
              // native scrolling unless this flag is set. Snap stays disabled
              // in scroll mode, so no snap animation is installed there.
              useSnapAnimationAndroid: flow == EpubFlow.scrolled,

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
              unawaited(_installPageGestures().then((_) async {
                if (widgetResume != null && mounted && attempt == _attempt) {
                  await restoreWidgetPosition(widgetResume);
                } else if (mounted && attempt == _attempt && _locationsReady) {
                  try {
                    final location = await _controller.getCurrentLocation();
                    if (mounted && attempt == _attempt)
                      await _emitPosition(location);
                  } catch (_) {
                    // The next location event will retry after layout settles.
                  }
                }
              }));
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

            onLocationLoaded: () {
              if (attempt == _attempt) unawaited(_onLocationsLoaded());
            },

            // ---------------------------------------------------
            // PAGE NAVIGATION / PROGRESS
            // ---------------------------------------------------

            onRelocated: (location) {
              if (attempt == _attempt) _emitPosition(location);
            },

            // ---------------------------------------------------
            // TEXT SELECTION
            // ---------------------------------------------------

            // Mobile platforms need native selection handles and action mode to
            // establish a range before the reader can receive its EPUB CFI.
            suppressNativeContextMenu: kIsWeb ||
                (defaultTargetPlatform != TargetPlatform.android &&
                    defaultTargetPlatform != TargetPlatform.iOS),

            selectionContextMenu: !kIsWeb &&
                    (defaultTargetPlatform == TargetPlatform.android ||
                        defaultTargetPlatform == TargetPlatform.iOS)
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
            clearSelectionOnPageChange: flow == EpubFlow.paginated,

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
      ),
    );
  }
}
