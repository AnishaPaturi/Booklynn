import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/widgets/clay_components.dart';
import '../../data/models/reader_settings.dart';

/// Outer lavender clay backdrop with floating 3D clay stars and spheres.
class BooklynnClayCanvas extends StatelessWidget {
  final Widget child;
  final bool showOrnaments;

  const BooklynnClayCanvas({
    super.key,
    required this.child,
    this.showOrnaments = true,
  });

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFFF3EEFC),
            Color(0xFFEDE5FA),
            Color(0xFFE7DDF8),
          ],
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (showOrnaments) const SafeArea(child: _FloatingClayOrnaments()),
          KeyedSubtree(
            key: const ValueKey('reader-canvas-content'),
            child: child,
          ),
        ],
      ),
    );
  }
}

/// Central white clay tablet card housing the reader header, title pill,
/// inset cream reading well, and page-turn footer.
class BooklynnReaderShell extends StatelessWidget {
  final Widget child;
  final bool fullScreen;
  final bool preserveChildOnModeChange;

  const BooklynnReaderShell({
    super.key,
    required this.child,
    required this.fullScreen,
    this.preserveChildOnModeChange = false,
  });

  @override
  Widget build(BuildContext context) {
    if (fullScreen && !preserveChildOnModeChange) return child;

    return SafeArea(
      left: !fullScreen,
      top: !fullScreen,
      right: !fullScreen,
      bottom: !fullScreen,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isTall = constraints.maxHeight >= 560;
          final outerPadding = isTall
              ? const EdgeInsets.fromLTRB(20, 42, 20, 40)
              : const EdgeInsets.fromLTRB(16, 12, 16, 14);
          return Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: fullScreen ? double.infinity : 740,
              ),
              child: Padding(
                padding: fullScreen ? EdgeInsets.zero : outerPadding,
                child: Container(
                  decoration: fullScreen ? const BoxDecoration() : BoxDecoration(
                    borderRadius: BorderRadius.circular(34),
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Color(0xFFFFFFFF),
                        Color(0xFFFAF8FF),
                        Color(0xFFF3EEFC),
                      ],
                      stops: [0.0, 0.55, 1.0],
                    ),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.92),
                      width: 1.6,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF6B599C).withValues(alpha: 0.20),
                        blurRadius: 28,
                        offset: const Offset(0, 14),
                      ),
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.05),
                        blurRadius: 8,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  padding: fullScreen
                      ? EdgeInsets.zero
                      : const EdgeInsets.fromLTRB(16, 14, 16, 14),
                  child: child,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Brand header row inside the reader card: sparkle cluster + "Booklynn reader"
/// and subtle compact clay actions on the right.
class BooklynnReaderHeader extends StatelessWidget {
  final bool isBookmarked;
  final bool isMusicPlaying;
  final VoidCallback onToggleBookmark;
  final VoidCallback? onOpenMusic;
  final VoidCallback onOpenSettings;
  final VoidCallback onOpenTableOfContents;
  final VoidCallback onOpenAnnotations;
  final VoidCallback? onSearch;
  final VoidCallback? onListenTts;
  final VoidCallback? onAskPage;
  final ValueChanged<String>? onOverflowSelected;

  const BooklynnReaderHeader({
    super.key,
    required this.isBookmarked,
    this.isMusicPlaying = false,
    required this.onToggleBookmark,
    this.onOpenMusic,
    required this.onOpenSettings,
    required this.onOpenTableOfContents,
    required this.onOpenAnnotations,
    this.onSearch,
    this.onListenTts,
    this.onAskPage,
    this.onOverflowSelected,
  });

