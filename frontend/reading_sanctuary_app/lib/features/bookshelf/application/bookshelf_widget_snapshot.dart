import 'dart:io';
import 'dart:convert';
import 'package:flutter/foundation.dart' show kIsWeb;
import '../../../core/widgets/book_cover.dart'
    show CoverImageCache, resolveCoverUrl;
import 'cover_palette_service.dart';
import 'shelf_slots.dart';
import '../presentation/providers/book_size_provider.dart';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../shared/models/book.dart';
import '../data/models/bookshelf_model.dart';
import '../data/models/decor_catalog.dart';
import '../data/models/shelf_customization.dart';
import '../presentation/widgets/figurine_studio_modal.dart';
import '../presentation/widgets/bookshelf_book_spine.dart';

/// One rendered attribute of a book in the shelf snapshot. It carries the real
/// placement, orientation, size and palette of the book.
class ShelfSnapshotBook {
  final String id;
  final String title;
  final String author;
  final BookDisplayOrientation orientation;
  final int tier;
  final double x;
  final double y;
  final double width;
  final double height;
  final List<Color> colors;
  final String? coverPath;

  const ShelfSnapshotBook({
    required this.id,
    required this.title,
    required this.author,
    required this.orientation,
    required this.tier,
    required this.x,
    required this.y,
    required this.width,
    required this.height,
    required this.colors,
    this.coverPath,
  });
}

class ShelfSnapshotDecor {
  final String assetId;
  final String label;
  final int tier;
  final double x;
  final double y;
  final double width;
  final double height;
  final double scale;

  const ShelfSnapshotDecor({
    required this.assetId,
    required this.label,
    required this.tier,
    required this.x,
    required this.y,
    required this.width,
    required this.height,
    required this.scale,
  });
}

class ShelfSnapshotFigurine {
  final String id;
  final String name;
  final String pose;
  final String expression;
  final int tier;
  final double x;
  final double y;
  final double scale;
  final Color hairColor;
  final Color skinColor;
  final Color outfitColor;
  final FigurineSpec spec;

  const ShelfSnapshotFigurine({
    required this.id,
    required this.name,
    required this.pose,
    required this.expression,
    required this.tier,
    required this.x,
    required this.y,
    required this.scale,
    required this.hairColor,
    required this.skinColor,
    required this.outfitColor,
    required this.spec,
  });
}

class ShelfSnapshotScene {
  final String shelfId;
  final String shelfName;
  final int bookCount;
  final ShelfMaterialPreset material;
  final ShelfLightingPreset lighting;
  final Color shelfBase;
  final Color shelfTrim;
  final Color accent;
  final int tierCount;
  final double width;
  final double height;
  final List<ShelfSnapshotBook> books;
  final List<ShelfSnapshotDecor> decor;
  final List<ShelfSnapshotFigurine> figurines;

  const ShelfSnapshotScene({
    required this.shelfId,
    required this.shelfName,
    required this.bookCount,
    required this.material,
    required this.lighting,
    required this.shelfBase,
    required this.shelfTrim,
    required this.accent,
    required this.tierCount,
    required this.width,
    required this.height,
    required this.books,
    required this.decor,
    required this.figurines,
  });

  Map<String, dynamic> toLayoutJson() => {
        'shelfId': shelfId,
        'name': shelfName,
        'bookCount': bookCount,
        'tierCount': tierCount,
        'books': [
          for (final book in books)
            {
              'id': book.id,
              'title': book.title,
              'orientation': book.orientation.key,
              'tier': book.tier,
              'x': book.x,
              'y': book.y,
              'width': book.width,
              'height': book.height,
            },
        ],
        'decor': [
          for (final item in decor)
            {
              'assetId': item.assetId,
              'label': item.label,
              'tier': item.tier,
              'x': item.x,
              'y': item.y,
              'scale': item.scale,
            },
        ],
        'figurines': [
          for (final fig in figurines)
            {
              'id': fig.id,
              'name': fig.name,
              'pose': fig.pose,
              'tier': fig.tier,
              'x': fig.x,
              'y': fig.y,
              'scale': fig.scale,
            },
        ],
      };
}

