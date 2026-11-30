import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../../core/widgets/clay_components.dart';

class ReaderToolbar extends StatelessWidget implements PreferredSizeWidget {
  final String title;
  final String format;
  final bool isBookmarked;
  final VoidCallback onBack;
  final VoidCallback onToggleBookmark;
  final VoidCallback onOpenSettings;
  final VoidCallback onOpenAnnotations;
  final VoidCallback? onOpenTableOfContents;
  final VoidCallback? onSearch;
  final VoidCallback? onListenTts;
  final VoidCallback? onAskPage;
  final ValueChanged<String>? onOverflowSelected;

  const ReaderToolbar({
    super.key,
    required this.title,
    required this.format,
    required this.isBookmarked,
    required this.onBack,
    required this.onToggleBookmark,
    required this.onOpenSettings,
    required this.onOpenAnnotations,
    this.onOpenTableOfContents,
    this.onSearch,
    this.onListenTts,
    this.onAskPage,
    this.onOverflowSelected,
  });

  static const Color _iconColor = Color(0xFF2D2148);

  @override
  Size get preferredSize => const Size.fromHeight(64);

  @override
  Widget build(BuildContext context) {
    return Material(
      type: MaterialType.transparency,
      child: SafeArea(
        bottom: false,
        child: SizedBox(
          height: 64,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final horizontalPadding =
                  constraints.maxWidth < 360 ? 10.0 : 14.0;
              final barWidth = math.min(constraints.maxWidth, 720.0);
              final availableWidth =
                  math.max(0.0, barWidth - horizontalPadding * 2);

              final items = <Widget>[
                _ClayCircleButton(
                  icon: Icons.arrow_back_rounded,
                  tooltip: 'Exit Reader',
                  onTap: onBack,
                  size: 40,
                ),
                if (onOpenTableOfContents != null)
                  _ClayCircleButton(
                    icon: Icons.menu_book_outlined,
                    tooltip: 'Table of Contents',
                    onTap: onOpenTableOfContents!,
                    size: 40,
                  ),
                if (onListenTts != null)
                  _ClayCircleButton(
                    icon: Icons.record_voice_over_rounded,
                    tooltip: 'Listen with Text-to-Speech',
                    onTap: onListenTts!,
                    size: 40,
                  ),
                _ClayCircleButton(
                  icon: isBookmarked
                      ? Icons.bookmark_rounded
                      : Icons.bookmark_border_rounded,
                  iconColor: isBookmarked ? ClayColors.royalLilac : _iconColor,
                  tooltip: isBookmarked ? 'Remove Bookmark' : 'Add Bookmark',
                  onTap: onToggleBookmark,
                  size: 40,
                ),
                if (onSearch != null)
                  _ClayCircleButton(
                    icon: Icons.search_rounded,
                    tooltip: 'Search Document',
                    onTap: onSearch!,
                    size: 40,
                  ),
                _ClayCircleButton(
                  icon: Icons.text_format_rounded,
                  tooltip: 'Reader Preferences',
                  onTap: onOpenSettings,
                  size: 40,
                ),
                _ClayCircleButton(
                  icon: Icons.notes_rounded,
                  tooltip: 'Annotations & Notes',
                  onTap: onOpenAnnotations,
                  size: 40,
                ),
                if (onOverflowSelected != null || onAskPage != null)
                  _ClayMoreMenuButton(
                    size: 40,
                    onAskPage: onAskPage,
                    onOverflowSelected: onOverflowSelected,
                  ),
              ];

              final slotWidth = availableWidth / items.length;

              return Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: barWidth),
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: horizontalPadding,
                      vertical: 8,
                    ),
                    child: Row(
                      children: [
                        for (final item in items)
                          Expanded(
                            child: SizedBox(
                              height: 48,
                              child: Center(
                                child: SizedBox(
                                  width: math.min(
                                      40.0, math.max(0.0, slotWidth - 6)),
                                  height: 40,
                                  child: FittedBox(child: item),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _ClayCircleButton extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String tooltip;
  final VoidCallback onTap;
  final double size;

  const _ClayCircleButton({
    required this.icon,
    this.iconColor = ReaderToolbar._iconColor,
    required this.tooltip,
    required this.onTap,
    required this.size,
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
          child: _ClayCircleSurface(
            size: size,
            child: Icon(icon, size: size * 0.50, color: iconColor),
          ),
        ),
      ),
    );
  }
}

class _ClayMoreMenuButton extends StatelessWidget {
  final double size;
  final VoidCallback? onAskPage;
  final ValueChanged<String>? onOverflowSelected;

  const _ClayMoreMenuButton({
    required this.size,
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
        if (value == 'ask_page') {
          onAskPage?.call();
        } else {
          onOverflowSelected?.call(value);
        }
      },
      itemBuilder: (context) => [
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
      child: _ClayCircleSurface(
        size: size,
        child: Icon(
          Icons.more_horiz_rounded,
          size: size * 0.52,
          color: ReaderToolbar._iconColor,
        ),
      ),
    );
  }
}

class _ClayCircleSurface extends StatelessWidget {
  final double size;
  final Widget child;

  const _ClayCircleSurface({
    required this.size,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFFF7F4FE),
            Color(0xFFDFD4F3),
          ],
        ),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.80),
          width: 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF7B67AB).withValues(alpha: 0.28),
            blurRadius: 8,
            offset: const Offset(0, 4),
          ),
          BoxShadow(
            color: Colors.white.withValues(alpha: 0.85),
            blurRadius: 3,
            offset: const Offset(-1.5, -1.5),
          ),
        ],
      ),
      child: Center(child: child),
    );
  }
}
