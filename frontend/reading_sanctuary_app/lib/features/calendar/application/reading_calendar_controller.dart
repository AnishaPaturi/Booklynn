import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../authentication/presentation/providers/auth_provider.dart';
import '../../analytics/application/analytics_providers.dart';
import '../../reading_activity/activity_store.dart';
import '../data/models/reading_calendar_models.dart';

class CalendarState {
  final int year;
  final int month;
  final CalendarDayData? selectedDay;
  final AsyncValue<CalendarMonthData> monthData;

  const CalendarState({
    required this.year,
    required this.month,
    this.selectedDay,
    required this.monthData,
  });

  CalendarState copyWith({
    int? year,
    int? month,
    CalendarDayData? selectedDay,
    AsyncValue<CalendarMonthData>? monthData,
  }) {
    return CalendarState(
      year: year ?? this.year,
      month: month ?? this.month,
      selectedDay: selectedDay ?? this.selectedDay,
      monthData: monthData ?? this.monthData,
    );
  }
}

class ReadingCalendarNotifier extends StateNotifier<CalendarState> {
  final Ref _ref;
  int _generation = 0;

  ReadingCalendarNotifier(this._ref)
      : super(CalendarState(
          year: DateTime.now().year,
          month: DateTime.now().month,
          monthData: const AsyncLoading(),
        )) {
    loadMonth(state.year, state.month);
  }

  Future<void> loadMonth(int year, int month) async {
    final generation = ++_generation;
    final previousSelection = state.selectedDay?.date;
    state = CalendarState(
        year: year, month: month, monthData: const AsyncLoading());

    try {
      final repo = _ref.read(analyticsRepositoryProvider);
      final store = _ref.read(readingActivityProvider);
      final first = DateTime(year, month);
      final last = DateTime(year, month + 1, 0);
      CalendarMonthData data;
      try {
        data = await repo.getCalendar(year: year, month: month);
        if (!mounted || generation != _generation) return;
        if (store != null) {
          try {
            await store.pull(first, last);
          } catch (_) {}
          if (!mounted || generation != _generation) return;
          try {
            final rows = await store.between(first, last);
            if (rows.isNotEmpty) data = reconcile(data, rows);
          } catch (_) {
            // A failed local read should not discard the server month.
          }
        }
      } catch (_) {
        if (store == null || !mounted || generation != _generation) rethrow;
        final rows = await store.between(first, last);
        if (rows.isEmpty) rethrow;
        data = reconcile(emptyMonth(year, month, DateTime.now()), rows);
      }
      if (!mounted || generation != _generation) return;
      final today = DateTime.now();
      CalendarDayData? defaultSelection;
      for (final d in data.days) {
        if (d.date.year == today.year &&
            d.date.month == today.month &&
            d.date.day == today.day) {
          defaultSelection = d;
          break;
        }
      }
      if (previousSelection != null &&
          previousSelection.year == year &&
          previousSelection.month == month) {
        defaultSelection = data.days
                .where((d) => d.date.day == previousSelection.day)
                .firstOrNull ??
            defaultSelection;
      }
      defaultSelection ??= data.days.isNotEmpty ? data.days.first : null;

      state = state.copyWith(
        monthData: AsyncData(data),
        selectedDay: defaultSelection,
      );
    } catch (e, st) {
      if (mounted && generation == _generation)
        state = state.copyWith(monthData: AsyncError(e, st));
    }
  }

  static CalendarMonthData emptyMonth(int year, int month, DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    final days = List.generate(DateTime(year, month + 1, 0).day, (index) {
      final date = DateTime(year, month, index + 1);
      return CalendarDayData(
          date: date,
          isToday: date == today,
          isFuture: date.isAfter(today),
          hasRead: false,
          pagesRead: 0,
          minutesRead: 0,
          booksReadCount: 0,
          books: const []);
    });
    return CalendarMonthData(
        month: activityDate(days.first.date).substring(0, 7),
        year: year,
        monthValue: month,
        daysRead: 0,
        daysMissed: 0,
        totalPagesRead: 0,
        totalMinutesRead: 0,
        bestStreakInMonth: 0,
        days: days);
  }

