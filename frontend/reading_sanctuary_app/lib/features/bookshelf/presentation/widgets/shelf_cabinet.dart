import 'package:flutter/material.dart';

/// The last four pixels of the content overlap the lip of the board.
class ShelfCabinet extends StatelessWidget {
  const ShelfCabinet({super.key, required this.child, this.mauve = false});
  final Widget child;
  final bool mauve;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          boxShadow: const [
            BoxShadow(
                color: Color(0x38624691), blurRadius: 10, offset: Offset(0, 5))
          ],
        ),
        child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: CustomPaint(
                painter: _CabinetPainter(mauve),
                child: Padding(
                    padding: const EdgeInsets.fromLTRB(10, 12, 10, 16),
                    child: child))),
      );
}

class ShelfContactShadow extends StatelessWidget {
  const ShelfContactShadow(
      {super.key, required this.width, required this.child});
  final double width;
  final Widget child;
  @override
  Widget build(BuildContext context) => Stack(
          alignment: Alignment.bottomCenter,
          clipBehavior: Clip.none,
          children: [
            Positioned(
                bottom: -1,
                child: Container(
                    width: width * .88,
                    height: 3,
                    decoration: const BoxDecoration(
                        borderRadius:
                            BorderRadius.all(Radius.elliptical(50, 3)),
                        boxShadow: [
                          BoxShadow(
                              color: Color(0x66604487),
                              blurRadius: 5,
                              spreadRadius: 1)
                        ]))),
            child,
          ]);
}

class _CabinetPainter extends CustomPainter {
  const _CabinetPainter(this.mauve);
  final bool mauve;
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final paint = Paint();
    void panel(Rect rect, List<Color> colors) {
      paint.shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: colors)
          .createShader(rect);
      canvas.drawRect(rect, paint);
    }

    panel(Offset.zero & size, const [Color(0xfff0e4ff), Color(0xffbba0dd)]);
    final back = Rect.fromLTRB(6, 6, w - 6, h - 12);
    panel(back, const [
      Color(0xffbda8d8),
      Color(0xffefe4fa),
      Color(0xfffaf8ff),
      Color(0xffe6d8f2)
    ]);
    panel(Rect.fromLTWH(6, 6, w - 12, 26),
        const [Color(0x55483374), Color(0x00483374)]);
    for (final left in [true, false]) {
      final x = left ? 6.0 : w - 6, inner = left ? 16.0 : w - 16;
      paint.shader = null;
      paint.color = Color(left ? 0x44865da9 : 0x5576549e);
      canvas.drawPath(
          Path()
            ..moveTo(x, 6)
            ..lineTo(inner, 15)
            ..lineTo(inner, h - 22)
            ..lineTo(x, h - 12)
            ..close(),
          paint);
    }
    panel(
        Rect.fromLTRB(0, h - 21, w, h - 12),
        mauve
            ? const [Color(0xffc293b2), Color(0xfff8dccb)]
            : const [Color(0xffb39ad3), Color(0xffe7dbff)]);
    panel(
        Rect.fromLTRB(0, h - 12, w, h),
        mauve
            ? const [Color(0xffd5aac6), Color(0xffa279ae)]
            : const [Color(0xffb79fe5), Color(0xff9378c8)]);
    paint.shader = null;
    paint.color = const Color(0x99ffffff);
    canvas.drawLine(
        Offset(0, h - 12), Offset(w, h - 12), paint..strokeWidth = 1);
  }

  @override
  bool shouldRepaint(_CabinetPainter oldDelegate) => mauve != oldDelegate.mauve;
}
