import 'dart:typed_data';
import 'dart:convert';
import 'package:archive/archive.dart';
import 'package:xml/xml.dart';
import '../../data/models/reader_chapter.dart';
import '../../../text_to_speech/data/services/narration_import_service.dart';
import 'package:docx_viewer/docx_viewer.dart';
import 'package:flutter/material.dart';
import '../../data/models/reader_position.dart';
import '../../data/models/reader_settings.dart';
import '../../data/services/system_font_service.dart';

class DocxReaderView extends StatefulWidget {
  final Uint8List fileBytes;
  final bool plainText;
  final ValueChanged<List<ReaderChapter>>? onChaptersLoaded;
  final ReaderPosition? initialPosition;
  final ReaderSettings settings;
  final void Function(ReaderPosition position) onPositionChanged;
  final VoidCallback? onToggleTheme;
  final VoidCallback? onPageTap;
  final VoidCallback? onBookmarkCorner;

  const DocxReaderView({
    super.key,
    required this.fileBytes,
    this.plainText = false,
    this.onChaptersLoaded,
    this.initialPosition,
    required this.settings,
    required this.onPositionChanged,
    this.onToggleTheme,
    this.onPageTap,
    this.onBookmarkCorner,
  });

  @override
  DocxReaderViewState createState() => DocxReaderViewState();
}

class DocxReaderViewState extends State<DocxReaderView> {
  final ScrollController _scrollController = ScrollController();
  late final String _text = _readPlainText();

  String _readPlainText() {
    try {
      return NarrationImportService.plainText(widget.fileBytes);
    } on FormatException {
      return 'Could not open this text file. Use UTF-8 or UTF-16 with a byte order mark.';
    }
  }

  List<({String? heading, String text, int level})> _wordSections = [];
  final _headingKeys = <GlobalKey>[];

  void _loadWordOutline() {
    if (widget.plainText) return;
    try {
      final archive = ZipDecoder().decodeBytes(widget.fileBytes);
      XmlDocument? read(String path) {
        final file = archive.findFile(path);
        if (file == null || file.size > 12 * 1024 * 1024) return null;
        return XmlDocument.parse(utf8.decode(file.content));
      }

      XmlElement? child(XmlElement? node, String name) => node?.childElements
          .where((item) => item.name.local == name)
          .firstOrNull;
      String? attribute(XmlElement? node, String name) => node?.attributes
          .where((item) => item.name.local == name)
          .firstOrNull
          ?.value;
      int? levelFromId(String? value) {
        final match = RegExp(r'^heading\s*([1-9])$', caseSensitive: false)
            .firstMatch(value ?? '');
        return match == null ? null : int.parse(match.group(1)!);
      }

      final document = read('word/document.xml');
      final styles = read('word/styles.xml');
      final levels = <String, int>{};
      for (final style
          in styles?.rootElement.childElements ?? const <XmlElement>[]) {
        final id = attribute(style, 'styleId');
        final outline = int.tryParse(
            attribute(child(child(style, 'pPr'), 'outlineLvl'), 'val') ?? '');
        final level = outline != null && outline >= 0 && outline < 9
            ? outline + 1
            : levelFromId(attribute(child(style, 'name'), 'val')) ??
                levelFromId(id);
        if (id != null && level != null) levels[id] = level;
      }

      final sections = <({String? heading, String text, int level})>[];
      String? heading;
      var depth = 0;
      var body = <String>[];
      void flush() {
        if (heading != null || body.isNotEmpty) {
          sections
              .add((heading: heading, text: body.join('\n\n'), level: depth));
        }
        body = [];
      }

      for (final paragraph in document?.descendants.whereType<XmlElement>() ??
          const <XmlElement>[]) {
        if (paragraph.name.local != 'p') continue;
        final text = paragraph.descendants
            .whereType<XmlElement>()
            .where((node) => const {'t', 'tab', 'br'}.contains(node.name.local))
            .map((node) => node.name.local == 'tab'
                ? '\t'
                : node.name.local == 'br'
                    ? '\n'
                    : node.innerText)
            .join()
            .trim();
        if (text.isEmpty) continue;
        final props = child(paragraph, 'pPr');
        final id = attribute(child(props, 'pStyle'), 'val');
        final outline =
            int.tryParse(attribute(child(props, 'outlineLvl'), 'val') ?? '');
        final level = outline != null && outline >= 0 && outline < 9
            ? outline + 1
            : levels[id] ?? levelFromId(id);
        if (level == null) {
          body.add(text);
          continue;
        }
        flush();
        heading = text;
        depth = level;
      }
      flush();
      if (!sections.any((section) => section.heading != null)) return;
      _wordSections = sections;
      _headingKeys.addAll(List.generate(sections.length, (_) => GlobalKey()));
    } catch (_) {
      // Let the existing Word reader handle files without a usable outline.
    }
  }

