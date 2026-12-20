import '../../features/analytics/data/models/daily_activity.dart';
import '../../features/analytics/data/models/goal_progress.dart';
import '../../features/analytics/data/models/reading_goal.dart';
import '../../shared/models/book.dart';

/// Shared schema version for every native widget snapshot written by Booklynn.
/// Native widgets must ignore snapshots with a newer major version.
const int widgetSnapshotSchemaVersion = 2;

/// Stable widget kinds. These match the existing native widget identifiers so
/// installed widgets keep working; the personal shelf is an added ninth kind.
class WidgetKinds {
  static const nowPlaying = 'now_playing';
  static const shelf = 'shelf';
  static const reader = 'reader';
  static const streak = 'streak';
  static const voice = 'voice';
  static const today = 'today';
  static const goals = 'goals';
  static const calendar = 'calendar';
  static const bookshelf = 'bookshelf';

  static const all = [
    nowPlaying,
    shelf,
    reader,
    streak,
    voice,
    today,
    goals,
    calendar,
    bookshelf,
  ];

  static const iosReloadKinds = {
    nowPlaying: ['AudiobookNowPlayingWidget', 'AudiobookShelfWidget'],
    shelf: ['AudiobookShelfWidget'],
    reader: ['ReaderWidget'],
    streak: ['ReadingStreakWidget', 'ReadingCalendarWidget'],
    voice: ['TranscriptWidget'],
    today: ['TodayActivityWidget'],
    goals: ['ReadingGoalsWidget'],
    calendar: ['ReadingCalendarWidget'],
    bookshelf: ['PersonalBookshelfWidget'],
  };
}

// Move by calendar dates, even on 23- and 25-hour local days.
DateTime widgetCalendarDay(DateTime value, int delta) {
  final local = value.toLocal();
  return DateTime(local.year, local.month, local.day + delta);
}

String widgetDateKey(DateTime value) {
  final local = value.toLocal();
  return '${local.year.toString().padLeft(4, '0')}-'
      '${local.month.toString().padLeft(2, '0')}-'
      '${local.day.toString().padLeft(2, '0')}';
}

Map<String, dynamic> buildWidgetEnvelope({
  required String kind,
  required Map<String, dynamic> data,
  required String? accountId,
  required int dataVersion,
  required DateTime updatedAt,
  bool darkTheme = false,
  String availability = 'ok',
}) {
  return {
    'schemaVersion': widgetSnapshotSchemaVersion,
    'kind': kind,
    'accountId': accountId ?? '',
    'dataVersion': dataVersion,
    'updatedAtMs': updatedAt.millisecondsSinceEpoch,
    'theme': darkTheme ? 'dark' : 'light',
    'availability': availability,
    'data': data,
  };
}

/// Reading-status eligibility for the Currently Reading widget. Only books
/// explicitly marked Currently Reading qualify. There is no arbitrary limit.
class CurrentlyReadingFilter {
  static bool isEligible(Book book) {
    if (book.status != ReadingStatus.currentlyReading) return false;
    if (book.deletedAt != null) return false;
    return book.files.any(
      (file) =>
          file.format == BookFileFormat.pdf ||
          file.format == BookFileFormat.epub,
    );
  }

  static List<Book> eligibleBooks(Iterable<Book> books) {
    final list = books.where(isEligible).toList();
    list.sort((a, b) {
      final aTime = a.lastOpenedAt ?? a.addedAt;
      final bTime = b.lastOpenedAt ?? b.addedAt;
      return bTime.compareTo(aTime);
    });
    return list;
  }

  static List<BookFile> readerFiles(Book book) => book.files
      .where((file) =>
          file.format == BookFileFormat.pdf ||
          file.format == BookFileFormat.epub)
      .toList();
}

class WidgetWeekDay {
  final String date;
  final bool active;
  final bool today;
  final bool future;
  final int readingMinutes;
  final int listeningMinutes;
  final int pagesRead;

  const WidgetWeekDay({
    required this.date,
    required this.active,
    required this.today,
    required this.future,
    this.readingMinutes = 0,
    this.listeningMinutes = 0,
    this.pagesRead = 0,
  });