/// Builds a deterministic layout from the application's real bookshelf data:
/// arrangement config, book sizes, orientations, decor placements and figurine
/// poses. No random book rectangles are generated.
class ShelfSceneBuilder {
  static const double canvasWidth = 900;
  static const double canvasHeight = 620;
  static const int booksPerTier = ShelfSlots.perTier;
  static const int maxTiers = 3;

  static ShelfSnapshotScene build({
    required BookshelfModel shelf,
    required List<Book> books,
    List<PlacedShelfDecor> decor = const [],
    List<FigurineSpec> figurines = const [],
    BookSizeSettings? sizes,
  }) {
    final config = ShelfArrangementConfig.fromBookshelfModel(shelf);
    final placements = <String, BookPlacementSpec>{};
    for (final placement in config.manualPlacements) {
      placements.putIfAbsent(placement.bookId, () => placement);
    }
    final ordered = List<Book>.from(books);
    if (placements.isNotEmpty) {
      ordered.sort((a, b) {
        final pa = placements[a.id];
        final pb = placements[b.id];
        final aOrder =
            pa == null ? 1 << 20 : pa.compartmentIndex * 10000 + pa.orderIndex;
        final bOrder =
            pb == null ? 1 << 20 : pb.compartmentIndex * 10000 + pb.orderIndex;
        return aOrder.compareTo(bOrder);
      });
    }

    final accent = _parseHex(shelf.accentColor) ?? const Color(0xFFD4AF37);
    final topPad = 24.0;
    const sidePad = 26.0;
    const ledgeHeight = 16.0;
    final usableWidth = canvasWidth - sidePad * 2;
    final loadedBooks = ordered.take(maxTiers * booksPerTier).toList();
    final tierCount = math.max(
      1,
      (loadedBooks.length + booksPerTier - 1) ~/ booksPerTier,
    );
    final tierHeight =
        (canvasHeight - topPad - ledgeHeight * tierCount) / tierCount;

    final sceneBooks = <ShelfSnapshotBook>[];
    final sceneDecor = <ShelfSnapshotDecor>[];
    final sceneFigurines = <ShelfSnapshotFigurine>[];

    for (var tier = 0; tier < tierCount; tier++) {
      final tierTop = topPad + tier * (tierHeight + ledgeHeight);
      final baseline = tierTop + tierHeight;
      final tierBooks =
          loadedBooks.skip(tier * booksPerTier).take(booksPerTier).toList();
      final offset = tier * booksPerTier;
      final gapMap = <int, List<PlacedShelfDecor>>{};
      for (final d in decor) {
        if (d.shelfId != shelf.id && d.shelfId != 'custom:${shelf.id}')
          continue;
        if (!ShelfSlots.includesGap(
            d.slotIndex, offset, tierBooks.length, ordered.length)) continue;
        gapMap
            .putIfAbsent(
                (d.slotIndex - offset).clamp(0, tierBooks.length), () => [])
            .add(d);
      }
      final figures = figurines.where((f) =>
          f.shelfId == shelf.id &&
          f.targetTierIndex.clamp(
                  0, math.max(0, (ordered.length - 1) ~/ booksPerTier)) ==
              tier);
      final items = <({
        double width,
        double height,
        Object object,
        BookDisplayOrientation? pose
      })>[];
      for (var i = 0; i <= tierBooks.length; i++) {
        for (final d in gapMap[i] ?? const <PlacedShelfDecor>[]) {
          final catalog = DecorCatalog.byId(d.assetId);
          final scale = d.scale.clamp(.6, 1.5);
          items.add((
            width: (catalog?.baseWidth ?? 56.0) * scale,
            height: (catalog?.baseHeight ?? 62.0) * scale,
            object: d,
            pose: null
          ));
        }
        for (final f in figures.where(
            (f) => ShelfSlots.figureGap(f.positionX, tierBooks.length) == i)) {
          final h = 96 * f.scale.clamp(.6, 1.5);
          items.add((width: h * .78, height: h, object: f, pose: null));
        }
        if (i == tierBooks.length) break;
        final book = tierBooks[i];
        final pose = sizes?.viewMode == 'covers'
            ? BookDisplayOrientation.coverFacing
            : placements[book.id]?.orientation ??
                (sizes?.viewMode == 'hybrid' && i % 4 == 0
                    ? BookDisplayOrientation.coverFacing
                    : BookDisplayOrientation.upright);
        final factor = sizes?.factorFor(book.id) ?? 1.0;
        final thickness = BookshelfBookSpine.widthFor(book);
        final h = (tierHeight - 12) * factor;
        items.add((
          width: pose == BookDisplayOrientation.coverFacing
              ? h * .66
              : pose == BookDisplayOrientation.stacked
                  ? h
                  : thickness * factor,
          height:
              pose == BookDisplayOrientation.stacked ? thickness * factor : h,
          object: book,
          pose: pose
        ));
      }
      final total = items.fold<double>(0, (w, t) => w + t.width + 6);
      final tallest = items.fold<double>(0, (h, t) => math.max(h, t.height));
      final fit = math.min(
          1.0,
          math.min(usableWidth / math.max(1, total),
              (tierHeight - 6) / math.max(1, tallest)));
      var x = sidePad;
      for (final item in items) {
        final w = item.width * fit, h = item.height * fit, y = baseline - h;
        final obj = item.object;
        if (obj is Book) {
          sceneBooks.add(ShelfSnapshotBook(
              id: obj.id,
              title: obj.title,
              author: obj.author,
              orientation: item.pose!,
              tier: tier,
              x: x,
              y: y,
              width: w,
              height: h,
              colors: CoverPaletteService.syncPaletteFor(obj),
              coverPath: _localCoverPath(obj)));
        } else if (obj is PlacedShelfDecor) {
          sceneDecor.add(ShelfSnapshotDecor(
              assetId: obj.assetId,
              label: DecorCatalog.byId(obj.assetId)?.label ?? obj.assetId,
              tier: tier,
              x: x,
              y: y,
              width: w,
              height: h,
              scale: obj.scale * fit));
        } else if (obj is FigurineSpec) {
          sceneFigurines.add(ShelfSnapshotFigurine(
              spec: obj,
              id: obj.id ?? obj.characterName,
              name: obj.characterName,
              pose: obj.pose,
              expression: obj.expression,
              tier: tier,
              x: x,
              y: y,
              scale: h / 96,
              hairColor: obj.hairColor,
              skinColor: obj.skinColor,
              outfitColor: obj.outfitColor));
        }
        x += w + 6 * fit;
      }
    }
    final base = config.material.baseColor;
    final trim = config.material.trimColor;
    return ShelfSnapshotScene(
      shelfId: shelf.id,
      shelfName: shelf.name,
      bookCount: shelf.bookCount > 0 ? shelf.bookCount : books.length,
      material: config.material,
      lighting: config.lighting,
      shelfBase: base,
      shelfTrim: trim,
      accent: accent,
      tierCount: tierCount,
      width: canvasWidth,
      height: canvasHeight,
      books: sceneBooks,
      decor: sceneDecor,
      figurines: sceneFigurines,
    );
  }

