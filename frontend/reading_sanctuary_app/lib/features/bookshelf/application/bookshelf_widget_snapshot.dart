import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../shared/models/book.dart';
import '../data/models/bookshelf_model.dart';
import '../data/models/decor_catalog.dart';
import '../data/models/shelf_customization.dart';
import '../presentation/widgets/figurine_studio_modal.dart';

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
  static const int booksPerTier = 7;
  static const int maxTiers = 3;

  static ShelfSnapshotScene build({
    required BookshelfModel shelf,
    required List<Book> books,
    List<PlacedShelfDecor> decor = const [],
    List<FigurineSpec> figurines = const [],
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
        final aOrder = pa == null
            ? 1 << 20
            : pa.compartmentIndex * 10000 + pa.orderIndex;
        final bOrder = pb == null
            ? 1 << 20
            : pb.compartmentIndex * 10000 + pb.orderIndex;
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
    final tierHeight = (canvasHeight - topPad - ledgeHeight * tierCount) /
        tierCount;

    final sceneBooks = <ShelfSnapshotBook>[];
    final sceneDecor = <ShelfSnapshotDecor>[];
    final sceneFigurines = <ShelfSnapshotFigurine>[];

    for (var tier = 0; tier < tierCount; tier++) {
      final tierTop = topPad + tier * (tierHeight + ledgeHeight);
      final baseline = tierTop + tierHeight;
      final tierBooks = loadedBooks
          .skip(tier * booksPerTier)
          .take(booksPerTier)
          .toList();
      final gapMap = <int, List<PlacedShelfDecor>>{};
      for (final item in decor.where((d) => d.shelfId == shelf.id)) {
        final gap = item.slotIndex.clamp(0, tierBooks.length);
        gapMap.putIfAbsent(gap, () => []).add(item);
      }
      final figurinesOnTier = figurines
          .where((f) =>
              f.shelfId == shelf.id && f.targetTierIndex.clamp(0, 99) == tier)
          .toList();

      var cursorX = sidePad;
      const itemGap = 6.0;
      final totalSlots = tierBooks.length;
      for (var i = 0; i < totalSlots; i++) {
        final book = tierBooks[i];
        final placement = placements[book.id];
        final orientation =
            placement?.orientation ?? BookDisplayOrientation.upright;
        // Individual width from page thickness, individual height from pages.
        final thickness = (book.pages > 0
                ? (book.pages / 520.0).clamp(0.55, 1.7)
                : 0.8) *
            28.0;
        final heightFactor = book.pages > 0
            ? (0.72 + (book.pages / 900.0).clamp(0.0, 0.28))
            : 0.82;
        double width;
        double height;
        if (orientation == BookDisplayOrientation.coverFacing) {
          width = math.min(112, usableWidth / math.max(3, totalSlots) * 1.3);
          height = math.min(tierHeight - 12, width * 1.45);
        } else if (orientation == BookDisplayOrientation.stacked) {
          width = math.min(118, usableWidth / math.max(4, totalSlots));
          height = 22;
        } else {
          width = thickness;
          height = (tierHeight - 12) * heightFactor;
        }
        width = width.clamp(16.0, 140.0);
        height = height.clamp(14.0, tierHeight - 6);
        final remainingSlots = totalSlots - i;
        final slotWidth = (tierTop > 0 && remainingSlots > 0)
            ? math.max(width + itemGap, (canvasWidth - sidePad - cursorX) / remainingSlots)
            : width + itemGap;
        var x = cursorX + slotWidth / 2 - width / 2;
        var y = baseline - height;
        if (orientation == BookDisplayOrientation.stacked) {
          y = baseline - height - (i == 0 ? 0 : 0);
          x = cursorX + 4;
        }

        // Decor at this gap sits beside the books.
        for (final item in gapMap[i] ?? const <PlacedShelfDecor>[]) {
          final catalog = DecorCatalog.byId(item.assetId);
          final dScale = item.scale.clamp(0.6, 1.5);
          final dw = (catalog?.baseWidth ?? 56) *
              (usableWidth / 420.0) *
              dScale *
              0.75;
          final dh = (catalog?.baseHeight ?? 62) *
              (tierHeight / 170.0) *
              dScale *
              0.75;
          sceneDecor.add(ShelfSnapshotDecor(
            assetId: item.assetId,
            label: catalog?.label ?? item.assetId,
            tier: tier,
            x: (x + width + 4).clamp(sidePad, canvasWidth - sidePad - dw),
            y: baseline - dh.clamp(18.0, tierHeight - 8),
            width: dw.clamp(20.0, 110),
            height: dh.clamp(20.0, tierHeight - 8),
            scale: dScale,
          ));
        }

        {
          final palette = book.coverColors.isNotEmpty
              ? book.coverColors
              : const [Color(0xFF8B79F4), Color(0xFF6C5CE7)];
          sceneBooks.add(ShelfSnapshotBook(
            id: book.id,
            title: book.title,
            author: book.author,
            orientation: orientation,
            tier: tier,
            x: x.clamp(sidePad, canvasWidth - sidePad - width),
            y: math.max(tierTop + 4, y),
            width: width,
            height: height,
            colors: palette,
            coverPath: _localCoverPath(book),
          ));
        }
        cursorX += slotWidth;
      }

      // Decor after the last book.
      for (final item
          in gapMap[tierBooks.length] ?? const <PlacedShelfDecor>[]) {
        final catalog = DecorCatalog.byId(item.assetId);
        final dScale = item.scale.clamp(0.6, 1.5);
        final dw = ((catalog?.baseWidth ?? 56) * 0.45 * dScale)
            .clamp(20.0, 110.0);
        final dh = ((catalog?.baseHeight ?? 62) * 0.7 * dScale)
            .clamp(20.0, tierHeight - 8);
        sceneDecor.add(ShelfSnapshotDecor(
          assetId: item.assetId,
          label: catalog?.label ?? item.assetId,
          tier: tier,
          x: (cursorX + 6).clamp(sidePad, canvasWidth - sidePad - dw),
          y: baseline - dh,
          width: dw,
          height: dh,
          scale: dScale,
        ));
      }

      // Figurines use their actual tier, position and pose.
      for (final fig in figurinesOnTier) {
        final fScale = fig.scale.clamp(0.6, 1.5);
        final fw = 46.0 * fScale;
        final fh = 96.0 * fScale;
        final ratio = fig.positionX.clamp(0.0, 1.0);
        sceneFigurines.add(ShelfSnapshotFigurine(
          id: fig.id ?? '${fig.shelfId}-${fig.characterName}',
          name: fig.characterName,
          pose: fig.pose,
          expression: fig.expression,
          tier: tier,
          x: (sidePad + ratio * (usableWidth - fw))
              .clamp(sidePad, canvasWidth - sidePad - fw),
          y: baseline - fh,
          scale: fScale,
          hairColor: fig.hairColor,
          skinColor: fig.skinColor,
          outfitColor: fig.outfitColor,
        ));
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
    final url = book.coverImageUrl;
    if (url == null || url.isEmpty) return null;
    if (url.startsWith('/') && !url.startsWith('//')) return url;
    if (url.startsWith('file://')) return Uri.parse(url).toFilePath();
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
      } catch (_) {
        // Asset missing in a headless environment: painted fallback is used.
      }
    }
    final coverImages = <String, ui.Image>{};
    for (final book in scene.books) {
      final path = book.coverPath;
      if (path == null || coverImages.containsKey(path)) continue;
      try {
        final bytes = await rootBundle.load(path);
        final codec = await ui.instantiateImageCodec(bytes.buffer.asUint8List());
        final frame = await codec.getNextFrame();
        coverImages[path] = frame.image;
      } catch (_) {}
    }

    for (final book in scene.books) {
      _paintBook(canvas, scene, book,
          coverImages[book.coverPath]);
    }
    for (final item in scene.decor) {
      _paintDecor(canvas, scene, item, assetImages[item.assetId]);
    }
    for (final fig in scene.figurines) {
      _paintFigurine(canvas, fig);
    }
    _paintLighting(canvas, scene);

    final picture = recorder.endRecording();
    final image = await picture.toImage(
      scene.width.toInt(),
      scene.height.toInt(),
    );
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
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
      ..shader = ui.Gradient.linear(rect.topLeft, rect.bottomRight, [base, second]);
    final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(4));
    canvas.drawRRect(rrect, paint);
    if (book.orientation == BookDisplayOrientation.coverFacing && cover != null) {
      canvas.save();
      canvas.clipRRect(rrect);
      final imageSize = Size(cover.width.toDouble(), cover.height.toDouble());
      final fitted = applyBoxFit(BoxFit.cover, imageSize, rect.size);
      final src = Alignment.center.inscribe(
          fitted.source, Offset.zero & imageSize);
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
          Rect.fromLTWH(rect.left + 2, rect.top + rect.height * fy, rect.width - 4, 2),
          Paint()..color = scene.accent.withValues(alpha: 0.75),
        );
      }
      if (book.orientation == BookDisplayOrientation.stacked) {
        _paintText(canvas, book.title, rect.deflate(4),
            const Color(0xFFFFFFFF), 11, maxLines: 1, horizontal: true);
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
      final src = Alignment.bottomCenter.inscribe(
          fitted.source, Offset.zero & imageSize);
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

  static void _paintFigurine(Canvas canvas, ShelfSnapshotFigurine fig) {
    final scale = fig.scale;
    final baseX = fig.x + 23 * scale;
    final baseY = fig.y + 96 * scale;
    final headR = 11.0 * scale;
    final pose = fig.pose.toUpperCase();
    final leaning = pose.contains('SIT') || pose.contains('READ');
    final armLift = pose.contains('WAVE') || pose.contains('POINT');
    final bodyHeight = leaning ? 42.0 * scale : 54.0 * scale;

    final outfit = Paint()..color = fig.outfitColor;
    final skin = Paint()..color = fig.skinColor;
    final hair = Paint()..color = fig.hairColor;

    // Legs / seated base.
    if (leaning) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(baseX - 16 * scale, baseY - 18 * scale, 32 * scale, 14 * scale),
          Radius.circular(7 * scale),
        ),
        outfit,
      );
    } else {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(baseX - 9 * scale, baseY - 26 * scale, 7 * scale, 26 * scale),
          Radius.circular(3 * scale),
        ),
        outfit,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(baseX + 2 * scale, baseY - 26 * scale, 7 * scale, 26 * scale),
          Radius.circular(3 * scale),
        ),
        outfit,
      );
    }
    // Torso.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(baseX - 13 * scale, baseY - bodyHeight, 26 * scale, bodyHeight - 16 * scale),
        Radius.circular(8 * scale),
      ),
      outfit,
    );
    // Arms honour the real pose.
    final armPaint = Paint()
      ..color = fig.outfitColor
      ..strokeWidth = 5 * scale
      ..strokeCap = StrokeCap.round;
    final shoulderY = baseY - bodyHeight + 8 * scale;
    canvas.drawLine(
      Offset(baseX - 11 * scale, shoulderY),
      Offset(baseX - (armLift ? 24 : 15) * scale,
          shoulderY + (armLift ? -14 : 22) * scale),
      armPaint,
    );
    canvas.drawLine(
      Offset(baseX + 11 * scale, shoulderY),
      Offset(baseX + 15 * scale, shoulderY + 22 * scale),
      armPaint,
    );
    // Head, hair and expression.
    final headCenter = Offset(baseX, baseY - bodyHeight - headR * 0.6);
    canvas.drawCircle(headCenter, headR, skin);
    canvas.drawArc(
      Rect.fromCircle(center: headCenter, radius: headR + 1),
      math.pi,
      math.pi,
      true,
      hair,
    );
    final eyeColor = Paint()..color = const Color(0xFF2B234A);
    final expression = fig.expression.toUpperCase();
    final eyeY = headCenter.dy + 1;
    canvas.drawCircle(Offset(headCenter.dx - 3.5 * scale, eyeY), 1.2 * scale, eyeColor);
    canvas.drawCircle(Offset(headCenter.dx + 3.5 * scale, eyeY), 1.2 * scale, eyeColor);
    if (expression.contains('HAPPY') || expression.contains('SMILE')) {
      canvas.drawArc(
        Rect.fromCenter(center: Offset(headCenter.dx, eyeY + 3 * scale), width: 7 * scale, height: 5 * scale),
        0,
        math.pi,
        false,
        Paint()
          ..color = const Color(0xFF6B3E3E)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1 * scale,
      );
    }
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
