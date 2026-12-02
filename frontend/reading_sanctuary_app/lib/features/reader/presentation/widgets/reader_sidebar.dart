import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../../core/widgets/clay_components.dart';
import '../../data/models/reader_annotations.dart';
import '../../data/models/reader_chapter.dart';

class ReaderSidebar extends StatefulWidget {
  final List<ReaderChapter> chapters;
  final List<ReaderBookmark> bookmarks;
  final ValueChanged<ReaderChapter> onSelectChapter;
  final ValueChanged<ReaderBookmark> onSelectBookmark;
  final ValueChanged<ReaderBookmark> onDeleteBookmark;
  final int? currentPage;

  const ReaderSidebar({
    super.key,
    this.chapters = const [],
    required this.bookmarks,
    required this.onSelectChapter,
    required this.onSelectBookmark,
    required this.onDeleteBookmark,
    this.currentPage,
  });

  @override
  State<ReaderSidebar> createState() => _ReaderSidebarState();
}

class _ReaderSidebarState extends State<ReaderSidebar>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final drawerWidth =
        (MediaQuery.sizeOf(context).width * 0.78).clamp(240.0, 340.0);

    return Drawer(
      width: drawerWidth,
      backgroundColor: Colors.transparent,
      elevation: 0,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.only(
          topRight: Radius.circular(28),
          bottomRight: Radius.circular(28),
        ),
      ),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: const BorderRadius.only(
            topRight: Radius.circular(28),
            bottomRight: Radius.circular(28),
          ),
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color(0xFFF5F0FD),
              Color(0xFFEBE2F9),
            ],
          ),
          border: Border(
            right: BorderSide(
              color: Colors.white.withValues(alpha: 0.85),
              width: 1.4,
            ),
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF3E2B68).withValues(alpha: 0.24),
              blurRadius: 24,
              offset: const Offset(6, 0),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: const BorderRadius.only(
            topRight: Radius.circular(28),
            bottomRight: Radius.circular(28),
          ),
          child: Stack(
            children: [
              SafeArea(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
                      child: _ClayTabPillBar(
                        controller: _tabController,
                        chapterCount: widget.chapters.length,
                        bookmarkCount: widget.bookmarks.length,
                      ),
                    ),
                    Expanded(
                      child: TabBarView(
                        controller: _tabController,
                        children: [
                          _buildContentsTab(),
                          _buildBookmarksTab(),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const _SidebarSparklesOverlay(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildContentsTab() {
    if (widget.chapters.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 24),
          child: _ClayEmptyCard(
            icon: Icons.menu_book_rounded,
            message: 'No table of contents available.',
          ),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 20),
      itemCount: widget.chapters.length,
      itemBuilder: (context, index) {
        return _buildChapterTile(widget.chapters[index], depth: 0);
      },
    );
  }

  Widget _buildChapterTile(ReaderChapter chapter, {int depth = 0}) {
    final hasChildren = chapter.subchapters.isNotEmpty;
    final isCurrent = widget.currentPage != null &&
        chapter.pageNumber == widget.currentPage;

    if (hasChildren) {
      return Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: Container(
          margin: EdgeInsets.only(left: depth * 10.0, bottom: 10),
          decoration: _clayCardDecoration(isCurrent: isCurrent),
          child: ExpansionTile(
            shape: const RoundedRectangleBorder(
              borderRadius: BorderRadius.all(Radius.circular(22)),
            ),
            collapsedShape: const RoundedRectangleBorder(
              borderRadius: BorderRadius.all(Radius.circular(22)),
            ),
            tilePadding: const EdgeInsets.fromLTRB(14, 4, 12, 4),
            childrenPadding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
            leading: Icon(
              Icons.folder_open_rounded,
              size: 20,
              color:
                  isCurrent ? ClayColors.deepPurple : const Color(0xFF6B6085),
            ),
            title: Text(
              chapter.title,
              style: GoogleFonts.inter(
                fontWeight: isCurrent ? FontWeight.w700 : FontWeight.w600,
                fontSize: 13.5,
                color:
                    isCurrent ? ClayColors.deepPurple : const Color(0xFF1E1533),
                height: 1.28,
              ),
            ),
            trailing: chapter.pageNumber != null
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _ClayPagePill(pageNumber: chapter.pageNumber!),
                      const SizedBox(width: 4),
                      const Icon(Icons.expand_more_rounded,
                          size: 18, color: Color(0xFF6B6085)),
                    ],
                  )
                : null,
            children: chapter.subchapters
                .map((sub) => _buildChapterTile(sub, depth: depth + 1))
                .toList(),
          ),
        ),
      );
    }

    return Container(
      margin: EdgeInsets.only(left: depth * 10.0, bottom: 10),
      decoration: _clayCardDecoration(isCurrent: isCurrent),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(22),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: () {
            Navigator.of(context).pop();
            widget.onSelectChapter(chapter);
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            child: Row(
              children: [
                Icon(
                  Icons.article_outlined,
                  size: 19,
                  color: isCurrent
                      ? ClayColors.deepPurple
                      : const Color(0xFF6B6085),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Text(
                    chapter.title,
                    style: GoogleFonts.inter(
                      fontWeight: isCurrent ? FontWeight.w700 : FontWeight.w600,
                      fontSize: 13.5,
                      color: isCurrent
                          ? ClayColors.deepPurple
                          : const Color(0xFF1E1533),
                      height: 1.28,
                    ),
                  ),
                ),
                if (chapter.pageNumber != null) ...[
                  const SizedBox(width: 10),
                  _ClayPagePill(pageNumber: chapter.pageNumber!),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBookmarksTab() {
    if (widget.bookmarks.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 24),
          child: _ClayEmptyCard(
            icon: Icons.bookmark_border_rounded,
            message: 'No bookmarks saved yet.',
          ),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 20),
      itemCount: widget.bookmarks.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final b = widget.bookmarks[index];
        return Container(
          decoration: _clayCardDecoration(isCurrent: false),
          child: Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(22),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              borderRadius: BorderRadius.circular(22),
              onTap: () {
                Navigator.of(context).pop();
                widget.onSelectBookmark(b);
              },
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
                child: Row(
                  children: [
                    const Icon(
                      Icons.bookmark_rounded,
                      size: 20,
                      color: ClayColors.royalLilac,
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            b.label?.isNotEmpty == true
                                ? b.label!
                                : (b.pageNumber != null
                                    ? 'Page ${b.pageNumber}'
                                    : 'Bookmark ${index + 1}'),
                            style: GoogleFonts.inter(
                              fontWeight: FontWeight.w700,
                              fontSize: 13.5,
                              color: const Color(0xFF1E1533),
                            ),
                          ),
                          if (b.note != null && b.note!.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              b.note!,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.inter(
                                fontSize: 12,
                                color: ClayColors.textMuted,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (b.pageNumber != null) ...[
                      const SizedBox(width: 6),
                      _ClayPagePill(pageNumber: b.pageNumber!),
                    ],
                    IconButton(
                      icon: const Icon(
                        Icons.delete_outline_rounded,
                        size: 20,
                        color: ClayColors.coralDark,
                      ),
                      tooltip: 'Delete bookmark',
                      onPressed: () => widget.onDeleteBookmark(b),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  BoxDecoration _clayCardDecoration({required bool isCurrent}) {
    return BoxDecoration(
      borderRadius: BorderRadius.circular(22),
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: isCurrent
            ? const [Color(0xFFF3ECFF), Color(0xFFE5D9FA)]
            : const [Color(0xFFFFFEFB), Color(0xFFF4EFF9)],
      ),
      border: Border.all(
        color: isCurrent
            ? ClayColors.royalLilac.withValues(alpha: 0.72)
            : Colors.white.withValues(alpha: 0.94),
        width: isCurrent ? 1.5 : 1.1,
      ),
      boxShadow: [
        BoxShadow(
          color: const Color(0xFF7B67AB).withValues(alpha: 0.20),
          blurRadius: 10,
          offset: const Offset(0, 4),
        ),
        BoxShadow(
          color: Colors.white.withValues(alpha: 0.88),
          blurRadius: 3,
          offset: const Offset(0, -1.5),
        ),
      ],
    );
  }
}

class _ClayTabPillBar extends StatelessWidget {
  final TabController controller;
  final int chapterCount;
  final int bookmarkCount;

  const _ClayTabPillBar({
    required this.controller,
    required this.chapterCount,
    required this.bookmarkCount,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFFE7DFF8),
            Color(0xFFF4F0FA),
          ],
        ),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.85),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF7B67AB).withValues(alpha: 0.22),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
          BoxShadow(
            color: Colors.white.withValues(alpha: 0.90),
            blurRadius: 3,
            offset: const Offset(0, -1),
          ),
        ],
      ),
      child: TabBar(
        controller: controller,
        dividerColor: Colors.transparent,
        indicatorSize: TabBarIndicatorSize.tab,
        splashBorderRadius: BorderRadius.circular(999),
        labelPadding: const EdgeInsets.symmetric(horizontal: 6),
        indicator: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFF7D66F0),
              Color(0xFF5640C8),
            ],
          ),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.28),
            width: 1.0,
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF5B43D0).withValues(alpha: 0.38),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        labelColor: Colors.white,
        unselectedLabelColor: const Color(0xFF2B1E48),
        labelStyle: GoogleFonts.inter(
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
        ),
        unselectedLabelStyle: GoogleFonts.inter(
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
        ),
        tabs: [
          Tab(
            height: 40,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.format_list_bulleted_rounded, size: 17),
                  const SizedBox(width: 6),
                  Text('Contents ($chapterCount)'),
                ],
              ),
            ),
          ),
          Tab(
            height: 40,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.bookmark_rounded, size: 16),
                  const SizedBox(width: 5),
                  Text('Bookmarks ($bookmarkCount)'),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ClayPagePill extends StatelessWidget {
  final int pageNumber;

  const _ClayPagePill({required this.pageNumber});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFFE7DFFA),
            Color(0xFFCBBCEE),
          ],
        ),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.78),
          width: 0.9,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF7A66A8).withValues(alpha: 0.25),
            blurRadius: 5,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Text(
        'p. $pageNumber',
        style: GoogleFonts.inter(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          color: const Color(0xFF24193E),
        ),
      ),
    );
  }
}

