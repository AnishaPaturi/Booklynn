import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../../core/widgets/clay_components.dart';
import '../../data/models/reader_settings.dart';

class ReaderBottomBar extends StatefulWidget {
  final int? currentPage;
  final int? totalPages;
  final String? pageLabel;
  final double progressPercentage;
  final ReaderPageIndicator? indicator;
  final ValueChanged<double>? onSeek;
  final ValueChanged<int>? onPageSelected;
  final ValueChanged<int>? onPagePreview;
  final VoidCallback? onShowThumbnails;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;
  final VoidCallback? onChooseOrientation;

  const ReaderBottomBar({
    super.key,
    this.currentPage,
    this.totalPages,
    this.pageLabel,
    required this.progressPercentage,
    this.indicator,
    this.onSeek,
    this.onPageSelected,
    this.onPagePreview,
    this.onShowThumbnails,
    this.onPrevious,
    this.onNext,
    this.onChooseOrientation,
  });

  @override
  State<ReaderBottomBar> createState() => _ReaderBottomBarState();
}

class _ReaderBottomBarState extends State<ReaderBottomBar> {
  int? _previewPage;
  double? _previewProgress;

  @override
  Widget build(BuildContext context) {
    final hasPages = widget.currentPage != null &&
        widget.totalPages != null &&
        widget.totalPages! > 0;
    final safeTotal = hasPages ? widget.totalPages! : 1;
    final activePage =
        (_previewPage ?? widget.currentPage ?? 1).clamp(1, safeTotal);

    final double displayProgress;
    if (_previewPage != null && hasPages) {
      displayProgress =
          (safeTotal == 1 ? 100.0 : (_previewPage! / safeTotal * 100))
              .clamp(0.0, 100.0);
    } else if (_previewProgress != null) {
      displayProgress = _previewProgress!.clamp(0.0, 100.0);
    } else {
      displayProgress = widget.progressPercentage.clamp(0.0, 100.0);
    }

    if (widget.indicator == ReaderPageIndicator.disabled) {
      return const SizedBox.shrink();
    }

    if (widget.indicator == ReaderPageIndicator.line) {
      return SafeArea(
        top: false,
        child: LinearProgressIndicator(
          value: (displayProgress / 100.0).clamp(0.0, 1.0),
          minHeight: 4,
          backgroundColor: const Color(0xFFDDD2F5),
          color: ClayColors.royalLilac,
        ),
      );
    }

    final showPageLabel = widget.indicator == null ||
        widget.indicator == ReaderPageIndicator.pageNumber;
    final showPercentLabel = widget.indicator == null ||
        widget.indicator == ReaderPageIndicator.percentage ||
        widget.indicator == ReaderPageIndicator.pageNumber;

    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFFFAF8FF),
            Color(0xFFEDE6FA),
          ],
        ),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        border: Border(
          top: BorderSide(
            color: Colors.white.withValues(alpha: 0.9),
            width: 1.2,
          ),
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF6B599C).withValues(alpha: 0.16),
            blurRadius: 18,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Center(
          heightFactor: 1.0,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      if (widget.onShowThumbnails != null) ...[
                        _ClayNavCircleButton(
                          icon: Icons.grid_view_rounded,
                          tooltip: 'Page thumbnails',
                          onTap: widget.onShowThumbnails!,
                        ),
                        const SizedBox(width: 8),
                      ],
                      if (widget.onPrevious != null) ...[
                        _ClayNavCircleButton(
                          icon: Icons.chevron_left_rounded,
                          tooltip: 'Previous',
                          onTap: widget.onPrevious!,
                        ),
                        const SizedBox(width: 6),
                      ],
                      Expanded(
                        child: SliderTheme(
                          data: SliderTheme.of(context).copyWith(
                            trackHeight: 11,
                            trackShape: const _ClaySliderTrackShape(),
                            thumbShape: const _ClaySliderThumbShape(
                              thumbRadius: 12,
                            ),
                            overlayShape: const RoundSliderOverlayShape(
                              overlayRadius: 18,
                            ),
                            overlayColor:
                                const Color(0xFF7B61FF).withValues(alpha: 0.14),
                            activeTrackColor: const Color(0xFF785FF0),
                            inactiveTrackColor: const Color(0xFFDED4F4),
                            thumbColor: const Color(0xFF745AE8),
                          ),
                          child: hasPages
                              ? Slider(
                                  value: activePage.toDouble(),
                                  min: 1.0,
                                  max: safeTotal.toDouble(),
                                  divisions: (safeTotal > 1 && safeTotal <= 500)
                                      ? (safeTotal - 1)
                                      : null,
                                  onChanged: (value) {
                                    final page =
                                        value.round().clamp(1, safeTotal);
                                    setState(() {
                                      _previewPage = page;
                                    });
                                    widget.onPagePreview?.call(page);
                                    widget.onSeek?.call((page / safeTotal * 100)
                                        .clamp(0.0, 100.0));
                                  },
                                  onChangeEnd: (value) {
                                    final page =
                                        value.round().clamp(1, safeTotal);
                                    setState(() {
                                      _previewPage = null;
                                    });
                                    widget.onPageSelected?.call(page);
                                  },
                                )
                              : Slider(
                                  value: displayProgress,
                                  min: 0,
                                  max: 100,
                                  onChanged: (value) {
                                    setState(() {
                                      _previewProgress = value;
                                    });
                                  },
                                  onChangeEnd: (value) {
                                    setState(() {
                                      _previewProgress = null;
                                    });
                                    widget.onSeek?.call(value);
                                  },
                                ),
                        ),
                      ),
                      if (widget.onNext != null) ...[
                        const SizedBox(width: 6),
                        _ClayNavCircleButton(
                          icon: Icons.chevron_right_rounded,
                          tooltip: 'Next',
                          onTap: widget.onNext!,
                        ),
                      ],
                      if (widget.onChooseOrientation != null) ...[
                        const SizedBox(width: 8),
                        _ClayNavCircleButton(
                          icon: Icons.screen_rotation_rounded,
                          tooltip: 'Screen orientation',
                          onTap: widget.onChooseOrientation!,
                        ),
                      ],
                    ],
                  ),
                  if (showPageLabel || showPercentLabel)
                    Padding(
                      padding: const EdgeInsets.only(top: 4, left: 4, right: 2),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          if (showPageLabel)
                            Text(
                              widget.pageLabel ??
                                  (hasPages
                                      ? 'Page $activePage of $safeTotal'
                                      : 'Progress'),
                              style: GoogleFonts.inter(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: ClayColors.textMuted,
                              ),
                            )
                          else
                            const SizedBox.shrink(),
                          if (showPercentLabel)
                            Text(
                              '${displayProgress.toStringAsFixed(1)}%',
                              style: GoogleFonts.inter(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: const Color(0xFF2D2148),
                              ),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ClayNavCircleButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  const _ClayNavCircleButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.transparent,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xFFF6F2FD),
                  Color(0xFFE0D5F4),
                ],
              ),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.85),
                width: 1.0,
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF7B67AB).withValues(alpha: 0.25),
                  blurRadius: 7,
                  offset: const Offset(0, 3),
                ),
                BoxShadow(
                  color: Colors.white.withValues(alpha: 0.9),
                  blurRadius: 3,
                  offset: const Offset(-1, -1),
                ),
              ],
            ),
            child: Center(
              child: Icon(
                icon,
                size: 22,
                color: const Color(0xFF2D2148),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ClaySliderTrackShape extends RoundedRectSliderTrackShape {
  const _ClaySliderTrackShape();

  @override
  Rect getPreferredRect({
    required RenderBox parentBox,
    Offset offset = Offset.zero,
    required SliderThemeData sliderTheme,
    bool isEnabled = false,
    bool isDiscrete = false,
  }) {
    final trackHeight = sliderTheme.trackHeight ?? 11.0;
    final trackLeft = offset.dx + 12.0;
    final trackTop = offset.dy + (parentBox.size.height - trackHeight) / 2;
    final trackWidth =
        (parentBox.size.width - 24.0).clamp(0.0, double.infinity);
    return Rect.fromLTWH(trackLeft, trackTop, trackWidth, trackHeight);
  }

  @override
  void paint(
    PaintingContext context,
    Offset offset, {
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required Animation<double> enableAnimation,
    required TextDirection textDirection,
    required Offset thumbCenter,
    Offset? secondaryOffset,
    bool isDiscrete = false,
    bool isEnabled = false,
    double additionalActiveTrackHeight = 0,
  }) {
    final trackRect = getPreferredRect(
      parentBox: parentBox,
      offset: offset,
      sliderTheme: sliderTheme,
      isEnabled: isEnabled,
      isDiscrete: isDiscrete,
    );
    if (trackRect.width <= 0 || trackRect.height <= 0) return;

    final canvas = context.canvas;
    final radius = Radius.circular(trackRect.height / 2);
    final fullRRect = RRect.fromRectAndRadius(trackRect, radius);

    // Soft drop shadow beneath the pill track
    canvas.drawRRect(
      fullRRect.shift(const Offset(0, 2)),
      Paint()
        ..color = const Color(0xFF7B67AB).withValues(alpha: 0.18)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
    );

    // Inactive track pill
    canvas.drawRRect(
      fullRRect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFFD5CAE9),
            Color(0xFFE7DFFA),
          ],
        ).createShader(trackRect),
    );

    // Active filled track pill
    final activeRight = thumbCenter.dx.clamp(trackRect.left, trackRect.right);
    if (activeRight > trackRect.left) {
      final activeRect = Rect.fromLTRB(
        trackRect.left,
        trackRect.top,
        activeRight,
        trackRect.bottom,
      );
      final activeRRect = RRect.fromRectAndRadius(activeRect, radius);
      canvas.drawRRect(
        activeRRect,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color(0xFF8C74F8),
              Color(0xFF6B52DE),
            ],
          ).createShader(activeRect),
      );
    }
  }
}

