import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/analytics3d/analytics_3d_stage.dart';
import '../../core/analytics3d/analytics_scene_controller.dart';
import '../../core/rendering3d/sanctuary_backend.dart';
import '../../core/widgets/clay_components.dart';
import '../../shared/models/book.dart';
import '../../shared/services/providers.dart';
import '../analytics/application/analytics_providers.dart';
import '../analytics/application/authoritative_analytics_service.dart';
import 'activity_store.dart';

typedef ActivityRange = ({DateTime first, DateTime last});
final activityRowsProvider = FutureProvider.autoDispose
    .family<List<Map<String, Object?>>, ActivityRange>((ref, range) async {
  ref.watch(activityChangesProvider);
  return await ref
          .watch(readingActivityProvider)
          ?.between(range.first, range.last) ??
      const [];
});

final _activityPullProvider =
    FutureProvider.autoDispose.family<void, ActivityRange>((ref, range) async {
  final store = ref.watch(readingActivityProvider);
  if (store == null) return;
  try {
    await store.sync();
    await store.pull(range.first, range.last);
  } catch (_) {
    // Offline history remains available.
  }
});

const _units = [
  'PDF pages',
  'EPUB locations',
  'Chapters listened',
  'Reading minutes',
  'Listening minutes'
];

class _Totals {
  final values = List<int>.filled(5, 0);

  void add(Map<String, Object?> row) {
    final index = switch (row['kind']) {
      'PDF' => 0,
      'EPUB' => 1,
      'CHAPTER' => 2,
      'READING' => 3,
      _ => 4,
    };
    values[index] += index < 3 ? 1 : row['seconds'] as int;
  }

  int display(int index) => index < 3 ? values[index] : values[index] ~/ 60;
}

final _todayTotalsProvider = Provider.autoDispose<_Totals?>((ref) {
  if (ref.watch(readingActivityProvider) == null) return null;
  final today = DateUtils.dateOnly(DateTime.now());
  final rows =
      ref.watch(activityRowsProvider((first: today, last: today))).valueOrNull;
  if (rows == null) return null;
  final totals = _Totals();
  for (final row in rows) {
    totals.add(row);
  }
  return totals;
});

class FloatingActivityCounters extends ConsumerWidget {
  const FloatingActivityCounters({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final totals = ref.watch(_todayTotalsProvider);
    if (totals == null) return const SizedBox.shrink();
    final pages = totals.values[0];
    final locations = totals.values[1];
    final chapters = totals.values[2];
    void open() => context.push('/reading-activity');

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _FloatingCounter(
          icon: Icons.menu_book_rounded,
          value: pages + locations,
          color: ClayColors.deepPurple,
          label:
              'Today: $pages PDF pages and $locations EPUB locations. Open reading stats',
          onTap: open,
        ),
        const SizedBox(width: 10),
        _FloatingCounter(
          icon: Icons.headphones_rounded,
          value: chapters,
          color: const Color(0xFF785027),
          label:
              'Today: $chapters audiobook chapters completed. Open reading stats',
          onTap: open,
        ),
      ],
    );
  }
}

class _FloatingCounter extends StatelessWidget {
  const _FloatingCounter(
      {required this.icon,
      required this.value,
      required this.color,
      required this.label,
      required this.onTap});