class _ClayEmptyCard extends StatelessWidget {
  final IconData icon;
  final String message;

  const _ClayEmptyCard({
    required this.icon,
    required this.message,
  });

  @override
  Widget build(BuildContext context) {
    return ClayCard(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 26),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 44,
            color: ClayColors.textMuted.withValues(alpha: 0.55),
          ),
          const SizedBox(height: 12),
          Text(
            message,
            textAlign: TextAlign.center,
            style: GoogleFonts.inter(
              color: ClayColors.textMuted,
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _SidebarSparklesOverlay extends StatelessWidget {
  const _SidebarSparklesOverlay();

  @override
  Widget build(BuildContext context) {
    return const IgnorePointer(
      child: Stack(
        children: [
          Positioned(
            right: 8,
            top: 52,
            child: _SidebarSparkle(size: 11, color: Color(0xFFEDD077)),
          ),
          Positioned(
            right: 2,
            top: 122,
            child: _SidebarSparkle(size: 15, color: Color(0xFFF1A682)),
          ),
          Align(
            alignment: Alignment(-0.98, -0.32),
            child: _SidebarSparkle(size: 11, color: Color(0xFFF1A682)),
          ),
          Positioned(
            right: 4,
            bottom: 132,
            child: _SidebarSparkle(size: 11, color: Color(0xFFF1A682)),
          ),
        ],
      ),
    );
  }
}

class _SidebarSparkle extends StatelessWidget {
  final double size;
  final Color color;

  const _SidebarSparkle({
    required this.size,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _SidebarSparklePainter(color),
    );
  }
}

class _SidebarSparklePainter extends CustomPainter {
  final Color color;

  const _SidebarSparklePainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final inner = (size.width / 2) * 0.24;

    final path = Path()
      ..moveTo(cx, 0)
      ..quadraticBezierTo(cx + inner * 0.6, cy - inner * 0.6, size.width, cy)
      ..quadraticBezierTo(cx + inner * 0.6, cy + inner * 0.6, cx, size.height)
      ..quadraticBezierTo(cx - inner * 0.6, cy + inner * 0.6, 0, cy)
      ..quadraticBezierTo(cx - inner * 0.6, cy - inner * 0.6, cx, 0)
      ..close();

    canvas.drawPath(
      path,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.lerp(color, Colors.white, 0.35)!,
            color,
            Color.lerp(color, const Color(0xFF9C5E45), 0.25)!,
          ],
        ).createShader(Offset.zero & size),
    );
  }

  @override
  bool shouldRepaint(_SidebarSparklePainter oldDelegate) =>
      oldDelegate.color != color;
}
