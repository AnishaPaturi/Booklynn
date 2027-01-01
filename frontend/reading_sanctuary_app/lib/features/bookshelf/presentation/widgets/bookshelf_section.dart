import 'dart:math' as math;
import '../../application/shelf_slots.dart';
import '../../data/models/shelf_customization.dart';
import 'shelf_cabinet.dart';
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
  final Map<String, BookDisplayOrientation> poses;
  final int? tierStart;
  final int? totalBooks;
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
    this.poses = const {},
    this.tierStart,
    this.totalBooks,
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
          onReorderBook?.call(
              payload.sourceIndex, (tierStart ?? 0) + books.length);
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
              if (tierStart == null) ...[
                _buildShelfHeader(context, count, primaryAccent),
                const SizedBox(height: 12),
              ],
              if (books.isEmpty &&
                  figurines.isEmpty &&
                  !ref
                      .watch(shelfDecorProvider)
                      .any((item) => item.shelfId == shelfId))
                DragTarget<FigurineSpec>(
                  onWillAcceptWithDetails: (details) =>
                      _canAcceptFigurine(details.data),
                  onAcceptWithDetails: (details) =>
                      _openFigurineDrop(context, details.data, 0),
                  builder: (context, candidates, _) =>
                      _buildEmptyShelf(context),
                )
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
                  bookCount: totalBooks ?? books.length,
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

  bool _canAcceptFigurine(FigurineSpec figure) => figure.id != null;

  void _openFigurineDrop(BuildContext context, FigurineSpec figure, int gap) {
    final position = books.isEmpty ? 0.0 : (2.0 * gap / books.length - 1.0);
    FigurineStudioModal.show(
      context,
      shelfId: figure.shelfId,
      destinationShelfId:
          shelfId.startsWith('custom:') ? shelfId.substring(7) : shelfId,
      tierCount: ((totalBooks ?? books.length) / ShelfSlots.perTier)
          .ceil()
          .clamp(1, 1000)
          .toInt(),
      initial: figure.copyWith(
        positionX: position,
        targetTierIndex: (tierStart ?? 0) ~/ ShelfSlots.perTier,
      ),
    );
  }

  Widget _buildActiveShelf(
    BuildContext context,
    WidgetRef ref,
    BookSizeSettings sizeSettings,
  ) {
    final offset = tierStart ?? 0;

    final placedDecor = ref
        .watch(shelfDecorProvider)
        .where((d) =>
            d.shelfId == shelfId &&
            ShelfSlots.includesGap(
                d.slotIndex, offset, books.length, totalBooks ?? books.length))
        .toList();
    final decorByGap = <int, List<PlacedShelfDecor>>{};
    for (final d in placedDecor) {
      final gap = (d.slotIndex - offset).clamp(0, books.length);
      decorByGap.putIfAbsent(gap, () => []).add(d);
    }

    final displayEntries = <Widget>[];
    final isSpines = sizeSettings.viewMode == 'spines';
    final isHybrid = sizeSettings.viewMode == 'hybrid';
    final usesWoodenShelfBackdrop = isSpines || isHybrid;

    Widget wrapWithShadow(Widget child, double width) =>
        ShelfContactShadow(width: width, child: child);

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
          bookCount: totalBooks ?? books.length,
        ),
        child: Tooltip(
          message: '${item.label} (hold to move)',
          child: SizedBox(
            width: w,
            height: h,
            child: Image.asset(
              item.assetPath,
              fit: BoxFit.contain,
              alignment: Alignment.bottomCenter,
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
      displayEntries.add(DragTarget<FigurineSpec>(
        onWillAcceptWithDetails: (details) => _canAcceptFigurine(details.data),
        onAcceptWithDetails: (details) =>
            _openFigurineDrop(context, details.data, gapIndex),
        builder: (context, candidates, rejected) => SizedBox(
          width: candidates.isEmpty ? 6 : 28,
          height: bookHeight,
          child: candidates.isEmpty
              ? null
              : const ColoredBox(color: Color(0x557D5AB5)),
        ),
      ));
      final itemsAtGap = decorByGap[gapIndex];
      if (itemsAtGap == null) return;
      for (final d in itemsAtGap) {
        displayEntries.add(buildDecorSprite(d));
      }
    }

    void addFigures(int slot) {
      for (final fig in figurines) {
        final x = ShelfSlots.figureGap(fig.positionX, books.length);
        if (slot != x) continue;
        final sprite = GestureDetector(
          onTap: onFigurineTap != null ? () => onFigurineTap!(fig) : null,
          child: Tooltip(
            message: '${fig.characterName} (hold to move)',
            triggerMode: TooltipTriggerMode.manual,
            child: wrapWithShadow(
                Padding(
                    padding: EdgeInsets.symmetric(
                        horizontal: fig.scale > 1 ? (fig.scale - 1) * 37 : 0),
                    child: RiggedFigurineWidget(spec: fig, size: 92)),
                68),
          ),
        );
        displayEntries.add(Align(
          alignment: Alignment.bottomCenter,
          child: LongPressDraggable<FigurineSpec>(
            data: fig,
            feedback: Material(
              color: Colors.transparent,
              child: RiggedFigurineWidget(spec: fig, size: 92),
            ),
            childWhenDragging: Opacity(opacity: 0.35, child: sprite),
            child: sprite,
          ),
        ));
      }
    }

    addDecorGap(0);
    addFigures(0);

    for (var index = 0; index < books.length; index++) {
      final book = books[index];
      final factor = sizeSettings.factorFor(book.id);
      final isSelected = sizeSettings.selectedBookId == book.id;

      // Hybrid uses the arrangement/default until this individual placement
      // is tapped. Cover-only and spine-only modes ignore the override.
      final pose = poses[book.id];
      final hybridSpine = sizeSettings.hybridSpineFor(shelfId, book.id) ??
          (pose == null
              ? (offset + index) % 4 != 0
              : pose != BookDisplayOrientation.coverFacing);
      final showAsSpine = isSpines || (isHybrid && hybridSpine);
      final isLeaning = showAsSpine &&
          (pose == BookDisplayOrientation.leaning ||
              (pose == null && isHybrid && (offset + index) % 4 == 3));
      final isStacked = showAsSpine && pose == BookDisplayOrientation.stacked;

      final currentH = bookHeight *
          factor *
          (showAsSpine ? BookshelfBookSpine.heightFactorFor(book) : 1);
      final artworkRatio = showAsSpine
          ? ref.watch(spineAspectRatioProvider(book.id)).valueOrNull
          : null;
      final currentW = artworkRatio != null && artworkRatio.isFinite && artworkRatio > 0
          ? (currentH * artworkRatio).clamp(12.0 * factor, 72.0 * factor).toDouble()
          : (showAsSpine ? BookshelfBookSpine.widthFor(book) : bookWidth) * factor;

      void handleTap() {
        if (sizeSettings.isResizeModeActive) {
          ref.read(bookSizeProvider.notifier).selectBook(book.id);
        } else if (isHybrid) {
          ref.read(bookSizeProvider.notifier).toggleHybridPlacement(
              shelfId, book.id, currentlySpine: showAsSpine);
        } else {
          onBookTap(book);
        }
      }

      final canDrag = (onReorderBook != null || onAcceptBookDrop != null) &&
          !sizeSettings.isResizeModeActive;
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
                onLongPress: !canDrag && onBookLongPress != null
                    ? () => onBookLongPress!(book)
                    : null,
              )
            : BookshelfBookItem(
                book: book,
                width: currentW,
                height: currentH,
                onTap: handleTap,
                onLongPress: !canDrag && onBookLongPress != null
                    ? () => onBookLongPress!(book)
                    : null,
              ),
      );

      // In Hybrid, the book surface is reserved for flipping. Keep access to
      // its existing preview via a separate, labelled action on the cover.
      if (isHybrid && !showAsSpine && !sizeSettings.isResizeModeActive) {
        baseTile = Stack(
          children: [
            baseTile,
            Positioned(
              top: 0,
              left: 0,
              child: IconButton(
                tooltip: 'Open book details',
                onPressed: () => onBookTap(book),
                constraints: const BoxConstraints.tightFor(width: 34, height: 34),
                padding: EdgeInsets.zero,
                style: IconButton.styleFrom(
                    backgroundColor: Colors.black54, foregroundColor: Colors.white),
                icon: const Icon(Icons.open_in_new_rounded, size: 17),
              ),
            ),
          ],
        );
      }
      if (isStacked) {
        baseTile = RotatedBox(quarterTurns: 3, child: baseTile);
      }
      if (isLeaning) {
        baseTile = Padding(
          padding: EdgeInsets.symmetric(
              horizontal: currentH * math.sin(0.075) / 2),
          child: Transform.rotate(
            angle: -0.075,
            alignment: Alignment.bottomCenter,
            child: baseTile,
          ),
        );
      }

      Widget bookTile =
          wrapWithShadow(baseTile, isStacked ? currentH : currentW);
      if (canDrag) {
        final dragPayload = ShelfBookDragPayload(
          book: book,
          sourceShelfId: shelfId,
          sourceIndex: offset + index,
        );
        bookTile = DragTarget<ShelfBookDragPayload>(
          onWillAcceptWithDetails: (details) =>
              details.data.book.id != book.id ||
              details.data.sourceShelfId != shelfId,
          onAcceptWithDetails: (details) {
            final incoming = details.data;
            if (incoming.sourceShelfId == shelfId) {
              onReorderBook?.call(incoming.sourceIndex, offset + index);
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

      final figureDropChild = bookTile;
      bookTile = DragTarget<FigurineSpec>(
        onWillAcceptWithDetails: (details) => _canAcceptFigurine(details.data),
        onAcceptWithDetails: (details) =>
            _openFigurineDrop(context, details.data, index + 1),
        builder: (context, candidates, _) => DecoratedBox(
          decoration: BoxDecoration(
            border: candidates.isNotEmpty
                ? Border.all(color: ClayColors.royalLilac, width: 2)
                : null,
            borderRadius: BorderRadius.circular(8),
          ),
          child: figureDropChild,
        ),
      );

      final innerBookTile = bookTile;
      bookTile = DragTarget<ShelfDecorDragPayload>(
        onWillAcceptWithDetails: (_) => true,
        onAcceptWithDetails: (details) {
          final p = details.data;
          if (p.existingInstanceId != null) {
            ref.read(shelfDecorProvider.notifier).moveDecor(
                p.existingInstanceId!, offset + index + 1,
                shelfId: shelfId);
          } else {
            ref.read(shelfDecorProvider.notifier).addDecor(
                  shelfId: shelfId,
                  assetId: p.assetId,
                  slotIndex: offset + index + 1,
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
      addFigures(index + 1);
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
          ref.read(shelfDecorProvider.notifier).moveDecor(
              p.existingInstanceId!, offset + books.length,
              shelfId: shelfId);
        } else {
          ref.read(shelfDecorProvider.notifier).addDecor(
                shelfId: shelfId,
                assetId: p.assetId,
                slotIndex: offset + books.length,
              );
        }
      },
      builder: (context, _, __) => ShelfCabinet(
        mauve: usesWoodenShelfBackdrop,
        child: SizedBox(
          height: maxShelfHeight.clamp(135.0, double.infinity),
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 2),
            itemCount: displayEntries.length,
            separatorBuilder: (_, __) =>
                SizedBox(width: isSpines || isHybrid ? 0 : 2),
            itemBuilder: (_, idx) => displayEntries[idx],
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyShelf(BuildContext context) {
    return ShelfCabinet(
      child: Container(
        constraints: const BoxConstraints(minHeight: 115),
        alignment: Alignment.center,
        padding: const EdgeInsets.all(12),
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
    );
  }
}