  Map<String, dynamic> toJson() => {
        'date': date,
        'active': active,
        'today': today,
        'future': future,
        'readingMinutes': readingMinutes,
        'listeningMinutes': listeningMinutes,
        'pagesRead': pagesRead,
      };
}

class StreakSummary {
  final int current;
  final int longest;
  final bool todayQualified;
  final String? lastActiveDate;
  final int totalActiveDays;
  final List<WidgetWeekDay> week;
  final List<String> monthActiveDates;

  const StreakSummary({
    required this.current,
    required this.longest,
    required this.todayQualified,
    required this.lastActiveDate,
    required this.totalActiveDays,
    required this.week,
    required this.monthActiveDates,
  });

  Map<String, dynamic> toJson() => {
        'current': current,
        'longest': longest,
        'todayQualified': todayQualified,
        'lastActiveDate': lastActiveDate ?? '',
        'totalActiveDays': totalActiveDays,
        'week': week.map((e) => e.toJson()).toList(),
        'monthActiveDates': monthActiveDates,
      };
}

/// One canonical streak calculation. The same result is shared with the
/// native widgets instead of being recomputed differently in Swift and Kotlin.
class StreakMath {
  static DateTime _utcDay(DateTime local) =>
      DateTime.utc(local.year, local.month, local.day);

  static String _key(DateTime utcDay) =>
      '${utcDay.year.toString().padLeft(4, '0')}-'
      '${utcDay.month.toString().padLeft(2, '0')}-'
      '${utcDay.day.toString().padLeft(2, '0')}';

  static StreakSummary compute({
    required Iterable<String> activeDates,
    Iterable<String> frozenDates = const [],
    required DateTime now,
    int currentFallback = 0,
    int longestFallback = 0,
    DailyActivityResponse? activity,
  }) {
    final active =
        activeDates.map((e) => e.trim()).where((e) => e.isNotEmpty).toSet();
    final frozen =
        frozenDates.map((e) => e.trim()).where((e) => e.isNotEmpty).toSet();
    final today = _utcDay(now);
    final todayKey = _key(today);
    final yesterday = today.subtract(const Duration(days: 1));

    // Today is only required after the local day ends; an unfinished today
    // never breaks a streak that was alive yesterday.
    var cursor = active.contains(todayKey) || frozen.contains(todayKey)
        ? today
        : yesterday;
    var computedCurrent = 0;
    while (true) {
      final key = _key(cursor);
      if (active.contains(key)) {
        computedCurrent++;
      } else if (!frozen.contains(key)) {
        break;
      }
      cursor = cursor.subtract(const Duration(days: 1));
      if (computedCurrent > 100000) break;
    }

    final streakDays = <String>{...active, ...frozen};
    final ordered = streakDays.toList()..sort();
    var computedLongest = 0;
    var run = 0;
    DateTime? previous;
    for (final key in ordered) {
      final parsed = DateTime.tryParse('${key}T00:00:00Z');
      if (parsed == null) continue;
      if (previous == null || parsed.difference(previous).inDays == 1) {
        if (active.contains(key)) run++;
      } else {
        run = active.contains(key) ? 1 : 0;
      }
      if (run > computedLongest) computedLongest = run;
      previous = parsed;
    }

    final current = computedCurrent > 0
        ? computedCurrent
        : (active.isEmpty ? maxZero(currentFallback) : 0);
    final longest = [computedLongest, maxZero(longestFallback), current]
        .reduce((a, b) => a > b ? a : b);

    final byDate = <String, DailyActivityItem>{
      for (final item
          in activity?.dailyBreakdown ?? const <DailyActivityItem>[])
        item.date: item,
    };
    final week = <WidgetWeekDay>[];
    for (var offset = 6; offset >= 0; offset--) {
      final day = today.subtract(Duration(days: offset));
      final key = _key(day);
      final item = byDate[key];
      week.add(WidgetWeekDay(
        date: key,
        active: active.contains(key) || (item?.active ?? false),
        today: key == todayKey,
        future: false,
        readingMinutes: item?.readingMinutes ?? 0,
        listeningMinutes: item?.listeningMinutes ?? 0,
        pagesRead: item?.pagesRead ?? 0,
      ));
    }
    final lastActive =
        active.isNotEmpty ? (active.toList()..sort()).last : null;
    final monthPrefix =
        '${today.year.toString().padLeft(4, '0')}-${today.month.toString().padLeft(2, '0')}-';
    final monthActive = active.where((d) => d.startsWith(monthPrefix)).toList()
      ..sort();
    return StreakSummary(
      current: current,
      longest: longest,
      todayQualified: active.contains(todayKey),
      lastActiveDate: lastActive,
      totalActiveDays: active.length,
      week: week,
      monthActiveDates: monthActive,
    );
  }

