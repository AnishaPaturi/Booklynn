import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'spine_artwork.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/widgets/clay_components.dart';
import '../../../../shared/models/book.dart';
import '../../../library/theme/bookshelf_theme.dart';

class BookshelfBookSpine extends StatelessWidget {
  final Book book;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final double height;
  final double width;
  final bool isSelected;

  const BookshelfBookSpine({
    super.key,
    required this.book,
    required this.onTap,
    this.onLongPress,
    this.height = 150,
    this.width = 36,
    this.isSelected = false,
  });

  @override
  Widget build(BuildContext context) {
    final palette = BookshelfTheme.paletteForId(book.id);
    final baseColor = palette.base;
    final darkerColor = palette.shadow;
    final lighterColor = Color.lerp(baseColor, Colors.white, 0.22)!;

    return Tooltip(
      message: '${book.title}\nby ${book.author}',
      child: GestureDetector(
        onTap: onTap,
        onLongPress: onLongPress,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          width: width,
          height: height,
          margin: const EdgeInsets.symmetric(horizontal: 3),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            gradient: LinearGradient(
              colors: [
                lighterColor,
                baseColor,
                darkerColor,
              ],
              stops: const [0.0, 0.45, 1.0],
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
            ),
            border: Border.all(
              color: isSelected
                  ? const Color(0xFFFFB300)
                  : Colors.white.withValues(alpha: 0.35),
              width: isSelected ? 3.0 : 1.0,
            ),
            boxShadow: [
              BoxShadow(
                color: isSelected
                    ? const Color(0xFFFFB300).withValues(alpha: 0.5)
                    : darkerColor.withValues(alpha: 0.32),
                blurRadius: isSelected ? 10 : 8,
                offset: const Offset(2, 4),
              ),
            ],
          ),
          child: Consumer(builder: (context, ref, _) {
            final art = ref.watch(spineArtworkProvider(book.id)).valueOrNull;
            if (art != null) {
              return ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: SizedBox.expand(
                    child: Image.memory(
                  art,
                  fit: BoxFit.fill,
                  errorBuilder: (_, __, ___) => Center(
                      child: RotatedBox(
                    quarterTurns: 3,
                    child: Text(book.title),
                  )),
                )),
              );
            }
            return Stack(
              children: [
                // Raised 3D clay bands top and bottom
                Positioned(
                  top: 10,
                  left: 0,
                  right: 0,
                  child: Container(
                    height: 4,
                    decoration: BoxDecoration(
                      color: lighterColor.withValues(alpha: 0.7),
                      border: Border(
                        bottom: BorderSide(
                          color: darkerColor.withValues(alpha: 0.45),
                          width: 1,
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  bottom: 11,
                  left: 0,
                  right: 0,
                  child: Container(
                    height: 4,
                    decoration: BoxDecoration(
                      color: lighterColor.withValues(alpha: 0.7),
                      border: Border(
                        bottom: BorderSide(
                          color: darkerColor.withValues(alpha: 0.45),
                          width: 1,
                        ),
                      ),
                    ),
                  ),
                ),

                // Bookmark ribbon
                if (book.status == ReadingStatus.currentlyReading ||
                    book.status == ReadingStatus.wantToRead)
                  Positioned(
                    top: 0,
                    right: 5,
                    child: Container(
                      width: 6,
                      height: 16,
                      decoration: const BoxDecoration(
                        color: ClayColors.coral,
                        borderRadius:
                            BorderRadius.vertical(bottom: Radius.circular(3)),
                      ),
                    ),
                  ),

                // Vertical Spine Title
                Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 20),
                    child: RotatedBox(
                      quarterTurns: 3,
                      child: Text(
                        book.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: Colors.white.withValues(alpha: 0.96),
                          letterSpacing: 0.2,
                          shadows: [
                            Shadow(
                              color: Colors.black.withValues(alpha: 0.3),
                              blurRadius: 2,
                              offset: const Offset(0, 1),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          }),
        ),
      ),
    );
  }
}