  static String? _localCoverPath(Book book) {
    final url = book.effectiveCoverUrl;
    if (url == null || url.isEmpty) return null;
    if (url.startsWith('data:image/')) return url;
    if (url.startsWith('/api/') ||
        url.startsWith('/books/') ||
        url.startsWith('https://') ||
        url.startsWith('http://')) {
      return resolveCoverUrl(url);
    }
    if (url.contains('/Documents/audiobook_covers/') && url.startsWith('/'))
      return url;
    if (url.startsWith('file:///') &&
        url.contains('/Documents/audiobook_covers/'))
      return Uri.parse(url).toFilePath();
    return null;
  }

  static Color? _parseHex(String? value) {
    if (value == null) return null;
    var hex = value.trim().replaceFirst('#', '');
    if (hex.length == 6) hex = 'FF$hex';
    if (hex.length != 8) return null;
    final parsed = int.tryParse(hex, radix: 16);
    return parsed == null ? null : Color(parsed);
  }
}

/// Renders a shelf scene to PNG using real shelf data. Decorations use the
/// canonical catalog artwork when it can be decoded; otherwise a deterministic
/// shape in the catalog category color is drawn.
class ShelfSnapshotRenderer {
  static Future<Uint8List?> render(ShelfSnapshotScene scene) async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(
      recorder,
      Rect.fromLTWH(0, 0, scene.width, scene.height),
    );
    _paintBackground(canvas, scene);
    _paintTiers(canvas, scene);