  static int maxZero(int value) => value < 0 ? 0 : value;
}

class TodayActivityData {
  final Map<String, dynamic> json;
  const TodayActivityData(this.json);
}

/// Builds today's activity payload from the canonical analytics response plus
/// local activity rows. Availability flags keep "unavailable" separate from a
/// genuine zero.
Map<String, dynamic> buildTodayActivityData({
  required DateTime now,
  DailyActivityResponse? activity,
  List<Map<String, Object?>> localRows = const [],
  Iterable<Book> books = const [],
  List<ReadingGoalResponse> goals = const [],
  Map<String, GoalProgressResponse> goalProgress = const {},
  int defaultDailyGoalMinutes = 30,
  bool activityLoaded = false,
}) {
  final todayKey = widgetDateKey(now);
  DailyActivityItem? todayItem;
  for (final item in activity?.dailyBreakdown ?? const <DailyActivityItem>[]) {
    if (item.date == todayKey) {
      todayItem = item;
      break;
    }
  }
  final hasServerToday = activityLoaded && todayItem != null;
  final hasServerZero = activityLoaded && activity != null && todayItem == null;
  final serverToday = todayItem;
  final weekDays = activity?.dailyBreakdown ?? const <DailyActivityItem>[];
  final previousActivity = weekDays
      .where((item) => item.date == widgetDateKey(widgetCalendarDay(now, -1)))
      .firstOrNull;

  final localToday =
      localRows.where((row) => (row['day'] as String?) == todayKey).toList();
  final localPages = localToday
      .where((row) {
        final kind = (row['kind'] as String?) ?? '';
        return kind == 'PDF' || kind == 'EPUB';
      })
      .map((row) => row['id'])
      .whereType<String>()
      .toSet()
      .length;
  int localSeconds(bool listening) => localToday
      .where((row) =>
          (row['kind'] as String?) == (listening ? 'LISTENING' : 'READING'))
      .fold<int>(
          0, (sum, row) => sum + ((row['seconds'] as num?)?.toInt() ?? 0));
  final localChaptersListened = localToday
      .where((row) => (row['kind'] as String?) == 'CHAPTER')
      .map((row) => row['id'])
      .whereType<String>()
      .toSet()
      .length;

  final pagesRead = hasServerToday
      ? (serverToday?.pagesRead ?? 0)
      : (localPages > 0 ? localPages : 0);
  final chaptersRead = hasServerToday ? (serverToday?.chaptersRead ?? 0) : 0;
  final serverChaptersListened =
      hasServerToday ? (serverToday?.chaptersListened ?? 0) : 0;
  final chaptersListened = serverChaptersListened > 0
      ? serverChaptersListened
      : localChaptersListened;
  final readingMinutes = hasServerToday
      ? (serverToday?.readingMinutes ?? 0)
      : (localSeconds(false) / 60).round();
  final listeningMinutes = hasServerToday
      ? (serverToday?.listeningMinutes ?? 0)
      : (localSeconds(true) / 60).round();

  final completedToday = <String>[];
  final accessedToday = <String>{};
  for (final book in books) {
    if (book.deletedAt != null) continue;
    final completed = book.completionDate;
    if (book.status == ReadingStatus.completed &&
        completed != null &&
        widgetDateKey(completed) == todayKey) {
      completedToday.add(book.title);
    }
    final opened = book.lastOpenedAt;
    if (opened != null && widgetDateKey(opened) == todayKey) {
      accessedToday.add(book.title);
    }
  }
  for (final row in localToday) {
    final label = (row['label'] as String?)?.trim();
    if (label != null && label.isNotEmpty) accessedToday.add(label);
  }
  final booksCompleted = hasServerToday
      ? (serverToday?.booksCompleted ?? 0)
      : completedToday.length;

  // Daily goal preference: explicit daily goal, then daily reading minutes.
  ReadingGoalResponse? dailyGoal;
  for (final goal in goals) {
    if (!goal.active) continue;
    if (goal.periodType == GoalPeriod.DAILY) {
      dailyGoal = goal;
      break;
    }
  }
  String goalType = 'READING_MINUTES';
  String goalLabel = 'Daily reading';
  int goalCurrent = readingMinutes + listeningMinutes;
  int goalTarget = defaultDailyGoalMinutes;
  bool hasGoal = false;
  bool goalAvailable = true;
  if (dailyGoal != null) {
    hasGoal = true;
    goalType = dailyGoal.goalType.name;
    goalTarget = dailyGoal.targetValue;
    goalLabel = 'Daily ${dailyGoal.goalType.displayName.toLowerCase()}';
    final progress = goalProgress[dailyGoal.id];
    if (progress != null) {
      goalCurrent = progress.currentValue;
    } else {
      goalAvailable = false;
      goalCurrent = switch (dailyGoal.goalType) {
        GoalType.BOOKS_COMPLETED => booksCompleted,
        GoalType.PAGES_READ => pagesRead,
        GoalType.LISTENING_MINUTES => listeningMinutes,
        GoalType.READING_MINUTES => readingMinutes,
      };
    }
  }
  final goalPercent = goalTarget > 0
      ? ((goalCurrent * 100.0 / goalTarget).clamp(0.0, 100.0)).round()
      : 0;
  final goalRemaining = goalTarget > goalCurrent ? goalTarget - goalCurrent : 0;

  final byDate = <String, DailyActivityItem>{
    for (final item in weekDays) item.date: item,
  };
  final week = <Map<String, dynamic>>[];
  for (var offset = 6; offset >= 0; offset--) {
    final day = widgetCalendarDay(now, -offset);
    final key = widgetDateKey(day);
    final item = byDate[key];
    week.add({
      'date': key,
      'readingMinutes': item?.readingMinutes ?? 0,
      'listeningMinutes': item?.listeningMinutes ?? 0,
      'pagesRead': item?.pagesRead ?? 0,
    });
  }
  final previous = previousActivity;

  final dataAvailable =
      activityLoaded || hasServerToday || localToday.isNotEmpty;
  final availability = !dataAvailable
      ? 'unavailable'
      : (hasServerToday || hasServerZero || localToday.isNotEmpty)
          ? 'ok'
          : 'stale';

  return {
    'date': todayKey,
    'pagesRead': pagesRead,
    'chaptersRead': chaptersRead,
    'chaptersListened': chaptersListened,
    'readingMinutes': readingMinutes,
    'listeningMinutes': listeningMinutes,
    'totalActiveMinutes': readingMinutes + listeningMinutes,
    'booksCompleted': booksCompleted,
    'booksCompletedTitles': completedToday,
    'booksAccessed': accessedToday.take(8).toList(),
    'goalType': goalType,
    'goalLabel': goalLabel,
    'goalCurrent': goalCurrent,
    'goalTarget': hasGoal ? goalTarget : 0,
    'goalPercent': hasGoal ? goalPercent : 0,
    'goalRemaining': hasGoal ? goalRemaining : 0,
    'hasGoal': hasGoal && goalAvailable,
    'defaultGoalMinutes': defaultDailyGoalMinutes,
    'goalComplete': hasGoal && goalTarget > 0 && goalCurrent >= goalTarget,
    'week': week,
    'previousDay': {
      'pagesRead': previous?.pagesRead ?? 0,
      'readingMinutes': previous?.readingMinutes ?? 0,
      'listeningMinutes': previous?.listeningMinutes ?? 0,
      'available': previous != null,
    },
    'availability': availability,
    'metricsAvailable': {
      'pagesRead': true,
      'chaptersRead': chaptersRead > 0,
      'chaptersListened': chaptersListened > 0,
      'readingMinutes': true,
      'listeningMinutes': true,
      'booksCompleted': true,
    },
  };
}

