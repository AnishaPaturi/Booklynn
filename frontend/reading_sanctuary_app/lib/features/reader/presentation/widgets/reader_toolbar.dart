import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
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
  });

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 426;
    final buttonConstraints =
        compact ? const BoxConstraints.tightFor(width: 44, height: 48) : null;
    return AppBar(
      titleSpacing: compact ? 0 : null,
      backgroundColor: ClayColors.background,
      elevation: 0,
      leadingWidth: onOpenTableOfContents != null
          ? (compact ? 88 : 96)
          : (compact ? 44 : 56),
      leading: Row(
        children: [
          Expanded(
            child: IconButton(
              icon: const Icon(Icons.arrow_back_rounded,
                  color: ClayColors.deepPurple),
              tooltip: 'Exit Reader',
              onPressed: onBack,
            ),
          ),
          if (onOpenTableOfContents != null)
            Expanded(
              child: IconButton(
                icon: const Icon(Icons.toc_rounded,
                    color: ClayColors.deepPurple, size: 24),
                tooltip: 'Table of Contents',
                onPressed: onOpenTableOfContents,
              ),
            ),
        ],
      ),
      title: compact
          ? null
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    title,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.inter(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: ClayColors.textDark),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFAF7FE),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFDDD2F5)),
                  ),
                  child: Text(
                    format.toUpperCase(),
                    style: GoogleFonts.inter(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: ClayColors.deepPurple,
                    ),
                  ),
                ),
              ],
            ),
      actions: [
        if (onAskPage != null)
          IconButton(
            constraints: buttonConstraints,
            icon: const Icon(Icons.question_answer_outlined,
                color: ClayColors.deepPurple),
            tooltip: 'Ask about this page',
            onPressed: onAskPage,
          ),
        if (onListenTts != null)
          IconButton(
            constraints: buttonConstraints,
            icon: const Icon(Icons.record_voice_over_rounded,
                color: ClayColors.deepPurple),
            tooltip: 'Listen with Text-to-Speech',
            onPressed: onListenTts,
          ),
        IconButton(
          constraints: buttonConstraints,
          icon: Icon(
            isBookmarked
                ? Icons.bookmark_rounded
                : Icons.bookmark_border_rounded,
            color: isBookmarked ? ClayColors.amber : ClayColors.deepPurple,
          ),
          tooltip: isBookmarked ? 'Remove Bookmark' : 'Add Bookmark',
          onPressed: onToggleBookmark,
        ),
        if (onSearch != null)
          IconButton(
            constraints: buttonConstraints,
            icon:
                const Icon(Icons.search_rounded, color: ClayColors.deepPurple),
            tooltip: 'Search Document',
            onPressed: onSearch,
          ),
        IconButton(
          constraints: buttonConstraints,
          icon: const Icon(Icons.text_format_rounded,
              color: ClayColors.deepPurple),
          tooltip: 'Reader Preferences',
          onPressed: onOpenSettings,
        ),
        IconButton(
          constraints: buttonConstraints,
          icon: const Icon(Icons.notes_rounded, color: ClayColors.deepPurple),
          tooltip: 'Annotations & Notes',
          onPressed: onOpenAnnotations,
        ),
      ],
    );
  }
}
