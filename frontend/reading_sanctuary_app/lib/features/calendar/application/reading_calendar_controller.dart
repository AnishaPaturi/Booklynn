import 'package:flutter_riverpod/flutter_riverpod.dart';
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
      var data = await repo.getCalendar(year: year, month: month).timeout(const Duration(seconds: 20));
      final store = _ref.read(readingActivityProvider);
      if (store != null) {
        final first = DateTime(year, month);
        final last = DateTime(year, month + 1, 0);
        try {
          await store.pull(first, last).timeout(const Duration(seconds: 10));
        } catch (_) {}
        final rows = await store.between(first, last).timeout(const Duration(seconds: 10));
        if (rows.isNotEmpty) data = _withActivity(data, rows);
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

  CalendarMonthData _withActivity(
      CalendarMonthData remote, List<Map<String, Object?>> rows) {
    final days = remote.days.map((day) {
      final events =
          rows.where((r) => r['day'] == activityDate(day.date)).toList();
      if (events.isEmpty) return day;
      final pages =
          events.where((r) => r['kind'] == 'PDF' || r['kind'] == 'EPUB').length;
      final seconds = events
          .where((r) => r['kind'] == 'LISTENING')
          .fold<int>(0, (sum, r) => sum + (r['seconds'] as int? ?? 0));
      final books = events.map((r) => r['book'] as String).toSet();
      final active = events.any((r) =>
          r['kind'] == 'PDF' ||
          r['kind'] == 'EPUB' ||
          r['kind'] == 'LISTENING' ||
          r['kind'] == 'READING');
      return CalendarDayData(
          date: day.date,
          hasRead: day.hasRead || active,
          isToday: day.isToday,
          isFuture: day.isFuture,
          pagesRead: pages > day.pagesRead ? pages : day.pagesRead,
          minutesRead:
              seconds ~/ 60 > day.minutesRead ? seconds ~/ 60 : day.minutesRead,
          booksReadCount: books.length > day.booksReadCount
              ? books.length
              : day.booksReadCount,
          books: day.books);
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
      final updated = _withActivity(data, rows);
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
  final notifier = ReadingCalendarNotifier(ref);
  ref.listen(activityChangesProvider, (_, next) {
    if (next is AsyncData<void> && notifier.mounted) {
      // Refresh on recorded activity without pulling again and causing a loop.
      notifier.refreshLocalActivity();
    }
  });
  return notifier;
});
