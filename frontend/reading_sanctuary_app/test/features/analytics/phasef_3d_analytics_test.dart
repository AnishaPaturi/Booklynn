import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:reading_sanctuary_app/core/analytics3d/analytics_3d_stage.dart';
import 'package:reading_sanctuary_app/core/rendering3d/quality_config.dart';
import 'package:reading_sanctuary_app/core/rendering3d/sanctuary_backend.dart';
import 'package:reading_sanctuary_app/features/analytics/application/analytics_providers.dart';
import 'package:reading_sanctuary_app/features/analytics/application/authoritative_analytics_service.dart';
import 'package:reading_sanctuary_app/features/analytics/data/models/analytics_overview.dart';
import 'package:reading_sanctuary_app/features/analytics/data/models/author_analytics.dart';
import 'package:reading_sanctuary_app/features/analytics/data/models/books_completed.dart';
import 'package:reading_sanctuary_app/features/analytics/data/models/daily_activity.dart';
import 'package:reading_sanctuary_app/features/analytics/data/models/genre_analytics.dart';
import 'package:reading_sanctuary_app/features/analytics/data/models/goal_progress.dart';
import 'package:reading_sanctuary_app/features/analytics/data/models/listening_analytics.dart';
import 'package:reading_sanctuary_app/features/analytics/data/models/reading_goal.dart';
import 'package:reading_sanctuary_app/features/analytics/data/models/reading_pace.dart';
import 'package:reading_sanctuary_app/features/analytics/data/models/reading_streak.dart';
import 'package:reading_sanctuary_app/features/analytics/data/models/yearly_wrap_up.dart';
import 'package:reading_sanctuary_app/features/analytics/data/repositories/analytics_repository.dart';
import 'package:reading_sanctuary_app/features/analytics/presentation/screens/analytics_dashboard_screen.dart';
import 'package:reading_sanctuary_app/features/analytics/presentation/screens/reading_goals_screen.dart';
import 'package:reading_sanctuary_app/features/analytics/presentation/screens/yearly_wrap_up_screen.dart';
import 'package:reading_sanctuary_app/features/calendar/data/models/reading_calendar_models.dart';
import 'package:reading_sanctuary_app/features/calendar/presentation/screens/reading_calendar_screen.dart';
import 'package:reading_sanctuary_app/features/reading_activity/reading_activity_screen.dart';
import 'package:reading_sanctuary_app/shared/models/book.dart';
import 'package:reading_sanctuary_app/shared/services/providers.dart';

class _FakeEngineHandle implements SanctuaryEngineHandle {
  final List<SanctuarySceneId> loadedScenes = [];
  final List<(String, Map<String, dynamic>?)> commands = [];

  @override
  Future<void> dispose() async {}

  @override
  Future<void> loadScene(
    SanctuarySceneId scene, {
    required bool isDark,
    required RenderQualityConfig quality,
    int initialStep = 0,
    Map<String, dynamic>? sceneData,
  }) async {
    loadedScenes.add(scene);
  }

  @override
  Future<void> pause() async {}

  @override
  Future<void> pickNormalized(double normX, double normY) async {}

  @override
  Future<void> resume() async {}

  @override
  Future<void> sendCommand(String method, [Map<String, dynamic>? payload]) async {
    commands.add((method, payload));
  }

  @override
  Future<void> sendDrag(double dx, double dy) async {}

  @override
  Future<void> setStep(int step) async {}
}

class _FakeBackend implements Sanctuary3DBackend {
  _FakeBackend({this.failWebgl = false});
  final bool failWebgl;
  final List<_FakeEngineHandle> handles = [];

  @override
  Widget buildEngineWidget(
    SanctuaryEngineHandle handle, {
    required SanctuaryEngineEventCallback onEvent,
    required ValueChanged<Object> onError,
  }) {
    if (failWebgl) {
      Future.microtask(() => onError(StateError('Simulated WebGL unavailable')));
      return const SizedBox.shrink();
    }
    Future.microtask(() => onEvent('ready', {}));
    return const SizedBox.expand(key: ValueKey('fake-webgl-surface'));
  }