class _ClaySliderThumbShape extends SliderComponentShape {
  final double thumbRadius;

  const _ClaySliderThumbShape({this.thumbRadius = 12});

  @override
  Size getPreferredSize(bool isEnabled, bool isDiscrete) =>
      Size.fromRadius(thumbRadius);

  @override
  void paint(
    PaintingContext context,
    Offset center, {
    required Animation<double> activationAnimation,
    required Animation<double> enableAnimation,
    required bool isDiscrete,
    required TextPainter labelPainter,
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required TextDirection textDirection,
    required double value,
    required double textScaleFactor,
    required Size sizeWithOverflow,
  }) {
    final canvas = context.canvas;

    // Drop shadow
    canvas.drawCircle(
      center.translate(0, 3),
      thumbRadius,
      Paint()
        ..color = const Color(0xFF5D43D0).withValues(alpha: 0.35)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
    );

    // 3D glossy purple orb gradient
    final rect = Rect.fromCircle(center: center, radius: thumbRadius);
    canvas.drawCircle(
      center,
      thumbRadius,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-0.35, -0.4),
          radius: 0.9,
          colors: [
            Color(0xFF9B86FC),
            Color(0xFF7257E6),
            Color(0xFF5940C7),
          ],
          stops: [0.0, 0.6, 1.0],
        ).createShader(rect),
    );

    // Subtle specular rim
    canvas.drawCircle(
      center,
      thumbRadius - 0.6,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0
        ..color = Colors.white.withValues(alpha: 0.35),
    );
  }
}
