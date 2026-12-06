import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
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
}