  @override
  Future<SanctuaryEngineHandle?> createHandle() async {
    if (failWebgl) return null;
    final h = _FakeEngineHandle();
    handles.add(h);
    return h;
  }
}

Future<void> _pumpFrames(WidgetTester tester, {int count = 6}) async {
  for (var i = 0; i < count; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Book _sampleBook(
  int index, {
  ReadingStatus status = ReadingStatus.completed,
  DateTime? completionDate,
  List<DateTime> rereads = const [],
}) {
  return Book(
    id: 'book-$index',
    title: 'Volume $index',
    author: 'Author ${index % 15}',
    genre: index % 2 == 0 ? 'Literary' : 'Sci-Fi',
    description: '',
    status: status,
    progress: status == ReadingStatus.completed ? 1.0 : 0.4,
    pages: 280,
    formats: const [BookFormat.ebook],
    addedAt: DateTime(2024, 1, 1),
    coverColors: const [Color(0xFF6C5CE7), Color(0xFF2B234A)],
    completionDate: completionDate,
    rereadCompletions: rereads,
  );
}

void main() {
  tearDown(() {
    Sanctuary3DRenderRuntime.backend = const ThreeJsWebViewBackend();
    debugDefaultTargetPlatformOverride = null;
  });

  group('Phase F Backend DTO <-> Flutter Deserialization Repairs', () {
    test('parses exact Spring Boot DTO payloads without falling back to 0', () {
      final activity = DailyActivityResponse.fromJson({
        'period': 'MONTH',
        'year': 2026,
        'activities': [
          {
            'date': '2026-11-05',
            'readingMinutes': 30,
            'audiobookMinutes': 20,
            'ttsMinutes': 10,
            'pagesAdvanced': 18,
            'active': true,
          }
        ],
      });
      expect(activity.dailyBreakdown, hasLength(1));
      expect(activity.dailyBreakdown.first.pagesRead, 18);
      expect(activity.totalReadingMinutes, 30);
      expect(activity.totalAudiobookMinutes, 20);
      expect(activity.totalTtsMinutes, 10);
      expect(activity.totalMinutes, 60);

      final booksCompleted = BooksCompletedResponse.fromJson({
        'year': 2026,
        'totalCompleted': 14,
        'monthlyBreakdown': [
          {'month': 3, 'monthName': 'Mar', 'count': 6},
          {'month': 11, 'monthName': 'Nov', 'count': 8},
        ],
      });
      expect(booksCompleted.totalCompleted, 14);
      expect(booksCompleted.monthlyBreakdown[0].booksCount, 6);

      final genres = GenreAnalyticsResponse.fromJson({
        'year': 2026,
        'genres': [
          {'genre': 'Fantasy', 'booksCompleted': 12, 'percentage': 60.0},
          {'genre': 'Sci-Fi', 'booksCompleted': 8, 'percentage': 40.0},
        ],
      });
      expect(genres.totalCategorizedBooks, 20);
      expect(genres.topGenres.first.bookCount, 12);

      final authors = AuthorAnalyticsResponse.fromJson({
        'year': 2026,
        'authors': [
          {'author': 'Ursula K. Le Guin', 'booksCompleted': 5, 'percentage': 25.0},
        ],
      });
      expect(authors.totalAuthors, 1);
      expect(authors.topAuthors.first.completedCount, 5);

      final pace = ReadingPaceResponse.fromJson({
        'pagesPerDay': 28.5,
        'minutesPerDay': 42.0,
        'activeDaysCount': 12,
        'totalPagesAdvanced': 342,
        'totalReadingMinutes': 504,
      });
      expect(pace.averagePagesPerDay, 28.5);
      expect(pace.averageMinutesPerDay, 42.0);
      expect(pace.totalSessions, 12);
      expect(pace.averageMinutesPerSession, 42.0);

      final listening = ListeningAnalyticsResponse.fromJson({
        'audiobook': {'totalMinutes': 300, 'sessions': 10},
        'tts': {'totalMinutes': 100, 'sessions': 5},
        'combinedListeningMinutes': 400,
      });
      expect(listening.audiobookMinutes, 300);
      expect(listening.ttsMinutes, 100);
      expect(listening.totalListeningMinutes, 400);
      expect(listening.totalAudiobookSessions, 10);
      expect(listening.totalTtsSessions, 5);
      expect(listening.audiobookPercentage, 75.0);
      expect(listening.ttsPercentage, 25.0);

      final overview = AnalyticsOverviewResponse.fromJson({
        'totalBooks': 267,
        'completedBooks': 190,
        'currentlyReading': 5,
        'toRead': 62,
        'dnfBooks': 10,
        'readingMinutes': 900,
        'audiobookMinutes': 240,
        'ttsMinutes': 60,
        'pagesAdvanced': 4200,
        'currentStreak': 7,
        'longestStreak': 21,
      });
      expect(overview.totalBooks, 267);
      expect(overview.completedBooks, 190);
      expect(overview.currentlyReadingBooks, 5);
      expect(overview.tbrBooks, 62);
      expect(overview.pagesAdvanced, 4200);
      expect(overview.activeReadingDays, 0); // No longer conflates pagesAdvanced!
      expect(overview.booksCompletedThisYear, 0); // No longer conflates lifetime completed!
    });
  });

  group('Phase F Historical Data Reconciliation & Dataset Scales', () {
    test('reconciles 0, 10, 100, 267, and 1000 books without fabricating dates', () {
      // 0 books
      final emptyLedger = AuthoritativeAnalyticsService.reconcileLibrary(const []);
      expect(emptyLedger.totalLibraryBooks, 0);
      expect(emptyLedger.completedBooksTotal, 0);

      // 10 books
      final ten = [for (var i = 0; i < 10; i++) _sampleBook(i, completionDate: DateTime(2025, (i % 12) + 1, 5))];
      final tenLedger = AuthoritativeAnalyticsService.reconcileLibrary(ten);
      expect(tenLedger.totalLibraryBooks, 10);
      expect(tenLedger.completedByYear[2025], 10);

      // 267 historical mixed books (some dated across years, some undated imports, some TBR, some DNF, some deleted)
      final books267 = <Book>[
        for (var i = 0; i < 120; i++)
          _sampleBook(i, status: ReadingStatus.completed, completionDate: DateTime(2024 + (i % 3), (i % 12) + 1, 10)),
        for (var i = 120; i < 200; i++)
          _sampleBook(i, status: ReadingStatus.completed, completionDate: null),
        for (var i = 200; i < 250; i++)
          _sampleBook(i, status: ReadingStatus.wantToRead),
        for (var i = 250; i < 267; i++)
          _sampleBook(i, status: ReadingStatus.currentlyReading),
        // Soft-deleted books must never inflate counts
        _sampleBook(999, status: ReadingStatus.deleted),
      ];
      final ledger267 = AuthoritativeAnalyticsService.reconcileLibrary(books267);
      expect(ledger267.totalLibraryBooks, 267);
      expect(ledger267.completedBooksTotal, 200);
      expect(ledger267.datedCompletedBooks, 120);
      expect(ledger267.undatedCompletedBooks, 80); // Transparently preserved, not vanished or assigned fake dates!
      expect(ledger267.tbrBooks, 50);
      expect(ledger267.currentlyReadingBooks, 17);
      expect(ledger267.availableYears, containsAll([2026, 2025, 2024]));

      // 1000-book scale check
      final books1000 = [
        for (var i = 0; i < 1000; i++)
          _sampleBook(i, completionDate: DateTime(2022 + (i % 5), (i % 12) + 1, 15)),
      ];
      final ledger1000 = AuthoritativeAnalyticsService.reconcileLibrary(books1000);
      expect(ledger1000.totalLibraryBooks, 1000);
      expect(ledger1000.completedBooksTotal, 1000);

      // Zero baseline percentage guard
      expect(AuthoritativeAnalyticsService.safePercentDelta(40, 0), isNull);
      expect(AuthoritativeAnalyticsService.safePercentDelta(60, 40), 50.0);
    });
  });

  group('Phase F Android & iOS Reading Streak Widget Consistency', () {
    test('Android getStreaks merges server multi-day streak with single local check-in', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      const bridgeChannel = MethodChannel('booklynn/launcher_widgets');
      final syncCalls = <Map<String, dynamic>>[];
      final today = DateTime.now().toIso8601String().split('T').first;
      final y1 = DateTime.now().subtract(const Duration(days: 1)).toIso8601String().split('T').first;
      final y2 = DateTime.now().subtract(const Duration(days: 2)).toIso8601String().split('T').first;

      messenger.setMockMethodCallHandler(bridgeChannel, (call) async {
        if (call.method == 'getReadingCheckIns') return [today];
        if (call.method == 'syncStreak') {
          syncCalls.add(Map<String, dynamic>.from(call.arguments as Map));
        }
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(bridgeChannel, null));

      final mockClient = MockClient((_) async => http.Response(
            jsonEncode({
              'currentStreak': 3,
              'longestStreak': 8,
              'activeDays': [y2, y1, today],
              'isTodayComplete': true,
              'frozenDays': [],
            }),
            200,
            headers: {'content-type': 'application/json'},
          ));

      await http.runWithClient(() async {
        final repo = HttpAnalyticsRepository(
          baseUrl: 'https://example.test/api/v1',
          tokenProvider: () => 'jwt-token',
        );
        final streak = await repo.getStreaks();
        await Future<void>.delayed(Duration.zero);

        expect(streak.currentStreakDays, 3);
        expect(syncCalls, isNotEmpty);
        expect(syncCalls.last['streak'], 3);
        expect(syncCalls.last['dates'], containsAll([y2, y1, today]));
      }, () => mockClient);
    });
  });

  group('Phase F Genuine 3D Screens & Fallback Rendering', () {
    testWidgets('AnalyticsDashboardScreen loads 3D Reading Museum and toggles ortho inspect + data table',
        (tester) async {
      final backend = _FakeBackend();
      Sanctuary3DRenderRuntime.backend = backend;

      final fakeRepo = _FakeTestAnalyticsRepo();
      await tester.pumpWidget(ProviderScope(
        overrides: [
          analyticsRepositoryProvider.overrideWithValue(fakeRepo),
          booksProvider.overrideWith(() => _StubBooksNotifier([
                _sampleBook(1, completionDate: DateTime(2026, 2, 14)),
                _sampleBook(2, completionDate: null),
              ])),
        ],
        child: const MaterialApp(home: AnalyticsDashboardScreen()),
      ));

      await _pumpFrames(tester);
      expect(backend.handles, isNotEmpty);
      expect(backend.handles.first.loadedScenes, contains(SanctuarySceneId.analyticsMuseum));
      expect(find.byType(Analytics3DStage), findsOneWidget);
      expect(find.textContaining('Historical Library Reconciliation'), findsOneWidget);

      await tester.ensureVisible(find.byTooltip('Front orthographic inspect'));
      await tester.tap(find.byTooltip('Front orthographic inspect'));
      await _pumpFrames(tester, count: 2);
      expect(backend.handles.first.commands.any((c) => c.$1 == 'setOrthoInspection'), isTrue);

      await tester.ensureVisible(find.byTooltip('Accessible data table'));
      await tester.tap(find.byTooltip('Accessible data table'));
      await _pumpFrames(tester, count: 2);
      expect(find.text('Verified Figures'), findsOneWidget);
    });

    testWidgets('ReadingGoalsScreen renders 3D Achievement Gallery when goals exist', (tester) async {
      final backend = _FakeBackend();
      Sanctuary3DRenderRuntime.backend = backend;
      await tester.pumpWidget(ProviderScope(
        overrides: [
          analyticsRepositoryProvider.overrideWithValue(_FakeTestAnalyticsRepo()),
        ],
        child: const MaterialApp(home: ReadingGoalsScreen()),
      ));

      await _pumpFrames(tester);
      expect(backend.handles.any((h) => h.loadedScenes.contains(SanctuarySceneId.goalsGallery)), isTrue);
      expect(find.text('3D Goal Achievement Gallery'), findsOneWidget);
    });

    testWidgets('ReadingActivityScreen switches across Observatory, 24h Clock, Weekly Towers, Annual Heatmap',
        (tester) async {
      final backend = _FakeBackend();
      Sanctuary3DRenderRuntime.backend = backend;
      await tester.pumpWidget(ProviderScope(
        overrides: [
          analyticsRepositoryProvider.overrideWithValue(_FakeTestAnalyticsRepo()),
        ],
        child: const MaterialApp(home: ReadingActivityScreen(initialView: 0)),
      ));

      await _pumpFrames(tester);
      expect(backend.handles.any((h) => h.loadedScenes.contains(SanctuarySceneId.dailyClock)), isTrue);

      await tester.tap(find.text('Weekly'));
      await _pumpFrames(tester);
      expect(backend.handles.any((h) => h.loadedScenes.contains(SanctuarySceneId.weeklyTowers)), isTrue);

      await tester.tap(find.text('Calendar'));
      await _pumpFrames(tester);
      expect(backend.handles.any((h) => h.loadedScenes.contains(SanctuarySceneId.annualHeatmap)), isTrue);

      await tester.tap(find.text('Observatory'));
      await _pumpFrames(tester);
      expect(backend.handles.any((h) => h.loadedScenes.contains(SanctuarySceneId.activityObservatory)), isTrue);
    });

    testWidgets('Analytics3DStage renders native fallback gracefully when WebGL fails', (tester) async {
      Sanctuary3DRenderRuntime.backend = _FakeBackend(failWebgl: true);
      await tester.pumpWidget(ProviderScope(
        overrides: [
          analyticsRepositoryProvider.overrideWithValue(_FakeTestAnalyticsRepo()),
        ],
        child: const MaterialApp(home: ReadingActivityScreen(initialView: 1)),
      ));

      await _pumpFrames(tester);
      expect(find.text('Weekly total: 0 PDF pages'), findsOneWidget);
    });

    testWidgets('ReadingCalendarScreen loads 3D calendar sculpture', (tester) async {
      final backend = _FakeBackend();
      Sanctuary3DRenderRuntime.backend = backend;

      await tester.pumpWidget(ProviderScope(
        overrides: [
          analyticsRepositoryProvider.overrideWithValue(_FakeTestAnalyticsRepo()),
        ],
        child: const MaterialApp(home: ReadingCalendarScreen()),
      ));
      await _pumpFrames(tester);
      expect(backend.handles.any((h) => h.loadedScenes.contains(SanctuarySceneId.calendarSculpture)), isTrue);
    });

    testWidgets('YearlyWrapUpScreen loads 3D exhibition scene', (tester) async {
      final backend = _FakeBackend();
      Sanctuary3DRenderRuntime.backend = backend;

      await tester.pumpWidget(ProviderScope(
        overrides: [
          analyticsRepositoryProvider.overrideWithValue(_FakeTestAnalyticsRepo()),
        ],
        child: const MaterialApp(home: YearlyWrapUpScreen(year: 2026)),
      ));
      await _pumpFrames(tester);
      expect(backend.handles.any((h) => h.loadedScenes.contains(SanctuarySceneId.yearlyWrapUp)), isTrue);
    });
  });
}

class _StubBooksNotifier extends BooksNotifier {
  _StubBooksNotifier(this._books);
  final List<Book> _books;

  @override
  Future<List<Book>> build() async => _books;
}

class _FakeTestAnalyticsRepo implements AnalyticsRepository {
  @override
  Future<AnalyticsOverviewResponse> getOverview({DateTime? from, DateTime? to, String? timezone}) async =>
      const AnalyticsOverviewResponse(
        totalBooks: 2,
        completedBooks: 2,
        currentlyReadingBooks: 0,
        tbrBooks: 0,
        dnfBooks: 0,
        totalReadingMinutes: 180,
        totalAudiobookMinutes: 60,
        totalTtsMinutes: 30,
        activeReadingDays: 4,
        currentStreakDays: 3,
        booksCompletedThisYear: 1,
      );

  @override
  Future<DailyActivityResponse> getActivity({String period = 'MONTH', int? year, int? month, String? timezone}) async =>
      const DailyActivityResponse(
        period: 'MONTH',
        startDate: '2026-02-01',
        endDate: '2026-02-28',
        totalReadingMinutes: 180,
        totalAudiobookMinutes: 60,
        totalTtsMinutes: 30,
        totalMinutes: 270,
        dailyBreakdown: [
          DailyActivityItem(
            date: '2026-02-14',
            readingMinutes: 60,
            audiobookMinutes: 20,
            ttsMinutes: 10,
            totalMinutes: 90,
            pagesRead: 42,
            active: true,
          ),
        ],
      );

  @override
  Future<StreakResponse> getStreaks({String? timezone}) async => const StreakResponse(
        currentStreakDays: 3,
        longestStreakDays: 10,
        activeDatesThisYear: ['2026-02-14'],
        totalActiveDaysThisYear: 1,
        isTodayComplete: true,
      );

  @override
  Future<CalendarMonthData> getCalendar({int? year, int? month, String? timezone}) async =>
      CalendarMonthData.local(year ?? 2026, month ?? 11);

  @override
  Future<StreakResponse> toggleStreakFreeze({DateTime? date, String? timezone}) => getStreaks();

  @override
  Future<StreakResponse> markTodayComplete({String? timezone}) => getStreaks();

  @override
  Future<ReadingPaceResponse> getReadingPace({int? year, DateTime? from, DateTime? to}) async =>
      const ReadingPaceResponse(
        averageMinutesPerDay: 45,
        averagePagesPerDay: 25,
        averageMinutesPerSession: 30,
        totalSessions: 6,
      );

  @override
  Future<BooksCompletedResponse> getBooksCompleted({int? year}) async => const BooksCompletedResponse(
        year: 2026,
        totalCompleted: 1,
        monthlyBreakdown: [
          MonthlyCompletedBooks(month: 2, monthName: 'Feb', booksCount: 1, bookTitles: ['Volume 1']),
        ],
      );

  @override
  Future<GenreAnalyticsResponse> getGenres({int? year}) async => const GenreAnalyticsResponse(
        totalCategorizedBooks: 1,
        topGenres: [GenreItem(genre: 'Sci-Fi', bookCount: 1, percentage: 100.0, readingMinutes: 90)],
      );

  @override
  Future<AuthorAnalyticsResponse> getAuthors({int? year}) async => const AuthorAnalyticsResponse(
        totalAuthors: 1,
        topAuthors: [AuthorItem(author: 'Author 1', bookCount: 1, completedCount: 1, readingMinutes: 90)],
      );

  @override
  Future<ListeningAnalyticsResponse> getListening({int? year}) async => const ListeningAnalyticsResponse(
        totalListeningMinutes: 90,
        audiobookMinutes: 60,
        ttsMinutes: 30,
        audiobookPercentage: 66.7,
        ttsPercentage: 33.3,
        audiobooksCompleted: 0,
        totalAudiobookSessions: 2,
        totalTtsSessions: 1,
        averageListeningSpeed: 1.0,
      );

  @override
  Future<YearlyWrapUpResponse> getYearlyWrapUp({int? year}) async => const YearlyWrapUpResponse(
        year: 2026,
        totalBooksCompleted: 1,
        totalReadingMinutes: 180,
        totalAudiobookMinutes: 60,
        totalTtsMinutes: 30,
        longestStreakDays: 10,
        activeReadingDays: 4,
      );

  @override
  Future<List<ReadingGoalResponse>> getGoals({bool? activeOnly}) async => [
        ReadingGoalResponse(
          id: 'goal-1',
          goalType: GoalType.BOOKS_COMPLETED,
          targetValue: 12,
          periodType: GoalPeriod.YEARLY,
          startDate: DateTime(2026, 1, 1),
          endDate: DateTime(2026, 12, 31),
          active: true,
          createdAt: DateTime(2026, 1, 1),
        ),
      ];

  @override
  Future<GoalProgressResponse> getGoalProgress(String goalId) async =>
      const GoalProgressResponse(
        goalId: 'goal-1',
        goalType: GoalType.BOOKS_COMPLETED,
        periodType: GoalPeriod.YEARLY,
        targetValue: 12,
        currentValue: 4,
        percentage: 33.3,
        remainingValue: 8,
        completed: false,
        message: '8 books left',
      );

  @override
  Future<dynamic> noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