  static const Color _inkColor = Color(0xFF2B234A);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(
        children: [
          const _HeaderSparkleCluster(),
          const SizedBox(width: 8),
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  'Booklynn reader',
                  maxLines: 1,
                  style: TextStyle(
                    fontFamily: 'Nunito',
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.4,
                    color: _inkColor,
                    shadows: [
                      Shadow(
                        color: const Color(0xFF6B599C).withValues(alpha: 0.12),
                        offset: const Offset(0, 1),
                        blurRadius: 2,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          if (onOpenMusic != null) ...[
            _MiniClayActionButton(
              icon: isMusicPlaying
                  ? Icons.music_note_rounded
                  : Icons.library_music_outlined,
              iconColor: isMusicPlaying ? ClayColors.royalLilac : _inkColor,
              tooltip: isMusicPlaying ? 'Reading Music (Playing)' : 'Reading Music',
              onTap: onOpenMusic!,
            ),
            const SizedBox(width: 6),
          ],
          _MiniClayActionButton(
            icon: isBookmarked
                ? Icons.bookmark_rounded
                : Icons.bookmark_border_rounded,
            iconColor: isBookmarked ? ClayColors.royalLilac : _inkColor,
            tooltip: isBookmarked ? 'Remove Bookmark' : 'Add Bookmark',
            onTap: onToggleBookmark,
          ),
          const SizedBox(width: 6),
          _MiniClayActionButton(
            icon: Icons.text_format_rounded,
            iconColor: _inkColor,
            tooltip: 'Reader Preferences',
            onTap: onOpenSettings,
          ),
          const SizedBox(width: 6),
          _ToolsPopupButton(
            onOpenTableOfContents: onOpenTableOfContents,
            onOpenAnnotations: onOpenAnnotations,
            onSearch: onSearch,
            onListenTts: onListenTts,
            onOpenMusic: onOpenMusic,
            onAskPage: onAskPage,
            onOverflowSelected: onOverflowSelected,
          ),
        ],
      ),
    );
  }
}

/// Full-width 3D Royal Lilac clay pill displaying "< Book Title" and acting as back navigation.
class BooklynnBookTitlePill extends StatelessWidget {
  final String title;
  final VoidCallback onBack;

  const BooklynnBookTitlePill({
    super.key,
    required this.title,
    required this.onBack,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Exit Reader',
      child: Semantics(
        button: true,
        label: 'Exit Reader',
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(999),
          child: InkWell(
            borderRadius: BorderRadius.circular(999),
            onTap: onBack,
            child: Container(
              height: 50,
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 18),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(999),
                gradient: const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0xFF7F6EF5),
                    Color(0xFF6A57E5),
                    Color(0xFF5643CC),
                  ],
                  stops: [0.0, 0.55, 1.0],
                ),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.35),
                  width: 1.0,
                ),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF5542C4).withValues(alpha: 0.36),
                    blurRadius: 14,
                    offset: const Offset(0, 6),
                  ),
                  BoxShadow(
                    color: Colors.white.withValues(alpha: 0.45),
                    blurRadius: 2,
                    offset: const Offset(0, -1),
                  ),
                ],
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(
                    Icons.chevron_left_rounded,
                    color: Colors.white,
                    size: 26,
                    shadows: [
                      Shadow(
                        color: Color(0x40291D6E),
                        offset: Offset(0, 1.5),
                        blurRadius: 3,
                      ),
                    ],
                  ),
                  const SizedBox(width: 2),
                  Flexible(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'Nunito',
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.2,
                        color: Colors.white,
                        shadows: [
                          Shadow(
                            color: Color(0x40291D6E),
                            offset: Offset(0, 1.5),
                            blurRadius: 3,
                          ),
                        ],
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

/// Recessed / inset cream reading page well with soft inner clay shadows.
class BooklynnInsetReadingWell extends StatelessWidget {
  final ReaderThemeMode themeMode;
  final bool fullScreen;
  final bool preserveChildOnModeChange;
  final Widget child;

  const BooklynnInsetReadingWell({
    super.key,
    required this.themeMode,
    required this.fullScreen,
    required this.child,
    this.preserveChildOnModeChange = false,
  });

  @override
  Widget build(BuildContext context) {
    if (fullScreen && !preserveChildOnModeChange) return child;

    final isDark = themeMode.isDark;
    final radius = fullScreen
        ? BorderRadius.zero
        : const BorderRadius.all(Radius.circular(22));

    return Container(
      decoration: BoxDecoration(
        color: themeMode.backgroundColor,
        borderRadius: radius,
        border: Border.all(
          color: fullScreen
              ? Colors.transparent
              : isDark
                  ? Colors.white.withValues(alpha: 0.10)
                  : const Color(0xFFE7E0CE),
          width: fullScreen ? 0.0 : 1.0,
        ),
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: Stack(
          fit: StackFit.expand,
          children: [
            child,
            if (!fullScreen)
              Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(
                    painter: _InsetWellShadowPainter(isDark: isDark),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Footer row inside the white clay card: `<` clay pill, centered `FORMAT · X / Y`, `>` clay pill.
class BooklynnReaderFooter extends StatelessWidget {
  final String format;
  final int? currentPage;
  final int? totalPages;
  final String? pageLabel;
  final double progressPercentage;
  final ReaderPageIndicator? indicator;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final VoidCallback? onTapProgress;

  const BooklynnReaderFooter({
    super.key,
    required this.format,
    this.currentPage,
    this.totalPages,
    this.pageLabel,
    required this.progressPercentage,
    this.indicator,
    required this.onPrevious,
    required this.onNext,
    this.onTapProgress,
  });

  String _formatReadout() {
    final fmt = format.trim().isEmpty ? 'BOOK' : format.trim().toUpperCase();
    final hasPages =
        currentPage != null && totalPages != null && totalPages! > 0;
    final clampedProgress = progressPercentage.clamp(0.0, 100.0);

    if (indicator == ReaderPageIndicator.percentage) {
      return '$fmt · ${clampedProgress.toStringAsFixed(1)}%';
    }
    if (hasPages) {
      return '$fmt · $currentPage / $totalPages';
    }
    if (pageLabel != null && pageLabel!.trim().isNotEmpty) {
      return '$fmt · ${pageLabel!.trim()}';
    }
    return '$fmt · ${clampedProgress.toStringAsFixed(0)}%';
  }

  @override
  Widget build(BuildContext context) {
    final showText = indicator != ReaderPageIndicator.disabled;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: (progressPercentage / 100.0).clamp(0.0, 1.0),
              minHeight: 5,
              backgroundColor: const Color(0xFFE3DAF6),
              color: ClayColors.royalLilac,
            ),
          ),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _ClayPillNavButton(
              icon: Icons.chevron_left_rounded,
              tooltip: 'Previous',
              onTap: onPrevious,
            ),
            Expanded(
              child: showText
                  ? GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: onTapProgress,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 6),
                        child: Text(
                          _formatReadout(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: GoogleFonts.inter(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.2,
                            color: const Color(0xFF473E5E),
                          ),
                        ),
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
            _ClayPillNavButton(
              icon: Icons.chevron_right_rounded,
              tooltip: 'Next',
              onTap: onNext,
            ),
          ],
        ),
      ],
    );
  }
}

class _ClayPillNavButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  const _ClayPillNavButton({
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
        borderRadius: BorderRadius.circular(999),
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: onTap,
          child: Container(
            width: 68,
            height: 36,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(999),
              gradient: const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0xFFFFFFFF),
                  Color(0xFFECE6FA),
                ],
              ),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.92),
                width: 1.2,
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF6B599C).withValues(alpha: 0.22),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
                BoxShadow(
                  color: Colors.white.withValues(alpha: 0.95),
                  blurRadius: 3,
                  offset: const Offset(-1, -1),
                ),
              ],
            ),
            child: Center(
              child: Icon(
                icon,
                size: 22,
                color: const Color(0xFF2B234A),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MiniClayActionButton extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String tooltip;
  final VoidCallback onTap;

  const _MiniClayActionButton({
    required this.icon,
    required this.iconColor,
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
          child: _MiniClayCircleSurface(
            child: Icon(icon, size: 17, color: iconColor),
          ),
        ),
      ),
    );
  }
}

