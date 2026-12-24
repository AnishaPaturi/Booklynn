import '../../notifications/notification_service.dart';
import 'dart:async';
import 'package:flutter/foundation.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/services/ios_widget_service.dart';
import '../../../core/services/widget_data_builders.dart';
import '../../../core/services/widget_snapshot_service.dart';
import '../../../app/theme/app_theme.dart';
import '../../authentication/presentation/providers/auth_provider.dart';
import '../../reading_activity/activity_store.dart';
import '../../../shared/models/book.dart';
import '../../../shared/services/providers.dart';
import '../../reader/presentation/providers/reader_provider.dart';
import '../data/models/analytics_overview.dart';
import '../data/models/author_analytics.dart';
import '../data/models/books_completed.dart';
import '../data/models/daily_activity.dart';
import '../data/models/genre_analytics.dart';
import '../data/models/goal_progress.dart';
import '../data/models/listening_analytics.dart';
import '../data/models/reading_goal.dart';
import '../data/models/reading_pace.dart';
import '../data/models/reading_streak.dart';
import '../data/models/yearly_wrap_up.dart';
import '../data/repositories/analytics_repository.dart';
import '../data/services/activity_tracking_service.dart';
import 'authoritative_analytics_service.dart';

final analyticsRepositoryProvider = Provider<AnalyticsRepository>((ref) {
  final token = ref.watch(authTokenProvider);
  return HttpAnalyticsRepository(
    widgetOwner: ref.watch(authNotifierProvider.select((a) => a.user?.id)),
    tokenProvider: () => token,
  );
});

final activityTrackingServiceProvider =
    Provider<ActivityTrackingService>((ref) {
  final repo = ref.watch(analyticsRepositoryProvider);
  final service = ActivityTrackingService(repo);
  ref.onDispose(() => service.dispose());
  return service;
});

final selectedAnalyticsYearProvider =
    StateProvider<int>((ref) => DateTime.now().year);

final activityPeriodProvider = StateProvider<String>((ref) => 'MONTH');

final analyticsFilterProvider = StateProvider<AnalyticsFilterState>(
  (ref) => AnalyticsFilterState(year: DateTime.now().year),
);

List<Book> _safeWatchLibraryBooks(Ref ref) {
  try {
    return ref.watch(booksProvider).valueOrNull ?? const <Book>[];
  } catch (_) {
    return const <Book>[];
  }
}

final historicalReconciliationProvider =
    Provider<HistoricalReconciliationReport>((ref) {
  final books = _safeWatchLibraryBooks(ref);
  final selectedYear = ref.watch(selectedAnalyticsYearProvider);
  return AuthoritativeAnalyticsService.reconcileLibrary(
    books,
    fallbackCurrentYear: selectedYear,
  );
});

final analyticsOverviewProvider =
    FutureProvider<AnalyticsOverviewResponse>((ref) async {
  final repo = ref.watch(analyticsRepositoryProvider);
  final year = ref.watch(selectedAnalyticsYearProvider);
  final books = _safeWatchLibraryBooks(ref);
  final raw = await repo.getOverview();
  return AuthoritativeAnalyticsService.reconcileOverview(
    serverOverview: raw,
    libraryBooks: books,
    selectedYear: year,
  );
});

Future<void> publishStreakAndCalendarSnapshots(
  Ref ref,
  StreakResponse streak, {
  DailyActivityResponse? activity,
}) async {
  try {
    final now = DateTime.now();
    final books = ref.read(booksProvider).valueOrNull ?? const <Book>[];
    final summary = StreakMath.compute(
      activeDates: streak.activeDatesThisYear,
      frozenDates: streak.frozenDays,
      now: now,
      currentFallback: streak.currentStreakDays,
      longestFallback: streak.longestStreakDays,
      activity: activity,
    );
    final owner = ref.read(authNotifierProvider).user?.id;
    final dark = ref.read(themeProvider) == AppThemeChoice.dark;
    await WidgetSnapshotService.publish(
      kind: WidgetKinds.streak,
      accountId: owner,
      darkTheme: dark,
      data: {
        ...summary.toJson(),
        'today': widgetDateKey(now),
        'momentumStatus': streak.momentumStatus,
        'totalActiveDaysThisYear': streak.totalActiveDaysThisYear,
        'freezesAvailable': streak.freezesAvailable,
        'freezesUsed': streak.freezesUsed,
        'availability': 'ok',
      },
    );
    final calendar = buildCalendarData(
      now: now,
      activity: activity,
      activeDates: streak.activeDatesThisYear,
      books: books,
      activityLoaded: activity != null,
    );
    await WidgetSnapshotService.publish(
      kind: WidgetKinds.calendar,
      accountId: owner,
      darkTheme: dark,
      data: calendar,
      availability: calendar['availability'] as String? ?? 'unavailable',
    );
  } catch (_) {
    // Widget refresh must never fail the analytics provider.
  }
}

