import 'dart:typed_data';
import 'package:docx_viewer/docx_viewer.dart';
import 'package:flutter/material.dart';
import '../../data/models/reader_position.dart';
import '../../data/models/reader_settings.dart';

class DocxReaderView extends StatefulWidget {
  final Uint8List fileBytes;
  final ReaderPosition? initialPosition;
  final ReaderSettings settings;
  final void Function(ReaderPosition position) onPositionChanged;

  const DocxReaderView({
    super.key,
    required this.fileBytes,
    this.initialPosition,
    required this.settings,
    required this.onPositionChanged,
  });

  @override
  DocxReaderViewState createState() => DocxReaderViewState();
}

class DocxReaderViewState extends State<DocxReaderView> {
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_handleScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) {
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

    return Directionality(
      textDirection: effectiveDirection,
      child: Container(
        color: widget.settings.themeMode.backgroundColor,
        padding: EdgeInsets.symmetric(
          horizontal: widget.settings.margin.horizontalPadding,
          vertical: 24,
        ),
        child: SingleChildScrollView(
          controller: _scrollController,
          child: DefaultTextStyle(
            style: TextStyle(
              color: widget.settings.themeMode.textColor,
              fontSize: widget.settings.fontSize,
              height: widget.settings.lineSpacing,
              fontFamily: widget.settings.customFontFamily,
              fontWeight:
                  widget.settings.bold ? FontWeight.bold : FontWeight.normal,
            ),
            child: DocxView(
              bytes: widget.fileBytes,
              fontSize: widget.settings.fontSize.round(),
            ),
          ),
        ),
      ),
    );
  }
}
