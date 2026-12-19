import 'dart:async';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reading_sanctuary_app/features/text_to_speech/data/models/tts_document.dart';
import 'package:reading_sanctuary_app/features/text_to_speech/data/repositories/tts_repository.dart';
import 'package:reading_sanctuary_app/features/text_to_speech/data/services/tts_service.dart';
import 'package:reading_sanctuary_app/features/text_to_speech/presentation/providers/tts_provider.dart';

class _Speech extends TtsService {
  final spoken = <String>[];
  final mediaStates = <bool>[];
  bool cleared = false;
  String? activeVoice;
  String? detectedLanguage;
  Map<String, String>? defaultVoice;
  List<Map<String, String>> voices = [];

  @override
  Future<String?> identifySpeechLanguage(String text,
          {int minimumLength = 80}) async =>
      detectedLanguage;
  double? activeRate;
  double? activePitch;

  @override
  Future<void> setSpeechRate(double rate) async => activeRate = rate;

  @override
  Future<void> setPitch(double pitch) async => activePitch = pitch;

  @override
  Future<void> setVoice(Map<String, String> voice) async =>
      activeVoice = voice['name'];

  @override
  Future<void> clearVoice() async => activeVoice = null;

  @override
  Future<Map<String, String>?> getDefaultVoice() async => defaultVoice;

  @override
  Future<void> initialize() async {}

  @override
  Future<List<Map<String, String>>> getVoices() async => voices;

  @override
  Future<void> speak(String text) async => spoken.add(text);

  @override
  Future<void> stop() async {}

  @override
  Future<void> updateMedia(String? title,
          {required bool playing,
          String? artwork,
          int? position,
          int? duration,
          int? positionMs,
          String? sourceLabel,
          double? speed,
          String? subtitle}) async =>
      mediaStates.add(playing);

  @override
  Future<void> clearMedia() async => cleared = true;
}

class _Repository implements TtsRepository {
  String format = 'epub';
  String text = 'First second third';
  TtsPosition position = TtsPosition(
    chapterIndex: 2,
    characterOffset: 6,
    updatedAt: DateTime(2026),
  );

  @override
  Future<TtsDocument> extractText({
    required String bookId,
    required String fileId,
    int chapter = 1,
  }) async =>
      TtsDocument(
        bookId: bookId,
        bookFileId: fileId,
        format: format,
        chapter: chapter,
        title: 'Chapter',
        chunks: [TtsChunk(index: 0, text: text)],
        hasNextChapter: false,
      );

  @override
  Future<TtsPosition> getPosition({
    required String bookId,
    required String fileId,
    bool pdfPage = false,
  }) async =>
      position;

  @override
  Future<TtsPosition> savePosition({
    required String bookId,
    required String fileId,
    required TtsPosition position,
  }) async =>
      this.position = position;