    final assetImages = <String, ui.Image>{};
    for (final item in scene.decor) {
      if (assetImages.containsKey(item.assetId)) continue;
      final catalog = DecorCatalog.byId(item.assetId);
      if (catalog == null) continue;
      try {
        final data = await rootBundle.load(catalog.assetPath);
        final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
        final frame = await codec.getNextFrame();
        assetImages[item.assetId] = frame.image;
        codec.dispose();
      } catch (_) {
        // Asset missing in a headless environment: painted fallback is used.
      }
    }
    final coverImages = <String, ui.Image>{};
    for (final book in scene.books) {
      final path = book.coverPath;
      if (path == null || coverImages.containsKey(path)) continue;
      try {
        Uint8List? bytes = CoverImageCache.get(path);
        if (path.startsWith('data:image/')) {
          bytes = base64Decode(path.split(',').last);
        } else if (!kIsWeb &&
            RegExp(r'^/[^.]+/Documents/audiobook_covers/(cover|custom)_[a-zA-Z0-9_-]+\.[a-zA-Z0-9]+$')
                .hasMatch(path)) {
          bytes = await File(path).readAsBytes();
        }
        if (bytes == null || bytes.isEmpty) continue;
        final codec = await ui.instantiateImageCodec(bytes,
            targetWidth: 180, allowUpscaling: false);
        try {
          coverImages[path] = (await codec.getNextFrame()).image;
        } finally {
          codec.dispose();
        }
      } catch (_) {}
    }

    for (final book in scene.books) {
      _paintBook(canvas, scene, book, coverImages[book.coverPath]);
    }
    for (final item in scene.decor) {
      _paintDecor(canvas, scene, item, assetImages[item.assetId]);
    }
    for (final fig in scene.figurines) {
      _paintFigurine(canvas, fig, fig.spec.artwork < 0 ? null : await CollectibleArt.load(fig.spec.artwork));
    }
    _paintLighting(canvas, scene);

