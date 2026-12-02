import 'package:flutter/material.dart';

import '../../../shared/models/book.dart';
import '../../bookshelf/presentation/widgets/bookshelf_book_spine.dart';

class ClayBookSpine extends StatelessWidget {
  final Book book;
  final VoidCallback onTap;
  final double? customHeight;
  final double? customWidth;

  const ClayBookSpine({
    super.key,
    required this.book,
    required this.onTap,
    this.customHeight,
    this.customWidth,
  });

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 1.5),
        child: BookshelfBookSpine(
          book: book,
          onTap: onTap,
          width: customWidth ?? BookshelfBookSpine.widthFor(book),
          height:
              customHeight ?? 158 * BookshelfBookSpine.heightFactorFor(book),
        ),
      );
}
