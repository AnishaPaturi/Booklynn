import '../../../audiobook/presentation/providers/audiobook_library_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/widgets/book_cover.dart';
import '../../../../core/widgets/clay_components.dart';
import '../../../../shared/models/book.dart';
import '../../../../shared/services/providers.dart';

class DeletedBooksScreen extends ConsumerWidget {
  const DeletedBooksScreen({super.key});

  Future<void> _restoreBook(
      BuildContext context, WidgetRef ref, Book book) async {
    try {
      if (book.id.startsWith('local-audio:')) {
        await ref.read(audiobookLibraryProvider.notifier).restoreAudiobook(
              book.id.substring('local-audio:'.length),
            );
      } else {
        await ref.read(booksProvider.notifier).restoreBook(book.id);
      }
      if (context.mounted) {
        final target = book.previousStatus?.label ?? 'Library';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '"${book.title}" restored to $target',
              style: GoogleFonts.inter(
                color: Colors.white,
                fontWeight: FontWeight.w500,
              ),
            ),
            backgroundColor: const Color(0xFF171322),
            behavior: SnackBarBehavior.floating,
            margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to restore book: $e'),
            backgroundColor: const Color(0xFF8B2635),
            behavior: SnackBarBehavior.floating,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          ),
        );
      }
    }
  }

  Future<void> _confirmPermanentDelete(
      BuildContext context, WidgetRef ref, Book book) async {
    final confirmed = await showDialog<bool>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.48),
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        insetPadding: const EdgeInsets.symmetric(horizontal: 28),
        contentPadding: EdgeInsets.zero,
        content: Container(
          padding: const EdgeInsets.fromLTRB(24, 26, 24, 22),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            gradient: const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color(0xFFFDF9EC),
                Color(0xFFF6EFDA),
              ],
            ),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.92),
              width: 1.5,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.28),
                blurRadius: 28,
                offset: const Offset(0, 14),
              ),
              BoxShadow(
                color: const Color(0xFFD5CBB5).withValues(alpha: 0.45),
                blurRadius: 4,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ShaderMask(
                blendMode: BlendMode.srcIn,
                shaderCallback: (bounds) => const LinearGradient(
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                  colors: [
                    Color(0xFF4F3187),
                    Color(0xFF6B2E6B),
                    Color(0xFFA62936),
                  ],
                  stops: [0.0, 0.58, 1.0],
                ).createShader(bounds),
                child: Text(
                  'DELETE FOREVER?',
                  style: GoogleFonts.inter(
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.3,
                    color: Colors.white,
                    shadows: [
                      Shadow(
                        color: const Color(0xFF3E266B).withValues(alpha: 0.25),
                        offset: const Offset(0, 2),
                        blurRadius: 4,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Are you sure you want to permanently delete "${book.title}" and all its reading data and files? This cannot be undone.',
                style: GoogleFonts.inter(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: const Color(0xFF1F1A29),
                  height: 1.42,
                ),
              ),
              const SizedBox(height: 22),
              Row(
                children: [
                  Expanded(
                    flex: 4,
                    child: GestureDetector(
                      onTap: () => Navigator.of(ctx).pop(false),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(999),
                          gradient: const LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Color(0xFFFFFFFF),
                              Color(0xFFEDE6FB),
                              Color(0xFFDFD4F5),
                            ],
                          ),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.95),
                            width: 1.2,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF8C7AB8)
                                  .withValues(alpha: 0.28),
                              blurRadius: 10,
                              offset: const Offset(0, 5),
                            ),
                          ],
                        ),
                        child: Center(
                          child: Text(
                            'Cancel',
                            style: GoogleFonts.inter(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w600,
                              color: const Color(0xFF1F1634),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 6,
                    child: GestureDetector(
                      onTap: () => Navigator.of(ctx).pop(true),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(999),
                          gradient: const LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Color(0xFFA62733),
                              Color(0xFF881923),
                              Color(0xFF6B1119),
                            ],
                          ),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.28),
                            width: 1.0,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF6B1119)
                                  .withValues(alpha: 0.42),
                              blurRadius: 12,
                              offset: const Offset(0, 5),
                            ),
                          ],
                        ),
                        child: Center(
                          child: Text(
                            'Delete Forever',
                            style: GoogleFonts.inter(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );

    if (confirmed == true && context.mounted) {
      try {
        if (book.id.startsWith('local-audio:')) {
          await ref
              .read(audiobookLibraryProvider.notifier)
              .permanentlyDeleteAudiobook(
                book.id.substring('local-audio:'.length),
              );
        } else {
          await ref.read(booksProvider.notifier).permanentlyDeleteBook(book.id);
        }
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                '"${book.title}" was permanently removed.',
                style: GoogleFonts.inter(
                  color: Colors.white,
                  fontWeight: FontWeight.w500,
                ),
              ),
              backgroundColor: const Color(0xFF171322),
              behavior: SnackBarBehavior.floating,
              margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20)),
            ),
          );
        }
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Failed to permanently delete: $e'),
              backgroundColor: const Color(0xFF8B2635),
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20)),
            ),
          );
        }
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final deletedAudio = ref.watch(audiobookLibraryProvider).allBooks.where(
          (audio) =>
              audio.deletedAt != null &&
              audio.deletedAt!.add(Book.trashRetention).isAfter(DateTime.now()),
        );
    final deletedAsync = ref.watch(deletedBooksProvider).whenData((books) => [
          ...books,
          for (final audio in deletedAudio)
            Book(
              id: 'local-audio:${audio.id}',
              title: audio.title,
              author: audio.author,
              genre: '',
              description: audio.description ?? '',
              status: ReadingStatus.deleted,
              progress: 0,
              pages: 0,
              formats: const [BookFormat.audiobook],
              addedAt: audio.dateAdded,
              deletedAt: audio.deletedAt,
              coverColors: const [],
            ),
        ]);
    final isWide = MediaQuery.of(context).size.width >= 800;

    return Scaffold(
      backgroundColor: const Color(0xFFF3EEFC),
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
                    Color(0xFFF4EFFD),
                    Color(0xFFEDE5FA),
                    Color(0xFFEAE1F9),
                  ],
                ),
              ),
            ),
          ),

          // Decorative floating sparkles & confetti accents
          const Positioned.fill(
            child: IgnorePointer(
              child: _ForgottenShelfDecorations(),
            ),
          ),

          // Main content
          SafeArea(
            child: Column(
              children: [
                // Custom 3D Clay Top Bar
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    isWide ? 32 : 20,
                    10,
                    isWide ? 32 : 20,
                    6,
                  ),
                  child: Row(
                    children: [
                      _ClayBackButton(
                        onTap: () => context.canPop()
                            ? context.pop()
                            : context.go('/library'),
                      ),
                      const SizedBox(width: 14),
                      Text(
                        'Trash',
                        style: GoogleFonts.inter(
                          fontSize: 21,
                          fontWeight: FontWeight.w800,
                          color: const Color(0xFF472B7A),
                          letterSpacing: -0.3,
                        ),
                      ),
                    ],
                  ),
                ),

                // Body
                Expanded(
                  child: deletedAsync.when(
                    loading: () => const Center(
                      child: CircularProgressIndicator(
                          color: ClayColors.deepPurple),
                    ),
                    error: (err, _) => Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.error_outline_rounded,
                            size: 48,
                            color: ClayColors.textMuted,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'Could not load deleted books',
                            style: GoogleFonts.inter(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: const Color(0xFF472B7A),
                            ),
                          ),
                          const SizedBox(height: 16),
                          OutlinedButton(
                            onPressed: () =>
                                ref.invalidate(deletedBooksProvider),
                            child: const Text('Retry'),
                          ),
                        ],
                      ),
                    ),
                    data: (books) {
                      if (books.isEmpty) {
                        return Center(
                          child: SingleChildScrollView(
                            physics: const BouncingScrollPhysics(),
                            padding: const EdgeInsets.fromLTRB(32, 16, 32, 48),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                // 3D Clay Cream Book Medallion
                                Container(
                                  width: 152,
                                  height: 152,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    gradient: const LinearGradient(
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                      colors: [
                                        Color(0xFFFFFDF5),
                                        Color(0xFFFAF2DB),
                                        Color(0xFFEDE1C4),
                                      ],
                                      stops: [0.0, 0.55, 1.0],
                                    ),
                                    border: Border.all(
                                      color:
                                          Colors.white.withValues(alpha: 0.95),
                                      width: 2.0,
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: const Color(0xFF7D69AE)
                                            .withValues(alpha: 0.28),
                                        blurRadius: 28,
                                        offset: const Offset(0, 14),
                                      ),
                                      BoxShadow(
                                        color: Colors.black
                                            .withValues(alpha: 0.14),
                                        blurRadius: 10,
                                        offset: const Offset(0, 6),
                                      ),
                                      BoxShadow(
                                        color: Colors.white
                                            .withValues(alpha: 0.85),
                                        blurRadius: 6,
                                        offset: const Offset(0, -3),
                                      ),
                                    ],
                                  ),
                                  child: Stack(
                                    alignment: Alignment.center,
                                    children: [
                                      Transform.translate(
                                        offset: const Offset(0, 1.5),
                                        child: Icon(
                                          Icons.auto_stories_outlined,
                                          size: 74,
                                          color: Colors.white
                                              .withValues(alpha: 0.75),
                                        ),
                                      ),
                                      const Icon(
                                        Icons.auto_stories_outlined,
                                        size: 72,
                                        color: Color(0xFFC2A374),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 30),
                                Text(
                                  'THE FORGOTTEN\nSHELF IS EMPTY',
                                  textAlign: TextAlign.center,
                                  style: GoogleFonts.inter(
                                    fontSize: 27,
                                    fontWeight: FontWeight.w900,
                                    height: 1.12,
                                    letterSpacing: 0.3,
                                    color: const Color(0xFF4F3284),
                                    shadows: [
                                      Shadow(
                                        color: const Color(0xFF3E266B)
                                            .withValues(alpha: 0.25),
                                        offset: const Offset(0, 3),
                                        blurRadius: 7,
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 14),
                                ConstrainedBox(
                                  constraints:
                                      const BoxConstraints(maxWidth: 300),
                                  child: Text(
                                    'Restore a book within 30 days, or delete it permanently now.',
                                    textAlign: TextAlign.center,
                                    style: GoogleFonts.inter(
                                      fontSize: 14,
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

                      return CustomScrollView(
                        physics: const AlwaysScrollableScrollPhysics(
                          parent: BouncingScrollPhysics(),
                        ),
                        slivers: [
                          // Header description
                          SliverPadding(
                            padding: EdgeInsets.fromLTRB(
                              isWide ? 32 : 22,
                              14,
                              isWide ? 32 : 22,
                              18,
                            ),
                            sliver: SliverToBoxAdapter(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Text(
                                        'THE FORGOTTEN SHELF',
                                        style: GoogleFonts.inter(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: 1.1,
                                          color: const Color(0xFF62479E),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      const _ClayInboxBadge(),
                                      const Spacer(),
                                      Icon(
                                        Icons.archive_rounded,
                                        size: 20,
                                        color: const Color(0xFF6343A8)
                                            .withValues(alpha: 0.85),
                                      ),
                                      const SizedBox(width: 12),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  Row(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Flexible(
                                        child: Text(
                                          'BOOKS RESTING\nIN DELETED',
                                          style: GoogleFonts.inter(
                                            fontSize: 29,
                                            fontWeight: FontWeight.w900,
                                            height: 1.08,
                                            letterSpacing: 0.2,
                                            color: const Color(0xFF4E3282),
                                            shadows: [
                                              Shadow(
                                                color: const Color(0xFF3E266B)
                                                    .withValues(alpha: 0.22),
                                                offset: const Offset(0, 3),
                                                blurRadius: 6,
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      const Padding(
                                        padding: EdgeInsets.only(bottom: 4),
                                        child: _FourPointStar(
                                          size: 16,
                                          color: Color(0xFFE97D6B),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 10),
                                  Text(
                                    'Restore your books to return them to their original shelves with all progress intact, or delete forever.',
                                    style: GoogleFonts.inter(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w500,
                                      color: const Color(0xFF2B223C),
                                      height: 1.4,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),

                          // List of Deleted Books
                          SliverPadding(
                            padding: EdgeInsets.fromLTRB(
                              isWide ? 32 : 20,
                              0,
                              isWide ? 32 : 20,
                              32,
                            ),
                            sliver: SliverList(
                              delegate: SliverChildBuilderDelegate(
                                (context, index) {
                                  final book = books[index];
                                  return _DeletedBookCard(
                                    book: book,
                                    onRestore: () =>
                                        _restoreBook(context, ref, book),
                                    onPermanentDelete: () =>
                                        _confirmPermanentDelete(
                                            context, ref, book),
                                  );
                                },
                                childCount: books.length,
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ClayBackButton extends StatelessWidget {
  final VoidCallback onTap;

  const _ClayBackButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Back to Library',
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
                Color(0xFFFFFFFF),
                Color(0xFFF3EEFC),
                Color(0xFFE3D9F6),
              ],
            ),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.9),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF8C7AB8).withValues(alpha: 0.25),
                blurRadius: 12,
                offset: const Offset(0, 5),
              ),
              BoxShadow(
                color: Colors.white.withValues(alpha: 0.8),
                blurRadius: 3,
                offset: const Offset(0, -1),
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

class _ClayInboxBadge extends StatelessWidget {
  const _ClayInboxBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 22,
      height: 18,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(5),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFFFFDF73),
            Color(0xFFF0BC3C),
          ],
        ),
        border:
            Border.all(color: Colors.white.withValues(alpha: 0.7), width: 0.8),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFD49E24).withValues(alpha: 0.35),
            blurRadius: 5,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Center(
        child: Container(
          width: 10,
          height: 3.5,
          decoration: BoxDecoration(
            color: const Color(0xFF9C6B10).withValues(alpha: 0.55),
            borderRadius: BorderRadius.circular(2),
          ),
        ),
      ),
    );
  }
}

class _DeletedBookCard extends StatelessWidget {
  final Book book;
  final VoidCallback onRestore;
  final VoidCallback onPermanentDelete;

  const _DeletedBookCard({
    required this.book,
    required this.onRestore,
    required this.onPermanentDelete,
  });

  @override
  Widget build(BuildContext context) {
    final prevStatusLabel = book.previousStatus?.label ?? 'Want to Read';
    final expiresAt = book.trashExpiresAt;
    final expiryLabel = expiresAt == null
        ? null
        : MaterialLocalizations.of(context)
            .formatMediumDate(expiresAt.toLocal());

    return Container(
      margin: const EdgeInsets.only(bottom: 18),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFFFCF9EA),
            Color(0xFFF7F1DC),
          ],
        ),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.9),
          width: 1.4,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF8A76B8).withValues(alpha: 0.22),
            blurRadius: 20,
            offset: const Offset(0, 10),
          ),
          BoxShadow(
            color: const Color(0xFFD5CBB5).withValues(alpha: 0.45),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 3D Violet Hardcover Book Sleeve
          Container(
            width: 96,
            height: 142,
            padding: const EdgeInsets.fromLTRB(6, 5, 5, 9),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xFF967CE0),
                  Color(0xFF775BC7),
                  Color(0xFF5D43AD),
                ],
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF5D43AD).withValues(alpha: 0.34),
                  blurRadius: 14,
                  offset: const Offset(0, 6),
                ),
                BoxShadow(
                  color: Colors.white.withValues(alpha: 0.3),
                  blurRadius: 2,
                  offset: const Offset(0, -1),
                ),
              ],
            ),
            child: Container(
              padding: const EdgeInsets.only(bottom: 4),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                gradient: const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0xFFD4C5F5),
                    Color(0xFFBBA7E8),
                  ],
                ),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(9),
                child: BookCover(
                  book: book,
                  borderRadius: 9,
                  elevation: 0,
                  aspectRatio: null,
                ),
              ),
            ),
          ),

          const SizedBox(width: 16),

          // Details & Clay Actions
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  book.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: const Color(0xFF4C307F),
                    height: 1.15,
                    letterSpacing: -0.2,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  book.author,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w500,
                    color: const Color(0xFF6B5A94),
                  ),
                ),
                const SizedBox(height: 8),

                // Peach 3D Clay "Previously" Tag
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(999),
                    gradient: const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Color(0xFFFDE3C5),
                        Color(0xFFF5C99A),
                      ],
                    ),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.65),
                      width: 0.8,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFFD9A36C).withValues(alpha: 0.25),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.schedule_rounded,
                        size: 13.5,
                        color: Color(0xFF7D5636),
                      ),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          'Previously: $prevStatusLabel',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.inter(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: const Color(0xFF472C16),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                if (expiryLabel != null) ...[
                  Text('Permanently deletes $expiryLabel'),
                  const SizedBox(height: 8),
                ],
                // 3D Clay Restore Pill Button
                GestureDetector(
                  onTap: onRestore,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 20, vertical: 10),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(18),
                      gradient: const LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Color(0xFFFDFBFF),
                          Color(0xFFECE4FB),
                          Color(0xFFDED3F5),
                        ],
                      ),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.95),
                        width: 1.2,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color:
                              const Color(0xFF8C7AB8).withValues(alpha: 0.28),
                          blurRadius: 12,
                          offset: const Offset(0, 5),
                        ),
                        BoxShadow(
                          color: Colors.white.withValues(alpha: 0.7),
                          blurRadius: 2,
                          offset: const Offset(0, -1),
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.restore_rounded,
                          size: 18,
                          color: Color(0xFF3E2968),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Restore',
                          style: GoogleFonts.inter(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: const Color(0xFF281A45),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),

                // Delete Forever Link
                GestureDetector(
                  onTap: onPermanentDelete,
                  behavior: HitTestBehavior.opaque,
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.delete_rounded,
                          size: 17,
                          color: Color(0xFFCF584E),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'Delete Forever',
                          style: GoogleFonts.inter(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: const Color(0xFF8D2A24),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ForgottenShelfDecorations extends StatelessWidget {
  const _ForgottenShelfDecorations();

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        // Top-right yellow & lilac sparkles and tiny pill confetti
        const Positioned(
          top: 98,
          right: 26,
          child: _FourPointStar(size: 18, color: Color(0xFFF6CB46)),
        ),
        const Positioned(
          top: 146,
          right: 24,
          child: _FourPointStar(size: 12, color: Color(0xFFC7B8EB)),
        ),
        Positioned(
          top: 86,
          right: 78,
          child: Transform.rotate(
            angle: -0.6,
            child: Container(
              width: 12,
              height: 4,
              decoration: BoxDecoration(
                color: const Color(0xFFCBBEEB),
                borderRadius: BorderRadius.circular(99),
              ),
            ),
          ),
        ),
        Positioned(
          top: 108,
          right: 60,
          child: Transform.rotate(
            angle: 0.4,
            child: Container(
              width: 10,
              height: 4,
              decoration: BoxDecoration(
                color: const Color(0xFFD5C8F0),
                borderRadius: BorderRadius.circular(99),
              ),
            ),
          ),
        ),
        // Mid-page sparkles flanking the cards
        const Positioned(
          top: 295,
          left: 16,
          child: _FourPointStar(size: 12, color: Color(0xFFC8B9EC)),
        ),
        const Positioned(
          top: 300,
          right: 16,
          child: _FourPointStar(size: 15, color: Color(0xFFF4C84D)),
        ),
        const Positioned(
          top: 560,
          left: 14,
          child: _FourPointStar(size: 11, color: Color(0xFFF2C85B)),
        ),
        const Positioned(
          top: 560,
          right: 14,
          child: _FourPointStar(size: 14, color: Color(0xFFE97E6B)),
        ),
      ],
    );
  }
}

class _FourPointStar extends StatelessWidget {
  final double size;
  final Color color;

  const _FourPointStar({required this.size, required this.color});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _FourPointStarPainter(color: color),
    );
  }
}

class _FourPointStarPainter extends CustomPainter {
  final Color color;

  _FourPointStarPainter({required this.color});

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

    final paint = Paint()..color = color;
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _FourPointStarPainter oldDelegate) =>
      oldDelegate.color != color;
}
