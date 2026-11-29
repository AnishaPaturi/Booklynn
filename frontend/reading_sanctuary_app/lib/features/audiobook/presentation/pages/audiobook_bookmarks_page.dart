import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../../core/widgets/clay_components.dart';
import '../../../home/presentation/widgets/reader_sidebar.dart';
import '../../utils/audiobook_duration_utils.dart';
import '../providers/audiobook_providers.dart';

class AudiobookBookmarksPage extends ConsumerStatefulWidget {
  const AudiobookBookmarksPage({super.key});

  @override
  ConsumerState<AudiobookBookmarksPage> createState() =>
      _AudiobookBookmarksPageState();
}

class _AudiobookBookmarksPageState
    extends ConsumerState<AudiobookBookmarksPage> {
  String _activeCategory = 'all'; // 'all', 'favorites', 'quote', 'note', 'revisit'

  @override
  Widget build(BuildContext context) {
    final bookmarkService = ref.watch(audiobookBookmarkServiceProvider);
    final localDb = ref.watch(audiobookLocalDatasourceProvider);

    final totalCount = bookmarkService.getAllBookmarks().length;
    final allBookmarks = bookmarkService.getAllBookmarks(
      categoryFilter: (_activeCategory != 'all' && _activeCategory != 'favorites')
          ? _activeCategory
          : null,
      onlyFavorites: _activeCategory == 'favorites',
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 850;

        return Scaffold(
          backgroundColor: const Color(0xFFF3EEFC),
          bottomNavigationBar: isWide
              ? null
              : const SafeArea(
                  top: false,
                  child: ClayBottomNav(activeRoute: '/audiobooks'),
                ),
          body: Stack(
            children: [
              // Soft pastel lavender gradient canvas
              Positioned.fill(
                child: Container(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Color(0xFFF5F0FD),
                        Color(0xFFEEE6FA),
                        Color(0xFFEAE1F9),
                      ],
                    ),
                  ),
                ),
              ),

              // Decorative pastel 4-point sparkles
              const Positioned.fill(
                child: IgnorePointer(
                  child: _BookmarksDecorations(),
                ),
              ),

              SafeArea(
                bottom: false,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (isWide) const ReaderSidebar(activeRoute: '/audiobooks'),
                    Expanded(
                      child: Column(
                        children: [
                          // 3D Clay Header Bar
                          Padding(
                            padding: const EdgeInsets.fromLTRB(18, 12, 18, 8),
                            child: Row(
                              children: [
                                _ClayBackCircleButton(
                                  onTap: () {
                                    if (Navigator.of(context).canPop()) {
                                      Navigator.of(context).pop();
                                    } else {
                                      context.go('/audiobooks');
                                    }
                                  },
                                ),
                                const SizedBox(width: 14),
                                Text(
                                  'Saved Bookmarks',
                                  style: GoogleFonts.inter(
                                    fontWeight: FontWeight.w900,
                                    fontSize: 22,
                                    color: const Color(0xFF472B7A),
                                    letterSpacing: -0.3,
                                  ),
                                ),
                              ],
                            ),
                          ),

                          // 3D Clay Filter Pills Row
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            physics: const BouncingScrollPhysics(),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 18, vertical: 10),
                            child: Row(
                              children: [
                                _buildFilterPill('all', 'All ($totalCount)'),
                                const SizedBox(width: 10),
                                _buildFilterPill('favorites', 'Favorites ★'),
                                const SizedBox(width: 10),
                                _buildFilterPill('quote', 'Quotes'),
                                const SizedBox(width: 10),
                                _buildFilterPill('note', 'Notes'),
                                const SizedBox(width: 10),
                                _buildFilterPill('revisit', 'Revisit'),
                              ],
                            ),
                          ),

                          Container(
                            height: 1,
                            margin: const EdgeInsets.symmetric(horizontal: 18),
                            color: const Color(0xFFDAD0EE),
                          ),

                          Expanded(
                            child: allBookmarks.isEmpty
                                ? _buildEmptyState()
                                : ListView.builder(
                                    physics: const BouncingScrollPhysics(),
                                    padding: const EdgeInsets.fromLTRB(
                                        18, 16, 18, 24),
                                    itemCount: allBookmarks.length,
                                    itemBuilder: (context, index) {
                                      final bm = allBookmarks[index];
                                      final book =
                                          localDb.getAudiobook(bm.audiobookId);

                                      return Container(
                                        margin:
                                            const EdgeInsets.only(bottom: 12),
                                        decoration: BoxDecoration(
                                          borderRadius:
                                              BorderRadius.circular(22),
                                          gradient: const LinearGradient(
                                            begin: Alignment.topCenter,
                                            end: Alignment.bottomCenter,
                                            colors: [
                                              Color(0xFFFCF9EA),
                                              Color(0xFFF5EED8),
                                            ],
                                          ),
                                          border: Border.all(
                                            color: Colors.white
                                                .withValues(alpha: 0.94),
                                            width: 1.3,
                                          ),
                                          boxShadow: [
                                            BoxShadow(
                                              color: const Color(0xFF8C7AB8)
                                                  .withValues(alpha: 0.2),
                                              blurRadius: 14,
                                              offset: const Offset(0, 6),
                                            ),
                                          ],
                                        ),
                                        child: Material(
                                          color: Colors.transparent,
                                          borderRadius:
                                              BorderRadius.circular(22),
                                          child: ListTile(
                                            contentPadding:
                                                const EdgeInsets.symmetric(
                                                    horizontal: 14,
                                                    vertical: 8),
                                            leading: IconButton(
                                              icon: Icon(
                                                bm.isFavorite
                                                    ? Icons.star_rounded
                                                    : Icons.star_outline_rounded,
                                                color: bm.isFavorite
                                                    ? const Color(0xFFF5B73B)
                                                    : const Color(0xFF8D82A2),
                                                size: 26,
                                              ),
                                              onPressed: () async {
                                                await bookmarkService
                                                    .toggleFavorite(
                                                        bm.audiobookId, bm.id);
                                                setState(() {});
                                              },
                                            ),
                                            title: Text(
                                              bm.title,
                                              style: GoogleFonts.inter(
                                                fontWeight: FontWeight.w800,
                                                fontSize: 14.5,
                                                color: const Color(0xFF23173D),
                                              ),
                                            ),
                                            subtitle: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                const SizedBox(height: 3),
                                                Text(
                                                  '${book?.title ?? "Audiobook"} · ${AudiobookDurationUtils.formatDuration(Duration(milliseconds: bm.positionMs))}',
                                                  style: GoogleFonts.inter(
                                                    fontSize: 11.5,
                                                    color:
                                                        const Color(0xFF5D42A6),
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                                ),
                                                if (bm.note != null &&
                                                    bm.note!.isNotEmpty) ...[
                                                  const SizedBox(height: 4),
                                                  Text(
                                                    bm.note!,
                                                    maxLines: 2,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: GoogleFonts.inter(
                                                      fontSize: 12.5,
                                                      fontStyle:
                                                          bm.category == 'quote'
                                                              ? FontStyle.italic
                                                              : FontStyle
                                                                  .normal,
                                                      color: const Color(
                                                          0xFF3E3552),
                                                    ),
                                                  ),
                                                ],
                                              ],
                                            ),
                                            trailing: IconButton(
                                              icon: const Icon(
                                                Icons.delete_outline_rounded,
                                                size: 20,
                                                color: Color(0xFF7D7292),
                                              ),
                                              onPressed: () async {
                                                await bookmarkService
                                                    .deleteBookmark(
                                                        bm.audiobookId, bm.id);
                                                setState(() {});
                                              },
                                            ),
                                            onTap: () async {
                                              if (book != null) {
                                                final playback = ref.read(
                                                    audiobookPlaybackServiceProvider);
                                                await playback.loadAudiobook(
                                                  book: book,
                                                  initialTrackIndex:
                                                      bm.trackIndex,
                                                  initialPosition: Duration(
                                                      milliseconds:
                                                          bm.positionMs),
                                                  autoPlay: true,
                                                );
                                                if (context.mounted) {
                                                  context.push(
                                                      '/audiobooks/${book.id}/player');
                                                }
                                              }
                                            },
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(32, 24, 32, 48),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // 3D Peach Clay Bookmark Medallion with surrounding sparkles
            SizedBox(
              width: 190,
              height: 150,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  const Positioned(
                    top: 18,
                    left: 20,
                    child: _BookmarkStar(size: 8, color: Color(0xFFE97D6B)),
                  ),
                  const Positioned(
                    top: 56,
                    left: 6,
                    child: _BookmarkStar(size: 12, color: Color(0xFFE97D6B)),
                  ),
                  const Positioned(
                    top: 12,
                    right: 26,
                    child: _BookmarkStar(size: 9, color: Color(0xFFF6CB46)),
                  ),
                  const Positioned(
                    top: 28,
                    right: 14,
                    child: _BookmarkStar(size: 16, color: Color(0xFFE97D6B)),
                  ),
                  // Outer 3D peach clay ring
                  Container(
                    width: 122,
                    height: 122,
                    padding: const EdgeInsets.all(11),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          Color(0xFFFFECD8),
                          Color(0xFFF8D0AC),
                          Color(0xFFEBB387),
                        ],
                      ),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.85),
                        width: 1.5,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFFD5966A).withValues(alpha: 0.34),
                          blurRadius: 24,
                          offset: const Offset(0, 12),
                        ),
                      ],
                    ),
                    child: Container(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            Color(0xFFF5C8A3),
                            Color(0xFFFFE5CC),
                          ],
                        ),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.55),
                          width: 1.0,
                        ),
                      ),
                      child: Center(
                        child: CustomPaint(
                          size: const Size(44, 54),
                          painter: _ClayBookmarkRibbonPainter(),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Text(
              'No bookmarks saved yet',
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: const Color(0xFF3E246C),
              ),
            ),
            const SizedBox(height: 10),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 290),
              child: Text(
                'Tap the bookmark icon while listening to save notable moments, quotes, or timestamps.',
                textAlign: TextAlign.center,
                style: GoogleFonts.inter(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w500,
                  color: const Color(0xFF2B223C),
                  height: 1.45,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFilterPill(String cat, String label) {
    final isSelected = _activeCategory == cat;
    return Semantics(
      button: true,
      selected: isSelected,
      label: label,
      child: GestureDetector(
        onTap: () => setState(() => _activeCategory = cat),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: isSelected
                  ? const [
                      Color(0xFF5D429E),
                      Color(0xFF3E2771),
                    ]
                  : const [
                      Color(0xFFFEFCFF),
                      Color(0xFFEEE7FA),
                      Color(0xFFE0D5F3),
                    ],
            ),
            border: Border.all(
              color: isSelected
                  ? Colors.white.withValues(alpha: 0.25)
                  : Colors.white.withValues(alpha: 0.94),
              width: 1.1,
            ),
            boxShadow: [
              BoxShadow(
                color: isSelected
                    ? const Color(0xFF3E2771).withValues(alpha: 0.36)
                    : const Color(0xFF8C7AB8).withValues(alpha: 0.22),
                blurRadius: 10,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (isSelected) ...[
                const Icon(
                  Icons.check_rounded,
                  size: 15,
                  color: Colors.white,
                ),
                const SizedBox(width: 6),
              ],
              Text(
                label,
                style: GoogleFonts.inter(
                  fontSize: 12.5,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                  color: isSelected ? Colors.white : const Color(0xFF281A45),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ClayBackCircleButton extends StatelessWidget {
  final VoidCallback onTap;

  const _ClayBackCircleButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Back',
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color(0xFFF6F2FD),
                Color(0xFFDAD0F2),
                Color(0xFFC6B6E9),
              ],
            ),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.88),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF8C7AB8).withValues(alpha: 0.28),
                blurRadius: 12,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          child: const Icon(
            Icons.arrow_back_rounded,
            color: Color(0xFF472B7A),
            size: 20,
          ),
        ),
      ),
    );
  }
}

class _ClayBookmarkRibbonPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    const r = 8.0;

    final path = Path()
      ..moveTo(r, 0)
      ..lineTo(w - r, 0)
      ..quadraticBezierTo(w, 0, w, r)
      ..lineTo(w, h - 4)
      ..quadraticBezierTo(w, h + 1, w - 5, h - 2)
      ..lineTo(w * 0.5, h * 0.78)
      ..lineTo(5, h - 2)
      ..quadraticBezierTo(0, h + 1, 0, h - 4)
      ..lineTo(0, r)
      ..quadraticBezierTo(0, 0, r, 0)
      ..close();

    // Soft drop shadow
    canvas.drawShadow(
      path.shift(const Offset(0, 3)),
      const Color(0xFFB5663C).withValues(alpha: 0.55),
      8,
      false,
    );

    final rect = Rect.fromLTWH(0, 0, w, h);
    final fillPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Color(0xFFFFCBA8),
          Color(0xFFF5A377),
          Color(0xFFDF8154),
        ],
      ).createShader(rect);
    canvas.drawPath(path, fillPaint);

    // Subtle specular rim
    final borderPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1
      ..color = Colors.white.withValues(alpha: 0.55);
    canvas.drawPath(path, borderPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _BookmarksDecorations extends StatelessWidget {
  const _BookmarksDecorations();

  @override
  Widget build(BuildContext context) {
    return const Stack(
      children: [
        Positioned(
          top: 96,
          right: 48,
          child: _BookmarkStar(size: 13, color: Color(0xFFE97D6B)),
        ),
        Positioned(
          top: 230,
          right: 44,
          child: _BookmarkStar(size: 14, color: Color(0xFFF6CB46)),
        ),
        Positioned(
          bottom: 290,
          left: 20,
          child: _BookmarkStar(size: 13, color: Color(0xFFE97D6B)),
        ),
        Positioned(
          bottom: 120,
          right: 54,
          child: _BookmarkStar(size: 16, color: Color(0xFFE97D6B)),
        ),
        Positioned(
          bottom: 144,
          right: 72,
          child: _BookmarkStar(size: 10, color: Color(0xFFF6CB46)),
        ),
      ],
    );
  }
}

class _BookmarkStar extends StatelessWidget {
  final double size;
  final Color color;

  const _BookmarkStar({required this.size, required this.color});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _BookmarkStarPainter(color: color),
    );
  }
}

class _BookmarkStarPainter extends CustomPainter {
  final Color color;

  _BookmarkStarPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final path = Path()
      ..moveTo(cx, 0)
      ..quadraticBezierTo(cx, cy, size.width, cy)
      ..quadraticBezierTo(cx, cy, cx, size.height)
      ..quadraticBezierTo(cx, cy, 0, cy)
      ..quadraticBezierTo(cx, cy, cx, 0)
      ..close();

    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _BookmarkStarPainter oldDelegate) =>
      oldDelegate.color != color;
}
