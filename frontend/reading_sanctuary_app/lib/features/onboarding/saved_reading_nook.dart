import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/account_preferences.dart';
import '../analytics/application/analytics_providers.dart';
import '../authentication/presentation/providers/auth_provider.dart';
import '../reading_activity/activity_store.dart';
import 'reading_nook.dart';

final _savedNookProvider = FutureProvider.autoDispose
    .family<({Map<String, dynamic> style, int? week, int growth})?, String>(
        (ref, shelfId) async {
  final owner =
      ref.watch(authNotifierProvider.select((state) => state.user?.id));
  if (owner == null) return null;
  ref.watch(activityChangesProvider);
  final activity = ref.watch(readingActivityProvider);
  final analytics = ref.watch(analyticsRepositoryProvider);
  final prefs = await AccountPreferences.forAccount(owner);
  final key = 'booklynn.nook.$shelfId';
  final stored = prefs.getString(key);
  if (stored == null) return null;
  final Map<String, dynamic> style;
  try {
    style = jsonDecode(stored) as Map<String, dynamic>;
  } catch (_) {
    return null;
  }
  final today = DateUtils.dateOnly(DateTime.now());
  final monday =
      DateTime(today.year, today.month, today.day - today.weekday + 1);
  final started =
      DateTime.tryParse(style['startedAt']?.toString() ?? '') ?? today;
  final days = <DateTime>{};
  int? week;
  var growth = int.tryParse(prefs.getString('$key.growth') ?? '') ?? 0;
  try {
    if (activity != null) {
      final rows = await activity.between(
          started.isBefore(monday) ? started : monday, today);
      for (final row in rows) {
        final date = DateTime.tryParse(row['day']?.toString() ?? '');
        if (date != null) days.add(DateUtils.dateOnly(date));
      }
    } else {
      final months = <(int, int)>{
        (today.year, today.month),
        (monday.year, monday.month)
      };
      for (final (year, month) in months) {
        final calendar = await analytics.getCalendar(year: year, month: month);
        days.addAll(calendar.days
            .where((d) => d.hasRead)
            .map((d) => DateUtils.dateOnly(d.date)));
      }
    }
    week = days
        .where((day) => !day.isBefore(monday) && !day.isAfter(today))
        .length;
    final activeDays = days
        .where((day) => !day.isBefore(started) && !day.isAfter(today))
        .length;
    final nextGrowth = math.max(growth, math.min(12, activeDays));
    if (nextGrowth > growth) {
      growth = nextGrowth;
      await prefs.setString('$key.growth', '$growth');
    }
  } catch (_) {
    // The saved shelf remains available when activity is offline.
  }
  return (style: style, week: week, growth: growth);
});

class SavedReadingNook extends ConsumerWidget {
  const SavedReadingNook({
    super.key,
    required this.shelfId,
    required this.bookCount,
    required this.featuredTitle,
  });

  final String shelfId, featuredTitle;
  final int bookCount;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final saved = ref.watch(_savedNookProvider(shelfId)).valueOrNull;
    if (saved == null) return const SizedBox.shrink();
    final style = saved.style;
    int choice(String key) => ((style[key] as num?)?.toInt() ?? 0).clamp(0, 2);
    final goal = style['weekly'] is num
        ? (style['weekly'] as num).toInt().clamp(1, 7)
        : 4;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 530),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            ReadingNook(
              name: style['name']?.toString() ?? '',
              bookCount: bookCount,
              room: choice('room'),
              wall: choice('wall'),
              board: choice('board'),
              light: choice('light'),
              ornament: choice('ornament'),
              plant: choice('plant'),
              companion: choice('companion'),
              cool: style['cool'] == true,
              featuredTitle: featuredTitle,
              growthDays: saved.growth,
              character: choice('character'),
            ),
            const SizedBox(height: 10),
            Text(
                saved.week == null
                    ? 'Weekly reading goal · $goal days'
                    : '${saved.week} reading days this week · Goal $goal',
                style: Theme.of(context).textTheme.titleSmall),
          ]),
        ),
      ),
    );
  }
}