class WidgetGoalItem {
  final String id;
  final String type;
  final String period;
  final String label;
  final String unit;
  final int current;
  final int target;
  final int percent;
  final int remaining;
  final bool completed;
  final bool expired;
  final String startDate;
  final String endDate;
  final int daysRemaining;
  final bool available;

  const WidgetGoalItem({
    required this.id,
    required this.type,
    required this.period,
    required this.label,
    required this.unit,
    required this.current,
    required this.target,
    required this.percent,
    required this.remaining,
    required this.completed,
    required this.expired,
    required this.startDate,
    required this.endDate,
    required this.daysRemaining,
    required this.available,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'type': type,
        'period': period,
        'label': label,
        'unit': unit,
        'current': current,
        'target': target,
        'percent': percent,
        'remaining': remaining,
        'completed': completed,
        'expired': expired,
        'startDate': startDate,
        'endDate': endDate,
        'daysRemaining': daysRemaining,
        'available': available,
      };
}

String _goalUnit(GoalType type) => switch (type) {
      GoalType.BOOKS_COMPLETED => 'books',
      GoalType.PAGES_READ => 'pages',
      GoalType.READING_MINUTES || GoalType.LISTENING_MINUTES => 'mins',
    };

String _goalLabel(ReadingGoalResponse goal) {
  final period = switch (goal.periodType) {
    GoalPeriod.DAILY => 'Daily',
    GoalPeriod.MONTHLY => 'Monthly',
    GoalPeriod.YEARLY => 'Annual',
  };
  final type = switch (goal.goalType) {
    GoalType.BOOKS_COMPLETED => 'books',
    GoalType.PAGES_READ => 'pages read',
    GoalType.READING_MINUTES => 'reading',
    GoalType.LISTENING_MINUTES => 'listening',
  };
  return '$period $type';
}

Map<String, dynamic> buildGoalsData({
  required List<ReadingGoalResponse> goals,
  Map<String, GoalProgressResponse> progress = const {},
  required DateTime now,
  String? label,
}) {
  final today = DateTime.utc(now.year, now.month, now.day);
  final items = <WidgetGoalItem>[];
  for (final goal in goals) {
    final p = progress[goal.id];
    final current = p?.currentValue ?? 0;
    final target = p?.targetValue ?? goal.targetValue;
    final available = p != null || goal.targetValue > 0;
    final percent =
        target > 0 ? ((current * 100.0 / target).clamp(0.0, 100.0)).round() : 0;
    final end =
        DateTime.utc(goal.endDate.year, goal.endDate.month, goal.endDate.day);
    final daysRemaining = end.difference(today).inDays;
    final expired = daysRemaining < 0;
    final completed = target > 0 && current >= target;
    items.add(WidgetGoalItem(
      id: goal.id,
      type: goal.goalType.name,
      period: goal.periodType.name,
      label: _goalLabel(goal),
      unit: _goalUnit(goal.goalType),
      current: current,
      target: target,
      percent: percent,
      remaining: target > current ? target - current : 0,
      completed: completed,
      expired: expired && !completed,
      startDate: widgetDateKey(goal.startDate),
      endDate: widgetDateKey(goal.endDate),
      daysRemaining: daysRemaining < 0 ? 0 : daysRemaining,
      available: available,
    ));
  }
  items.sort((a, b) {
    const order = {'DAILY': 0, 'MONTHLY': 1, 'YEARLY': 2};
    return (order[a.period] ?? 3).compareTo(order[b.period] ?? 3);
  });
  final active = items.where((i) => !i.expired && i.target > 0).toList();
  return {
    'label': (label == null || label.trim().isEmpty) ? 'Reading Goals' : label,
    'goals': items.map((e) => e.toJson()).toList(),
    'activeGoals': active.map((e) => e.toJson()).toList(),
    'needsGoal': items.isEmpty,
    'availability': 'ok',
  };
}

class WidgetCalendarDay {
  final String date;
  final bool reading;
  final bool listening;
  final bool bookCompleted;
  final int pagesRead;
  final int readingMinutes;
  final int listeningMinutes;
  final int chaptersListened;
  final int booksCompleted;

