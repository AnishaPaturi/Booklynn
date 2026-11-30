import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../../core/widgets/clay_components.dart';

enum ReadAlongPreset {
  standard('Standard', 16, 1.6, 0, false),
  spaced('Spaced text', 19, 1.95, .55, false),
  largeContrast('Large text and high contrast', 26, 1.75, .25, true);

  const ReadAlongPreset(
      this.label, this.size, this.height, this.spacing, this.highContrast);
  final String label;
  final double size;
  final double height;
  final double spacing;
  final bool highContrast;
}

class TtsTextDisplay extends StatefulWidget {
  final String text;
  final String? spokenWord;
  final int? spokenStart;
  final int? spokenEnd;
  final int currentChunk;
  final int totalChunks;
  final int currentChapter;
  final bool showPageNumber;
  final ReadAlongPreset preset;
  final bool followSpeech;

  const TtsTextDisplay({
    super.key,
    required this.text,
    this.spokenWord,
    this.spokenStart,
    this.spokenEnd,
    required this.currentChunk,
    required this.totalChunks,
    required this.currentChapter,
    this.showPageNumber = false,
    this.preset = ReadAlongPreset.standard,
    this.followSpeech = true,
  });

  @override
  State<TtsTextDisplay> createState() => _TtsTextDisplayState();
}

class _TtsTextDisplayState extends State<TtsTextDisplay> {
  final _textKey = GlobalKey();

  String get text => widget.text;

  @override
  void didUpdateWidget(covariant TtsTextDisplay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.followSpeech) return;
    if (widget.preset == oldWidget.preset &&
        widget.followSpeech == oldWidget.followSpeech &&
        widget.spokenStart == oldWidget.spokenStart &&
        widget.spokenEnd == oldWidget.spokenEnd &&
        widget.text == oldWidget.text) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !widget.followSpeech) return;
      final context = _textKey.currentContext;
      final start = widget.spokenStart;
      final end = widget.spokenEnd;
      if (context == null ||
          start == null ||
          end == null ||
          start < 0 ||
          end <= start ||
          end > text.length) return;

      final paragraph = context.findRenderObject();
      final scroll = Scrollable.maybeOf(context)?.position;
      if (paragraph is! RenderParagraph ||
          scroll == null ||
          !scroll.hasContentDimensions ||
          scroll.isScrollingNotifier.value) return;

      final boxes = paragraph.getBoxesForSelection(
        TextSelection(baseOffset: start, extentOffset: end),
      );
      final viewport = RenderAbstractViewport.maybeOf(paragraph);
      if (boxes.isEmpty || viewport == null) return;
      final word = boxes.first.toRect();
      final top = viewport.getOffsetToReveal(paragraph, 0, rect: word).offset;
      final bottom =
          viewport.getOffsetToReveal(paragraph, 1, rect: word).offset;
      if (top < scroll.pixels + 24 || bottom > scroll.pixels - 24) {
        final target = viewport
            .getOffsetToReveal(paragraph, .35, rect: word)
            .offset
            .clamp(scroll.minScrollExtent, scroll.maxScrollExtent);
        if ((target - scroll.pixels).abs() > 12) {
          if (MediaQuery.disableAnimationsOf(context)) {
            scroll.jumpTo(target);
            return;
          }
          scroll.animateTo(target,
              duration: const Duration(milliseconds: 160),
              curve: Curves.easeOut);
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return ClayCard(
      borderRadius: 20,
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFFFAF7FE),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFDDD2F5)),
                ),
                child: Text(
                  '${widget.showPageNumber ? 'Page' : 'Chapter'} ${widget.currentChapter}',
                  style: GoogleFonts.inter(
                    color: ClayColors.deepPurple,
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                  ),
                ),
              ),
              Text(
                widget.totalChunks > 0
                    ? 'Paragraph ${widget.currentChunk + 1} of ${widget.totalChunks}'
                    : 'Loading...',
                style: GoogleFonts.inter(
                  color: ClayColors.textMuted,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (text.isEmpty)
            Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 32),
                child: Text(
                  'No text available for this chapter',
                  style: GoogleFonts.inter(
                    color: ClayColors.textMuted,
                    fontSize: 14,
                  ),
                ),
              ),
            )
          else
            Container(
              width: double.infinity,
              color: widget.preset.highContrast ? Colors.white : null,
              padding:
                  widget.preset.highContrast ? const EdgeInsets.all(12) : null,
              child: _buildHighlightedText(context),
            ),
        ],
      ),
    );
  }

  Widget _buildHighlightedText(BuildContext context) {
    final style = GoogleFonts.inter(
      fontSize: widget.preset.size,
      height: widget.preset.height,
      letterSpacing: widget.preset.spacing,
      color: widget.preset.highContrast ? Colors.black : ClayColors.textDark,
    );
    final start = widget.spokenStart ?? -1;
    final end = widget.spokenEnd ?? -1;
    if (start < 0 || start >= end || end > text.length) {
      return Text(text, style: style);
    }

    final sentenceEndings =
        RegExp(r'[.!?]+(?=\s|$)|[\u3002\uFF01\uFF1F\u0964\u061F]|\n');
    var sentenceStart = 0;
    var sentenceEnd = text.length;
    for (final boundary in sentenceEndings.allMatches(text)) {
      if (boundary.end <= start) {
        sentenceStart = boundary.end;
      } else if (boundary.end >= end) {
        sentenceEnd = boundary.end;
        break;
      }
    }
    final highContrast = widget.preset.highContrast;
    final sentenceStyle = TextStyle(
        backgroundColor:
            highContrast ? const Color(0xFFFFF2BF) : const Color(0xFFF5EEFC));
    return Text.rich(
      TextSpan(
        style: style,
        children: [
          TextSpan(text: text.substring(0, sentenceStart)),
          TextSpan(
              text: text.substring(sentenceStart, start), style: sentenceStyle),
          TextSpan(
            text: text.substring(start, end),
            style: TextStyle(
              backgroundColor: highContrast
                  ? const Color(0xFFFFD34E)
                  : const Color(0xFFE8E0FB),
              color: highContrast ? Colors.black : ClayColors.deepPurple,
              fontWeight: FontWeight.bold,
              decoration: TextDecoration.underline,
            ),
          ),
          TextSpan(
              text: text.substring(end, sentenceEnd), style: sentenceStyle),
          TextSpan(text: text.substring(sentenceEnd)),
        ],
      ),
      key: _textKey,
    );
  }
}
