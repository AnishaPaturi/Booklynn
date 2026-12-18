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
import '../../data/models/decor_catalog.dart';
import 'figurine_studio_modal.dart';
import 'shelf_decor_tray_sheet.dart';

class ShelfBookDragPayload {
  final Book book;
  final String sourceShelfId;
  final int sourceIndex;

  const ShelfBookDragPayload({
    required this.book,
    required this.sourceShelfId,
    required this.sourceIndex,
  });
}

class BookshelfSection extends ConsumerWidget {
  final String shelfId;
  final String title;
  final int bookCount;
  final List<Book> books;
  final List<FigurineSpec> figurines;
  final ValueChanged<Book> onBookTap;
  final ValueChanged<Book>? onBookLongPress;
  final ValueChanged<FigurineSpec>? onFigurineTap;
  final VoidCallback? onHeaderTap;
  final VoidCallback? onAddBooksTap;
  final void Function(int oldIndex, int newIndex)? onReorderBook;
  final void Function(ShelfBookDragPayload payload, int targetIndex)?
      onAcceptBookDrop;
  final String? subtitle;
  final IconData? icon;
  final Color? accentColor;
  final BookshelfDecorationType? decorationType;
  final double bookWidth;
  final double bookHeight;
  final EdgeInsetsGeometry padding;

  const BookshelfSection({
    super.key,
    String? shelfId,
    required this.title,
    required this.books,
    required this.onBookTap,
    this.figurines = const [],
    this.bookCount = 0,
    this.onBookLongPress,
    this.onFigurineTap,
    this.onHeaderTap,
    this.onAddBooksTap,
    this.onReorderBook,
    this.onAcceptBookDrop,
    this.subtitle,
    this.icon,
    this.accentColor,
    this.decorationType,
    this.bookWidth = 96,
    this.bookHeight = 144,
    this.padding = const EdgeInsets.symmetric(vertical: 14),
  }) : shelfId = shelfId ?? title;