  static CalendarMonthData reconcile(
      CalendarMonthData remote, List<Map<String, Object?>> rows) {
    final byDay = <String, List<Map<String, Object?>>>{};
    final seen = <String>{};
    for (final row in rows) {
      final id = row['id'] as String?;
      if (id != null && !seen.add(id)) continue;
      if (!const {'READING', 'LISTENING', 'EPUB', 'PDF'}.contains(row['kind']))
        continue;
      (byDay[row['day'] as String] ??= []).add(row);
    }
    final days = remote.days.map((day) {
      final events = byDay[activityDate(day.date)];
      if (events == null || day.isFuture) return day;
      final details = {for (final book in day.books) book.bookId: book};
      final grouped = <String, List<Map<String, Object?>>>{};
      for (final event in events) {
        (grouped[event['book'] as String] ??= []).add(event);
      }
      var localSeconds = 0;
      for (final group in grouped.entries) {
        final old = details[group.key];
        final seconds = group.value
            .where((r) => r['kind'] == 'LISTENING' || r['kind'] == 'READING')
            .fold<int>(0, (n, r) => n + (r['seconds'] as int? ?? 0));
        localSeconds += seconds;
        final pages = group.value
            .where((r) => r['kind'] == 'PDF' || r['kind'] == 'EPUB')
            .length;
        details[group.key] = CalendarBookActivity(
            bookId: group.key,
            title: old?.title ??
                group.value.first['label'] as String? ??
                'Untitled',
            author: old?.author ?? '',
            pagesRead:
                pages > (old?.pagesRead ?? 0) ? pages : old?.pagesRead ?? 0,
            minutesRead: seconds ~/ 60 > (old?.minutesRead ?? 0)
                ? seconds ~/ 60
                : old?.minutesRead ?? 0);
      }
      final pages = details.values.fold<int>(0, (n, b) => n + b.pagesRead);
      final detailedMinutes =
          details.values.fold<int>(0, (n, b) => n + b.minutesRead);
      final minutes = detailedMinutes > localSeconds ~/ 60
          ? detailedMinutes
          : localSeconds ~/ 60;
      return CalendarDayData(
          date: day.date,
          hasRead: true,
          isToday: day.isToday,
          isFuture: day.isFuture,
          pagesRead: pages > day.pagesRead ? pages : day.pagesRead,
          minutesRead: minutes > day.minutesRead ? minutes : day.minutesRead,
          booksReadCount: details.length > day.booksReadCount
              ? details.length
              : day.booksReadCount,
          books: details.values.toList());
    }).toList();
    var run = 0;
    var best = 0;
    for (final day in days) {
      run = day.hasRead && !day.isFuture ? run + 1 : 0;
      if (run > best) best = run;
    }
    return CalendarMonthData(
        month: remote.month,
        year: remote.year,
        monthValue: remote.monthValue,
        daysRead: days.where((d) => d.hasRead && !d.isFuture).length,
        daysMissed:
            days.where((d) => !d.hasRead && !d.isFuture && !d.isToday).length,
        totalPagesRead: days.fold<int>(0, (s, d) => s + d.pagesRead),
        totalMinutesRead: days.fold<int>(0, (s, d) => s + d.minutesRead),
        bestStreakInMonth: best,
        freezeUsed: remote.freezeUsed,
        totalFreezes: remote.totalFreezes,
        days: days);
  }

  Future<void> refreshLocalActivity() async {
    final generation = _generation;
    final data = state.monthData.valueOrNull;
    final store = _ref.read(readingActivityProvider);
    if (data == null || store == null) return;
    try {
      final rows = await store.between(DateTime(state.year, state.month),
          DateTime(state.year, state.month + 1, 0));
      if (!mounted || generation != _generation) return;
      final updated = reconcile(data, rows);
      final selected = updated.days
          .where((d) => d.date.day == state.selectedDay?.date.day)
          .firstOrNull;
      state =
          state.copyWith(monthData: AsyncData(updated), selectedDay: selected);
    } catch (_) {}
  }

  void previousMonth() {
    int y = state.year;
    int m = state.month - 1;
    if (m < 1) {
      m = 12;
      y--;
    }
    loadMonth(y, m);
  }

  void nextMonth() {
    int y = state.year;
    int m = state.month + 1;
    if (m > 12) {
      m = 1;
      y++;
    }
    loadMonth(y, m);
  }

  void selectDay(CalendarDayData day) {
    state = state.copyWith(selectedDay: day);
  }
}

final readingCalendarProvider =
    StateNotifierProvider<ReadingCalendarNotifier, CalendarState>((ref) {
  ref.watch(authNotifierProvider.select((auth) => auth.user?.id));
  final notifier = ReadingCalendarNotifier(ref);
  ref.listen(activityChangesProvider, (_, next) {
    if (next is AsyncData<void> && notifier.mounted) {
      // Refresh on recorded activity without pulling again and causing a loop.
      notifier.refreshLocalActivity();
    }
  });
  return notifier;
});