final FutureProvider<DailyActivityResponse> dailyActivityProvider =
    FutureProvider<DailyActivityResponse>((ref) async {
  final repo = ref.watch(analyticsRepositoryProvider);
  final period = ref.watch(activityPeriodProvider);
  final year = ref.watch(selectedAnalyticsYearProvider);
  final owner = ref.watch(authNotifierProvider.select((a) => a.user?.id));
  final books = _safeWatchLibraryBooks(ref);
  var stale = false;
  ref.onDispose(() => stale = true);

  final now = DateTime.now();
  final selectedResult = repo
      .getActivity(period: period, year: year)
      .then<Object>((value) => value,
          onError: (Object error, StackTrace stack) =>
              AsyncError<DailyActivityResponse>(error, stack));

  Future<DailyActivityResponse> finish() async {
    final result = await selectedResult;
    if (result is AsyncError<DailyActivityResponse>) {
      Error.throwWithStackTrace(result.error, result.stackTrace);
    }
    return result as DailyActivityResponse;
  }

  if (owner == null) return finish();

  DailyActivityResponse? activity;
  try {
    if (period == 'YEAR' && year == now.year) {
      final result = await selectedResult;
      if (result is DailyActivityResponse) activity = result;
    } else {
      activity = await repo.getActivity(period: 'YEAR', year: now.year);
    }
  } catch (_) {}

  if (stale || ref.read(authNotifierProvider).user?.id != owner) {
    return finish();
  }

  List<Map<String, Object?>> localRows = const [];
  try {
    final store = ref.read(readingActivityProvider);
    if (store != null) {
      localRows = await store.between(now, now);
    }
  } catch (_) {}

  if (stale || ref.read(authNotifierProvider).user?.id != owner) {
    return finish();
  }

  var goals = const <ReadingGoalResponse>[];
  final progress = <String, GoalProgressResponse>{};

  try {
    goals = await repo.getGoals(activeOnly: true);
    final dailyGoals = goals
        .where((goal) => goal.active && goal.periodType == GoalPeriod.DAILY)
        .toList();
    for (var offset = 0; offset < dailyGoals.length && !stale; offset += 4) {
      await Future.wait(dailyGoals.skip(offset).take(4).map((goal) async {
        try {
          final value = await repo.getGoalProgress(goal.id);
          if (!stale) progress[goal.id] = value;
        } catch (_) {}
      }));
    }
  } catch (_) {}

  if (stale || ref.read(authNotifierProvider).user?.id != owner) {
    return finish();
  }

  if (activity != null || localRows.isNotEmpty) {
    final payload = buildTodayActivityData(
      now: now,
      activity: activity,
      localRows: localRows,
      books: books,
      goals: goals,
      goalProgress: progress,
      activityLoaded: activity != null,
    );

    final dark = ref.read(themeProvider) == AppThemeChoice.dark;
    final currentStreak = ref.read(readingStreakProvider).valueOrNull;
    if (!kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.iOS ||
            defaultTargetPlatform == TargetPlatform.android)) {
      unawaited(ref
          .read(notificationsControllerProvider.notifier)
          .evaluateReadingDay(
            owner: owner,
            now: now,
            day: widgetDateKey(now),
            progress: payload['goalCurrent'] as int? ?? 0,
            target:
                goals.any((g) => g.active && g.periodType == GoalPeriod.DAILY)
                    ? payload['goalTarget'] as int? ?? 0
                    : 0,
            hasActivity: localRows.isNotEmpty ||
                (payload['pagesRead'] as int? ?? 0) > 0 ||
                (payload['totalActiveMinutes'] as int? ?? 0) > 0,
            streak:
                activity == null ? 0 : currentStreak?.currentStreakDays ?? 0,
            todayComplete: currentStreak?.isTodayComplete ?? false,
          ));
    }

    unawaited(WidgetSnapshotService.publish(
      kind: WidgetKinds.today,
      accountId: owner,
      darkTheme: dark,
      data: payload,
      availability: payload['availability'] as String? ?? 'ok',
    ));

    if (defaultTargetPlatform == TargetPlatform.android) {
      unawaited(IOSWidgetService.updateTodayActivity(
        pagesRead: payload['pagesRead'] as int? ?? 0,
        chaptersListened: payload['chaptersListened'] as int? ?? 0,
        readingMinutes: payload['readingMinutes'] as int? ?? 0,
        listeningMinutes: payload['listeningMinutes'] as int? ?? 0,
      ));
    }
  }

  final streak = ref.read(readingStreakProvider).valueOrNull;
  if (streak != null && activity != null) {
    unawaited(publishStreakAndCalendarSnapshots(
      ref,
      streak,
      activity: activity,
    ));
  }

  return finish();
});