  factory BookshelfSection.fromModel({
    Key? key,
    required BookshelfModel shelf,
    required List<Book> books,
    List<FigurineSpec> figurines = const [],
    required ValueChanged<Book> onBookTap,
    ValueChanged<Book>? onBookLongPress,
    ValueChanged<FigurineSpec>? onFigurineTap,
    VoidCallback? onHeaderTap,
    VoidCallback? onAddBooksTap,
    void Function(int oldIndex, int newIndex)? onReorderBook,
    void Function(ShelfBookDragPayload payload, int targetIndex)?
        onAcceptBookDrop,
    int decorationSeed = 0,
    double bookWidth = 96,
    double bookHeight = 144,
  }) {
    return BookshelfSection(
      key: key,
      shelfId: 'custom:${shelf.id}',
      title: shelf.name,
      bookCount: shelf.bookCount > 0 ? shelf.bookCount : books.length,
      subtitle: shelf.description,
      icon: shelf.resolveIcon(),
      books: books,
      figurines: figurines,
      onBookTap: onBookTap,
      onBookLongPress: onBookLongPress,
      onFigurineTap: onFigurineTap,
      onHeaderTap: onHeaderTap,
      onAddBooksTap: onAddBooksTap,
      onReorderBook: onReorderBook,
      onAcceptBookDrop: onAcceptBookDrop,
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

    return DragTarget<ShelfBookDragPayload>(
      onWillAcceptWithDetails: (details) =>
          onAcceptBookDrop != null || onReorderBook != null,
      onAcceptWithDetails: (details) {
        final payload = details.data;
        if (payload.sourceShelfId == shelfId) {
          onReorderBook?.call(payload.sourceIndex, books.length);
        } else {
          onAcceptBookDrop?.call(payload, books.length);
        }
      },
      builder: (context, candidateData, _) {
        final isHovering = candidateData.isNotEmpty;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: padding,
          decoration: isHovering
              ? BoxDecoration(
                  color: ClayColors.royalLilac.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: ClayColors.royalLilac.withValues(alpha: 0.7),
                    width: 1.5,
                  ),
                )
              : null,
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
      },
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
              IconButton(
                icon: const Icon(Icons.auto_awesome_outlined, size: 19),
                color: ClayColors.primaryPurple,
                tooltip: 'Decorate shelf',
                onPressed: () => ShelfDecorTraySheet.show(
                  context,
                  shelfId: shelfId,
                  shelfTitle: title,
                  bookCount: books.length,
                ),
                visualDensity: VisualDensity.compact,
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
    final placedDecor = ref
        .watch(shelfDecorProvider)
        .where((d) => d.shelfId == shelfId)
        .toList();
    final decorByGap = <int, List<PlacedShelfDecor>>{};
    for (final d in placedDecor) {
      final gap = d.slotIndex.clamp(0, books.length);
      decorByGap.putIfAbsent(gap, () => []).add(d);
    }

    final displayEntries = <Widget>[];
    final isSpines = sizeSettings.viewMode == 'spines';
    final isHybrid = sizeSettings.viewMode == 'hybrid';
    final usesWoodenShelfBackdrop = isSpines || isHybrid;

    Widget wrapWithShadow(Widget child, double width) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          child,
          Container(
            width: (width * 0.88).clamp(16.0, 96.0),
            height: 4,
            margin: const EdgeInsets.only(top: 1),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(999),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF3E2B66).withValues(alpha: 0.30),
                  blurRadius: 6,
                  spreadRadius: 0.5,
                ),
              ],
            ),
          ),
        ],
      );
    }

    Widget buildDecorSprite(PlacedShelfDecor placed) {
      final item = DecorCatalog.byId(placed.assetId);
      if (item == null) return const SizedBox.shrink();
      final w = item.baseWidth * placed.scale;
      final h = item.baseHeight * placed.scale;
      final sprite = GestureDetector(
        onTap: () => ShelfDecorTraySheet.show(
          context,
          shelfId: shelfId,
          shelfTitle: title,
          bookCount: books.length,
        ),
        child: Tooltip(
          message: '${item.label} (hold to move)',
          child: SizedBox(
            width: w,
            height: h,
            child: Image.asset(
              item.assetPath,
              fit: BoxFit.contain,
              errorBuilder: (_, __, ___) => const Icon(
                Icons.spa_rounded,
                color: ClayColors.primaryPurple,
              ),
            ),
          ),
        ),
      );
      return Align(
        alignment: Alignment.bottomCenter,
        child: LongPressDraggable<ShelfDecorDragPayload>(
          data: ShelfDecorDragPayload(
            existingInstanceId: placed.instanceId,
            assetId: placed.assetId,
            sourceShelfId: shelfId,
          ),
          feedback: Material(
            color: Colors.transparent,
            child: Opacity(opacity: 0.88, child: sprite),
          ),
          childWhenDragging: Opacity(opacity: 0.35, child: sprite),
          child: wrapWithShadow(sprite, w),
        ),
      );
    }

    void addDecorGap(int gapIndex) {
      final itemsAtGap = decorByGap[gapIndex];
      if (itemsAtGap == null) return;
      for (final d in itemsAtGap) {
        displayEntries.add(buildDecorSprite(d));
      }
    }

    addDecorGap(0);

    for (var index = 0; index < books.length; index++) {
      final book = books[index];
      final factor = sizeSettings.factorFor(book.id);
      final isSelected = sizeSettings.selectedBookId == book.id;

      // Hybrid mixes front-facing feature covers (every 4th item) with upright & leaning spines
      final showAsSpine = isSpines || (isHybrid && index % 4 != 0);
      final isLeaning = isHybrid && showAsSpine && index % 4 == 3;

      final currentH = bookHeight *
          factor *
          (showAsSpine ? BookshelfBookSpine.heightFactorFor(book) : 1);
      final currentW = (showAsSpine
              ? BookshelfBookSpine.widthFor(book)
              : bookWidth) *
          factor;

      void handleTap() {
        if (sizeSettings.isResizeModeActive) {
          ref.read(bookSizeProvider.notifier).selectBook(book.id);
        } else {
          onBookTap(book);
        }
      }

      Widget baseTile = AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        decoration: isSelected && !showAsSpine
            ? BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFFFB300), width: 3),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFFFFB300).withValues(alpha: 0.5),
                    blurRadius: 10,
                  ),
                ],
              )
            : null,
        child: showAsSpine
            ? BookshelfBookSpine(
                book: book,
                width: currentW,
                height: currentH,
                isSelected: isSelected,
                onTap: handleTap,
                onLongPress: onBookLongPress != null
                    ? () => onBookLongPress!(book)
                    : null,
              )
            : BookshelfBookItem(
                book: book,
                width: currentW,
                height: currentH,
                onTap: handleTap,
                onLongPress: onBookLongPress != null
                    ? () => onBookLongPress!(book)
                    : null,
              ),
      );

      if (isLeaning) {
        baseTile = Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3),
          child: Transform.rotate(
            angle: -0.075,
            alignment: Alignment.bottomCenter,
            child: baseTile,
          ),
        );
      }

      Widget bookTile = wrapWithShadow(baseTile, currentW);
      final canDrag = onReorderBook != null || onAcceptBookDrop != null;
      if (canDrag) {
        final dragPayload = ShelfBookDragPayload(
          book: book,
          sourceShelfId: shelfId,
          sourceIndex: index,
        );
        bookTile = DragTarget<ShelfBookDragPayload>(
          onWillAcceptWithDetails: (details) =>
              details.data.book.id != book.id ||
              details.data.sourceShelfId != shelfId,
          onAcceptWithDetails: (details) {
            final incoming = details.data;
            if (incoming.sourceShelfId == shelfId) {
              onReorderBook?.call(incoming.sourceIndex, index);
            } else {
              onAcceptBookDrop?.call(incoming, index);
            }
          },
          builder: (context, hovering, _) {
            return Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (hovering.isNotEmpty)
                  Container(
                    width: 4,
                    height: currentH,
                    margin: const EdgeInsets.only(right: 4),
                    decoration: BoxDecoration(
                      color: ClayColors.royalLilac,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                LongPressDraggable<ShelfBookDragPayload>(
                  data: dragPayload,
                  feedback: Material(
                    color: Colors.transparent,
                    child: Opacity(
                      opacity: 0.88,
                      child: Transform.scale(scale: 1.05, child: baseTile),
                    ),
                  ),
                  childWhenDragging: Opacity(opacity: 0.35, child: baseTile),
                  child: wrapWithShadow(baseTile, currentW),
                ),
              ],
            );
          },
        );
      }

      final innerBookTile = bookTile;
      bookTile = DragTarget<ShelfDecorDragPayload>(
        onWillAcceptWithDetails: (_) => true,
        onAcceptWithDetails: (details) {
          final p = details.data;
          if (p.existingInstanceId != null) {
            ref
                .read(shelfDecorProvider.notifier)
                .moveDecor(p.existingInstanceId!, index + 1);
          } else {
            ref.read(shelfDecorProvider.notifier).addDecor(
                  shelfId: shelfId,
                  assetId: p.assetId,
                  slotIndex: index + 1,
                );
          }
        },
        builder: (_, hoveringDecor, __) => Container(
          padding: EdgeInsets.only(right: hoveringDecor.isNotEmpty ? 12 : 0),
          child: innerBookTile,
        ),
      );

      displayEntries.add(Align(
        alignment: Alignment.bottomCenter,
        child: bookTile,
      ));
      addDecorGap(index + 1);
    }

    for (final fig in figurines) {
      displayEntries.add(Align(
        alignment: Alignment.bottomCenter,
        child: GestureDetector(
          onTap: onFigurineTap != null ? () => onFigurineTap!(fig) : null,
          child: Tooltip(
            message: fig.characterName,
            child: wrapWithShadow(RiggedFigurineWidget(spec: fig, size: 92), 68),
          ),
        ),
      ));
    }

    if (placedDecor.isEmpty && decorationType != null) {
      displayEntries.add(Align(
        alignment: Alignment.bottomCenter,
        child: wrapWithShadow(
          BookshelfDecoration(type: decorationType!, scale: 0.95),
          56,
        ),
      ));
    }

    // Maximum shelf container height to accommodate resized books without clipping
    final maxShelfHeight = isSpines && !sizeSettings.isResizeModeActive
        ? books.fold(bookHeight, (height, book) {
              final scaled = bookHeight * sizeSettings.factorFor(book.id);
              return scaled > height ? scaled : height;
            }) +
            14
        : (bookHeight * 1.45) + 14;

    return DragTarget<ShelfDecorDragPayload>(
      onWillAcceptWithDetails: (_) => true,
      onAcceptWithDetails: (details) {
        final p = details.data;
        if (p.existingInstanceId != null) {
          ref
              .read(shelfDecorProvider.notifier)
              .moveDecor(p.existingInstanceId!, books.length);
        } else {
          ref.read(shelfDecorProvider.notifier).addDecor(
                shelfId: shelfId,
                assetId: p.assetId,
                slotIndex: books.length,
              );
        }
      },
      builder: (context, _, __) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Stack(
            alignment: Alignment.bottomCenter,
            children: [
              Container(
                height: maxShelfHeight,
                decoration: usesWoodenShelfBackdrop
                    ? const BoxDecoration(
                        borderRadius:
                            BorderRadius.vertical(top: Radius.circular(14)),
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Color(0xFFF0E5FA),
                            Color(0xFFFAF8FF),
                            Color(0xFFE6D8F2),
                          ],
                        ),
                      )
                    : null,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(8, 0, 8, 2),
                  itemCount: displayEntries.length,
                  separatorBuilder: (_, __) => SizedBox(
                    width: isSpines ? 3 : (isHybrid ? 8 : 14),
                  ),
                  itemBuilder: (_, idx) => displayEntries[idx],
                ),
              ),
            ],
          ),
          _buildLilacShelfPlank(spines: usesWoodenShelfBackdrop),
        ],
      ),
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
    return CustomPaint(
      foregroundPainter: _PlankGrainPainter(spines: spines),
      child: Container(
        height: spines ? 14 : 16,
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
      ),
    );
  }
}

class _PlankGrainPainter extends CustomPainter {
  final bool spines;
  const _PlankGrainPainter({required this.spines});

  @override
  void paint(Canvas canvas, Size size) {
    final topRim = Paint()
      ..color = Colors.white.withValues(alpha: spines ? 0.55 : 0.45)
      ..strokeWidth = 1.2;
    canvas.drawLine(
      Offset(12, 1.5),
      Offset(size.width - 12, 1.5),
      topRim,
    );
    final bottomLip = Paint()
      ..color = const Color(0xFF5D448E).withValues(alpha: 0.24)
      ..strokeWidth = 1.4;
    canvas.drawLine(
      Offset(10, size.height - 1.5),
      Offset(size.width - 10, size.height - 1.5),
      bottomLip,
    );
  }

  @override
  bool shouldRepaint(covariant _PlankGrainPainter oldDelegate) =>
      oldDelegate.spines != spines;
}