  final IconData icon;
  final int value;
  final Color color;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: label,
      excludeFromSemantics: true,
      child: Semantics(
        button: true,
        onTap: onTap,
        label: label,
        child: ExcludeSemantics(
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(28),
              onTap: onTap,
              child: SizedBox(
                width: 56,
                height: 66,
                child: Stack(
                  alignment: Alignment.topCenter,
                  children: [
                    ClayCard(
                      color: color,
                      borderRadius: 28,
                      padding: const EdgeInsets.fromLTRB(12, 10, 12, 14),
                      child: Icon(icon, color: Colors.white, size: 22),
                    ),
                    Positioned(
                      bottom: 0,
                      child: ClayCard(
                        color: const Color(0xFFFFF2D1),
                        borderRadius: 18,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 7, vertical: 3),
                        border: Border.all(color: color, width: 1.5),
                        child: Text(value > 999 ? '999+' : '$value',
                            style: TextStyle(
                                color: color, fontWeight: FontWeight.w900)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class ProfileActivityStats extends ConsumerWidget {
  const ProfileActivityStats({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final totals = ref.watch(_todayTotalsProvider);
    if (totals == null) return const SizedBox.shrink();
    return ClayCard(
      color: const Color(0xFFFFF3D5),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Today’s stats',
            style: Theme.of(context)
                .textTheme
                .titleMedium
                ?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        Wrap(spacing: 16, runSpacing: 8, children: [
          Text('${totals.values[0]} PDF pages'),
          Text('${totals.values[1]} EPUB locations'),
          Text('${totals.values[2]} audiobook chapters completed'),
        ]),
        TextButton.icon(
          onPressed: () => context.push('/reading-activity'),
          icon: const Icon(Icons.insights_outlined),
          label: const Text('See activity history'),
        ),
      ]),
    );
  }
}

class ReadingActivitySummary extends ConsumerWidget {
  const ReadingActivitySummary({super.key, this.year, this.month});

  final int? year;
  final int? month;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = DateUtils.dateOnly(DateTime.now());
    final first = year == null ? today : DateTime(year!, month ?? 1);
    final last = year == null
        ? today
        : month == null
            ? DateTime(year!, 12, 31)
            : DateTime(year!, month! + 1, 0);
    final rows =
        ref.watch(activityRowsProvider((first: first, last: last))).valueOrNull;
    if (rows == null) return const SizedBox.shrink();
    final totals = _Totals();
    for (final row in rows) {
      totals.add(row);
    }
    return Card(
      child: ListTile(
        leading: const Icon(Icons.insights_outlined),
        title:
            Text(year == null ? 'Reading activity today' : 'Reading activity'),
        subtitle: Text(
            '${totals.values[0]} PDF pages · ${totals.values[1]} EPUB locations · '
            '${totals.values[2]} chapters'),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => context.push(year == null
            ? '/reading-activity'
            : '/reading-activity/calendar?date=${activityDate(first)}'),
      ),
    );
  }
}

class ReadingActivityScreen extends ConsumerStatefulWidget {
  const ReadingActivityScreen(
      {super.key, this.initialView = 0, this.initialDate});
  final int initialView;
  final DateTime? initialDate;

  @override
  ConsumerState<ReadingActivityScreen> createState() =>
      _ReadingActivityScreenState();
}

class _ReadingActivityScreenState extends ConsumerState<ReadingActivityScreen> {
  late DateTime _date =
      DateUtils.dateOnly(widget.initialDate ?? DateTime.now());
  // 0 = Daily Clock, 1 = Weekly Towers, 2 = Calendar Heatmap, 3 = Observatory Overview
  late int _view = widget.initialView;
  int _unit = 0;
  String _modalityFilter = 'ALL'; // ALL | READING | LISTENING
  bool _syncing = false;
  String? _pickedInfo;

  late final Analytics3DSceneController _observatoryCtrl =
      Analytics3DSceneController(
    sceneId: SanctuarySceneId.activityObservatory,
    onPick: (p) => _handlePick('Observatory: ${p['label']} · ${p['value']} min'),
  );
  late final Analytics3DSceneController _dailyClockCtrl =
      Analytics3DSceneController(
    sceneId: SanctuarySceneId.dailyClock,
    onPick: (p) => _handlePick(
        'Hour ${p['hour'].toString().padLeft(2, '0')}:00 · ${p['minutes']} min'),
  );
  late final Analytics3DSceneController _weeklyTowersCtrl =
      Analytics3DSceneController(
    sceneId: SanctuarySceneId.weeklyTowers,
    onPick: (p) {
      final idx = (p['index'] as num?)?.toInt();
      if (idx != null) {
        final monday = DateTime(_date.year, _date.month, _date.day)
            .subtract(Duration(days: _date.weekday - 1));
        setState(() {
          _date = DateTime(monday.year, monday.month, monday.day + idx);
          _view = 0;
        });
      }
    },
  );
  late final Analytics3DSceneController _heatmapCtrl =
      Analytics3DSceneController(
    sceneId: SanctuarySceneId.annualHeatmap,
    onPick: (p) => _handlePick(
        '${p['date']} · ${p['minutes']} min · ${p['pages']} pages'),
  );

  void _handlePick(String message) {
    if (!mounted) return;
    setState(() => _pickedInfo = message);
  }

  @override
  void dispose() {
    _observatoryCtrl.onDispose();
    _dailyClockCtrl.onDispose();
    _weeklyTowersCtrl.onDispose();
    _heatmapCtrl.onDispose();
    super.dispose();
  }

  DateTime _day(int delta) =>
      DateTime(_date.year, _date.month, _date.day + delta);
  DateTime get _monthStart => DateTime(_date.year, _date.month);
  DateTime get _monthEnd => DateTime(_date.year, _date.month + 1, 0);

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
        context: context,
        initialDate: _date,
        firstDate: DateTime(2000),
        lastDate: DateTime(2100));
    if (picked != null && mounted) setState(() => _date = picked);
  }

  List<Book> _safeBooks() {
    try {
      return ref.watch(booksProvider).valueOrNull ?? const <Book>[];
    } catch (_) {
      return const <Book>[];
    }
  }

  List<Map<String, Object?>> _applyModalityFilter(
      List<Map<String, Object?>> rows) {
    if (_modalityFilter == 'ALL') return rows;
    return rows.where((r) {
      final kind = r['kind']?.toString() ?? '';
      if (_modalityFilter == 'READING') {
        return kind == 'READING' || kind == 'PDF' || kind == 'EPUB';
      }
      return kind == 'LISTENING' || kind == 'CHAPTER';
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final from = switch (_view) {
      1 => _day(1 - _date.weekday),
      2 => DateTime(_date.year, 1, 1),
      3 => _day(-29),
      _ => _date
    };
    final through = switch (_view) {
      1 => _day(7 - _date.weekday),
      2 => DateTime(_date.year, 12, 31),
      3 => _date,
      _ => _date
    };

    final monthStart = _monthStart;
    final monthEnd = _monthEnd;

    ref.watch(_activityPullProvider((first: from, last: through)));
    final data = ref.watch(activityRowsProvider((first: from, last: through)));
    final store = ref.watch(readingActivityProvider);
    final streak = ref.watch(readingStreakProvider).valueOrNull;

    return Scaffold(
      backgroundColor: ClayColors.background,
      appBar: AppBar(
        title: Text(switch (_view) {
          0 => 'Daily Reading Activity',
          1 => 'Weekly Reading Activity',
          2 => 'Annual Activity Heatmap',
          _ => 'Reading Activity Observatory',
        }),
        actions: [
          if (store != null)
            IconButton(
              tooltip: 'Retry activity sync',
              icon: const Icon(Icons.sync),
              onPressed: _syncing
                  ? null
                  : () async {
                      setState(() => _syncing = true);
                      try {
                        await store.sync();
                        await store.pull(from, through);
                      } finally {
                        if (mounted) setState(() => _syncing = false);
                      }
                    },
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Wrap(spacing: 8, runSpacing: 6, children: [
            for (final entry in const [
              (3, 'Observatory'),
              (0, 'Daily'),
              (1, 'Weekly'),
              (2, 'Calendar'),
            ])
              ChoiceChip(
                  label: Text(entry.$2),
                  selected: _view == entry.$1,
                  onSelected: (_) => setState(() => _view = entry.$1)),
          ]),
          const SizedBox(height: 8),
          Wrap(
              spacing: 6,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                TextButton(
                    onPressed: () => setState(
                        () => _date = DateUtils.dateOnly(DateTime.now())),
                    child: const Text('Today')),
                TextButton(
                    onPressed: () {
                      final now = DateTime.now();
                      setState(() =>
                          _date = DateTime(now.year, now.month, now.day - 1));
                    },
                    child: const Text('Yesterday')),
                OutlinedButton.icon(
                    onPressed: _pickDate,
                    icon: const Icon(Icons.event),
                    label: Text(DateFormat.yMMMd().format(_date))),
                for (final f in const [
                  ('ALL', 'All'),
                  ('READING', 'Reading'),
                  ('LISTENING', 'Listening'),
                ])
                  FilterChip(
                    label: Text(f.$2),
                    selected: _modalityFilter == f.$1,
                    onSelected: (_) => setState(() => _modalityFilter = f.$1),
                  ),
              ]),
          if (_pickedInfo != null) ...[
            const SizedBox(height: 8),
            ClayCard(
              color: const Color(0xFFFFF8E8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Text(_pickedInfo!,
                  style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
          ],
          const SizedBox(height: 12),
          data.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (_, __) => const Text('Could not open your activity history.'),
            data: (rawRows) {
              final rows = _applyModalityFilter(rawRows);
              return switch (_view) {
                3 => _observatory(rows, streak?.currentStreakDays ?? 0),
                1 => _weekly(from, rows),
                2 => _calendar(monthStart, monthEnd, rows),
                _ => _daily(rows),
              };
            },
          ),
        ],
      ),
    );
  }

  Widget _observatory(List<Map<String, Object?>> rows, int currentStreak) {
    final byDate = <String, _Totals>{};
    for (final row in rows) {
      (byDate[row['day'] as String] ??= _Totals()).add(row);
    }
    final totals = _Totals();
    for (final row in rows) {
      totals.add(row);
    }
    final timelineBars = <Map<String, dynamic>>[];
    final keys = byDate.keys.toList()..sort();
    for (final k in keys.skip((keys.length - 10).clamp(0, keys.length))) {
      final t = byDate[k]!;
      timelineBars.add({
        'label': k.length >= 10 ? k.substring(5) : k,
        'value': t.display(3) + t.display(4),
        'color': '#6C5CE7',
      });
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _observatoryCtrl.updateSceneData({'timeline': timelineBars});
      }
    });

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Analytics3DStage(
          controller: _observatoryCtrl,
          title: '3D Reading Activity Observatory',
          subtitle: '30-day session timeline · ${totals.display(3)}m reading · ${totals.display(4)}m listening',
          badgeText: '$currentStreak d streak',
          supportsOrtho: true,
          height: 205,
          accessibleSummaryRows: [
            (label: '30-day Reading Minutes', value: '${totals.display(3)} min'),
            (label: '30-day Listening Minutes', value: '${totals.display(4)} min'),
            (label: 'PDF Pages / EPUB Locations', value: '${totals.display(0)} / ${totals.display(1)}'),
            (label: 'Chapters Listened', value: '${totals.display(2)}'),
          ],
          fallbackChild: Container(
            color: const Color(0xFFF4EFFB),
            alignment: Alignment.center,
            child: Text(
              '30-day total: ${totals.display(3) + totals.display(4)} min · $currentStreak day streak',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ActionChip(
              avatar: const Icon(Icons.schedule_rounded, size: 16),
              label: const Text('24h Daily Clock'),
              onPressed: () => setState(() => _view = 0),
            ),
            ActionChip(
              avatar: const Icon(Icons.bar_chart_rounded, size: 16),
              label: const Text('Weekly Towers'),
              onPressed: () => setState(() => _view = 1),
            ),
            ActionChip(
              avatar: const Icon(Icons.terrain_rounded, size: 16),
              label: const Text('Annual Heatmap'),
              onPressed: () => setState(() => _view = 2),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _daily(rows),
      ],
    );
  }

  Widget _daily(List<Map<String, Object?>> rows) {
    final totals = _Totals();
    final books = <String, List<Map<String, Object?>>>{};
    final hours = List.generate(24, (h) => <String, dynamic>{
          'hour': h,
          'minutes': 0,
          'listening': false,
        });

    for (final row in rows) {
      totals.add(row);
      (books[row['book'] as String] ??= []).add(row);
      final stamp = DateTime.tryParse(row['stamp']?.toString() ?? '')?.toLocal();
      if (stamp != null) {
        final h = stamp.hour.clamp(0, 23);
        final kind = row['kind']?.toString() ?? '';
        final addMin = kind == 'READING' || kind == 'LISTENING'
            ? ((row['seconds'] as int? ?? 0) / 60).ceil()
            : 1;
        hours[h]['minutes'] = (hours[h]['minutes'] as int) + addMin;
        if (kind == 'LISTENING' || kind == 'CHAPTER') {
          hours[h]['listening'] = true;
        }
      }
    }

    // Historical date-only books completed on _date without timed sessions
    final dateOnlyCompletions = _safeBooks().where((b) {
      if (b.status == ReadingStatus.deleted) return false;
      final d = b.completionDate;
      if (d == null) return false;
      return d.year == _date.year &&
          d.month == _date.month &&
          d.day == _date.day;
    }).toList();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _view == 0) {
        _dailyClockCtrl.updateSceneData({'hours': hours});
      }
    });

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (_view == 0) ...[
        Analytics3DStage(
          controller: _dailyClockCtrl,
          title: '3D 24-Hour Reading Clock · ${DateFormat.yMMMd().format(_date)}',
          subtitle: 'Hourly pillars separate reading (violet) & listening (coral)',
          badgeText: '${totals.display(3) + totals.display(4)}m',
          supportsOrtho: false,
          height: 195,
          accessibleSummaryRows: [
            for (var i = 0; i < _units.length; i++)
              (label: _units[i], value: '${totals.display(i)}'),
          ],
          fallbackChild: Container(
            color: const Color(0xFFF4EFFB),
            alignment: Alignment.center,
            child: Text(
              '${totals.display(3)}m reading · ${totals.display(4)}m listening',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ),
        const SizedBox(height: 12),
      ],
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (var i = 0; i < _units.length; i++)
          ClayCard(child: Text('${totals.display(i)} ${_units[i]}')),
      ]),
      if (dateOnlyCompletions.isNotEmpty) ...[
        const SizedBox(height: 12),
        ClayCard(
          color: const Color(0xFFEAF7F0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Date-Only Completed Books',
                  style: TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              for (final b in dateOnlyCompletions)
                Text('• ${b.title} by ${b.author} (completion date recorded)'),
            ],
          ),
        ),
      ],
      const SizedBox(height: 12),
      if (rows.isEmpty && dateOnlyCompletions.isEmpty)
        const Text('No activity recorded for this date.'),
      for (final book in books.values) _bookBreakdown(book),
    ]);
  }

  Widget _bookBreakdown(List<Map<String, Object?>> rows) {
    final totals = _Totals();
    final sessions =
        <({DateTime start, DateTime end, int seconds, String kind})>[];
    final chapters = <Map<String, Object?>>[];
    for (final row in rows) {
      totals.add(row);
      final kind = row['kind'] as String;
      if (kind == 'CHAPTER') chapters.add(row);
      if (kind != 'READING' && kind != 'LISTENING') continue;
      final start = DateTime.parse(row['stamp'] as String).toLocal();
      final seconds = row['seconds'] as int;
      final end = start.add(Duration(seconds: seconds));
      final previous = sessions.lastOrNull;
      if (previous != null &&
          previous.kind == kind &&
          !start.isBefore(previous.end) &&
          start.difference(previous.end) <= const Duration(seconds: 2)) {
        sessions[sessions.length - 1] = (
          start: previous.start,
          end: end,
          seconds: previous.seconds + seconds,
          kind: kind
        );
      } else {
        sessions.add((start: start, end: end, seconds: seconds, kind: kind));
      }
    }
    final name = rows.firstWhere((row) => row['kind'] != 'CHAPTER',
        orElse: () => rows.first)['label'] as String;
    final earliest = DateTime.parse(rows.first['stamp'] as String).toLocal();
    final latestEvent = DateTime.parse(rows.last['stamp'] as String).toLocal();
    final sessionEnd = sessions.lastOrNull?.end;
    final latest = sessionEnd != null && sessionEnd.isAfter(latestEvent)
        ? sessionEnd
        : latestEvent;
    final time = DateFormat.jm();
    return Card(
        child: ExpansionTile(
      title: Text(name),
      subtitle: Text(
          '${totals.values[0]} PDF pages · ${totals.values[1]} EPUB locations · '
          '${totals.values[2]} chapters'),
      children: [
        ListTile(
            title: const Text('First and last activity'),
            subtitle:
                Text('${time.format(earliest)} – ${time.format(latest)}')),
        for (final item in sessions)
          ListTile(
            title: Text(item.kind == 'READING'
                ? 'Reading session'
                : 'Listening session'),
            subtitle:
                Text('${time.format(item.start)} – ${time.format(item.end)}'),
            trailing: Text('${item.seconds ~/ 60}m ${item.seconds % 60}s'),
          ),
        for (final chapter in chapters)
          ListTile(
            title: Text(chapter['label'] as String),
            subtitle: Text(time
                .format(DateTime.parse(chapter['stamp'] as String).toLocal())),
            trailing: Text("${chapter['seconds']}%"),
          ),
      ],
    ));
  }

  Widget _weekly(DateTime monday, List<Map<String, Object?>> rows) {
    final totals = <String, _Totals>{};
    for (final row in rows) {
      (totals[row['day'] as String] ??= _Totals()).add(row);
    }
    final counts = [
      for (var i = 0; i < 7; i++)
        totals[activityDate(
                    DateTime(monday.year, monday.month, monday.day + i))]
                ?.display(_unit) ??
            0,
    ];
    final weekSum = counts.fold<int>(0, (s, c) => s + c);
    final prevWeekEnd = monday.subtract(const Duration(days: 1));
    final prevWeekStart = monday.subtract(const Duration(days: 7));
    final prevRows = ref
            .watch(activityRowsProvider((first: prevWeekStart, last: prevWeekEnd)))
            .valueOrNull ??
        const [];
    final prevSum = prevRows.fold<int>(0, (sum, row) {
      final t = _Totals()..add(row);
      return sum + t.display(_unit);
    });
    final deltaPct = AuthoritativeAnalyticsService.safePercentDelta(weekSum, prevSum);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _weeklyTowersCtrl.updateSceneData({
          'days': [
            for (var i = 0; i < 7; i++)
              {
                'label': DateFormat.E().format(
                    DateTime(monday.year, monday.month, monday.day + i)),
                'value': counts[i],
                'color': _unit >= 4 ? '#FF9E7D' : '#6C5CE7',
              },
          ],
        });
      }
    });

