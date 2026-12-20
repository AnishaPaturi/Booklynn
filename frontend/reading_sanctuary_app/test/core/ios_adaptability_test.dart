import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:reading_sanctuary_app/core/services/ios_widget_service.dart';
import 'package:reading_sanctuary_app/features/analytics/data/repositories/analytics_repository.dart';
import 'package:reading_sanctuary_app/features/authentication/presentation/providers/auth_provider.dart';
import 'package:reading_sanctuary_app/features/reader/data/services/reader_file_service.dart';
import 'package:reading_sanctuary_app/features/reader/data/services/reader_platform_service.dart';
import 'package:reading_sanctuary_app/features/reader/presentation/providers/reader_provider.dart';
import 'package:reading_sanctuary_app/features/text_to_speech/data/repositories/local_tts_repository.dart';
import 'package:reading_sanctuary_app/features/text_to_speech/data/services/tts_service.dart';
import 'package:reading_sanctuary_app/features/text_to_speech/presentation/providers/tts_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    GoogleSignInManager.resetForTesting();
  });

  test(
      'ReaderPlatformService supports iOS screen, brightness, and share bridges',
      () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const channel = MethodChannel('reading_sanctuary/reader_platform');
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    await ReaderPlatformService.setKeepScreenOn(true);
    await ReaderPlatformService.setScreenBrightness(0.65);
    final shared = await ReaderPlatformService.shareBookFile(
      filePath: '/tmp/sample.pdf',
      fileName: 'sample.pdf',
      title: 'Sample',
    );
    final newWindow = await ReaderPlatformService.openBookInNewWindow(
      bookId: '1',
      fileId: '2',
      bookTitle: 'Sample',
      fileFormat: 'PDF',
    );

    expect(shared, isTrue);
    expect(newWindow, isFalse);
    expect(
      calls.map((c) => c.method).toList(),
      ['setKeepScreenOn', 'setScreenBrightness', 'shareBookFile'],
    );
  });

  test('ttsRepositoryProvider uses LocalTtsRepository on iOS', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    final container = ProviderContainer(
      overrides: [
        readerFileServiceProvider.overrideWithValue(
          ReaderFileService(tokenProvider: () => null),
        ),
      ],
    );
    addTearDown(container.dispose);

    expect(container.read(ttsRepositoryProvider), isA<LocalTtsRepository>());
  });

  test('googleSignInProvider prefers GOOGLE_IOS_CLIENT_ID on iOS', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    dotenv.testLoad(
      fileInput:
          'GOOGLE_WEB_CLIENT_ID=web-id\nGOOGLE_IOS_CLIENT_ID=ios-id\nGOOGLE_SERVER_CLIENT_ID=server-id\n',
    );
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final signIn = container.read(googleSignInProvider);
    expect(signIn.clientId, 'ios-id');
    expect(signIn.serverClientId, 'server-id');
  });

  test('TtsService bridges language detection and media updates on iOS',
      () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const channel = MethodChannel('reading_sanctuary/reader_speech');
    const ttsChannel = MethodChannel('flutter_tts');
    final methods = <String>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      methods.add(call.method);
      if (call.method == 'identifySpeechLanguage') return 'en';
      return null;
    });
    messenger.setMockMethodCallHandler(ttsChannel, (call) async => 1);
    addTearDown(() {
      messenger.setMockMethodCallHandler(channel, null);
      messenger.setMockMethodCallHandler(ttsChannel, null);
    });

    final service = TtsService();
    addTearDown(service.dispose);
    final lang = await service.identifySpeechLanguage('A' * 100);
    await service.updateMedia('Book Title', playing: true);
    await service.clearMedia();

    expect(lang, 'en');
    expect(methods, containsAll(['identifySpeechLanguage', 'update', 'stop']));
  });

  test('IOSWidgetService resolves covers and syncs all widget channels on iOS',
      () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const homeWidgetChannel = MethodChannel('home_widget');
    const bridgeChannel = MethodChannel('booklynn/launcher_widgets');

    final savedData = <String, dynamic>{};
    final updatedKinds = <String>[];
    final bridgeCalls = <MethodCall>[];

    messenger.setMockMethodCallHandler(homeWidgetChannel, (call) async {
      final args = call.arguments as Map?;
      if (call.method == 'setAppGroupId') return true;
      if (call.method == 'saveWidgetData') {
        savedData[args!['id'] as String] = args['data'];
        return true;
      }
      if (call.method == 'updateWidget') {
        updatedKinds.add((args!['ios'] ?? args['name']) as String);
        return true;
      }
      return null;
    });
    messenger.setMockMethodCallHandler(bridgeChannel, (call) async {
      bridgeCalls.add(call);
      if (call.method == 'cacheWidgetCover') return 'widget_covers/test.jpg';
      if (call.method == 'getWidgetReaderPosition') {
        return {'page': 4, 'totalPages': 20, 'format': 'PDF'};
      }
      if (call.method == 'getWidgetReaderPositions') {
        return {
          'f1': {'page': 4, 'totalPages': 20, 'format': 'PDF'},
        };
      }
      return null;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(homeWidgetChannel, null);
      messenger.setMockMethodCallHandler(bridgeChannel, null);
    });

    expect(
      IOSWidgetService.resolveCoverUrl('/api/v1/books/1/cover'),
      endsWith('/api/v1/books/1/cover'),
    );

    await IOSWidgetService.updateNowPlaying(
      title: 'Dune',
      author: 'Frank Herbert',
      coverPath: '/api/v1/books/1/cover',
      authToken: 'tok-123',
      accountId: 'acct-1',
      isPlaying: true,
      positionMs: 5000,
      durationMs: 100000,
      audiobookId: 'book-1',
      route: '/audiobooks/book-1/player',
      speed: 1.5,
    );
    final call =
        bridgeCalls.singleWhere((call) => call.method == 'saveWidgetSnapshot');
    final raw = call.arguments['json'] as String;
    final envelope = jsonDecode(raw) as Map;
    expect(envelope['kind'], 'now_playing');
    expect(envelope['data']['title'], 'Dune');
    expect(envelope['data']['cover'], 'widget_covers/test.jpg');
    expect(envelope['data']['speed'], '1.5\u00D7');
    expect(envelope['accountId'], 'acct-1');
    expect(envelope['data']['audiobookId'], 'book-1');
    expect(raw, isNot(contains('tok-123')));
    expect(savedData.containsKey('signed_in'), isFalse);

    await IOSWidgetService.updateReader(
      accountId: 'acct-1',
      title: 'The Odyssey',
      text: 'Sing in me, Muse...',
      page: 3,
      bookId: 'b1',
      fileId: 'f1',
      format: 'EPUB',
      totalPages: 42,
      progressPercentage: 7.1,
    );
    final readerCall = bridgeCalls.lastWhere(
      (c) => c.method == 'syncReaderPosition',
    );
    final readerArgs = Map<String, dynamic>.from(
      readerCall.arguments as Map,
    );
    expect(readerArgs['title'], 'The Odyssey');
    expect(readerArgs['format'], 'EPUB');
    expect(readerArgs['route'], contains('/reader/b1/f1'));
    expect(readerArgs['accountId'], 'acct-1');
    expect(readerArgs['fileId'], 'f1');
    expect(readerArgs['page'], 3);
    expect(readerArgs['progress'], 7.1);
    expect(
      bridgeCalls.where((c) => c.method == 'syncReaderPosition'),
      isNotEmpty,
    );

    final widgetPos = await IOSWidgetService.getWidgetReaderPosition('f1');
    expect(widgetPos?['page'], 4);

    final allWidgetPositions =
        await IOSWidgetService.getAllWidgetReaderPositions();
    expect(allWidgetPositions['f1']?['page'], 4);

    await IOSWidgetService.updateStreak(
      streak: 5,
      checkedInToday: true,
      activeDates: ['2026-12-08'],
      frozenDates: ['2026-12-09'],
      accountId: 'user-1',
    );
    final syncStreakCall =
        bridgeCalls.lastWhere((c) => c.method == 'syncStreak');
    final syncArgs = Map<String, dynamic>.from(syncStreakCall.arguments as Map);
    expect(syncArgs['streak'], 5);
    expect(syncArgs['checkedInToday'], isTrue);
    expect(syncArgs['dates'], ['2026-12-08']);
    expect(syncArgs['frozenDates'], ['2026-12-09']);
    expect(syncArgs['accountId'], 'user-1');
    expect(syncArgs['syncedDate'], matches(RegExp(r'^\d{4}-\d{2}-\d{2}$')));

    await IOSWidgetService.updateTranscript(transcript: 'Note one.');
    expect(savedData['latest_transcript'], 'Note one.');

    await IOSWidgetService.updateTodayActivity(
      pagesRead: 42,
      chaptersListened: 3,
      readingMinutes: 55,
      listeningMinutes: 25,
    );
    expect(savedData['today_pages_read'], 42);
    expect(updatedKinds, contains('TodayActivityWidget'));

    await IOSWidgetService.updateGoals(
      annualCurrent: 12,
      annualTarget: 24,
      weeklyCurrent: 3,
      weeklyTarget: 5,
    );
    expect(savedData['goals_annual_target'], 24);
    expect(updatedKinds, contains('ReadingGoalsWidget'));

    await IOSWidgetService.clearAll();
    expect(savedData['signed_in'], isFalse);
    expect(updatedKinds, contains('PersonalBookshelfWidget'));
    expect(
      bridgeCalls.where((c) => c.method == 'refreshAfterSignOut'),
      isNotEmpty,
    );
  });

  test(
      'IOSWidgetService.updateStreak falls back to HomeWidget when bridge is absent',
      () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const homeWidgetChannel = MethodChannel('home_widget');
    const bridgeChannel = MethodChannel('booklynn/launcher_widgets');

    final savedData = <String, dynamic>{};
    final updatedKinds = <String>[];

    messenger.setMockMethodCallHandler(homeWidgetChannel, (call) async {
      final args = call.arguments as Map?;
      if (call.method == 'setAppGroupId') return true;
      if (call.method == 'saveWidgetData') {
        savedData[args!['id'] as String] = args['data'];
        return true;
      }
      if (call.method == 'updateWidget') {
        updatedKinds.add((args!['ios'] ?? args['name']) as String);
        return true;
      }
      return null;
    });
    messenger.setMockMethodCallHandler(bridgeChannel, null);
    addTearDown(() {
      messenger.setMockMethodCallHandler(homeWidgetChannel, null);
    });

    await IOSWidgetService.updateStreak(
      streak: 3,
      checkedInToday: true,
      activeDates: ['2026-12-08', '2026-12-09', '2026-12-10'],
      frozenDates: const [],
    );

    expect(savedData.containsKey('signed_in'), isFalse,
        reason: 'Legacy writes must never establish a signed-in session');
    expect(savedData['reading_streak'], 3);
    expect(savedData['streak_checked_in_today'], isTrue);
    expect(savedData['streak_synced_date'],
        matches(RegExp(r'^\d{4}-\d{2}-\d{2}$')));
    expect(savedData['reading_check_in_dates'],
        ['2026-12-08', '2026-12-09', '2026-12-10']);
    expect(updatedKinds, contains('ReadingStreakWidget'));
  });

  test('HttpAnalyticsRepository syncs merged remote streak count to iOS widget',
      () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const homeWidgetChannel = MethodChannel('home_widget');
    const bridgeChannel = MethodChannel('booklynn/launcher_widgets');

    final syncCalls = <Map<String, dynamic>>[];
    final today = DateTime.now().toIso8601String().split('T').first;

    messenger.setMockMethodCallHandler(homeWidgetChannel, (call) async => true);
    messenger.setMockMethodCallHandler(bridgeChannel, (call) async {
      if (call.method == 'getReadingCheckIns') {
        return [today];
      }
      if (call.method == 'syncStreak') {
        syncCalls.add(Map<String, dynamic>.from(call.arguments as Map));
      }
      return null;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(homeWidgetChannel, null);
      messenger.setMockMethodCallHandler(bridgeChannel, null);
    });

    final mockClient = MockClient(
      (_) async => http.Response(
        jsonEncode({
          'currentStreak': 3,
          'longestStreak': 5,
          'activeDays': ['2026-12-08', '2026-12-10'],
          'isTodayComplete': true,
          'frozenDays': ['2026-12-09'],
        }),
        200,
        headers: {'content-type': 'application/json'},
      ),
    );

    await http.runWithClient(
      () async {
        final repo = HttpAnalyticsRepository(
          baseUrl: 'https://example.test/api/v1',
          tokenProvider: () => 'jwt-token',
          widgetOwner: 'acct-1',
        );
        final streak = await repo.getStreaks();
        await Future<void>.delayed(Duration.zero);

        expect(streak.currentStreakDays, 3);
        expect(syncCalls, isNotEmpty);
        expect(syncCalls.last['streak'], 3);
        expect(syncCalls.last['accountId'], 'acct-1');
        expect(syncCalls.last['checkedInToday'], isTrue);
        expect(syncCalls.last['frozenDates'], ['2026-12-09']);
      },
      () => mockClient,
    );
  });
}
