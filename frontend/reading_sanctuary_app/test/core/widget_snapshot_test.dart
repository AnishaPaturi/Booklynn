import 'package:flutter/foundation.dart';
import 'package:reading_sanctuary_app/core/services/widget_routes.dart';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:reading_sanctuary_app/core/services/widget_data_builders.dart';
import 'package:reading_sanctuary_app/core/services/widget_snapshot_service.dart';
import 'package:reading_sanctuary_app/features/analytics/data/models/daily_activity.dart';

void main() {
  test('native widget channels stay active for iOS cloud libraries', () {
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    expect(nativeWidgetsEnabled, isTrue);
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    expect(nativeWidgetsEnabled, isTrue);
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    expect(nativeWidgetsEnabled, isFalse);
  });

  test(
      'widget navigation resolves stable destinations and rejects malformed links',
      () {
    for (final link in [
      '/reader/book1/file2?title=The%20Book',
      '/listen/book1/audio2',
      '/audiobooks/track/player',
      '/bookshelf/s1',
      '/reading-activity',
      '/reading-activity/calendar?date=2026-12-19',
      '/statistics/goals',
      '/voice-recorder?dictate=1'
    ]) {
      expect(isAllowedWidgetRoute(link), isTrue, reason: link);
    }
    for (final link in [
      '//outside.example',
      'https://outside.example',
      '/reader/id',
      '/bookshelf/',
      '/reader/id/%2F',
      '/book/../home',
      '/book/%2e%2e/home',
      '/statistics/not-a-screen',
      '/bookshelf/id/missing'
    ]) {
      expect(isAllowedWidgetRoute(link), isFalse, reason: link);
    }
  });
  test('local calendar windows include leap day and cross year boundaries', () {
    expect(widgetDateKey(widgetCalendarDay(DateTime(2024, 3, 1, 0, 15), -1)),
        '2024-02-29');
    expect(widgetDateKey(widgetCalendarDay(DateTime(2026, 1, 1), -1)),
        '2025-12-31');
  });

  test('widget identities include the personal bookshelf and never overlap',
      () {
    expect(WidgetKinds.all.toSet().length, 9);
    expect(WidgetKinds.iosReloadKinds.keys, unorderedEquals(WidgetKinds.all));
    expect(
        WidgetKinds.iosReloadKinds.values.expand((v) => v).toSet().length, 9);
  });
  test('unknown and signed-out publications cannot retain account data',
      () async {
    WidgetSnapshotService.resetForTests();
    await WidgetSnapshotService.publish(
        kind: 'unknown', accountId: 'a', data: const {});
    expect(WidgetSnapshotService.lastPublished('unknown'), isNull);
    await WidgetSnapshotService.publish(
        kind: WidgetKinds.voice, accountId: 'a', data: const {});
    await WidgetSnapshotService.publish(
        kind: WidgetKinds.voice, signedIn: false, data: const {});
    expect(WidgetSnapshotService.lastPublished(WidgetKinds.voice), isNull);
  });

  TestWidgetsFlutterBinding.ensureInitialized();
  final now = DateTime(2024, 2, 29, 10, 30);

  group('snapshot envelope', () {
    test('carries schema, account, theme, availability and data version', () {
      final envelope = buildWidgetEnvelope(
        kind: WidgetKinds.today,
        data: const {'pagesRead': 3},
        accountId: 'acct-1',
        dataVersion: 42,
        updatedAt: now,
        darkTheme: true,
      );
      expect(envelope['schemaVersion'], widgetSnapshotSchemaVersion);
      expect(envelope['kind'], 'today');
      expect(envelope['accountId'], 'acct-1');
      expect(envelope['dataVersion'], 42);
      expect(envelope['theme'], 'dark');
      expect(envelope['availability'], 'ok');
      expect(envelope['updatedAtMs'], now.millisecondsSinceEpoch);
    });

    test('service encodes the same envelope and keeps the last payload',
        () async {
      await WidgetSnapshotService.publish(
        kind: WidgetKinds.voice,
        accountId: 'acct-2',
        darkTheme: true,
        data: const {'hidePreviews': true, 'recordings': []},
      );
      final raw = WidgetSnapshotService.lastPublished(WidgetKinds.voice);
      expect(raw, isNotNull);
      final decoded = jsonDecode(raw!) as Map<String, dynamic>;
      expect(decoded['schemaVersion'], widgetSnapshotSchemaVersion);
      expect(decoded['accountId'], 'acct-2');
      expect(decoded['theme'], 'dark');
      expect((decoded['data'] as Map)['hidePreviews'], true);
      WidgetSnapshotService.resetForTests();
    });
  });

  group('today activity', () {
    test('unavailable is distinct from a genuine zero day', () {
      final unavailable = buildTodayActivityData(now: now);
      expect(unavailable['availability'], 'unavailable');
      expect(unavailable['pagesRead'], 0);

      final zero = buildTodayActivityData(
        now: now,
        activityLoaded: true,
        activity: const DailyActivityResponse(
          period: 'day',
          startDate: '2024-02-29',
          endDate: '2024-02-29',
          totalReadingMinutes: 0,
          totalAudiobookMinutes: 0,
          totalTtsMinutes: 0,
          totalMinutes: 0,
          dailyBreakdown: [],
        ),
      );
      expect(zero['availability'], 'ok');
      expect(zero['pagesRead'], 0);
    });

    test('local rows fill today without a server row', () {
      final result = buildTodayActivityData(
        now: now,
        localRows: [
          {
            'kind': 'READING',
            'id': 'a',
            'seconds': 600,
            'day': widgetDateKey(now),
          },
          {
            'kind': 'PDF',
            'id': 'p1',
            'seconds': 0,
            'day': widgetDateKey(now),
            'label': 'Sample Book',
          },
          {
            'kind': 'LISTENING',
            'id': 'b',
            'seconds': 300,
            'day': widgetDateKey(now),
          },
        ],
      );
      expect(result['availability'], 'ok');
      expect(result['pagesRead'], 1);
      expect(result['readingMinutes'], 10);
      expect(result['listeningMinutes'], 5);
      expect(result['totalActiveMinutes'], 15);
      expect(result['booksAccessed'], contains('Sample Book'));
      expect((result['week'] as List).length, 7);
    });
  });

  group('streak math', () {
    test('keeps streak alive until today qualifies and handles leap day', () {
      final summary = StreakMath.compute(
        now: now,
        activeDates: ['2024-02-27', '2024-02-28', '2024-02-29', '2024-02-25'],
      );
      expect(summary.current, 3);
      expect(summary.longest, 3);
      expect(summary.todayQualified, isTrue);
      expect(summary.totalActiveDays, 4);
      expect(summary.week.last.today, isTrue);
      expect(summary.monthActiveDates, contains('2024-02-29'));
    });

    test('unfinished today does not break yesterday streak', () {
      final summary = StreakMath.compute(
        now: now,
        activeDates: ['2024-02-27', '2024-02-28'],
      );
      expect(summary.current, 2);
      expect(summary.todayQualified, isFalse);
    });
  });

  group('goals, calendar and voice builders', () {
    test('empty goals request a goal', () {
      final data = buildGoalsData(goals: const [], now: now);
      expect(data['needsGoal'], true);
      expect(data['activeGoals'], isEmpty);
    });

    test('calendar exposes month grid metadata and non-color states', () {
      final data = buildCalendarData(
        now: DateTime(2024, 2, 10),
        activityLoaded: true,
        activeDates: ['2024-02-01'],
      );
      expect(data['year'], 2024);
      expect(data['month'], 2);
      expect(data['daysInMonth'], 29);
      final days = data['days'] as Map<String, dynamic>;
      final day = days['2024-02-01'] as Map<String, dynamic>;
      expect(day['state'], 'reading');
      expect(day['reading'], true);
    });

    test('voice builder hides transcript previews when privacy is on', () {
      final data = buildVoiceNotesData(
        hidePreviews: true,
        recordings: [
          {
            'path': '/tmp/note.m4a',
            'text': 'private words',
            'date': now.toIso8601String(),
            'durationMs': '42000',
            'title': 'Lecture note',
          },
        ],
      );
      expect(data['hidePreviews'], true);
      expect(data['latestTranscript'], '');
      final first = (data['recordings'] as List).first as Map<String, dynamic>;
      expect(first['transcript'], '');
      expect(first['status'], 'ready');

      final visible = buildVoiceNotesData(
        recordings: [
          {
            'path': '/tmp/note.m4a',
            'text': 'shared words',
            'date': now.toIso8601String(),
            'durationMs': '42000',
          },
        ],
      );
      expect(visible['latestTranscript'], 'shared words');
    });
  });

  group('bookshelf catalog', () {
    test('maps shelves with deep links and emptiness', () {
      final data = BookshelfWidgetCatalog.build(shelves: [
        {
          'id': 'shelf 1',
          'name': 'Favorites',
          'bookCount': 3,
          'snapshot': 'widget_bookshelves/shelf_1.png',
        },
        {'id': 'shelf-2', 'name': 'Empty', 'bookCount': 0},
      ]);
      final shelves = data['shelves'] as List;
      expect(shelves.length, 2);
      expect((shelves[0] as Map)['route'], '/bookshelf/shelf%201');
      expect((shelves[0] as Map)['empty'], false);
      expect((shelves[1] as Map)['empty'], true);
    });
  });
}
