import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/widgets/clay_components.dart';
import '../../../../shared/models/book.dart';
import '../../application/cover_palette_service.dart';
import 'spine_artwork.dart';

final spineAspectRatioProvider = FutureProvider.autoDispose.family<double?, String>((ref, id) async {
  final bytes = await ref.watch(spineArtworkProvider(id).future);
  if (bytes == null || bytes.isEmpty) return null;
  final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
  try {
    final descriptor = await ui.ImageDescriptor.encoded(buffer);
    try {
      return descriptor.width / descriptor.height;
    } finally {
      descriptor.dispose();
    }
  } finally {
    buffer.dispose();
  }
});

class BookshelfBookSpine extends ConsumerWidget {
  final Book book;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final double height;
  final double width;
  final bool isSelected;

  const BookshelfBookSpine({
    super.key,
    required this.book,
    required this.onTap,
    this.onLongPress,
    this.height = 150,
    this.width = 36,
    this.isSelected = false,
  });

  static int editionSeed(Book book) => book.id.codeUnits
      .fold(0, (seed, code) => (seed * 31 + code) & 0x7fffffff);

  /// Width scales from page count (thin novella ~22px to epic ~46px) with
  /// deterministic seed fallback when page count is unavailable.
  static double widthFor(Book book) {
    if (book.pages > 0) {
      final clamped = book.pages.clamp(80, 950);
      return 22.0 + ((clamped - 80) / 870.0) * 24.0;
    }
    return 26 + (editionSeed(book) % 5) * 4.0;
  }

  /// Height varies gently across volumes using edition seed and page count.
  static double heightFactorFor(Book book) {
    final seedBump = (editionSeed(book) ~/ 5 % 5) * 0.035;
    final pageBump = book.pages > 0
        ? ((book.pages.clamp(120, 720) - 120) / 600.0) * 0.05
        : 0.0;
    return (0.83 + seedBump + pageBump).clamp(0.82, 1.03);
  }

