import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/widgets/clay_components.dart';

const shelfWalls = [
  Color(0xFFE2D7F8),
  Color(0xFFF5D9CD),
  Color(0xFFD9EEE8),
];
const shelfBoards = [
  Color(0xFF8973C9),
  Color(0xFFAB795E),
  Color(0xFF658677),
];
const shelfLights = [Color(0x00FFFFFF), Color(0xFFFFD166), Color(0xFFF7C3FF)];
const shelfOrnaments = [
  Icons.auto_awesome,
  Icons.coffee_rounded,
  Icons.dark_mode
];
const shelfPlants = [
  Icons.spa_rounded,
  Icons.grass_rounded,
  Icons.local_florist
];
const shelfCompanions = [
  Icons.pets_rounded,
  Icons.nightlight_round,
  Icons.favorite
];

const shelfCharacters = [
  Icons.brightness_5_rounded,
  Icons.auto_stories_rounded,
  Icons.eco_rounded,
];

class ReadingNook extends StatelessWidget {
  const ReadingNook({
    super.key,
    required this.name,
    this.bookCount = 22,
    this.room = 0,
    this.wall = 0,
    this.board = 0,
    this.light = 1,
    this.ornament = 0,
    this.plant = 0,
    this.companion = 0,
    this.cool = false,
    this.featuredTitle = '',
    this.featuredCoverUrl,
    this.growthDays = 0,
    this.character,
  });

  final String name;
  final int bookCount, room, wall, board, light, ornament, plant, companion;
  final bool cool;
  final String featuredTitle;
  final String? featuredCoverUrl;
  final int growthDays;
  final int? character;

  Widget _bookLabel(double unit) => Text(featuredTitle,
      textAlign: TextAlign.center,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(color: Colors.white, fontSize: 11 * unit));

  @override
  Widget build(BuildContext context) {
    final roomColor = shelfWalls[room];
    final wallColor = shelfWalls[wall];
    final boardColor = shelfBoards[board];
    return Semantics(
      image: true,
      label: name.isEmpty ? 'Booklynn shelf preview' : '$name’s shelf preview',
      child: AspectRatio(
        aspectRatio: 1.55,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(32),
          child: ColoredBox(
            color: cool ? Color.lerp(roomColor, Colors.white, .45)! : roomColor,
            child: LayoutBuilder(builder: (context, constraints) {
              final unit = constraints.maxWidth / 400;
              return Stack(
                fit: StackFit.expand,
                children: [
                  CustomPaint(
                    painter: _NookPainter(
                      wall: wallColor,
                      board: boardColor,
                      light: shelfLights[light],
                      books: bookCount,
                      hasFeatured: featuredTitle.isNotEmpty,
                    ),
                  ),
                  Positioned(
                    right: 27 * unit,
                    top: 16 * unit,
                    child: Icon(shelfCompanions[companion],
                        color: ClayColors.darkNavy.withValues(alpha: .58),
                        size: 19 * unit),
                  ),
                  Positioned(
                    left: 43 * unit,
                    bottom: 43 * unit,
                    child: Icon(shelfOrnaments[ornament],
                        color: ClayColors.deepPurple, size: 25 * unit),
                  ),
                  Positioned(
                    right: 46 * unit,
                    bottom: 43 * unit,
                    child: Icon(shelfPlants[plant],
                        color: const Color(0xFF427865),
                        size: (21 + math.min(growthDays, 12) * .7) * unit),
                  ),
                  if (character != null)
                    Positioned(
                      left: 26 * unit,
                      top: 13 * unit,
                      child: CircleAvatar(
                        radius: 12 * unit,
                        backgroundColor: ClayColors.cardSurface,
                        foregroundColor: ClayColors.deepPurple,
                        child:
                            Icon(shelfCharacters[character!], size: 15 * unit),
                      ),
                    ),
                  if (featuredTitle.isNotEmpty)
                    Positioned(
                      left: 139 * unit,
                      right: 139 * unit,
                      bottom: 47 * unit,
                      child: Transform.rotate(
                        angle: -.065,
                        child: Container(
                          height: 62 * unit,
                          alignment: Alignment.center,
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: ClayColors.deepPurple,
                            borderRadius: BorderRadius.circular(5),
                            border: Border.all(color: ClayColors.lilac),
                          ),
                          child: featuredCoverUrl == null
                              ? _bookLabel(unit)
                              : Image.network(featuredCoverUrl!,
                                  fit: BoxFit.contain,
                                  errorBuilder: (_, __, ___) =>
                                      _bookLabel(unit)),
                        ),
                      ),
                    ),
                  Positioned(
                    left: 46 * unit,
                    right: 46 * unit,
                    bottom: 13 * unit,
                    child: Text(
                      name.isEmpty ? 'Booklynn' : '$name’s shelf',
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: ClayColors.darkNavy,
                        fontSize: 12 * unit,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.2,
                      ),
                    ),
                  ),
                ],
              );
            }),
          ),
        ),
      ),
    );
  }
}

