import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../../shared/services/providers.dart';

class GenreItem {
  final String name;
  final double percentage;
  final Color color;
  final int count;

  const GenreItem({
    required this.name,
    required this.percentage,
    required this.color,
    this.count = 0,
  });
}

class TopGenresChart extends ConsumerStatefulWidget {
  final List<GenreItem>? genres;

  const TopGenresChart({super.key, this.genres});

  @override
  ConsumerState<TopGenresChart> createState() => _TopGenresChartState();
}

class _TopGenresChartState extends ConsumerState<TopGenresChart> {
  int? _selectedIndex;

  static const List<Color> _palette = [
    Color(0xFF9C8CE8),
    Color(0xFFF3919A),
    Color(0xFFF6C259),
    Color(0xFF7FD099),
    Color(0xFF69B2EC),
    Color(0xFFE083EE),
  ];

  @override
  Widget build(BuildContext context) {
    List<GenreItem> items = widget.genres ?? [];
    if (items.isEmpty) {
      final books = ref.watch(booksProvider).valueOrNull ?? [];
      if (books.isNotEmpty) {
        final Map<String, int> counts = {};
        for (final b in books) {
          final g = b.genre.trim().isNotEmpty ? b.genre.trim() : 'Fiction';
          counts[g] = (counts[g] ?? 0) + 1;
        }
        final total = books.length;
        final sortedEntries = counts.entries.toList()
          ..sort((a, b) => b.value.compareTo(a.value));
        final topEntries = sortedEntries.take(4).toList();
        final accounted = topEntries.fold<int>(0, (sum, e) => sum + e.value);
        final otherCount = total - accounted;

        items = [
          for (int i = 0; i < topEntries.length; i++)
            GenreItem(
              name: topEntries[i].key,
              percentage: ((topEntries[i].value / total) * 100).roundToDouble(),
              color: _palette[i % _palette.length],
              count: topEntries[i].value,
            ),
          if (otherCount > 0)
            GenreItem(
              name: 'Other',
              percentage: ((otherCount / total) * 100).roundToDouble(),
              color: _palette[topEntries.length % _palette.length],
              count: otherCount,
            ),
        ];
      }
    }

    final activeItem =
        (_selectedIndex != null && _selectedIndex! < items.length)
            ? items[_selectedIndex!]
            : null;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFFFCF9EA),
            Color(0xFFF5EED8),
          ],
        ),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.94),
          width: 1.3,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF8C7AB8).withValues(alpha: 0.22),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Top Genres',
            style: GoogleFonts.inter(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: const Color(0xFF23173D),
            ),
          ),
          const SizedBox(height: 16),
          if (items.isEmpty)
            const SizedBox(
              height: 110,
              child: Center(
                child: Text(
                  'No genre data available yet',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: Color(0xFF7D748D),
                  ),
                ),
              ),
            )
          else
            Row(
              children: [
                // 3D Clay Donut Chart
                Expanded(
                  flex: 4,
                  child: SizedBox(
                    height: 132,
                    child: Center(
                      child: AspectRatio(
                        aspectRatio: 1,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            CustomPaint(
                              size: const Size(128, 128),
                              painter: _DonutChartPainter(
                                items: items,
                                selectedIndex: _selectedIndex,
                              ),
                            ),
                            if (activeItem != null)
                              Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    '${activeItem.percentage.toInt()}%',
                                    style: GoogleFonts.inter(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w800,
                                      color: const Color(0xFF23173D),
                                    ),
                                  ),
                                  if (activeItem.count > 0)
                                    Text(
                                      '${activeItem.count} ${activeItem.count == 1 ? 'book' : 'books'}',
                                      style: GoogleFonts.inter(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w600,
                                        color: const Color(0xFF6B5E87),
                                      ),
                                    ),
                                ],
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                // Interactive Legend
                Expanded(
                  flex: 5,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: List.generate(items.length, (i) {
                      return _buildLegendRow(items[i], i);
                    }),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildLegendRow(GenreItem item, int index) {
    final isSelected = _selectedIndex == index;
    return GestureDetector(
      onTap: () {
        setState(() {
          _selectedIndex = isSelected ? null : index;
        });
      },
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 8),
        margin: const EdgeInsets.symmetric(vertical: 2),
        decoration: BoxDecoration(
          color: isSelected
              ? const Color(0xFFE7DFF8).withValues(alpha: 0.7)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                color: item.color,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: item.color.withValues(alpha: 0.45),
                    blurRadius: 4,
                    offset: const Offset(0, 1),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                item.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.inter(
                  fontSize: 13,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                  color: const Color(0xFF2B223C),
                ),
              ),
            ),
            Text(
              '${item.percentage.toInt()}%',
              style: GoogleFonts.inter(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: const Color(0xFF23173D),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DonutChartPainter extends CustomPainter {
  final List<GenreItem> items;
  final int? selectedIndex;

  _DonutChartPainter({required this.items, this.selectedIndex});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = math.min(size.width, size.height) / 2;
    const strokeWidth = 23.0;
    final total = items.fold<double>(0, (sum, item) => sum + item.percentage);
    if (total <= 0) return;

    final rect = Rect.fromCircle(
      center: center,
      radius: radius - strokeWidth / 2,
    );

    // Soft 3D drop shadow under donut
    final shadowPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..color = const Color(0xFF6B53A8).withValues(alpha: 0.24)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8);
    canvas.drawCircle(
      Offset(center.dx, center.dy + 4),
      radius - strokeWidth / 2,
      shadowPaint,
    );

    double startAngle = -math.pi / 2;

    for (int i = 0; i < items.length; i++) {
      final item = items[i];
      final sweepAngle = (item.percentage / total) * 2 * math.pi;
      final isSelected = selectedIndex == i;

      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = isSelected ? strokeWidth + 3 : strokeWidth
        ..strokeCap = items.length == 1 ? StrokeCap.butt : StrokeCap.round
        ..color = item.color;

      final gap = items.length == 1 ? 0.0 : 0.06;
      if (sweepAngle > gap) {
        canvas.drawArc(
          rect,
          startAngle + gap / 2,
          sweepAngle - gap,
          false,
          paint,
        );
      } else {
        canvas.drawArc(rect, startAngle, sweepAngle, false, paint);
      }

      // Soft inner specular highlight for 3D clay volume
      final highlightPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5
        ..strokeCap = StrokeCap.round
        ..color = Colors.white.withValues(alpha: 0.22);
      canvas.drawArc(
        Rect.fromCircle(
          center: Offset(center.dx - 1.5, center.dy - 1.5),
          radius: radius - strokeWidth / 2 - 4,
        ),
        startAngle + gap / 2,
        (sweepAngle - gap).clamp(0.0, 2 * math.pi),
        false,
        highlightPaint,
      );

      startAngle += sweepAngle;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutChartPainter oldDelegate) {
    return oldDelegate.items != items ||
        oldDelegate.selectedIndex != selectedIndex;
  }
}
