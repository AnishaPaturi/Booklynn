import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/widgets/book_cover.dart';
import '../../../../core/widgets/clay_components.dart';
import '../../../../shared/models/book.dart';
import '../../../library/theme/bookshelf_theme.dart';
import 'spine_artwork.dart';

class BookshelfBookSpine extends ConsumerWidget {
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

  static int editionSeed(Book book) => book.id.codeUnits
      .fold(0, (seed, code) => (seed * 31 + code) & 0x7fffffff);

  static double widthFor(Book book) => 26 + (editionSeed(book) % 5) * 4.0;

  static double heightFactorFor(Book book) =>
      0.83 + (editionSeed(book) ~/ 5 % 5) * 0.04;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = BookshelfTheme.paletteForId(book.id);
    final art = ref.watch(spineArtworkProvider(book.id)).valueOrNull;
    final radius = BorderRadius.circular(5);
    final hasCover = book.effectiveCoverUrl?.isNotEmpty == true ||
        book.id.startsWith('local-audio:');
    final titleColor =
        ThemeData.estimateBrightnessForColor(palette.base) == Brightness.dark
            ? Colors.white
            : ClayColors.blackberrySlate;

    Widget generatedSpine() => Stack(
          fit: StackFit.expand,
          children: [
            if (hasCover)
              Align(
                alignment: Alignment.bottomCenter,
                child: SizedBox(
                  width: double.infinity,
                  height: height * .28,
                  child: BookCover(
                      book: book,
                      borderRadius: 0,
                      elevation: 0,
                      aspectRatio: null),
                ),
              ),
            Positioned(
              top: 7,
              left: 4,
              right: 4,
              child: Divider(
                  color: titleColor.withValues(alpha: .62), thickness: 1),
            ),
            Positioned.fill(
              top: 16,
              bottom: hasCover ? height * .28 + 5 : 14,
              child: Center(
                child: RotatedBox(
                  quarterTurns: 1,
                  child: Text(
                    book.title,
                    maxLines: width >= 34 ? 2 : 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        fontFamily: 'Nunito',
                        fontWeight: FontWeight.w800,
                        fontSize: width < 26 ? 9 : 11,
                        height: 1.05,
                        color: titleColor),
                  ),
                ),
              ),
            ),
            if (!hasCover)
              Positioned(
                bottom: 7,
                left: 4,
                right: 4,
                child: Divider(
                    color: titleColor.withValues(alpha: .62), thickness: 1),
              ),
          ],
        );

    return Semantics(
      button: true,
      label: book.title,
      child: Tooltip(
        message: book.author.isEmpty
            ? book.title
            : '${book.title} by ${book.author}',
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          width: width,
          height: height,
          decoration: BoxDecoration(
            borderRadius: radius,
            gradient: LinearGradient(
              colors: [palette.highlight, palette.base, palette.shadow],
              stops: const [0, .4, 1],
            ),
            boxShadow: [
              BoxShadow(
                color: palette.shadow.withValues(alpha: .42),
                offset: const Offset(2, 2),
                blurRadius: 5,
              ),
            ],
          ),
          child: Material(
            type: MaterialType.transparency,
            borderRadius: radius,
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              onLongPress: onLongPress,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (art != null)
                    Image.memory(art,
                        fit: BoxFit.cover,
                        gaplessPlayback: true,
                        errorBuilder: (_, __, ___) => generatedSpine())
                  else
                    generatedSpine(),
                  IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: radius,
                        border: Border.all(
                          color: isSelected
                              ? ClayColors.buttercup
                              : Colors.white.withValues(alpha: .36),
                          width: isSelected ? 2 : 1,
                        ),
                        gradient: LinearGradient(
                          colors: [
                            Colors.white.withValues(alpha: .20),
                            Colors.transparent,
                            Colors.black.withValues(alpha: .18)
                          ],
                          stops: const [0, .18, 1],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
