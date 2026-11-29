import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/widgets/book_cover.dart';
import '../../../../shared/models/book.dart';

class BookGridCard extends StatelessWidget {
  final Book book;
  final bool useWarmPeach;

  const BookGridCard({
    super.key,
    required this.book,
    this.useWarmPeach = true,
  });

  @override
  Widget build(BuildContext context) {
    final cardColors = useWarmPeach
        ? const [Color(0xFFF9DFC3), Color(0xFFF2C89D)]
        : const [Color(0xFFFCF8DE), Color(0xFFF5ECC1)];

    return GestureDetector(
      onTap: () => context.push('/book/${book.id}'),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: cardColors,
          ),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.78),
            width: 1.3,
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF5B459E).withValues(alpha: 0.14),
              blurRadius: 16,
              offset: const Offset(0, 7),
            ),
            BoxShadow(
              color: Colors.white.withValues(alpha: 0.5),
              blurRadius: 3,
              offset: const Offset(-1, -1),
            ),
          ],
        ),
        padding: const EdgeInsets.fromLTRB(11, 11, 11, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 3D Book Cover with Status Pill & Audio Indicator
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF3E296C).withValues(alpha: 0.22),
                          blurRadius: 10,
                          offset: const Offset(0, 5),
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: BookCover(
                        book: book,
                        borderRadius: 14,
                        fit: BoxFit.cover,
                        elevation: 0,
                      ),
                    ),
                  ),

                  // Reading Status Badge (Dark Plum Pill)
                  Positioned(
                    top: 6,
                    left: 6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xD91E1338),
                        borderRadius: BorderRadius.circular(999),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.18),
                            blurRadius: 4,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Text(
                        book.status.shortLabel,
                        style: GoogleFonts.inter(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),

                  // Audio indicator if available
                  if (book.formats.contains(BookFormat.audiobook))
                    Positioned(
                      bottom: 6,
                      right: 6,
                      child: Container(
                        padding: const EdgeInsets.all(5),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [Color(0xFF6B92FA), Color(0xFF4371EB)],
                          ),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.75),
                            width: 1,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF2B4FC0).withValues(alpha: 0.35),
                              blurRadius: 5,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: const Icon(
                          Icons.headphones_rounded,
                          color: Colors.white,
                          size: 11,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 10),

            // Book Title
            Text(
              book.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.inter(
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
                color: const Color(0xFF281B45),
              ),
            ),
            const SizedBox(height: 2),

            // Book Author
            Text(
              book.author,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.inter(
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
                color: const Color(0xFF5D4D7B),
              ),
            ),
            const SizedBox(height: 5),

            // Star Rating on Card
            Row(
              children: [
                const Icon(
                  Icons.star_rounded,
                  size: 15,
                  color: Color(0xFFF6B730),
                ),
                const SizedBox(width: 4),
                Text(
                  (book.rating != null && book.rating! > 0)
                      ? book.rating!.toStringAsFixed(1)
                      : (book.avgRating != null
                          ? book.avgRating!.toStringAsFixed(1)
                          : 'Unrated'),
                  style: GoogleFonts.inter(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF281B45),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