  const WidgetCalendarDay({
    required this.date,
    required this.reading,
    required this.listening,
    required this.bookCompleted,
    required this.pagesRead,
    required this.readingMinutes,
    required this.listeningMinutes,
    required this.chaptersListened,
    required this.booksCompleted,
  });

  bool get active => reading || listening;

  /// Non-color distinguishable state key.
  String get state => active
      ? (reading && listening
          ? 'both'
          : reading
              ? 'reading'
              : 'listening')
      : 'none';

  Map<String, dynamic> toJson() => {
        'date': date,
        'state': state,
        'reading': reading,
        'listening': listening,
        'bookCompleted': bookCompleted,
        'pagesRead': pagesRead,
        'readingMinutes': readingMinutes,
        'listeningMinutes': listeningMinutes,
        'chaptersListened': chaptersListened,
        'booksCompleted': booksCompleted,
      };
}

Map<String, dynamic> buildCalendarData({
  required DateTime now,
  DailyActivityResponse? activity,
  Iterable<String> activeDates = const [],
  Iterable<Book> books = const [],
  bool activityLoaded = false,
}) {
  final year = now.year;
  final todayKey = widgetDateKey(now);
  final days = <String, WidgetCalendarDay>{};
  final activeSet = activeDates.where((e) => e.isNotEmpty).toSet();

  for (final item in activity?.dailyBreakdown ?? const <DailyActivityItem>[]) {
    if (item.date.isEmpty) continue;
    final reading = item.readingMinutes > 0 ||
        item.pagesRead > 0 ||
        activeSet.contains(item.date);
    final listening = item.listeningMinutes > 0;
    days[item.date] = WidgetCalendarDay(
      date: item.date,
      reading: reading,
      listening: listening,
      bookCompleted: item.booksCompleted > 0,
      pagesRead: item.pagesRead,
      readingMinutes: item.readingMinutes,
      listeningMinutes: item.listeningMinutes,
      chaptersListened: item.chaptersListened,
      booksCompleted: item.booksCompleted,
    );
  }
  // Active dates without minute detail still make the day active.
  for (final date in activeSet) {
    if (date.isEmpty) continue;
    final existing = days[date];
    if (existing == null) {
      days[date] = WidgetCalendarDay(
        date: date,
        reading: true,
        listening: false,
        bookCompleted: false,
        pagesRead: 0,
        readingMinutes: 0,
        listeningMinutes: 0,
        chaptersListened: 0,
        booksCompleted: 0,
      );
    }
  }
  // Completion dates from the library mark completed-book indicators.
  for (final book in books) {
    if (book.deletedAt != null) continue;
    final completed = book.completionDate;
    if (completed == null) continue;
    final key = widgetDateKey(completed);
    final existing = days[key];
    days[key] = WidgetCalendarDay(
      date: key,
      reading: existing?.reading ?? false,
      listening: existing?.listening ?? false,
      bookCompleted: true,
      pagesRead: existing?.pagesRead ?? 0,
      readingMinutes: existing?.readingMinutes ?? 0,
      listeningMinutes: existing?.listeningMinutes ?? 0,
      chaptersListened: existing?.chaptersListened ?? 0,
      booksCompleted: (existing?.booksCompleted ?? 0) + 1,
    );
  }

  final history = days.values.toList()
    ..sort((a, b) => a.date.compareTo(b.date));
  final monthPrefix =
      '${year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-';
  final monthDays = <String, WidgetCalendarDay>{
    for (final day in days.values)
      if (day.date.startsWith(monthPrefix)) day.date: day,
  };
  final firstWeekday = DateTime.utc(year, now.month, 1).weekday; // 1 = Mon
  final daysInMonth = DateTime.utc(year, now.month + 1, 0).day;
  final activeDays = monthDays.values.where((d) => d.active).length;
  final monthReadingMinutes =
      monthDays.values.fold<int>(0, (s, d) => s + d.readingMinutes);
  final monthListeningMinutes =
      monthDays.values.fold<int>(0, (s, d) => s + d.listeningMinutes);

  return {
    'year': year,
    'month': now.month,
    'today': todayKey,
    'firstWeekday': firstWeekday,
    'daysInMonth': daysInMonth,
    'activeDays': activeDays,
    'monthReadingMinutes': monthReadingMinutes,
    'monthListeningMinutes': monthListeningMinutes,
    'days': {
      for (final entry in monthDays.entries) entry.key: entry.value.toJson(),
    },
    'history': history.map((d) => d.toJson()).toList(),
    'availability': activityLoaded || days.isNotEmpty ? 'ok' : 'unavailable',
  };
}

class VoiceNoteItem {
  final String id;
  final String title;
  final String path;
  final int durationMs;
  final String date;
  final String transcript;
  final String status;

