import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/widgets/clay_components.dart';
import '../../../../shared/models/book.dart';
import '../../data/models/bookshelf_model.dart';
import '../providers/book_size_provider.dart';
import 'bookshelf_book_item.dart';
import 'bookshelf_book_spine.dart';
import 'bookshelf_decoration.dart';

class BookshelfSection extends ConsumerWidget {
  final String title;
  final int bookCount;
  final List<Book> books;
  final ValueChanged<Book> onBookTap;
  final ValueChanged<Book>? onBookLongPress;
  final VoidCallback? onHeaderTap;
  final VoidCallback? onAddBooksTap;
  final String? subtitle;
  final IconData? icon;
  final Color? accentColor;
  final BookshelfDecorationType? decorationType;
  final double bookWidth;
  final double bookHeight;
  final EdgeInsetsGeometry padding;

  const BookshelfSection({
    super.key,
    required this.title,
    required this.books,
    required this.onBookTap,
    this.bookCount = 0,
    this.onBookLongPress,
    this.onHeaderTap,
    this.onAddBooksTap,
    this.subtitle,
    this.icon,
    this.accentColor,
    this.decorationType,
    this.bookWidth = 96,
    this.bookHeight = 144,
    this.padding = const EdgeInsets.symmetric(vertical: 14),
  });