    final maximum =
        counts.fold<int>(1, (max, value) => value > max ? value : max);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Analytics3DStage(
        controller: _weeklyTowersCtrl,
        title: '3D Weekly Activity Towers',
        subtitle: deltaPct == null
            ? 'Weekly total: $weekSum ${_units[_unit]} (no prior week baseline)'
            : 'Weekly total: $weekSum ${_units[_unit]} (${deltaPct >= 0 ? '+' : ''}$deltaPct% vs prior week)',
        badgeText: '$weekSum',
        supportsOrtho: true,
        height: 205,
        accessibleSummaryRows: [
          for (var i = 0; i < 7; i++)
            (
              label: DateFormat.EEEE()
                  .format(DateTime(monday.year, monday.month, monday.day + i)),
              value: '${counts[i]} ${_units[_unit]}'
            ),
        ],
        fallbackChild: Container(
          color: const Color(0xFFF4EFFB),
          alignment: Alignment.center,
          child: Text(
            'Weekly total: $weekSum ${_units[_unit]}',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
      ),
      const SizedBox(height: 12),
      DropdownButton<int>(
          value: _unit,
          items: [
            for (final item in _units.asMap().entries)
              DropdownMenuItem(value: item.key, child: Text(item.value))
          ],
          onChanged: (value) {
            if (value != null) setState(() => _unit = value);
          }),
      for (var i = 0; i < 7; i++)
        ListTile(
          title: Text(DateFormat.E()
              .format(DateTime(monday.year, monday.month, monday.day + i))),
          subtitle: LinearProgressIndicator(value: counts[i] / maximum),
          trailing: Text('${counts[i]}'),
          onTap: () => setState(() {
            _date = DateTime(monday.year, monday.month, monday.day + i);
            _view = 0;
          }),
        ),
    ]);
  }

  Widget _calendar(
      DateTime monthStart, DateTime monthEnd, List<Map<String, Object?>> rows) {
    final totals = <String, _Totals>{};
    for (final row in rows) {
      (totals[row['day'] as String] ??= _Totals()).add(row);
    }

    // Build full 365/366-day heatmap cells for the selected year
    final jan1 = DateTime(_date.year, 1, 1);
    final dec31 = DateTime(_date.year, 12, 31);
    final totalDaysInYear = dec31.difference(jan1).inDays + 1;
    final cells = <Map<String, dynamic>>[];
    int activeDaysInYear = 0;
    for (var i = 0; i < totalDaysInYear; i++) {
      final d = jan1.add(Duration(days: i));
      final key = activityDate(d);
      final t = totals[key];
      final mins = (t?.display(3) ?? 0) + (t?.display(4) ?? 0);
      final pages = (t?.values[0] ?? 0) + (t?.values[1] ?? 0);
      if (mins > 0 || pages > 0) activeDaysInYear++;
      cells.add({
        'date': key,
        'minutes': mins,
        'pages': pages,
      });
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _heatmapCtrl.updateSceneData({'cells': cells, 'year': _date.year});
      }
    });

    final start = monthStart.weekday - 1;
    return Column(children: [
      Analytics3DStage(
        controller: _heatmapCtrl,
        title: '3D Annual Activity Heatmap · ${_date.year}',
        subtitle: '$activeDaysInYear active days across $totalDaysInYear days',
        badgeText: '$activeDaysInYear/${totalDaysInYear}d',
        supportsOrtho: true,
        height: 185,
        accessibleSummaryRows: [
          (label: 'Year', value: '${_date.year} ($totalDaysInYear days)'),
          (label: 'Active Days', value: '$activeDaysInYear'),
        ],
        fallbackChild: Container(
          color: const Color(0xFFF4EFFB),
          alignment: Alignment.center,
          child: Text(
            '${_date.year}: $activeDaysInYear active days out of $totalDaysInYear',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
      ),
      const SizedBox(height: 12),
      ListTile(
        leading: IconButton(
            tooltip: 'Previous month',
            icon: const Icon(Icons.chevron_left),
            onPressed: () =>
                setState(() => _date = DateTime(_date.year, _date.month - 1))),
        title:
            Text(DateFormat.yMMMM().format(_date), textAlign: TextAlign.center),
        trailing: IconButton(
            tooltip: 'Next month',
            icon: const Icon(Icons.chevron_right),
            onPressed: () =>
                setState(() => _date = DateTime(_date.year, _date.month + 1))),
      ),
      Row(children: [
        for (final day in ['M', 'T', 'W', 'T', 'F', 'S', 'S'])
          Expanded(child: Center(child: Text(day)))
      ]),
      GridView.count(
          crossAxisCount: 7,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          children: [
            for (var i = 0; i < start; i++) const SizedBox.shrink(),
            for (var i = 1; i <= monthEnd.day; i++)
              _calendarDay(i,
                  totals[activityDate(DateTime(_date.year, _date.month, i))]),
          ]),
      const Text('Green • Reading    Purple • Listening'),
    ]);
  }

  Widget _calendarDay(int day, _Totals? totals) {
    final read = totals != null && totals.values[0] + totals.values[1] > 0;
    final heard = totals != null && totals.values[2] > 0;
    return TextButton(
      style: TextButton.styleFrom(padding: EdgeInsets.zero),
      onPressed: () => setState(() {
        _date = DateTime(_date.year, _date.month, day);
        _view = 0;
      }),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Text('$day'),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          if (read) const Icon(Icons.circle, size: 6, color: Colors.green),
          if (heard)
            const Icon(Icons.circle, size: 6, color: ClayColors.primaryPurple),
        ]),
      ]),
    );
  }
}