class _NookPainter extends CustomPainter {
  const _NookPainter({
    required this.wall,
    required this.board,
    required this.light,
    required this.books,
    required this.hasFeatured,
  });

  final Color wall, board, light;
  final int books;
  final bool hasFeatured;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 400, size.height / 258);
    final paint = Paint();
    const arch = Rect.fromLTWH(24, 25, 352, 193);
    final shape = RRect.fromRectAndCorners(arch,
        topLeft: const Radius.circular(88),
        topRight: const Radius.circular(88),
        bottomLeft: const Radius.circular(13),
        bottomRight: const Radius.circular(13));
    canvas.drawShadow(
        Path()..addRRect(shape), const Color(0x4435245C), 9, true);
    paint.shader = LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color.lerp(wall, Colors.white, .59)!, wall],
    ).createShader(arch);
    canvas.drawRRect(shape, paint);
    paint.shader = null;
    canvas.save();
    canvas.clipRRect(shape);
    paint.color = Colors.white.withValues(alpha: .44);
    for (var i = 0; i < 11; i++) {
      canvas.drawCircle(Offset(49 + i * 28.0, 48 + i % 3 * 13.0), 1.6, paint);
    }
    const palette = [
      Color(0xFF7663BB),
      Color(0xFF9BCABB),
      Color(0xFFECA68B),
      Color(0xFFC0A8E9),
      Color(0xFFE4B966),
      Color(0xFF6F879B),
    ];
    final random = math.Random(47);
    final visible = books.clamp(0, 26);
    for (var i = 0; i < visible; i++) {
      final row = i ~/ 13;
      final col = i % 13;
      final h = 33 + random.nextInt(34).toDouble();
      final width = 12 + random.nextInt(8).toDouble();
      final x = 49 + col * 24.0;
      final y = row == 0 ? 124.0 : 215.0;
      if (row == 1 &&
          (col == 0 || col >= 11 || hasFeatured && col >= 4 && col <= 8)) {
        continue;
      }
      paint.color = palette[i % palette.length];
      canvas.drawRRect(
          RRect.fromRectAndRadius(
              Rect.fromLTWH(x, y - h, width, h), const Radius.circular(2.5)),
          paint);
      paint.color = const Color(0x88FFFFFF);
      canvas.drawRect(Rect.fromLTWH(x + 3, y - h + 7, width - 6, 1.6), paint);
      canvas.drawRect(Rect.fromLTWH(x + 3, y - 10, width - 6, 1.6), paint);
    }
    for (final y in [124.0, 215.0]) {
      paint.color = board;
      canvas.drawRect(Rect.fromLTWH(24, y, 352, 10), paint);
      paint.color = Color.lerp(board, Colors.white, .36)!;
      canvas.drawRect(Rect.fromLTWH(24, y, 352, 2), paint);
      for (var i = 0; i < 13; i++) {
        paint.color = light;
        canvas.drawCircle(Offset(51 + i * 24.0, y + 7), 1.9, paint);
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_NookPainter oldDelegate) =>
      oldDelegate.wall != wall ||
      oldDelegate.board != board ||
      oldDelegate.light != light ||
      oldDelegate.books != books ||
      oldDelegate.hasFeatured != hasFeatured;
}