    final picture = recorder.endRecording();
    final image = await picture.toImage(
      scene.width.toInt(),
      scene.height.toInt(),
    );
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    picture.dispose();
    for (final decoded in [...assetImages.values, ...coverImages.values]) {
      decoded.dispose();
    }
    return bytes?.buffer.asUint8List();
  }

  static void _paintBackground(Canvas canvas, ShelfSnapshotScene scene) {
    final rect = Rect.fromLTWH(0, 0, scene.width, scene.height);
    final start = _lighten(scene.shelfBase, 0.18);
    final end = _darken(scene.shelfBase, 0.12);
    final paint = Paint()
      ..shader = ui.Gradient.linear(
        rect.topLeft,
        rect.bottomRight,
        [start, end],
      );
    canvas.drawRect(rect, paint);
    if (scene.material.woodGrain) {
      final grain = Paint()
        ..color = scene.shelfTrim.withValues(alpha: 0.16)
        ..strokeWidth = 1.2;
      for (var y = 18.0; y < scene.height; y += 26) {
        canvas.drawLine(Offset(0, y), Offset(scene.width, y + 4), grain);
      }
    }
  }

  static void _paintTiers(Canvas canvas, ShelfSnapshotScene scene) {
    const topPad = 24.0;
    final tierHeight =
        scene.tierCount == 0 ? 0.0 : (scene.height - topPad) / scene.tierCount;
    for (var tier = 0; tier < scene.tierCount; tier++) {
      final bottom = topPad + (tier + 1) * tierHeight;
      final ledge = Rect.fromLTWH(0, bottom - 14, scene.width, 16);
      canvas.drawRect(
        ledge,
        Paint()..color = _darken(scene.shelfTrim, 0.08),
      );
      canvas.drawRect(
        Rect.fromLTWH(0, bottom - 14, scene.width, 4),
        Paint()..color = _lighten(scene.shelfTrim, 0.28),
      );
      canvas.drawRect(
        Rect.fromLTWH(0, bottom + 2, scene.width, 6),
        Paint()..color = Colors.black.withValues(alpha: 0.16),
      );
    }
  }

  static void _paintBook(
    Canvas canvas,
    ShelfSnapshotScene scene,
    ShelfSnapshotBook book,
    ui.Image? cover,
  ) {
    final rect = Rect.fromLTWH(book.x, book.y, book.width, book.height);
    final base = book.colors.first;
    final second = book.colors.length > 1 ? book.colors[1] : _darken(base, 0.2);
    final paint = Paint()
      ..shader =
          ui.Gradient.linear(rect.topLeft, rect.bottomRight, [base, second]);
    final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(4));
    canvas.drawRRect(rrect, paint);
    if (book.orientation == BookDisplayOrientation.coverFacing &&
        cover != null) {
      canvas.save();
      canvas.clipRRect(rrect);
      final imageSize = Size(cover.width.toDouble(), cover.height.toDouble());
      final fitted = applyBoxFit(BoxFit.cover, imageSize, rect.size);
      final src =
          Alignment.center.inscribe(fitted.source, Offset.zero & imageSize);
      canvas.drawImageRect(
          cover, src, rect, Paint()..filterQuality = FilterQuality.medium);
      canvas.restore();
    }
    // Spine highlight and bands give real spine artwork depth.
    canvas.drawRect(
      Rect.fromLTWH(rect.left + 2, rect.top, 2, rect.height),
      Paint()..color = Colors.white.withValues(alpha: 0.30),
    );
    if (book.width >= 16) {
      for (final fy in [0.18, 0.82]) {
        canvas.drawRect(
          Rect.fromLTWH(
              rect.left + 2, rect.top + rect.height * fy, rect.width - 4, 2),
          Paint()..color = scene.accent.withValues(alpha: 0.75),
        );
      }
      if (book.orientation == BookDisplayOrientation.stacked) {
        _paintText(
            canvas, book.title, rect.deflate(4), const Color(0xFFFFFFFF), 11,
            maxLines: 1, horizontal: true);
      } else if (book.width >= 24) {
        canvas.save();
        canvas.translate(rect.center.dx + 3, rect.center.dy);
        canvas.rotate(-math.pi / 2);
        _paintText(
          canvas,
          book.title,
          Rect.fromCenter(
            center: Offset.zero,
            width: rect.height - 12,
            height: rect.width - 6,
          ),
          const Color(0xFFFFFFFF).withValues(alpha: 0.92),
          11,
          maxLines: 1,
          align: TextAlign.center,
        );
        canvas.restore();
      }
    }
    if (book.orientation == BookDisplayOrientation.leaning) {
      canvas.drawLine(
        Offset(rect.right, rect.bottom - 4),
        Offset(rect.right + 8, rect.bottom),
        Paint()
          ..color = scene.shelfTrim.withValues(alpha: 0.6)
          ..strokeWidth = 2,
      );
    }
  }

  static void _paintDecor(
    Canvas canvas,
    ShelfSnapshotScene scene,
    ShelfSnapshotDecor item,
    ui.Image? art,
  ) {
    final rect = Rect.fromLTWH(item.x, item.y, item.width, item.height);
    if (art != null) {
      final imageSize = Size(art.width.toDouble(), art.height.toDouble());
      final fitted = applyBoxFit(BoxFit.contain, imageSize, rect.size);
      final src = Alignment.bottomCenter
          .inscribe(fitted.source, Offset.zero & imageSize);
      final dst = Alignment.bottomCenter.inscribe(fitted.destination, rect);
      canvas.drawImageRect(
          art, src, dst, Paint()..filterQuality = FilterQuality.medium);
      return;
    }
    final catalog = DecorCatalog.byId(item.assetId);
    final color = switch (catalog?.category) {
      DecorCategory.plants => const Color(0xFF7B9483),
      DecorCategory.lights => const Color(0xFFE0A84F),
      DecorCategory.curiosities => const Color(0xFF8B79F4),
      DecorCategory.cozy => const Color(0xFFD98B72),
      DecorCategory.companions => const Color(0xFF9C7BC2),
      null => const Color(0xFFB9A8D9),
    };
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect.deflate(2), const Radius.circular(8)),
      Paint()..color = color,
    );
    canvas.drawCircle(
      Offset(rect.center.dx, rect.top + rect.height * 0.28),
      rect.width * 0.2,
      Paint()..color = Colors.white.withValues(alpha: 0.35),
    );
  }

  static void _paintFigurine(Canvas canvas, ShelfSnapshotFigurine fig, CollectibleArt? art) {
    canvas.save();
    canvas.translate(fig.x, fig.y);
    if (art != null) {art.paint(canvas, Size(96 * .78 * fig.scale, 96 * fig.scale), fig.spec);} else paintShelfFigure(
        canvas, Size(96 * .78 * fig.scale, 96 * fig.scale), fig.spec);
    canvas.restore();
  }

  static void _paintLighting(Canvas canvas, ShelfSnapshotScene scene) {
    final rect = Rect.fromLTWH(0, 0, scene.width, scene.height);
    final warm = switch (scene.lighting) {
      ShelfLightingPreset.warmReadingLamp =>
        const Color(0xFFFFC978).withValues(alpha: 0.16),
      ShelfLightingPreset.eveningAmbience =>
        const Color(0xFF9F8FEF).withValues(alpha: 0.14),
      ShelfLightingPreset.softStudio =>
        const Color(0xFFFFFFFF).withValues(alpha: 0.06),
      _ => null,
    };
    if (warm == null) return;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset(scene.width * 0.2, scene.height * 0.1),
          scene.width * 0.9,
          [warm, Colors.transparent],
        ),
    );
  }

  static void _paintText(
    Canvas canvas,
    String text,
    Rect rect,
    Color color,
    double fontSize, {
    int maxLines = 2,
    TextAlign align = TextAlign.left,
    bool horizontal = false,
  }) {
    if (text.trim().isEmpty) return;
    final builder = ui.ParagraphBuilder(ui.ParagraphStyle(
      textAlign: align,
      maxLines: maxLines,
      ellipsis: '…',
      fontSize: fontSize,
      fontWeight: FontWeight.w700,
    ))
      ..pushStyle(ui.TextStyle(color: color))
      ..addText(text.trim());
    final paragraph = builder.build()
      ..layout(ui.ParagraphConstraints(width: math.max(1, rect.width)));
    canvas.drawParagraph(paragraph, rect.topLeft);
  }

  static Color _lighten(Color color, double amount) =>
      Color.lerp(color, Colors.white, amount) ?? color;
  static Color _darken(Color color, double amount) =>
      Color.lerp(color, Colors.black, amount) ?? color;
}