final annualActivityHeatmapProvider =
    FutureProvider.family<DailyActivityResponse, int>((ref, year) async {
  final repo = ref.watch(analyticsRepositoryProvider);
  return repo.getActivity(period: 'YEAR', year: year);
});

final FutureProvider<StreakResponse> readingStreakProvider =
    FutureProvider<StreakResponse>((ref) async {
  final repo = ref.watch(analyticsRepositoryProvider);
  final owner = ref.watch(authNotifierProvider.select((a) => a.user?.id));
  var stale = false;
  ref.onDispose(() => stale = true);
  final streak = await repo.getStreaks();
  if (!stale &&
      owner != null &&
      ref.read(authNotifierProvider).user?.id == owner) {
    unawaited(publishStreakAndCalendarSnapshots(ref, streak,
        activity: ref.read(dailyActivityProvider).valueOrNull));
  }
  return streak;
});

final readingPaceProvider = FutureProvider<ReadingPaceResponse>((ref) async {
  final repo = ref.watch(analyticsRepositoryProvider);
  final year = ref.watch(selectedAnalyticsYearProvider);
  final raw = await repo.getReadingPace(year: year);
  return AuthoritativeAnalyticsService.normalizePace(raw);
});

final booksCompletedProvider =
    FutureProvider<BooksCompletedResponse>((ref) async {
  final repo = ref.watch(analyticsRepositoryProvider);
  final year = ref.watch(selectedAnalyticsYearProvider);
  final filter = ref.watch(analyticsFilterProvider);
  final books = _safeWatchLibraryBooks(ref);
  final raw = await repo.getBooksCompleted(year: year);
  return AuthoritativeAnalyticsService.reconcileBooksCompleted(
    serverBooks: raw,
    libraryBooks: books,
    year: year,
    genreFilter: filter.genre,
    authorFilter: filter.author,
  );
});

final genreAnalyticsProvider =
    FutureProvider<GenreAnalyticsResponse>((ref) async {
  final repo = ref.watch(analyticsRepositoryProvider);
  final year = ref.watch(selectedAnalyticsYearProvider);
  final books = _safeWatchLibraryBooks(ref);
  final raw = await repo.getGenres(year: year);
  return AuthoritativeAnalyticsService.reconcileGenres(
    serverGenres: raw,
    libraryBooks: books,
    year: year,
  );
});

final authorAnalyticsProvider =
    FutureProvider<AuthorAnalyticsResponse>((ref) async {
  final repo = ref.watch(analyticsRepositoryProvider);
  final year = ref.watch(selectedAnalyticsYearProvider);
  final books = _safeWatchLibraryBooks(ref);
  final raw = await repo.getAuthors(year: year);
  return AuthoritativeAnalyticsService.reconcileAuthors(
    serverAuthors: raw,
    libraryBooks: books,
    year: year,
  );
});

final listeningAnalyticsProvider =
    FutureProvider<ListeningAnalyticsResponse>((ref) async {
  final repo = ref.watch(analyticsRepositoryProvider);
  final year = ref.watch(selectedAnalyticsYearProvider);
  return repo.getListening(year: year);
});

final yearlyWrapUpProvider =
    FutureProvider.family<YearlyWrapUpResponse, int>((ref, year) async {
  final repo = ref.watch(analyticsRepositoryProvider);
  final books = _safeWatchLibraryBooks(ref);
  final raw = await repo.getYearlyWrapUp(year: year);
  return AuthoritativeAnalyticsService.reconcileWrapUp(
    serverWrapUp: raw,
    libraryBooks: books,
    year: year,
  );
});

class ReadingGoalsNotifier extends AsyncNotifier<List<ReadingGoalResponse>> {
  @override
  Future<List<ReadingGoalResponse>> build() async {
    final repo = ref.read(analyticsRepositoryProvider);
    final goals = await repo.getGoals();
    // Publishing to a native widget must not hold the in-app summary open.
    unawaited(_syncGoalWidgets(repo, goals));
    return goals;
  }

  int _widgetGeneration = 0;

