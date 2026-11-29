import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../../core/widgets/book_cover.dart';
import '../../../../shared/models/book.dart';
import '../../../../shared/services/providers.dart';

class RecentlyReadBook {
  final String title;
  final String imagePath;
  final double progress; // 0.0 to 1.0
  final Book? book;

  const RecentlyReadBook({
    required this.title,
    required this.imagePath,
    required this.progress,
    this.book,
  });
}

class RecentlyReadCard extends ConsumerWidget {
  final List<RecentlyReadBook>? books;

  const RecentlyReadCard({super.key, this.books});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    List<RecentlyReadBook> items = books ?? [];
    if (items.isEmpty) {
      final allBooks = ref.watch(booksProvider).valueOrNull ?? [];
      final active = allBooks
          .where((b) =>
              b.progress > 0 || b.status == ReadingStatus.currentlyReading)
          .toList()
        ..sort((a, b) {
          final aTime = a.lastOpenedAt ?? a.addedAt;
          final bTime = b.lastOpenedAt ?? b.addedAt;
          return bTime.compareTo(aTime);
        });
      items = active
          .take(3)
          .map((b) => RecentlyReadBook(
                title: b.title,
                imagePath: 'assets/images/dashboard/book_midnight.png',
                progress: b.progress,
                book: b,
              ))
          .toList();
    }

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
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
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Recently Read',
            style: GoogleFonts.inter(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: const Color(0xFF23173D),
            ),
          ),
          const SizedBox(height: 16),
          if (items.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: Center(
                child: Text(
                  'No recently read books',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: Color(0xFF7D748D),
                  ),
                ),
              ),
            )
          else
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: items
                  .map((b) => Expanded(child: _buildBookItem(context, b)))
                  .toList(),
            ),
        ],
      ),
    );
  }

  Widget _buildBookItem(BuildContext context, RecentlyReadBook book) {
    return GestureDetector(
      onTap: () {
        final router = GoRouter.maybeOf(context);
        if (router == null) return;
        if (book.book != null) {
          router.push('/book/${book.book!.id}');
        } else {
          router.go('/library');
        }
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Column(
          children: [
            // 3D Violet-Framed Book Sleeve
            Container(
              height: 112,
              width: 80,
              padding: const EdgeInsets.fromLTRB(4, 4, 4, 7),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(13),
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color(0xFF9178DB),
                    Color(0xFF6B50BE),
                  ],
                ),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF5C42A8).withValues(alpha: 0.34),
                    blurRadius: 12,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Container(
                padding: const EdgeInsets.only(bottom: 3),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(9),
                  color: const Color(0xFFD5C6F4),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: book.book != null
                      ? BookCover(
                          book: book.book!,
                          fit: BoxFit.cover,
                          borderRadius: 8,
                          elevation: 0,
                          aspectRatio: null,
                        )
                      : Image.asset(
                          book.imagePath,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => Container(
                            color: const Color(0xFF9482E6).withValues(alpha: 0.2),
                            child: const Center(
                              child: Icon(Icons.book, color: Color(0xFF9482E6)),
                            ),
                          ),
                        ),
                ),
              ),
            ),
            const SizedBox(height: 10),

            // Progress bar
            Container(
              width: 72,
              height: 5,
              decoration: BoxDecoration(
                color: const Color(0xFFE0D7F2),
                borderRadius: BorderRadius.circular(999),
              ),
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: book.progress.clamp(0.08, 1.0),
                child: Container(
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF8C73DE), Color(0xFF6A4EC2)],
                    ),
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 7),

            // Title
            Text(
              book.title,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.inter(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: const Color(0xFF23173D),
                height: 1.2,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