  factory BookshelfSection.fromModel({
    Key? key,
    required BookshelfModel shelf,
    required List<Book> books,
    required ValueChanged<Book> onBookTap,
    ValueChanged<Book>? onBookLongPress,
    VoidCallback? onHeaderTap,
    VoidCallback? onAddBooksTap,
    int decorationSeed = 0,
    double bookWidth = 96,
    double bookHeight = 144,
  }) {
    return BookshelfSection(
      key: key,
      title: shelf.name,
      bookCount: shelf.bookCount > 0 ? shelf.bookCount : books.length,
      subtitle: shelf.description,
      icon: shelf.resolveIcon(),
      books: books,
      onBookTap: onBookTap,
      onBookLongPress: onBookLongPress,
      onHeaderTap: onHeaderTap,
      onAddBooksTap: onAddBooksTap,
      decorationType: BookshelfDecorationType
          .values[decorationSeed % BookshelfDecorationType.values.length],
      bookWidth: bookWidth,
      bookHeight: bookHeight,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final count = bookCount > 0 ? bookCount : books.length;
    final primaryAccent = accentColor ?? ClayColors.primaryPurple;
    final sizeSettings = ref.watch(bookSizeProvider);

    return Padding(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildShelfHeader(context, count, primaryAccent),
          const SizedBox(height: 12),
          if (books.isEmpty)
            _buildEmptyShelf(context)
          else
            _buildActiveShelf(context, ref, sizeSettings),
        ],
      ),
    );
  }

  Widget _buildShelfHeader(
      BuildContext context, int count, Color primaryAccent) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: InkWell(
        onTap: onHeaderTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              if (icon != null) ...[
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Color(0xFFFFFFFF),
                        Color(0xFFEBE3FA),
                        Color(0xFFDAD0F2),
                      ],
                    ),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.92),
                      width: 1.1,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF8C7AB8).withValues(alpha: 0.24),
                        blurRadius: 8,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: Icon(
                    icon,
                    size: 18,
                    color: const Color(0xFF6B53CE),
                  ),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.inter(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: const Color(0xFF1E1532),
                              height: 1.1,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 3),
                          decoration: BoxDecoration(
                            color: const Color(0xFFE1D8F4),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            '$count ${count == 1 ? 'book' : 'books'}',
                            style: GoogleFonts.inter(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: const Color(0xFF472B7A),
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (subtitle != null && subtitle!.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(
                          fontSize: 11.5,
                          color: ClayColors.textMuted,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (onAddBooksTap != null)
                IconButton(
                  icon: const Icon(Icons.add_circle_outline_rounded, size: 20),
                  color: ClayColors.primaryPurple,
                  tooltip: 'Add books to shelf',
                  onPressed: onAddBooksTap,
                  visualDensity: VisualDensity.compact,
                ),
              if (onHeaderTap != null)
                const Icon(
                  Icons.arrow_forward_ios_rounded,
                  size: 13,
                  color: ClayColors.primaryPurple,
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildActiveShelf(
    BuildContext context,
    WidgetRef ref,
    BookSizeSettings sizeSettings,
  ) {
    final hasDecoration = decorationType != null;
    final totalItems = books.length + (hasDecoration ? 1 : 0);
    final isSpines = sizeSettings.viewMode == 'spines';

    // Maximum shelf container height to accommodate resized books without clipping
    final maxShelfHeight = isSpines && !sizeSettings.isResizeModeActive
        ? books.fold(bookHeight, (height, book) {
              final scaled = bookHeight * sizeSettings.factorFor(book.id);
              return scaled > height ? scaled : height;
            }) +
            8
        : (bookHeight * 1.45) + 8;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: maxShelfHeight,
          decoration: isSpines
              ? const BoxDecoration(
                  borderRadius: BorderRadius.vertical(top: Radius.circular(14)),
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color(0xFFF0E5FA),
                      Color(0xFFFAF8FF),
                      Color(0xFFE6D8F2)
                    ],
                  ),
                )
              : null,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 8),
            itemCount: totalItems,
            separatorBuilder: (_, __) => SizedBox(width: isSpines ? 3 : 14),
            itemBuilder: (context, index) {
              if (index < books.length) {
                final book = books[index];
                final factor = sizeSettings.factorFor(book.id);
                final isSelected = sizeSettings.selectedBookId == book.id;

                final currentH = bookHeight *
                    factor *
                    (isSpines ? BookshelfBookSpine.heightFactorFor(book) : 1);
                final currentW =
                    (isSpines ? BookshelfBookSpine.widthFor(book) : bookWidth) *
                        factor;

                return Align(
                  alignment: Alignment.bottomCenter,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    decoration: isSelected && !isSpines
                        ? BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                                color: const Color(0xFFFFB300), width: 3),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFFFFB300)
                                    .withValues(alpha: 0.5),
                                blurRadius: 10,
                              ),
                            ],
                          )
                        : null,
                    child: isSpines
                        ? BookshelfBookSpine(
                            book: book,
                            width: currentW,
                            height: currentH,
                            isSelected: isSelected,
                            onTap: () {
                              if (sizeSettings.isResizeModeActive) {
                                ref
                                    .read(bookSizeProvider.notifier)
                                    .selectBook(book.id);
                              } else {
                                onBookTap(book);
                              }
                            },
                            onLongPress: onBookLongPress != null
                                ? () => onBookLongPress!(book)
                                : null,
                          )
                        : BookshelfBookItem(
                            book: book,
                            width: currentW,
                            height: currentH,
                            onTap: () {
                              if (sizeSettings.isResizeModeActive) {
                                ref
                                    .read(bookSizeProvider.notifier)
                                    .selectBook(book.id);
                              } else {
                                onBookTap(book);
                              }
                            },
                            onLongPress: onBookLongPress != null
                                ? () => onBookLongPress!(book)
                                : null,
                          ),
                  ),
                );
              } else {
                return Align(
                  alignment: Alignment.bottomCenter,
                  child: BookshelfDecoration(
                    type: decorationType!,
                    scale: 0.95,
                  ),
                );
              }
            },
          ),
        ),

        // 3D Soft Lilac Tactile Shelf Plank
        _buildLilacShelfPlank(spines: isSpines),
      ],
    );
  }

  Widget _buildEmptyShelf(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          constraints: const BoxConstraints(minHeight: 90),
          alignment: Alignment.center,
          margin: const EdgeInsets.symmetric(horizontal: 4),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.6),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: ClayColors.clayBorder.withValues(alpha: 0.8),
              style: BorderStyle.solid,
            ),
          ),
          child: Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            runSpacing: 4,
            children: [
              Icon(
                Icons.auto_stories_outlined,
                size: 26,
                color: ClayColors.textMuted.withValues(alpha: 0.5),
              ),
              Text(
                'This shelf is empty',
                style: GoogleFonts.inter(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: ClayColors.textMuted,
                ),
              ),
              if (onAddBooksTap != null)
                TextButton(
                  onPressed: onAddBooksTap,
                  child: Text(
                    '+ Add Books',
                    style: GoogleFonts.inter(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: ClayColors.primaryPurple,
                    ),
                  ),
                ),
            ],
          ),
        ),
        _buildLilacShelfPlank(),
      ],
    );
  }

  Widget _buildLilacShelfPlank({bool spines = false}) {
    return Container(
      height: spines ? 12 : 16,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: spines
              ? const [
                  Color(0xFFF8DCCB),
                  Color(0xFFD5AAC6),
                  Color(0xFFA279AE),
                ]
              : const [
                  Color(0xFFD9C9F7),
                  Color(0xFFB79FE5),
                  Color(0xFF9378C8),
                ],
          stops: const [0.0, 0.52, 1.0],
        ),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.65),
          width: 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF6B53A8).withValues(alpha: 0.28),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
    );
  }
}
