import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/widgets/clay_components.dart';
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
  late int _view = widget.initialView;
  int _unit = 0;
  bool _syncing = false;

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

  @override
  Widget build(BuildContext context) {
    final from = switch (_view) {
      1 => _day(1 - _date.weekday),
      2 => _monthStart,
      _ => _date
    };
    final through = switch (_view) {
      1 => _day(7 - _date.weekday),
      2 => _monthEnd,
      _ => _date
    };
    ref.watch(_activityPullProvider((first: from, last: through)));
    final data = ref.watch(activityRowsProvider((first: from, last: through)));
    final store = ref.watch(readingActivityProvider);
    return Scaffold(
      backgroundColor: ClayColors.background,
      appBar: AppBar(
        title: const Text('Reading Activity'),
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
          Wrap(spacing: 8, children: [
            for (final entry in ['Daily', 'Weekly', 'Calendar'].asMap().entries)
              ChoiceChip(
                  label: Text(entry.value),
                  selected: _view == entry.key,
                  onSelected: (_) => setState(() => _view = entry.key)),
          ]),
          Wrap(
              spacing: 4,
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
              ]),
          const SizedBox(height: 12),
          data.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (_, __) =>
                const Text('Could not open your activity history.'),
            data: (rows) => switch (_view) {
              1 => _weekly(from, rows),
              2 => _calendar(rows),
              _ => _daily(rows),
            },
          ),
        ],
      ),
    );
  }

  Widget _daily(List<Map<String, Object?>> rows) {
    final totals = _Totals();
    final books = <String, List<Map<String, Object?>>>{};
    for (final row in rows) {
      totals.add(row);
      (books[row['book'] as String] ??= []).add(row);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (var i = 0; i < _units.length; i++)
          ClayCard(child: Text('${totals.display(i)} ${_units[i]}')),
      ]),
      const SizedBox(height: 12),
      if (rows.isEmpty) const Text('No activity recorded for this date.'),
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
    final maximum =
        counts.fold<int>(1, (max, value) => value > max ? value : max);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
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
        ),
    ]);
  }

  Widget _calendar(List<Map<String, Object?>> rows) {
    final totals = <String, _Totals>{};
    for (final row in rows) {
      (totals[row['day'] as String] ??= _Totals()).add(row);
    }
    final start = _monthStart.weekday - 1;
    return Column(children: [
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
            for (var i = 1; i <= _monthEnd.day; i++)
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