  static _GenreBandStyle _bandStyleFor(String genre) {
    final g = genre.toLowerCase();
    if (g.contains('fantasy') || g.contains('magic') || g.contains('fae')) {
      return const _GenreBandStyle(Color(0xFFE7C26B), _BandPattern.diamond);
    }
    if (g.contains('romance') || g.contains('love')) {
      return const _GenreBandStyle(Color(0xFFF4B6C2), _BandPattern.doubleRule);
    }
    if (g.contains('sci') || g.contains('cyber') || g.contains('space')) {
      return const _GenreBandStyle(Color(0xFF9DD9F3), _BandPattern.twinTech);
    }
    if (g.contains('mystery') || g.contains('thriller') || g.contains('dark')) {
      return const _GenreBandStyle(Color(0xFFD77A78), _BandPattern.solidBand);
    }
    return const _GenreBandStyle(Color(0xFFE6C88A), _BandPattern.classicRule);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final saved = ref.watch(spineArtworkProvider(book.id));
    final art = saved.valueOrNull;
    final colors = (art == null && !saved.isLoading
            ? ref.watch(coverPaletteProvider(book)).valueOrNull
            : null) ??
        CoverPaletteService.syncPaletteFor(book);
    final baseColor = colors[0];
    final highlightColor = colors.length > 1 ? colors[1] : baseColor;
    final shadowColor = colors.length > 2 ? colors[2] : baseColor;

    final sourceKind = ref.watch(spineSourceProvider(book.id)).valueOrNull ??
        (art != null ? 'user_upload' : 'designed_fallback');
    final radius = BorderRadius.circular(5);

    final isDark =
        ThemeData.estimateBrightnessForColor(baseColor) == Brightness.dark;
    final titleColor = isDark ? Colors.white : ClayColors.blackberrySlate;
    final bandStyle = _bandStyleFor(book.genre);

    Widget buildBand({required bool top}) {
      final accent = bandStyle.color.withValues(alpha: isDark ? 0.85 : 0.9);
      return switch (bandStyle.pattern) {
        _BandPattern.diamond => Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(height: 1.4, color: accent),
                const SizedBox(height: 2),
                Transform.rotate(
                  angle: 0.785398,
                  child: Container(width: 5, height: 5, color: accent),
                ),
              ],
            ),
          ),
        _BandPattern.doubleRule => Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(height: 1.5, color: accent),
                const SizedBox(height: 2),
                Container(height: 1, color: accent.withValues(alpha: 0.7)),
              ],
            ),
          ),
        _BandPattern.twinTech => Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(height: 2, color: accent),
                const SizedBox(height: 1.5),
                Container(
                  height: 1.2,
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  color: accent,
                ),
              ],
            ),
          ),
        _BandPattern.solidBand => Container(
            height: top ? 5 : 3.5,
            margin: const EdgeInsets.symmetric(horizontal: 2),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.85),
              borderRadius: BorderRadius.circular(1.5),
            ),
          ),
        _BandPattern.classicRule => Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Divider(
              color: titleColor.withValues(alpha: .65),
              thickness: 1.2,
              height: 2,
            ),
          ),
      };
    }

    Widget generatedSpine() {
      final authorSurname = book.author.trim().isEmpty
          ? ''
          : book.author.trim().split(RegExp(r'\s+')).last;
      return Stack(
        fit: StackFit.expand,
        children: [
          Positioned(top: 7, left: 0, right: 0, child: buildBand(top: true)),
          Positioned.fill(
            top: 17,
            bottom: width >= 30 ? 34 : 23,
            left: 2,
            right: 2,
            child: Center(
              child: RotatedBox(
                quarterTurns: 1,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    book.title,
                    maxLines: width >= 34 ? 2 : 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: 'Nunito',
                      fontWeight: FontWeight.w800,
                      fontSize: width < 26 ? 10 : 12,
                      height: 1.05,
                      color: titleColor,
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (width >= 30 && authorSurname.isNotEmpty)
            Positioned(
              left: 3,
              right: 3,
              bottom: 20,
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    authorSurname.toUpperCase(),
                    maxLines: 1,
                    style: TextStyle(
                      fontFamily: 'Nunito',
                      fontWeight: FontWeight.w700,
                      fontSize: 7.5,
                      letterSpacing: 0.6,
                      color: titleColor.withValues(alpha: 0.84),
                    ),
                  ),
                ),
              ),
            ),
          Positioned(
              bottom: 10,
              left: 0,
              right: 0,
              child: Icon(Icons.auto_awesome,
                  size: 9,
                  color: highlightColor.computeLuminance() > .6 && !isDark
                      ? shadowColor
                      : highlightColor)),
          Positioned(
              bottom: 6, left: 0, right: 0, child: buildBand(top: false)),
        ],
      );
    }

    final sourceTag = switch (sourceKind) {
      'user_upload' => 'Uploaded spine',
      'shared_catalogue' => 'Shared edition spine',
      'auto_discovered' => 'Discovered spine',
      _ => 'Designed spine fallback',
    };

    return Semantics(
      button: true,
      label: '${book.title} ($sourceTag)',
      child: Tooltip(
        triggerMode: TooltipTriggerMode.manual,
        message: book.author.isEmpty
            ? '${book.title} · $sourceTag'
            : '${book.title} by ${book.author} · $sourceTag',
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          width: width,
          height: height,
          decoration: BoxDecoration(
            borderRadius: radius,
            gradient: LinearGradient(
              colors: [highlightColor, baseColor, shadowColor],
              stops: const [0, .38, 1],
            ),
            boxShadow: [
              BoxShadow(
                color: shadowColor.withValues(alpha: .42),
                offset: const Offset(2, 2),
                blurRadius: 5,
              ),
            ],
          ),
          child: Material(
            type: MaterialType.transparency,
            borderRadius: radius,
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              onLongPress: onLongPress,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (art != null)
                    Image.memory(
                      art,
                      fit: BoxFit.contain,
                      gaplessPlayback: false,
                      errorBuilder: (_, __, ___) => generatedSpine(),
                    )
                  else
                    generatedSpine(),
                  // Thin spine edge highlight + cylindrical curve shading
                  IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: radius,
                        border: Border.all(
                          color: isSelected
                              ? ClayColors.buttercup
                              : Colors.white.withValues(alpha: .38),
                          width: isSelected ? 2 : 1,
                        ),
                        gradient: LinearGradient(
                          colors: [
                            Colors.white.withValues(alpha: .24),
                            Colors.transparent,
                            Colors.black.withValues(alpha: .20),
                          ],
                          stops: const [0, .2, 1],
                        ),
                      ),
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

enum _BandPattern { diamond, doubleRule, twinTech, solidBand, classicRule }

class _GenreBandStyle {
  final Color color;
  final _BandPattern pattern;
  const _GenreBandStyle(this.color, this.pattern);
}
