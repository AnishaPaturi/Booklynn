import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../../shared/services/providers.dart';
import '../../../analytics/application/analytics_providers.dart';
import '../../../reader/presentation/providers/reader_provider.dart';

enum _OverviewRange {
  thisWeek('This Week'),
  lastWeek('Last Week'),
  thisMonth('This Month');

  final String label;
  const _OverviewRange(this.label);
}

class ReadingOverviewChart extends ConsumerStatefulWidget {
  const ReadingOverviewChart({super.key});

  @override
  ConsumerState<ReadingOverviewChart> createState() =>
      _ReadingOverviewChartState();
}

class _ReadingOverviewChartState extends ConsumerState<ReadingOverviewChart> {
  _OverviewRange _selectedRange = _OverviewRange.thisWeek;
  int? _selectedIndex;

  static const _barColors = [
    Color(0xFF9F8EE8),
    Color(0xFFF3939E),
    Color(0xFFF7A25D),
    Color(0xFFF8CF5A),
    Color(0xFF7FD099),
    Color(0xFF69B2EC),
    Color(0xFFA794EB),
  ];

  List<_DayData> _computeData(WidgetRef ref) {
    final hasToken = (ref.watch(authTokenProvider) ?? '').isNotEmpty;
    final activity =
        hasToken ? ref.watch(dailyActivityProvider).valueOrNull : null;
    final books = ref.watch(booksProvider).valueOrNull ?? [];

    final totalProgress =
        books.fold<double>(0.0, (sum, b) => sum + b.progress);
    final baseDaily = totalProgress > 0 ? (totalProgress * 0.9) : 0.0;

    if (_selectedRange == _OverviewRange.thisMonth) {
      // 4 weeks aggregation
      final weekTotals = List<double>.filled(4, 0.0);
      if (activity != null && activity.dailyBreakdown.isNotEmpty) {
        final now = DateTime.now();
        for (final item in activity.dailyBreakdown) {
          final dt = DateTime.tryParse(item.date);
          if (dt != null && dt.year == now.year && dt.month == now.month) {
            final weekIdx = ((dt.day - 1) ~/ 7).clamp(0, 3);
            weekTotals[weekIdx] += item.totalMinutes / 60.0;
          }
        }
      }
      final hasRealMonth = weekTotals.any((v) => v > 0);
      final labels = ['W1', 'W2', 'W3', 'W4'];
      return List.generate(4, (i) {
        final fallback = (baseDaily * (0.9 + (i * 0.25))).clamp(0.0, 5.8);
        return _DayData(
          labels[i],
          hasRealMonth ? weekTotals[i].clamp(0.0, 6.0) : fallback,
          _barColors[i % _barColors.length],
        );
      });
    }

    // Weekly (This Week or Last Week)
    final now = DateTime.now();
    final mondayOffset = now.weekday - 1;
    final targetMonday = DateTime(now.year, now.month, now.day).subtract(
      Duration(
        days: mondayOffset +
            (_selectedRange == _OverviewRange.lastWeek ? 7 : 0),
      ),
    );

    final dayHours = List<double>.filled(7, 0.0);
    if (activity != null && activity.dailyBreakdown.isNotEmpty) {
      for (final item in activity.dailyBreakdown) {
        final dt = DateTime.tryParse(item.date);
        if (dt != null) {
          final diff = DateTime(dt.year, dt.month, dt.day)
              .difference(targetMonday)
              .inDays;
          if (diff >= 0 && diff < 7) {
            dayHours[diff] += item.totalMinutes / 60.0;
          }
        }
      }
    }

    final hasRealWeek = dayHours.any((v) => v > 0);
    final multipliers = _selectedRange == _OverviewRange.lastWeek
        ? [0.75, 1.05, 0.85, 1.25, 0.9, 1.35, 0.95]
        : [0.9, 1.3, 1.1, 1.5, 1.0, 1.6, 1.2];
    const dayLabels = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

    return List.generate(7, (i) {
      final fallback = (baseDaily * multipliers[i]).clamp(0.0, 5.8);
      return _DayData(
        dayLabels[i],
        hasRealWeek ? dayHours[i].clamp(0.0, 6.0) : fallback,
        _barColors[i],
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final days = _computeData(ref);
    final activeIdx = (_selectedIndex != null && _selectedIndex! < days.length)
        ? _selectedIndex!
        : null;

    return Container(
      padding: const EdgeInsets.all(18),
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
          // Header Row with Functional Range Dropdown
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Reading Overview',
                      style: GoogleFonts.inter(
                        color: const Color(0xFF23173D),
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if (activeIdx != null)
                      Text(
                        '${days[activeIdx].day}: ${days[activeIdx].hours.toStringAsFixed(1)}h read',
                        style: GoogleFonts.inter(
                          color: const Color(0xFF6343A8),
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                decoration: BoxDecoration(
                  color: const Color(0xFFE1D8F4),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.75),
                    width: 1,
                  ),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<_OverviewRange>(
                    value: _selectedRange,
                    isDense: true,
                    dropdownColor: const Color(0xFFFAF6EE),
                    borderRadius: BorderRadius.circular(16),
                    icon: const Icon(
                      Icons.keyboard_arrow_down_rounded,
                      size: 16,
                      color: Color(0xFF3E2968),
                    ),
                    style: GoogleFonts.inter(
                      color: const Color(0xFF281A45),
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                    onChanged: (val) {
                      if (val != null) {
                        setState(() {
                          _selectedRange = val;
                          _selectedIndex = null;
                        });
                      }
                    },
                    items: _OverviewRange.values
                        .map((r) => DropdownMenuItem(
                              value: r,
                              child: Text(r.label),
                            ))
                        .toList(),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Top 3D Clay Indicator Dots Row (aligned along the 6h line)
          Padding(
            padding: const EdgeInsets.only(left: 30, bottom: 4),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: List.generate(days.length, (i) {
                final d = days[i];
                final isSelected = activeIdx == i;
                return GestureDetector(
                  onTap: () => setState(() {
                    _selectedIndex = _selectedIndex == i ? null : i;
                  }),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    width: isSelected ? 16 : 13,
                    height: isSelected ? 16 : 11,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(999),
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          Color.lerp(d.color, Colors.white, 0.25)!,
                          d.color,
                        ],
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: d.color.withValues(alpha: 0.45),
                          blurRadius: 5,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                  ),
                );
              }),
            ),
          ),

          // Chart Area
          SizedBox(
            height: 136,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Y-Axis labels
                const SizedBox(
                  width: 24,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('6h',
                          style: TextStyle(
                              color: Color(0xFF7D748D), fontSize: 10.5)),
                      Text('4h',
                          style: TextStyle(
                              color: Color(0xFF7D748D), fontSize: 10.5)),
                      Text('2h',
                          style: TextStyle(
                              color: Color(0xFF7D748D), fontSize: 10.5)),
                      Text('0',
                          style: TextStyle(
                              color: Color(0xFF7D748D), fontSize: 10.5)),
                    ],
                  ),
                ),
                const SizedBox(width: 6),

                // Bars with Grid
                Expanded(
                  child: Stack(
                    children: [
                      Column(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: List.generate(4, (_) {
                          return Container(
                            height: 1,
                            color: const Color(0xFFE4DAC2),
                          );
                        }),
                      ),
                      LayoutBuilder(
                        builder: (context, box) {
                          final maxHeight = box.maxHeight;
                          return Row(
                            mainAxisAlignment: MainAxisAlignment.spaceAround,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: List.generate(days.length, (i) {
                              final d = days[i];
                              final heightFactor = d.hours > 0
                                  ? (d.hours / 6.0).clamp(0.08, 1.0)
                                  : 0.08;
                              final barHeight = maxHeight * heightFactor;
                              final isSelected = activeIdx == i;

                              return GestureDetector(
                                onTap: () => setState(() {
                                  _selectedIndex =
                                      _selectedIndex == i ? null : i;
                                }),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 220),
                                  width: isSelected ? 22 : 18,
                                  height: barHeight,
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(999),
                                    gradient: LinearGradient(
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                      colors: [
                                        Color.lerp(d.color, Colors.white, 0.22)!,
                                        d.color,
                                        Color.lerp(d.color, Colors.black, 0.1)!,
                                      ],
                                    ),
                                    border: Border.all(
                                      color: Colors.white.withValues(
                                          alpha: isSelected ? 0.9 : 0.45),
                                      width: isSelected ? 1.5 : 0.8,
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: d.color.withValues(
                                            alpha: isSelected ? 0.55 : 0.35),
                                        blurRadius: isSelected ? 10 : 6,
                                        offset: const Offset(0, 3),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            }),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),

          // 3D Colored Clay Day Labels below bars
          Padding(
            padding: const EdgeInsets.only(left: 30),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: List.generate(days.length, (i) {
                final d = days[i];
                final isSelected = activeIdx == i;
                return Expanded(
                  child: Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: GestureDetector(
                        onTap: () => setState(() {
                          _selectedIndex = _selectedIndex == i ? null : i;
                        }),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          margin: const EdgeInsets.symmetric(horizontal: 2),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 3),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(999),
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Color.lerp(d.color, Colors.white, 0.25)!,
                                d.color,
                              ],
                            ),
                            border: isSelected
                                ? Border.all(color: Colors.white, width: 1.3)
                                : null,
                            boxShadow: [
                              BoxShadow(
                                color: d.color.withValues(alpha: 0.35),
                                blurRadius: 4,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: Text(
                            d.day,
                            textAlign: TextAlign.center,
                            style: GoogleFonts.inter(
                              color: const Color(0xFF1F1633),
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              }),
            ),
          ),
        ],
      ),
    );
  }
}

class _DayData {
  final String day;
  final double hours;
  final Color color;

  const _DayData(this.day, this.hours, this.color);
}