class _MiniClayCircleSurface extends StatelessWidget {
  final Widget child;

  const _MiniClayCircleSurface({required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 32,
      height: 32,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFFFAF8FF),
            Color(0xFFE7DDF8),
          ],
        ),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.9),
          width: 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF6B599C).withValues(alpha: 0.18),
            blurRadius: 6,
            offset: const Offset(0, 3),
          ),
          BoxShadow(
            color: Colors.white.withValues(alpha: 0.9),
            blurRadius: 2,
            offset: const Offset(-1, -1),
          ),
        ],
      ),
      child: Center(child: child),
    );
  }
}

class _ToolsPopupButton extends StatelessWidget {
  final VoidCallback onOpenTableOfContents;
  final VoidCallback onOpenAnnotations;
  final VoidCallback? onSearch;
  final VoidCallback? onListenTts;
  final VoidCallback? onOpenMusic;
  final VoidCallback? onAskPage;
  final ValueChanged<String>? onOverflowSelected;

  const _ToolsPopupButton({
    required this.onOpenTableOfContents,
    required this.onOpenAnnotations,
    this.onSearch,
    this.onListenTts,
    this.onOpenMusic,
    this.onAskPage,
    this.onOverflowSelected,
  });

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      tooltip: 'More options',
      padding: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      color: const Color(0xFFFAF7FE),
      onSelected: (value) {
        switch (value) {
          case 'toc':
            onOpenTableOfContents();
          case 'annotations':
            onOpenAnnotations();
          case 'search':
            onSearch?.call();
          case 'tts':
            onListenTts?.call();
          case 'music':
            onOpenMusic?.call();
          case 'ask_page':
            onAskPage?.call();
          default:
            onOverflowSelected?.call(value);
        }
      },
      itemBuilder: (_) => [
        const PopupMenuItem(
          value: 'toc',
          child: ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.menu_book_outlined, size: 20),
            title: Text('Table of Contents'),
          ),
        ),
        if (onSearch != null)
          const PopupMenuItem(
            value: 'search',
            child: ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.search_rounded, size: 20),
              title: Text('Search Document'),
            ),
          ),
        const PopupMenuItem(
          value: 'annotations',
          child: ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.notes_rounded, size: 20),
            title: Text('Annotations & Notes'),
          ),
        ),
        if (onListenTts != null)
          const PopupMenuItem(
            value: 'tts',
            child: ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.record_voice_over_rounded, size: 20),
              title: Text('Listen with Text-to-Speech'),
            ),
          ),
        if (onOpenMusic != null)
          const PopupMenuItem(
            value: 'music',
            child: ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.library_music_rounded, size: 20),
              title: Text('Reading Music'),
            ),
          ),
        if (onAskPage != null)
          const PopupMenuItem(
            value: 'ask_page',
            child: ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.question_answer_outlined, size: 20),
              title: Text('Ask about this page'),
            ),
          ),
        if (onOverflowSelected != null) ...const [
          PopupMenuDivider(),
          PopupMenuItem(
            value: 'environment',
            child: ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.landscape_outlined, size: 20),
              title: Text('Reading environment'),
            ),
          ),
          PopupMenuItem(
            value: 'theme',
            child: ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.brightness_6_rounded, size: 20),
              title: Text('Switch day/night'),
            ),
          ),
          PopupMenuItem(
            value: 'fullscreen',
            child: ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.fullscreen_rounded, size: 20),
              title: Text('Full screen'),
            ),
          ),
          PopupMenuItem(
            value: 'windows',
            child: ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.tab_rounded, size: 20),
              title: Text('Open windows'),
            ),
          ),
          PopupMenuItem(
            value: 'review',
            child: ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.rate_review_outlined, size: 20),
              title: Text('My review'),
            ),
          ),
          PopupMenuItem(
            value: 'share',
            child: ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.share_rounded, size: 20),
              title: Text('Share file'),
            ),
          ),
          PopupMenuItem(
            value: 'add_to',
            child: ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.playlist_add_rounded, size: 20),
              title: Text('Add to...'),
            ),
          ),
          PopupMenuItem(
            value: 'trash',
            child: ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.delete_outline_rounded,
                  size: 20, color: Colors.redAccent),
              title: Text('Move to trash'),
            ),
          ),
          PopupMenuItem(
            value: 'about',
            child: ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.info_outline_rounded, size: 20),
              title: Text('About'),
            ),
          ),
        ],
      ],
      child: const _MiniClayCircleSurface(
        child: Icon(
          Icons.more_horiz_rounded,
          size: 18,
          color: BooklynnReaderHeader._inkColor,
        ),
      ),
    );
  }
}