  const VoiceNoteItem({
    required this.id,
    required this.title,
    required this.path,
    required this.durationMs,
    required this.date,
    required this.transcript,
    required this.status,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'path': path,
        'durationMs': durationMs,
        'date': date,
        'transcript': transcript,
        'status': status,
      };
}

Map<String, dynamic> buildVoiceNotesData({
  required List<Map<String, String>> recordings,
  bool hidePreviews = false,
  String latestTranscript = '',
  DateTime? now,
}) {
  final clock = now ?? DateTime.now();
  final items = <VoiceNoteItem>[];
  for (var i = 0; i < recordings.length && items.length < 8; i++) {
    final item = recordings[i];
    final path = item['path'] ?? '';
    if (path.isEmpty) continue;
    final rawText = (item['text'] ?? '').trim();
    final date = item['date'] ?? '';
    final duration = int.tryParse(item['durationMs'] ?? '') ?? 0;
    final title = (item['title'] ?? '').trim().isNotEmpty
        ? item['title']!.trim()
        : 'Voice note ${recordings.length - i}';
    String status;
    if (rawText.isNotEmpty) {
      status = 'ready';
    } else if (item['status'] == 'failed') {
      status = 'failed';
    } else {
      final parsed = DateTime.tryParse(date);
      final recent = parsed != null &&
          clock.difference(parsed.toLocal()).inMinutes.abs() <= 2;
      status = recent ? 'pending' : 'empty';
    }
    items.add(VoiceNoteItem(
      id: path,
      title: title,
      path: path,
      durationMs: duration < 0 ? 0 : duration,
      date: date,
      transcript: hidePreviews ? '' : rawText,
      status: status,
    ));
  }
  final latest = hidePreviews
      ? ''
      : (latestTranscript.trim().isNotEmpty
          ? latestTranscript.trim()
          : items
              .map((e) => e.transcript)
              .firstWhere((t) => t.isNotEmpty, orElse: () => ''));
  return {
    'hidePreviews': hidePreviews,
    'latestTranscript': latest,
    'recordings': items.map((e) => e.toJson()).toList(),
    'availability': 'ok',
  };
}

/// Bookshelf catalog + scene descriptors published for the Personal Bookshelf
/// widget. Snapshots are rendered by the app and stored per shelf.
class BookshelfWidgetCatalog {
  static Map<String, dynamic> build({
    required List<Map<String, dynamic>> shelves,
    String? snapshotPrefix,
    bool signedIn = true,
  }) {
    final list = shelves
        .where((s) => (s['id'] ?? '').toString().isNotEmpty)
        .map((shelf) {
      final id = shelf['id'].toString();
      final name = (shelf['name'] ?? 'Bookshelf').toString();
      final count = (shelf['bookCount'] as num?)?.toInt() ?? 0;
      final snapshot = shelf['snapshot']?.toString() ?? '';
      return {
        'id': id,
        'name': name,
        'bookCount': count,
        'route': '/bookshelf/${Uri.encodeComponent(id)}',
        'snapshot': snapshot,
        'empty': count == 0 && snapshot.isEmpty && shelf['decorated'] != true,
        'isSmart': shelf['isSmart'] == true,
        'layoutStyle': shelf['layoutStyle']?.toString() ?? 'shelf',
      };
    }).toList();
    return {
      'shelves': list,
      'availability': signedIn ? 'ok' : 'signedOut',
    };
  }
}
