import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../features/bookshelf/presentation/widgets/bookshelf_book_spine.dart';
import '../../features/library/theme/bookshelf_theme.dart';
import '../../shared/models/book.dart';

/// Lightweight, non-duplicating 3D projection of an authoritative [Book]
/// record for Booklynn's shared Three.js bookshelf & reading scenes.
class VirtualBookSpec {
  const VirtualBookSpec({
    required this.bookId,
    required this.editionKey,
    required this.title,
    required this.author,
    required this.genre,
    required this.status,
    required this.progress,
    required this.pages,
    required this.currentPage,
    required this.widthM,
    required this.heightM,
    required this.thicknessM,
    required this.frontColorHex,
    required this.spineColorHex,
    required this.backColorHex,
    required this.foilColorHex,
    required this.spineDarkText,
    this.coverImageUrl,
    this.dnfReason,
    this.startDate,
    this.completionDate,
    this.dnfDate,
    this.rereadCount = 0,
  });

  final String bookId;
  final String editionKey;
  final String title;
  final String author;
  final String genre;
  final ReadingStatus status;
  final double progress;
  final int pages;
  final int currentPage;
  final double widthM;
  final double heightM;
  final double thicknessM;
  final String frontColorHex;
  final String spineColorHex;
  final String backColorHex;
  final String foilColorHex;
  final bool spineDarkText;
  final String? coverImageUrl;
  final String? dnfReason;
  final DateTime? startDate;
  final DateTime? completionDate;
  final DateTime? dnfDate;
  final int rereadCount;

  bool get hasBookmark =>
      status == ReadingStatus.currentlyReading ||
      (status == ReadingStatus.dnf && progress > 0.01);

  double get bookmarkFraction => progress.clamp(0.02, 0.98);

  factory VirtualBookSpec.fromBook(
    Book book, {
    String? baseUrl,
    double? heightScaleOverride,
  }) {
    final seed = BookshelfBookSpine.editionSeed(book);
    final palette = BookshelfTheme.paletteForId(book.id);
    final baseColor = book.coverColors.isNotEmpty
        ? book.coverColors.first
        : palette.base;
    final secondaryColor = book.coverColors.length > 1
        ? book.coverColors[1]
        : Color.lerp(baseColor, const Color(0xFF1E1733), 0.25)!;

    final effectivePages = book.pages > 0 ? book.pages : 240;
    final normalizedPages = ((effectivePages - 100) / 700).clamp(0.0, 1.0);
    final heightFactor =
        heightScaleOverride ?? BookshelfBookSpine.heightFactorFor(book);

    // Real-world meter scale (approx. 20–25cm tall paperback/hardcover)
    final heightM = (0.24 * heightFactor).clamp(0.185, 0.275);
    final widthM = (0.145 + (seed % 4) * 0.008).clamp(0.14, 0.175);
    final thicknessM =
        (0.024 + normalizedPages * 0.028 + ((seed % 3) * 0.004))
            .clamp(0.022, 0.058);

    final darkSpine =
        ThemeData.estimateBrightnessForColor(palette.base) == Brightness.light;
    final foilColor =
        darkSpine ? const Color(0xFF2B234A) : const Color(0xFFF3D58D);

    final rawCover = book.effectiveCoverUrl;
    String? resolvedCover;
    if (rawCover != null && rawCover.isNotEmpty) {
      if (rawCover.startsWith('http://') ||
          rawCover.startsWith('https://') ||
          rawCover.startsWith('data:')) {
        resolvedCover = rawCover;
      } else if (baseUrl != null && baseUrl.isNotEmpty && rawCover.startsWith('/')) {
        resolvedCover = '$baseUrl$rawCover';
      }
    }

    return VirtualBookSpec(
      bookId: book.id,
      editionKey: bookEditionIdentity(book.title, book.author) ?? book.id,
      title: book.title,
      author: book.author,
      genre: book.genre,
      status: book.status,
      progress: book.progress.clamp(0.0, 1.0),
      pages: effectivePages,
      currentPage: math.max(0, book.currentPage),
      widthM: widthM,
      heightM: heightM,
      thicknessM: thicknessM,
      frontColorHex: _toCssHex(baseColor),
      spineColorHex: _toCssHex(palette.base),
      backColorHex: _toCssHex(secondaryColor),
      foilColorHex: _toCssHex(foilColor),
      spineDarkText: darkSpine,
      coverImageUrl: resolvedCover,
      dnfReason: book.dnfReason,
      startDate: book.startDate,
      completionDate: book.completionDate,
      dnfDate: book.dnfDate,
      rereadCount: book.rereadCompletions.length,
    );
  }

  Map<String, dynamic> toSceneJson() => {
        'bookId': bookId,
        'title': title,
        'author': author,
        'status': status.name,
        'progress': progress,
        'width': widthM,
        'height': heightM,
        'thickness': thicknessM,
        'frontColor': frontColorHex,
        'spineColor': spineColorHex,
        'backColor': backColorHex,
        'foilColor': foilColorHex,
        'spineDarkText': spineDarkText,
        'hasBookmark': hasBookmark,
        'bookmarkFraction': bookmarkFraction,
        if (coverImageUrl != null) 'coverImageUrl': coverImageUrl,
      };

  static String _toCssHex(Color color) {
    final rgb = color.toARGB32() & 0x00FFFFFF;
    return '#${rgb.toRadixString(16).padLeft(6, '0').toUpperCase()}';
  }
}