class _InsetWellShadowPainter extends CustomPainter {
  final bool isDark;

  const _InsetWellShadowPainter({required this.isDark});

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(22));

    // Soft inner shadow around the recessed rim, slightly deeper along the top.
    final outerRect = rect.inflate(24);
    final shadowPath = Path.combine(
      PathOperation.difference,
      Path()..addRect(outerRect),
      Path()..addRRect(rrect.deflate(0.5).shift(const Offset(0.0, 2.5))),
    );

    canvas.save();
    canvas.clipRRect(rrect);
    canvas.drawPath(
      shadowPath,
      Paint()
        ..color = (isDark ? Colors.black : const Color(0xFF7B6D57))
            .withValues(alpha: isDark ? 0.42 : 0.24)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_InsetWellShadowPainter oldDelegate) =>
      oldDelegate.isDark != isDark;
}

class _HeaderSparkleCluster extends StatelessWidget {
  const _HeaderSparkleCluster();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      width: 34,
      height: 28,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: 0,
            top: 0,
            child: _ClayFourPointStar(
              size: 22,
              color: Color(0xFFF39C7B),
            ),
          ),
          Positioned(
            right: 1,
            bottom: 0,
            child: _ClayFourPointStar(
              size: 13,
              color: Color(0xFFF7D567),
            ),
          ),
          Positioned(
            right: 1,
            top: 4,
            child: _ClaySphere(
              size: 5,
              color: Color(0xFFB5A9DF),
            ),
          ),
        ],
      ),
    );
  }
}

class _FloatingClayOrnaments extends StatelessWidget {
  const _FloatingClayOrnaments();

