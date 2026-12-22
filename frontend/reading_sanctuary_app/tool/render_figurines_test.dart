// Run from the Flutter app on Windows with Georgia and Segoe UI installed.
// flutter test tool/render_figurines_test.dart
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reading_sanctuary_app/features/bookshelf/presentation/widgets/figurine_studio_modal.dart';

void main() {
  testWidgets('Render the complete Booklynn figurine catalogue',
      (tester) async {
    final fonts = {'Display': 'georgia', 'Label': 'segoeuib'};
    await tester.runAsync(() async {
      for (final e in fonts.entries) {
        final loader = FontLoader(e.key)
          ..addFont(File('C:/Windows/Fonts/${e.value}.ttf')
              .readAsBytes()
              .then((b) => ByteData.sublistView(b)));
        await loader.load();
      }
    });
    const width = 3200, height = 7020;
    final rec = ui.PictureRecorder(), c = Canvas(rec);
    const ink = Color(0xff32233b),
        gold = Color(0xffd7ae71),
        paper = Color(0xfffffbf2);
    void box(double x, double y, double w, double h, Color color,
        [double r = 0]) {
      c.drawRRect(
          RRect.fromRectAndRadius(
              Rect.fromLTWH(x, y, w, h), Radius.circular(r)),
          Paint()..color = color);
    }

    void label(String s, double x, double y, double sz, Color col,
        {bool serif = false, double tracking = 0, double max = 3000}) {
      final tp = TextPainter(
          text: TextSpan(
              text: s,
              style: TextStyle(
                  fontFamily: serif ? 'Display' : 'Label',
                  fontSize: sz,
                  letterSpacing: tracking,
                  color: col)),
          textDirection: TextDirection.ltr)
        ..layout();
      final scale = tp.width > max ? max / tp.width : 1.0;
      c.save();
      c.translate(x, y);
      c.scale(scale);
      tp.paint(c, Offset(-tp.width / 2, -tp.height / 2));
      c.restore();
      tp.dispose();
    }

    void star(double x, double y, double r, Color col) {
      c.drawPath(
          Path()
            ..moveTo(x, y - r)
            ..lineTo(x + r * .25, y - r * .25)
            ..lineTo(x + r, y)
            ..lineTo(x + r * .25, y + r * .25)
            ..lineTo(x, y + r)
            ..lineTo(x - r * .25, y + r * .25)
            ..lineTo(x - r, y)
            ..lineTo(x - r * .25, y - r * .25)
            ..close(),
          Paint()..color = col);
    }

    box(0, 0, 3200, 7020, ink);
    label('B O O K L Y N N', 1600, 80, 47, gold, tracking: 10);
    label('The Figurine Collection', 1600, 199, 134, paper, serif: true);
    label('162 FIGURINES     /     7 COLLECTIONS', 1600, 315, 32, gold,
        tracking: 6);
    for (final x in [320.0, 2880.0]) {
      star(x, 193, 51, gold);
      star(x - 86, 160, 13, gold);
      star(x + 86, 226, 13, gold);
    }
    final seen = <int>{};
    Future<void> group(int num, String name, int start, int count, int cols,
        double x, double y, double w, double h, Color bg, Color accent) async {
      box(x, y, w, h, bg, 36);
      label('0$num', x + 95, y + 80, 36, accent, tracking: 2);
      label(name, x + w / 2, y + 78, 63, accent, serif: true);
      box(x + w - 148, y + 48, 106, 62, accent, 31);
      label('$count', x + w - 95, y + 78, 34, paper);
      box(x + 54, y + 151, w - 108, 2, accent.withAlpha(95));
      final cw = (w - 60) / cols, rh = (h - 192) / (count / cols).ceil();
      for (int j = 0; j < count; j++) {
        final id = start + j;
        expect(seen.add(id), isTrue);
        final f = figurinePresets[id];
        final cx = x + 30 + (j % cols + .5) * cw,
            top = y + 171 + (j ~/ cols) * rh;
        final side = rh - 70;
        c.save();
        c.translate(cx - side / 2, top + 4);
        if (f.artwork >= 0) {
          final art =
              (await tester.runAsync(() => CollectibleArt.load(f.artwork)))!;
          art.paint(c, Size.square(side), f);
        } else {
          await tester.pumpWidget(Center(child: RiggedFigurineWidget(spec: f)));
          final painter =
              tester.widget<CustomPaint>(find.byType(CustomPaint)).painter!;
          c.translate(side * .11, 0);
          painter.paint(c, Size(side * .78, side));
        }
        c.restore();
        label(f.characterName, cx, top + rh - 36, 32, ink, max: cw - 14);
      }
    }

    await group(1, 'Premium Fantasy', 0, 25, 5, 60, 400, 1520, 1810,
        const Color(0xfff6eef9), const Color(0xff67427c));
    await group(2, 'Designer Vinyl', 25, 25, 5, 1620, 400, 1520, 1810,
        const Color(0xfffff2e6), const Color(0xff984731));
    await group(3, 'Realistic Fantasy', 50, 25, 5, 60, 2250, 1520, 1810,
        const Color(0xffeaf1f7), const Color(0xff315270));
    await group(4, 'Whimsical Cottagecore', 75, 25, 5, 1620, 2250, 1520, 1810,
        const Color(0xffeff4e6), const Color(0xff406149));
    await group(5, 'Book Boyfriends', 100, 9, 9, 60, 4100, 3080, 560,
        const Color(0xfffff4dd), const Color(0xff825125));
    await group(6, 'Rina Kent Universe', 109, 32, 8, 60, 4700, 3080, 1240,
        const Color(0xfffaeaeb), const Color(0xff803849));
    await group(7, 'Booklynn Originals', 141, 21, 7, 60, 5980, 3080, 980,
        const Color(0xfff1edf9), const Color(0xff544982));
    expect(seen.length, figurinePresets.length);
    final picture = rec.endRecording();
    await tester.runAsync(() async {
      for (final factor in [1.0, .25]) {
        final r = ui.PictureRecorder();
        Canvas(r)
          ..scale(factor)
          ..drawPicture(picture);
        final p = r.endRecording();
        final im = await p.toImage(
            (width * factor).round(), (height * factor).round());
        final bytes = await im.toByteData(format: ui.ImageByteFormat.png);
        final file = File(factor == 1
            ? '../../docs/Booklynn-162.png'
            : '../../docs/Booklynn-162-preview.png');
        await file.parent.create(recursive: true);
        await file.writeAsBytes(bytes!.buffer.asUint8List());
        im.dispose();
        p.dispose();
      }
    });
    picture.dispose();
  }, timeout: const Timeout(Duration(minutes: 3)));
}
