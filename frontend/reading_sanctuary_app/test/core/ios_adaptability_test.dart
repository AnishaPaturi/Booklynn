import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reading_sanctuary_app/core/services/ios_widget_service.dart';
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

  test('ReaderPlatformService supports iOS screen, brightness, and share bridges',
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
      isPlaying: true,
      positionMs: 5000,
      durationMs: 100000,
      audiobookId: 'book-1',
      route: '/audiobooks/book-1/player',
      speed: 1.5,
    );
    expect(savedData['now_playing_title'], 'Dune');
    expect(savedData['now_playing_cover'], 'widget_covers/test.jpg');
    expect(savedData['now_playing_speed'], '1.5×');
    expect(
      updatedKinds,
      containsAll([
        'AudiobookCompactWidget',
        'AudiobookExpandedWidget',
        'AudiobookNowPlayingWidget',
      ]),
    );

    await IOSWidgetService.updateReader(
      title: 'The Odyssey',
      text: 'Sing in me, Muse...',
      page: 3,
      bookId: 'b1',
      fileId: 'f1',
      format: 'EPUB',
      totalPages: 42,
      progressPercentage: 7.1,
    );
    expect(savedData['reader_title'], 'The Odyssey');
    expect(savedData['reader_format'], 'EPUB');
    expect(savedData['reader_route'], contains('/reader/b1/f1'));

    final widgetPos = await IOSWidgetService.getWidgetReaderPosition('f1');
    expect(widgetPos?['page'], 4);

    await IOSWidgetService.updateStreak(
      streak: 5,
      checkedInToday: true,
      activeDates: ['2026-12-08'],
    );
    expect(
      bridgeCalls.where((c) => c.method == 'syncStreak'),
      isNotEmpty,
    );

    await IOSWidgetService.updateTranscript(transcript: 'Note one.');
    expect(savedData['latest_transcript'], 'Note one.');

    await IOSWidgetService.clearAll();
    expect(savedData['signed_in'], isFalse);
    expect(
      bridgeCalls.where((c) => c.method == 'refreshAfterSignOut'),
      isNotEmpty,
    );
  });
}