  @override
  Widget build(BuildContext context) {
    return const IgnorePointer(
      child: Stack(
        children: [
          // Top-left cluster
          Positioned(
            left: 16,
            top: 12,
            child: _ClayFourPointStar(
              size: 26,
              color: Color(0xFFF19978),
              rotation: -0.18,
            ),
          ),
          Positioned(
            left: 52,
            top: 22,
            child: _ClaySphere(size: 10, color: Color(0xFF9AD2C6)),
          ),
          Positioned(
            left: 40,
            top: 40,
            child: _ClaySphere(size: 5, color: Color(0xFFBFCBE6)),
          ),
          // Top-right cluster
          Positioned(
            right: 48,
            top: 14,
            child: _ClaySphere(size: 12, color: Color(0xFF9AD2C6)),
          ),
          Positioned(
            right: 20,
            top: 28,
            child: _ClayFourPointStar(
              size: 20,
              color: Color(0xFFF9D567),
              rotation: 0.14,
            ),
          ),
          Positioned(
            right: 62,
            top: 32,
            child: _ClaySphere(size: 5, color: Color(0xFFF4B198)),
          ),
          // Bottom-left cluster
          Positioned(
            left: 22,
            bottom: 24,
            child: _ClayFourPointStar(
              size: 20,
              color: Color(0xFFF9D567),
              rotation: 0.12,
            ),
          ),
          Positioned(
            left: 48,
            bottom: 42,
            child: _ClaySphere(size: 9, color: Color(0xFF9AD2C6)),
          ),
          // Bottom-right cluster
          Positioned(
            right: 18,
            bottom: 18,
            child: _ClayFourPointStar(
              size: 26,
              color: Color(0xFFF19978),
              rotation: 0.16,
            ),
          ),
          Positioned(
            right: 26,
            bottom: 50,
            child: _ClaySphere(size: 9, color: Color(0xFFF9D567)),
          ),
          Positioned(
            right: 54,
            bottom: 24,
            child: _ClaySphere(size: 5, color: Color(0xFF9AD2C6)),
          ),
        ],
      ),
    );
  }
}

class _ClaySphere extends StatelessWidget {
  final double size;
  final Color color;

  const _ClaySphere({required this.size, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          center: const Alignment(-0.35, -0.35),
          radius: 0.85,
          colors: [
            Color.lerp(color, Colors.white, 0.45)!,
            color,
            Color.lerp(color, const Color(0xFF5D4C7A), 0.25)!,
          ],
          stops: const [0.0, 0.58, 1.0],
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF6B599C).withValues(alpha: 0.22),
            blurRadius: math.max(3.0, size * 0.45),
            offset: Offset(0, size * 0.22),
          ),
        ],
      ),
    );
  }
}

class _ClayFourPointStar extends StatelessWidget {
  final double size;
  final Color color;
  final double rotation;

  const _ClayFourPointStar({
    required this.size,
    required this.color,
    this.rotation = 0,
  });

  @override
  Widget build(BuildContext context) {
    return Transform.rotate(
      angle: rotation,
      child: CustomPaint(
        size: Size.square(size),
        painter: _ClayStarPainter(color),
      ),
    );
  }
}

class _ClayStarPainter extends CustomPainter {
  final Color color;

  const _ClayStarPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final r = size.width / 2;
    final inner = r * 0.34;

    final path = Path()
      ..moveTo(cx, 0)
      ..quadraticBezierTo(cx + inner * 0.55, cy - inner * 0.55, size.width, cy)
      ..quadraticBezierTo(cx + inner * 0.55, cy + inner * 0.55, cx, size.height)
      ..quadraticBezierTo(cx - inner * 0.55, cy + inner * 0.55, 0, cy)
      ..quadraticBezierTo(cx - inner * 0.55, cy - inner * 0.55, cx, 0)
      ..close();

    canvas.drawPath(
      path.shift(Offset(0, size.height * 0.08)),
      Paint()
        ..color = const Color(0xFF6B4C3B).withValues(alpha: 0.22)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5),
    );

    canvas.drawPath(
      path,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.3, -0.35),
          radius: 0.9,
          colors: [
            Color.lerp(color, Colors.white, 0.42)!,
            color,
            Color.lerp(color, const Color(0xFF9C5E45), 0.26)!,
          ],
          stops: const [0.0, 0.58, 1.0],
        ).createShader(Offset.zero & size),
    );
  }

  @override
  bool shouldRepaint(_ClayStarPainter oldDelegate) =>
      oldDelegate.color != color;
}
