import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/services/ios_widget_service.dart';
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
    tokenProvider: () => token,
  );
});

final activityTrackingServiceProvider = Provider<ActivityTrackingService>((ref) {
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

final dailyActivityProvider = FutureProvider<DailyActivityResponse>((ref) async {
  final repo = ref.watch(analyticsRepositoryProvider);
  final period = ref.watch(activityPeriodProvider);
  final year = ref.watch(selectedAnalyticsYearProvider);
  final res = await repo.getActivity(period: period, year: year);
  final todayKey = DateTime.now().toIso8601String().split('T').first;
  final todayItem = res.dailyBreakdown
      .where((item) => item.date == todayKey)
      .firstOrNull;
  unawaited(
    IOSWidgetService.updateTodayActivity(
      pagesRead: todayItem?.pagesRead ?? 0,
      chaptersListened:
          todayItem != null && todayItem.listeningMinutes > 0 ? 1 : 0,
      readingMinutes: todayItem?.readingMinutes ?? res.totalReadingMinutes,
      listeningMinutes:
          todayItem?.listeningMinutes ??
          (res.totalAudiobookMinutes + res.totalTtsMinutes),
    ),
  );
  return res;
});

final annualActivityHeatmapProvider =
    FutureProvider.family<DailyActivityResponse, int>((ref, year) async {
  final repo = ref.watch(analyticsRepositoryProvider);
  return repo.getActivity(period: 'YEAR', year: year);
});

final readingStreakProvider = FutureProvider<StreakResponse>((ref) async {
  final repo = ref.watch(analyticsRepositoryProvider);
  return repo.getStreaks();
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
    await _syncGoalWidgets(repo, goals);
    return goals;
  }

  Future<void> _syncGoalWidgets(
    AnalyticsRepository repo,
    List<ReadingGoalResponse> goals,
  ) async {
    ReadingGoalResponse? annual;
    ReadingGoalResponse? weekly;
    for (final g in goals) {
      if (!g.active) continue;
      if (g.periodType == GoalPeriod.YEARLY && annual == null) annual = g;
      if ((g.periodType == GoalPeriod.MONTHLY ||
              g.periodType == GoalPeriod.DAILY) &&
          weekly == null) weekly = g;
    }
    int annualCurrent = 0;
    int weeklyCurrent = 0;
    try {
      if (annual != null) {
        annualCurrent = (await repo.getGoalProgress(annual.id)).currentValue;
      }
      if (weekly != null) {
        weeklyCurrent = (await repo.getGoalProgress(weekly.id)).currentValue;
      }
    } catch (_) {}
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
      state = AsyncData(await repo.getGoals());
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
      state = AsyncData(await repo.getGoals());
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
      state = AsyncData(await repo.getGoals());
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