  void goToChapter(String href) {
    const prefix = 'word-heading:';
    if (!href.startsWith(prefix)) return;
    final index = int.tryParse(href.substring(prefix.length));
    if (index == null || index < 0 || index >= _headingKeys.length) return;
    final target = _headingKeys[index].currentContext;
    if (target != null) Scrollable.ensureVisible(target);
  }

  String get sampleText =>
      _text.length > 2000 ? _text.substring(0, 2000) : _text;

  void toProgressPercentage(double percentage) {
    if (!_scrollController.hasClients) return;
    final max = _scrollController.position.maxScrollExtent;
    final target =
        ((percentage.clamp(0.0, 100.0) / 100.0) * max).clamp(0.0, max);
    _scrollController.jumpTo(target);
  }

  void pageStep({required bool forward}) {
    if (!_scrollController.hasClients) return;
    final viewport = _scrollController.position.viewportDimension * 0.85;
    final target = (_scrollController.offset + (forward ? viewport : -viewport))
        .clamp(0.0, _scrollController.position.maxScrollExtent);
    if (widget.settings.flipAnimation) {
      _scrollController.animateTo(
        target,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    } else {
      _scrollController.jumpTo(target);
    }
  }

  Widget _outlinedWordDocument(BuildContext context) {
    final effectiveAlign = widget.settings.originalAlignment
        ? TextAlign.start
        : widget.settings.textAlign;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, section) in _wordSections.indexed) ...[
          if (section.heading case final heading?)
            Padding(
              key: _headingKeys[index],
              padding: const EdgeInsets.only(top: 12, bottom: 8),
              child: Semantics(
                header: true,
                child: SelectableText(
                  heading,
                  style: TextStyle(
                      fontSize: widget.settings.fontSize +
                          (section.level <= 2 ? 5 : 2),
                      fontWeight: FontWeight.bold),
                ),
              ),
            ),
          if (section.text.isNotEmpty)
            Padding(
              padding:
                  EdgeInsets.only(bottom: widget.settings.paragraphSpacing),
              child: SelectableText(
                widget.settings.paragraphIndent > 0
                    ? '    ${section.text}'
                    : section.text,
                textAlign: effectiveAlign,
              ),
            ),
        ],
      ],
    );
  }

  @override
  void initState() {
    super.initState();
    _loadWordOutline();
    _scrollController.addListener(_handleScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      widget.onChaptersLoaded?.call([
        for (final (index, section) in _wordSections.indexed)
          if (section.heading case final heading?)
            ReaderChapter(title: heading, href: 'word-heading:$index'),
      ]);
      final position = widget.initialPosition;
      if (position != null) jumpToPosition(position);
    });
  }

  void jumpToPosition(ReaderPosition position) {
    if (position.locationType != 'DOCX_ANCHOR' || !_scrollController.hasClients)
      return;
    final offset = double.tryParse(position.locationValue.split('=').last);
    if (offset == null || !offset.isFinite) return;
    _scrollController
        .jumpTo(offset.clamp(0, _scrollController.position.maxScrollExtent));
  }

  void _handleScroll() {
    if (!_scrollController.hasClients) return;
    final max = _scrollController.position.maxScrollExtent;
    final current = _scrollController.offset;
    final progress = max > 0 ? ((current / max) * 100).clamp(0.0, 100.0) : 0.0;

    widget.onPositionChanged(
      ReaderPosition(
        locationType: 'DOCX_ANCHOR',
        locationValue: 'offset=${current.round()}',
        progressPercentage: progress,
      ),
    );
  }

  @override
  void dispose() {
    _scrollController.removeListener(_handleScroll);
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final effectiveDirection = switch (widget.settings.writingSystem) {
      ReaderWritingSystem.rtl => TextDirection.rtl,
      ReaderWritingSystem.ltr => TextDirection.ltr,
      _ => Directionality.of(context),
    };

    final resolvedStyle = SystemFontService.resolveFontStyle(
          widget.settings.effectiveFlutterFontFamily,
          color: widget.settings.themeMode.textColor,
          fontSize: widget.settings.fontSize,
          height: widget.settings.lineSpacing,
          fontWeight: widget.settings.effectiveFontWeight,
        ) ??
        TextStyle(
          color: widget.settings.themeMode.textColor,
          fontSize: widget.settings.fontSize,
          height: widget.settings.lineSpacing,
          fontFamily: widget.settings.effectiveFlutterFontFamily,
          fontWeight: widget.settings.effectiveFontWeight,
        );

    final effectiveAlign = widget.settings.originalAlignment
        ? TextAlign.start
        : widget.settings.textAlign;

    return Directionality(
      textDirection: effectiveDirection,
      child: LayoutBuilder(
        builder: (context, constraints) => GestureDetector(
          key: const Key('docx-reader-gesture'),
          behavior: HitTestBehavior.translucent,
          onDoubleTap: widget.onToggleTheme,
          onTapUp: (details) {
            final local = details.localPosition;
            final corner = local.dy >= 0 &&
                local.dy < 48 &&
                local.dx > constraints.maxWidth - 48;
            if (corner) {
              widget.onBookmarkCorner?.call();
              return;
            }
            final scheme = widget.settings.activeTouchScheme;
            switch (scheme) {
              case ReaderTouchFlipScheme.scheme1:
                pageStep(forward: local.dx >= constraints.maxWidth * 0.5);
              case ReaderTouchFlipScheme.scheme2:
                pageStep(forward: local.dy >= constraints.maxHeight * 0.5);
              case ReaderTouchFlipScheme.scheme3:
                pageStep(forward: true);
              case ReaderTouchFlipScheme.disabled:
                widget.onPageTap?.call();
            }
          },
          child: Container(
            width: double.infinity,
            height: double.infinity,
            decoration: BoxDecoration(
              color: widget.settings.themeMode.backgroundColor,
              gradient: widget.settings.themeMode == ReaderThemeMode.twilight
                  ? const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Color(0xFF2B1D42),
                        Color(0xFF211534),
                      ],
                    )
                  : null,
            ),
            padding: EdgeInsets.symmetric(
              horizontal: widget.settings.effectiveHorizontalPadding,
              vertical: 24,
            ),
            child: SingleChildScrollView(
              controller: _scrollController,
              child: DefaultTextStyle(
                style: resolvedStyle,
                child: widget.plainText
                    ? SelectableText(
                        widget.settings.paragraphIndent > 0
                            ? _text.replaceAll('\n', '\n    ')
                            : _text,
                        textAlign: effectiveAlign,
                      )
                    : _wordSections.isNotEmpty
                        ? _outlinedWordDocument(context)
                        : DocxView(
                            bytes: widget.fileBytes,
                            fontSize: widget.settings.fontSize.round(),
                          ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