  @override
  Future<void> resetPosition({
    required String bookId,
    required String fileId,
  }) async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('assistant speech can stop and restore the book speed', () async {
    const channel = MethodChannel('flutter_tts');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final calls = <MethodCall>[];
    final started = Completer<void>();
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (call.method == 'speak' && !started.isCompleted) started.complete();
      return 1;
    });
    final speech = TtsService();
    addTearDown(() async {
      await speech.dispose();
      messenger.setMockMethodCallHandler(channel, null);
    });
    await speech.setSpeechRate(1.25);
    final playback = speech.speakEpisodeLine(
      'Read this answer.',
      speechRate: 2,
    );
    await started.future;
    await speech.stop();
    expect(await playback, isFalse);
    expect(
        calls
            .where((call) => call.method == 'setSpeechRate')
            .map((call) => call.arguments),
        [0.625, 1.0, 0.625]);
  });

  test('media transport resumes at the saved spoken word', () async {
    final speech = _Speech();
    final repository = _Repository();
    final notifier = TtsNotifier(ttsService: speech, repository: repository);
    addTearDown(notifier.dispose);

    await notifier.loadDocument(bookId: 'book', fileId: 'file');
    await notifier.play();
    expect(speech.spoken, ['second third']);

    speech.onProgress!(const TtsProgress(
      text: 'second third',
      start: 7,
      end: 12,
      word: 'third',
    ));
    await speech.onTransport!('pause');
    expect(repository.position.chapterIndex, 2);
    expect(repository.position.characterOffset, 13);

    await speech.onTransport!('play');
    expect(speech.spoken.last, 'third');
    expect(speech.mediaStates, [true, false, true]);
    await speech.onTransport!('stop');
    expect(speech.cleared, isTrue);
  });
  test('switching voices resumes the currently spoken position', () async {
    SharedPreferences.setMockInitialValues({});
    final speech = _Speech();
    final notifier = TtsNotifier(ttsService: speech, repository: _Repository());
    addTearDown(notifier.dispose);
    await notifier.loadDocument(bookId: 'book', fileId: 'file');
    await notifier.play();
    speech.onProgress!(const TtsProgress(
      text: 'second third',
      start: 7,
      end: 12,
      word: 'third',
    ));
    await notifier.setVoice({'name': 'Alternate', 'locale': 'en-GB'});
    expect(speech.activeVoice, 'Alternate');
    expect(speech.spoken, ['second third', 'third']);
    expect(speech.mediaStates, [true, false, true]);
  });
  test('speed and pitch changes are applied to the current passage', () async {
    SharedPreferences.setMockInitialValues({});
    final speech = _Speech();
    final notifier = TtsNotifier(ttsService: speech, repository: _Repository());
    addTearDown(notifier.dispose);
    await notifier.loadDocument(bookId: 'book', fileId: 'file');
    await notifier.play();
    await Future.wait([notifier.setSpeechRate(1.25), notifier.setPitch(1.15)]);
    expect(speech.activeRate, 1.25);
    expect(speech.activePitch, 1.15);
    expect(speech.spoken, ['second third', 'second third', 'second third']);
    expect(speech.mediaStates, [true, false, true, false, true]);
  });
  test('English PDF uses matching system voice when detection guesses Bosnian',
      () async {
    SharedPreferences.setMockInitialValues({
      'tts_voice': ['Bosnian', 'bs']
    });
    final speech = _Speech()
      ..detectedLanguage = 'bs'
      ..defaultVoice = {'name': 'English default', 'locale': 'en-US'}
      ..voices = [
        {'name': 'Bosnian', 'locale': 'bs'},
        {'name': 'English default', 'locale': 'en-US'},
      ];
    final repository = _Repository()
      ..format = 'pdf'
      ..text =
          'She said that they were in the library and that they would read from the book. She had been there before with her friends and would have stayed.';
    final notifier = TtsNotifier(ttsService: speech, repository: repository);
    addTearDown(notifier.dispose);
    await notifier.loadDocument(bookId: 'book', fileId: 'file');
    await notifier.play();
    expect(speech.activeVoice, isNull);
    expect(notifier.state.selectedVoice, isNull);
    expect(speech.spoken, hasLength(1));
  });

  test('English text replaces a saved Korean narrator before speech', () async {
    SharedPreferences.setMockInitialValues({
      'tts_voice': ['Korean', 'ko']
    });
    final speech = _Speech()
      ..detectedLanguage = 'en'
      ..voices = [
        {'name': 'Korean', 'locale': 'ko'},
        {'name': 'English', 'locale': 'en-GB', 'network_required': '0'},
      ];
    final notifier = TtsNotifier(ttsService: speech, repository: _Repository());
    addTearDown(notifier.dispose);
    await notifier.loadDocument(bookId: 'book', fileId: 'file');
    await notifier.play();
    expect(speech.activeVoice, 'English');
    expect(speech.spoken, ['second third']);
  });
  test('jump starts from requested section without reusing its old offset',
      () async {
    SharedPreferences.setMockInitialValues({});
    final speech = _Speech();
    final repository = _Repository();
    final notifier = TtsNotifier(ttsService: speech, repository: repository);
    addTearDown(notifier.dispose);
    await notifier.loadDocument(bookId: 'book', fileId: 'file');
    await notifier.goToNarrationPosition(27);
    expect(repository.position.chapterIndex, 27);
    expect(repository.position.characterOffset, 0);
    expect(speech.spoken, ['First second third']);
  });
  test('keeps system default voice when it already matches document language',
      () async {
    SharedPreferences.setMockInitialValues({});
    final speech = _Speech()
      ..detectedLanguage = 'en'
      ..defaultVoice = {
        'name': 'System Default Neural',
        'locale': 'en-US',
        'quality': 'high',
        'network_required': '0',
      }
      ..voices = [
        {
          'name': 'Low Quality Legacy',
          'locale': 'en-AU',
          'quality': 'low',
          'network_required': '0',
        },
        {
          'name': 'System Default Neural',
          'locale': 'en-US',
          'quality': 'high',
          'network_required': '0',
        },
      ];
    final notifier = TtsNotifier(ttsService: speech, repository: _Repository());
    addTearDown(notifier.dispose);
    await notifier.loadDocument(bookId: 'book', fileId: 'file');
    await notifier.play();
    expect(speech.activeVoice, isNull);
    expect(speech.spoken, ['second third']);
  });
  test(
      'auto-match skips not-installed and low-quality voices for high quality offline voice',
      () async {
    SharedPreferences.setMockInitialValues({
      'tts_voice': ['Korean', 'ko'],
    });
    final speech = _Speech()
      ..detectedLanguage = 'en'
      ..voices = [
        {'name': 'Korean', 'locale': 'ko'},
        {
          'name': 'Not Installed Voice',
          'locale': 'en-US',
          'quality': 'very high',
          'network_required': '0',
          'features': 'notInstalled',
        },
        {
          'name': 'Robotic Low Quality',
          'locale': 'en',
          'quality': 'very low',
          'network_required': '0',
        },
        {
          'name': 'Clear Offline Voice',
          'locale': 'en-US',
          'quality': 'high',
          'network_required': '0',
        },
      ];
    final notifier = TtsNotifier(ttsService: speech, repository: _Repository());
    addTearDown(notifier.dispose);
    await notifier.loadDocument(bookId: 'book', fileId: 'file');
    await notifier.play();
    expect(speech.activeVoice, 'Clear Offline Voice');
  });
  test(
      'resetNarrationAudio restores default rate, pitch, and clears custom voice',
      () async {
    SharedPreferences.setMockInitialValues({});
    final speech = _Speech();
    final notifier = TtsNotifier(ttsService: speech, repository: _Repository());
    addTearDown(notifier.dispose);
    await notifier.setVoice({'name': 'Custom', 'locale': 'en-US'});
    await notifier.setSpeechRate(1.5);
    await notifier.setPitch(0.75);
    await notifier.resetNarrationAudio();
    expect(speech.activeVoice, isNull);
    expect(speech.activeRate, 1.0);
    expect(speech.activePitch, 1.0);
    expect(notifier.state.selectedVoice, isNull);
  });
}