  Future<void> _syncGoalWidgets(
    AnalyticsRepository repo,
    List<ReadingGoalResponse> goals,
  ) async {
    final generation = ++_widgetGeneration;
    final String? owner;
    try {
      owner = ref.read(authNotifierProvider).user?.id;
      if (owner == null) return;
    } catch (_) {
      return;
    }
    ReadingGoalResponse? annual;
    ReadingGoalResponse? weekly;
    for (final g in goals) {
      if (!g.active) continue;
      if (g.periodType == GoalPeriod.YEARLY && annual == null) annual = g;
      if ((g.periodType == GoalPeriod.MONTHLY ||
              g.periodType == GoalPeriod.DAILY) &&
          weekly == null) weekly = g;
    }
    final progress = <String, GoalProgressResponse>{};
    final activeGoals = goals.where((goal) => goal.active).toList();
    for (var offset = 0; offset < activeGoals.length; offset += 4) {
      if (generation != _widgetGeneration ||
          owner != ref.read(authNotifierProvider).user?.id) return;
      await Future.wait(activeGoals.skip(offset).take(4).map((goal) async {
        try {
          progress[goal.id] = await repo.getGoalProgress(goal.id);
        } catch (_) {
          // Missing progress stays unavailable instead of showing a fake zero.
        }
      }));
    }
    final annualCurrent =
        annual == null ? 0 : (progress[annual.id]?.currentValue ?? 0);
    final weeklyCurrent =
        weekly == null ? 0 : (progress[weekly.id]?.currentValue ?? 0);
    try {
      final payload = buildGoalsData(
        goals: goals,
        progress: progress,
        now: DateTime.now(),
      );
      if (generation != _widgetGeneration ||
          owner != ref.read(authNotifierProvider).user?.id) return;
      final dark = ref.read(themeProvider) == AppThemeChoice.dark;
      await WidgetSnapshotService.publish(
        kind: WidgetKinds.goals,
        accountId: owner,
        darkTheme: dark,
        data: payload,
      );
      if (generation != _widgetGeneration ||
          owner != ref.read(authNotifierProvider).user?.id) return;
    } catch (_) {
      return;
    }
    unawaited(
      IOSWidgetService.updateGoals(
        annualCurrent: annualCurrent,
        annualTarget: annual?.targetValue ?? 0,
        weeklyCurrent: weeklyCurrent,
        weeklyTarget: weekly?.targetValue ?? 0,
      ),
    );
  }

  Future<void> createGoal(ReadingGoalRequest request) async {
    final repo = ref.read(analyticsRepositoryProvider);
    state = const AsyncLoading();
    try {
      await repo.createGoal(request);
      final goals = await repo.getGoals();
      state = AsyncData(goals);
      await _syncGoalWidgets(repo, goals);
      ref.invalidate(analyticsOverviewProvider);
    } catch (e, st) {
      state = AsyncError(e, st);
    }
  }

  Future<void> updateGoal(String goalId, ReadingGoalRequest request) async {
    final repo = ref.read(analyticsRepositoryProvider);
    state = const AsyncLoading();
    try {
      await repo.updateGoal(goalId, request);
      final goals = await repo.getGoals();
      state = AsyncData(goals);
      await _syncGoalWidgets(repo, goals);
      ref.invalidate(analyticsOverviewProvider);
      ref.invalidate(goalProgressProvider(goalId));
    } catch (e, st) {
      state = AsyncError(e, st);
    }
  }

  Future<void> deleteGoal(String goalId) async {
    final repo = ref.read(analyticsRepositoryProvider);
    state = const AsyncLoading();
    try {
      await repo.deleteGoal(goalId);
      final goals = await repo.getGoals();
      state = AsyncData(goals);
      await _syncGoalWidgets(repo, goals);
      ref.invalidate(analyticsOverviewProvider);
    } catch (e, st) {
      state = AsyncError(e, st);
    }
  }
}

final readingGoalsProvider =
    AsyncNotifierProvider<ReadingGoalsNotifier, List<ReadingGoalResponse>>(
  ReadingGoalsNotifier.new,
);

final goalProgressProvider =
    FutureProvider.family<GoalProgressResponse, String>((ref, goalId) async {
  final repo = ref.watch(analyticsRepositoryProvider);
  return repo.getGoalProgress(goalId);
});

final wrappedReportProvider = FutureProvider.autoDispose
    .family<YearlyWrapUpResponse, ({int year, int? month})>(
        (ref, period) async {
  final repo = ref.watch(analyticsRepositoryProvider);
  final books = _safeWatchLibraryBooks(ref);
  final raw = repo is HttpAnalyticsRepository
      ? await repo.getWrappedReport(year: period.year, month: period.month)
      : await repo.getYearlyWrapUp(year: period.year);
  return AuthoritativeAnalyticsService.reconcileWrapUp(
    serverWrapUp: raw,
    libraryBooks: books,
    year: period.year,
    month: period.month,
  );
});
