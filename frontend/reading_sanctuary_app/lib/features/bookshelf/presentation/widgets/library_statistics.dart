import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/widgets/clay_components.dart';
import '../../../../shared/models/book.dart';

class LibraryStatistics extends StatefulWidget {
  final int totalBooks;
  final int readCount;
  final int readingCount;
  final int? wantToReadCount;
  final int? totalShelves;
  final List<Book> allBooks;

  const LibraryStatistics({
    super.key,
    required this.totalBooks,
    int? readCount,
    int? readingCount,
    this.wantToReadCount,
    this.totalShelves,
    int? readThisYear,
    this.allBooks = const [],
  })  : readCount = readCount ?? readThisYear ?? 0,
        readingCount = readingCount ?? 0;

  @override
  State<LibraryStatistics> createState() => _LibraryStatisticsState();
}

class _LibraryStatisticsState extends State<LibraryStatistics> {
  bool _isExpanded = false;

  @override
  Widget build(BuildContext context) {
    final total = widget.totalBooks;
    final completed = widget.readCount;
    final double completionPct =
        total > 0 ? ((completed / total) * 100.0) : 0.0;
    final currentlyReading = widget.readingCount;
    final wantToRead = widget.wantToReadCount ??
        widget.allBooks
            .where((b) =>
                b.status == ReadingStatus.wantToRead ||
                b.status == ReadingStatus.toRead)
            .length;

    final ratedBooks = widget.allBooks
        .where((b) =>
            (b.rating != null && b.rating! > 0) ||
            (b.avgRating != null && b.avgRating! > 0))
        .toList();
    double avgScore = 0.0;
    if (ratedBooks.isNotEmpty) {
      final sum = ratedBooks.fold<double>(
          0.0, (acc, b) => acc + (b.rating ?? b.avgRating ?? 0.0));
      avgScore = sum / ratedBooks.length;
    }

    final Map<String, int> genreCounts = {};
    for (final b in widget.allBooks) {
      final g = b.genre.trim().isNotEmpty ? b.genre.trim() : 'Fiction';
      genreCounts[g] = (genreCounts[g] ?? 0) + 1;
    }
    final int distinctGenres = genreCounts.length;

    String favouriteGenre = 'None';
    int maxGenreCount = 0;
    if (genreCounts.isNotEmpty) {
      final sortedEntries = genreCounts.entries.toList()
        ..sort((a, b) => b.value.compareTo(a.value));
      maxGenreCount = sortedEntries.first.value;
      final topGenres = sortedEntries
          .where((e) => e.value == maxGenreCount)
          .map((e) => e.key)
          .toList();
      favouriteGenre = topGenres.join(' & ');
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final cardWidth = constraints.maxWidth > 600
            ? (constraints.maxWidth - 36) / 4
            : (constraints.maxWidth - 12) / 2;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Top Primary Stats Grid (3D Cream Clay Cards)
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                _buildStatCard(
                  title: total.toString(),
                  subtitle: 'Total Books',
                  icon: Icons.auto_stories_rounded,
                  iconColor: const Color(0xFF7B63D4),
                  badgeBg: const Color(0xFFE7DFFA),
                  width: cardWidth,
                ),
                _buildStatCard(
                  title: completed.toString(),
                  subtitle: 'Completed',
                  icon: Icons.check_circle_outline_rounded,
                  iconColor: const Color(0xFF56B48F),
                  badgeBg: const Color(0xFFDDF3E9),
                  width: cardWidth,
                ),
                _buildStatCard(
                  title: '${completionPct.toStringAsFixed(0)}%',
                  subtitle: 'Completion Rate',
                  icon: Icons.pie_chart_outline_rounded,
                  iconColor: const Color(0xFF5FA6DF),
                  badgeBg: const Color(0xFFDDEEFB),
                  width: cardWidth,
                ),
                _buildStatCard(
                  title: currentlyReading.toString(),
                  subtitle: 'Currently Reading / Listening',
                  subtitleLines: 2,
                  icon: Icons.timelapse_rounded,
                  iconColor: const Color(0xFFE49D56),
                  badgeBg: const Color(0xFFFBE6D0),
                  width: cardWidth,
                ),
              ],
            ),

            const SizedBox(height: 12),

            // Toggle Expand for Secondary Stats (3D Pill)
            GestureDetector(
              onTap: () => setState(() => _isExpanded = !_isExpanded),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(999),
                  gradient: const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color(0xFFFFFFFF),
                      Color(0xFFEDE6FA),
                    ],
                  ),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.94),
                    width: 1.2,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF8C7AB8).withValues(alpha: 0.22),
                      blurRadius: 12,
                      offset: const Offset(0, 5),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        _isExpanded
                            ? 'Hide Deep Statistics ▲'
                            : 'View Deep Bookshelf Statistics ▼',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFF1F1633),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        '${ratedBooks.length} rated · $distinctGenres genres',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.right,
                        style: GoogleFonts.inter(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: const Color(0xFF3D3450),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            if (_isExpanded) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  _buildStatCard(
                    title: wantToRead.toString(),
                    subtitle: 'Want to Read (TBR)',
                    icon: Icons.bookmark_border_rounded,
                    iconColor: const Color(0xFF9C27B0),
                    badgeBg: const Color(0xFFF3DDF7),
                    width: cardWidth,
                  ),
                  _buildStatCard(
                    title: avgScore > 0
                        ? '${avgScore.toStringAsFixed(1)} ★'
                        : 'N/A',
                    subtitle: 'Average Score',
                    icon: Icons.star_rounded,
                    iconColor: const Color(0xFFE5A41C),
                    badgeBg: const Color(0xFFFCF0CF),
                    width: cardWidth,
                  ),
                  _buildStatCard(
                    title: distinctGenres.toString(),
                    subtitle: 'Distinct Genres',
                    icon: Icons.category_rounded,
                    iconColor: const Color(0xFF289688),
                    badgeBg: const Color(0xFFD9F2EE),
                    width: cardWidth,
                  ),
                  _buildStatCard(
                    title: favouriteGenre,
                    subtitle: 'Top Genre ($maxGenreCount books)',
                    icon: Icons.favorite_rounded,
                    iconColor: ClayColors.coralDark,
                    badgeBg: const Color(0xFFFEE1D7),
                    width: cardWidth,
                  ),
                ],
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _buildStatCard({
    required String title,
    required String subtitle,
    required IconData icon,
    required Color iconColor,
    required Color badgeBg,
    required double width,
    int subtitleLines = 1,
  }) {
    return Container(
      width: width,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFFFCF9EA),
            Color(0xFFF5EED8),
          ],
        ),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.94),
          width: 1.3,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF8C7AB8).withValues(alpha: 0.22),
            blurRadius: 16,
            offset: const Offset(0, 7),
          ),
          BoxShadow(
            color: const Color(0xFFD5CBB5).withValues(alpha: 0.4),
            blurRadius: 3,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: const Color(0xFF1B142C),
                    height: 1.1,
                  ),
                ),
              ),
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: badgeBg,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.7),
                    width: 1,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: iconColor.withValues(alpha: 0.16),
                      blurRadius: 5,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Icon(icon, size: 17, color: iconColor),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            subtitle,
            maxLines: subtitleLines,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.inter(
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
              color: const Color(0xFF2B223C),
            ),
          ),
        ],
      ),
    );
  }
}
