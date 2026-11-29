import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';

class TtsProgress {
  final String text;
  final int start;
  final int end;
  final String word;

  const TtsProgress({
    required this.text,
    required this.start,
    required this.end,
    required this.word,
  });
}

class TtsService {
  static const _media = MethodChannel('reading_sanctuary/reader_speech');
  final FlutterTts _tts;
  bool _mediaActive = false;
  bool _mediaPlaying = false;
  String? _androidEngine;
  Timer? _startupTimer;
  Completer<bool>? _episodeSpeech;
  Future<void> Function(String)? onTransport;

  bool get _android =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  VoidCallback? onComplete;
  VoidCallback? onStart;
  ValueChanged<TtsProgress>? onProgress;
  ValueChanged<String>? onError;

  TtsService({FlutterTts? tts}) : _tts = tts ?? FlutterTts() {
    _initCallbacks();
    if (_android) {
      _media.setMethodCallHandler((call) async {
        if (call.method == 'transport' && call.arguments is String) {
          await onTransport?.call(call.arguments as String);
        }
      });
    }
  }

  void _initCallbacks() {
    _tts.setStartHandler(() {
      _startupTimer?.cancel();
      onStart?.call();
    });

    _tts.setCompletionHandler(() {
      _startupTimer?.cancel();
      final episode = _episodeSpeech;
      if (episode != null) {
        if (!episode.isCompleted) episode.complete(true);
        return;
      }
      onComplete?.call();
    });

    _tts.setProgressHandler((text, start, end, word) {
      _startupTimer?.cancel();
      onProgress?.call(TtsProgress(
        text: text,
        start: start,
        end: end,
        word: word,
      ));
    });

    _tts.setErrorHandler((dynamic message) {
      _startupTimer?.cancel();
      final episode = _episodeSpeech;
      if (episode != null) {
        if (!episode.isCompleted)
          episode.completeError(StateError(message.toString()));
        return;
      }
      onError?.call(message.toString());
    });
  }

  Future<void> initialize() async {
    try {
      await setSpeechRate(1.0);
      await _tts.setPitch(1.0);
      await _tts.awaitSpeakCompletion(false);
      if (_android) _androidEngine = await _systemEngine();
    } catch (e) {
      debugPrint('TtsService init warning: $e');
    }
  }

  Future<String?> _systemEngine() async {
    try {
      final Object? engine =
          await _tts.getDefaultEngine.timeout(const Duration(seconds: 4));
      return engine is String && engine.isNotEmpty ? engine : null;
    } catch (error) {
      debugPrint('Could not identify the Android speech engine: $error');
      return null;
    }
  }

  Future<bool> refreshSystemEngine({
    required double speechRate,
    required double pitch,
  }) async {
    if (!_android) return false;
    final engine = await _systemEngine();
    if (engine == null || engine == _androidEngine) return false;
    await _tts.setEngine(engine).timeout(const Duration(seconds: 8));
    await setSpeechRate(speechRate);
    await setPitch(pitch);
    _androidEngine = engine;
    return true;
  }

  Future<bool> openSpeechSettings() async =>
      _android && await _media.invokeMethod<bool>('openSpeechSettings') == true;

  Future<bool> installVoiceData() async {
    if (!_android) return false;
    final engine = await _systemEngine().timeout(
      const Duration(seconds: 4),
      onTimeout: () => _androidEngine,
    );
    return await _media
            .invokeMethod<bool>('installVoiceData', {'engine': engine}) ==
        true;
  }

  Future<String?> dictateQuestion() =>
      _media.invokeMethod<String>('dictateQuestion');

  Future<String?> identifySpeechLanguage(String text) async {
    if (!_android || text.trim().length < 80) return null;
    try {
      return await _media.invokeMethod<String>(
        'identifySpeechLanguage',
        {'text': text},
      ).timeout(const Duration(seconds: 4));
    } catch (error) {
      debugPrint('Could not identify narration language: $error');
      return null;
    }
  }

  Future<String?> recognizeImage({required bool camera}) =>
      _media.invokeMethod<String>('recognizeImage', {'camera': camera});

  Future<bool> speakEpisodeLine(String text) async {
    if (_episodeSpeech != null) return false;
    final completion = Completer<bool>();
    _episodeSpeech = completion;
    try {
      return await Future.wait<Object?>([
        completion.future,
        speak(text),
      ], eagerError: true)
          .timeout(const Duration(minutes: 2))
          .then((results) => results.first == true);
    } finally {
      if (identical(_episodeSpeech, completion)) _episodeSpeech = null;
    }
  }

  Future<void> speak(String text) async {
    if (text.trim().isEmpty) return;
    if (_android) {
      _startupTimer?.cancel();
      _startupTimer = Timer(const Duration(seconds: 12), () {
        onError?.call('The Android speech engine did not start.');
        unawaited(_tts.stop().catchError((Object error) {
          debugPrint('Could not stop stalled speech: $error');
          return null;
        }));
      });
    }
    try {
      final result = await _tts.speak(text);
      if (result != 1 && result != true && result != null) {
        throw StateError('The speech engine could not start.');
      }
    } catch (_) {
      _startupTimer?.cancel();
      rethrow;
    }
  }

  Future<void> updateMedia(String? title, {required bool playing}) async {
    if (!_android ||
        (!_mediaActive && !playing) ||
        (_mediaActive && _mediaPlaying == playing)) return;
    await _media
        .invokeMethod<void>('update', {'title': title, 'playing': playing});
    _mediaActive = true;
    _mediaPlaying = playing;
  }

  Future<void> clearMedia() async {
    if (!_mediaActive) return;
    _mediaActive = false;
    await _media.invokeMethod<void>('stop');
  }

  Future<void> stop() async {
    final episode = _episodeSpeech;
    if (episode != null && !episode.isCompleted) episode.complete(false);
    _startupTimer?.cancel();
    await _tts.stop();
  }

  Future<void> setSpeechRate(double rate) async {
    // Browser speech uses 1.0 as normal. Mobile engines use 0.5.
    await _tts.setSpeechRate(kIsWeb ? rate : rate * 0.5);
  }

  Future<void> setPitch(double pitch) async {
    await _tts.setPitch(pitch);
  }

  Future<List<Map<String, String>>> getVoices() async {
    try {
      final dynamic raw = await _tts.getVoices;
      if (raw is List) {
        final result = <Map<String, String>>[];
        for (final item in raw) {
          if (item is Map) {
            result.add({
              'name': item['name']?.toString() ?? '',
              'locale': item['locale']?.toString() ?? '',
              'quality': item['quality']?.toString() ?? '',
              'network_required': item['network_required']?.toString() ?? '',
            });
          }
        }
        return result;
      }
    } catch (e) {
      debugPrint('Error getting TTS voices: $e');
    }
    return [];
  }

  Future<void> setVoice(Map<String, String> voice) async {
    final result = await _tts.setVoice({
      'name': voice['name']!,
      'locale': voice['locale']!,
    }).timeout(const Duration(seconds: 8));
    if (result == 0 || result == false) {
      throw StateError('The speech engine could not load this voice.');
    }
  }

  Future<void> dispose() async {
    _startupTimer?.cancel();
    if (_android) _media.setMethodCallHandler(null);
    await clearMedia();
    await _tts.stop();
  }
}
