import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:just_audio/just_audio.dart';
import 'package:reading_sanctuary_app/core/account_preferences.dart';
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
  static const _piperUrl = String.fromEnvironment('READING_PIPER_URL');
  final FlutterTts _tts;
  AudioPlayer? _piperPlayer;
  StreamSubscription<Duration>? _piperProgress;
  String? _narrationLanguage;
  DateTime? _retryPiperAt;
  bool _piperActive = false;
  int _piperRevision = 0;
  double _rate = 1;
  double _volume = 1.0;
  bool preferPiper = true;
  final narrationEngine = ValueNotifier<String>('Voice engine ready');
  bool get supportsPiper => _android || kIsWeb;

  Future<void> setPreferPiper(bool value) async {
    preferPiper = value;
    _retryPiperAt = null;
    narrationEngine.value =
        value ? 'Piper preferred for English' : 'Device voice selected';
    final prefs = await AccountPreferences.getInstance();
    await prefs.setBool('tts_prefer_piper', value);
  }

  bool _mediaActive = false;
  bool _mediaUpdateSucceeded = false;
  bool _mediaPlaying = false;
  int? _mediaPosition;
  String? _mediaArtwork;
  String? _androidEngine;
  Timer? _startupTimer;
  Completer<bool>? _episodeSpeech;
  ValueChanged<TtsProgress>? _episodeProgress;
  Future<void> Function(String)? onTransport;

  bool get _android =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  bool get _ios => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  bool get _isMobile => _android || _ios;

  VoidCallback? onComplete;
  VoidCallback? onStart;
  ValueChanged<TtsProgress>? onProgress;
  ValueChanged<String>? onError;

  TtsService({FlutterTts? tts}) : _tts = tts ?? FlutterTts() {
    _initCallbacks();
    if (_isMobile) {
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
      if (_piperActive) return;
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
      final listener = _episodeSpeech == null ? onProgress : _episodeProgress;
      listener?.call(TtsProgress(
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
      preferPiper = (await AccountPreferences.getInstance())
              .getBool('tts_prefer_piper') ??
          (!_android || _piperUrl.isNotEmpty);
      await setSpeechRate(1.0);
      await _tts.setPitch(1.0);
      await _tts.setVolume(_volume);
      await _tts.awaitSpeakCompletion(false);
      if (_ios) {
        try {
          await _tts.setSharedInstance(true);
          await _tts.setIosAudioCategory(
            IosTextToSpeechAudioCategory.playback,
            [
              IosTextToSpeechAudioCategoryOptions.allowBluetooth,
              IosTextToSpeechAudioCategoryOptions.allowBluetoothA2DP,
              IosTextToSpeechAudioCategoryOptions.mixWithOthers,
            ],
            IosTextToSpeechAudioMode.spokenAudio,
          );
        } catch (e) {
          debugPrint('iOS TTS audio category warning: $e');
        }
      }
      if (_android) _androidEngine = await _systemEngine();
    } catch (e) {
      debugPrint('TtsService init warning: $e');
    }
  }

  static bool isVoiceInstalled(Map<String, String> voice) {
    final features = (voice['features'] ?? '').toLowerCase();
    if (features.isEmpty) return true;
    return !features.split('\t').contains('notinstalled');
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
    try {
      await _tts.setEngine(engine).timeout(const Duration(seconds: 8));
      await setSpeechRate(speechRate);
      await setPitch(pitch);
      _androidEngine = engine;
      return true;
    } catch (error) {
      debugPrint('Could not refresh device speech engine: $error');
      return false;
    }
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

  Future<String?> identifySpeechLanguage(
    String text, {
    int minimumLength = 80,
  }) async {
    if (!_isMobile || text.trim().length < minimumLength) return null;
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

  Future<bool> speakEpisodeLine(
    String text, {
    double? speechRate,
    ValueChanged<TtsProgress>? onProgress,
  }) async {
    if (_episodeSpeech != null) return false;
    final completion = Completer<bool>();
    _episodeSpeech = completion;
    _episodeProgress = onProgress;
    try {
      if (speechRate != null) {
        await _tts.setSpeechRate(kIsWeb ? speechRate : speechRate * 0.5);
      }
      if (completion.isCompleted) return await completion.future;
      return await Future.wait<Object?>([
        completion.future,
        speak(text),
      ], eagerError: true)
          .timeout(const Duration(minutes: 2))
          .then((results) => results.first == true);
    } finally {
      if (identical(_episodeSpeech, completion)) {
        try {
          if (speechRate != null)
            await _tts.setSpeechRate(kIsWeb ? _rate : _rate * 0.5);
        } finally {
          _episodeProgress = null;
          _episodeSpeech = null;
        }
      }
    }
  }

  bool _readingRequest = false;

  void setNarrationLanguage(String? language) {
    _readingRequest = true;
    _narrationLanguage = language;
  }

  Future<bool> _tryPiper(String text) async {
    final reading = _readingRequest;
    _readingRequest = false;
    final language = _narrationLanguage;
    _narrationLanguage = null;
    final english = language == 'en' ||
        (language == null &&
            PlatformDispatcher.instance.locale.languageCode == 'en' &&
            RegExp(r'[A-Za-z]{2,}').hasMatch(text));
    if (!reading ||
        !preferPiper ||
        (_android && _piperUrl.isEmpty) ||
        !english ||
        (_retryPiperAt?.isAfter(DateTime.now()) ?? false) ||
        !(_android || kIsWeb) ||
        text.length > 4000) {
      return false;
    }
    final revision = ++_piperRevision;
    final uri = Uri.parse(_piperUrl.isNotEmpty
        ? _piperUrl
        : 'http://${_android ? '10.0.2.2' : '127.0.0.1'}:11435/api/speech/piper');
    final response = await http
        .post(
          uri,
          headers: {'Content-Type': 'application/json', 'X-Dub-Request': '1'},
          body: jsonEncode({'text': text}),
        )
        .timeout(const Duration(seconds: 2))
        .catchError((Object error) {
      debugPrint('Local Piper unavailable: $error');
      return http.Response('', 503);
    });
    if (revision != _piperRevision) return true;
    if (response.statusCode != 200 ||
        response.bodyBytes.length < 44 ||
        !response.headers['content-type'].toString().startsWith('audio/wav')) {
      if (response.statusCode == 503) {
        _retryPiperAt = DateTime.now().add(const Duration(seconds: 15));
      }
      return false;
    }
    _piperActive = true;
    AudioPlayer? player;
    try {
      final audio = _piperPlayer ??= AudioPlayer(
        handleAudioSessionActivation: true,
      );
      player = audio;
      final source =
          Uri.dataFromBytes(response.bodyBytes, mimeType: 'audio/wav');
      final duration = await audio.setUrl(source.toString());
      if (revision != _piperRevision) return true;
      if (audio.speed != _rate) await audio.setSpeed(_rate);
      if (audio.volume != _volume) await audio.setVolume(_volume);
      if (revision != _piperRevision) return true;
      final words = RegExp(r'\S+').allMatches(text).toList();
      var current = -1;
      await _piperProgress?.cancel();
      if (revision != _piperRevision) return true;
      _piperProgress = audio.positionStream.listen((position) {
        if (revision != _piperRevision ||
            duration == null ||
            duration.inMilliseconds <= 0 ||
            words.isEmpty) {
          return;
        }
        final index =
            (position.inMilliseconds * words.length ~/ duration.inMilliseconds)
                .clamp(0, words.length - 1);
        if (current == index) return;
        current = index;
        final match = words[index];
        final listener = _episodeSpeech == null ? onProgress : _episodeProgress;
        listener?.call(TtsProgress(
          text: text,
          start: match.start,
          end: match.end,
          word: match.group(0)!,
        ));
      });
      onStart?.call();
      unawaited(audio.play().then<void>((_) async {
        if (revision != _piperRevision ||
            audio.processingState != ProcessingState.completed) return;
        await _piperProgress?.cancel();
        if (revision != _piperRevision) return;
        _piperActive = false;
        final episode = _episodeSpeech;
        if (episode != null) {
          if (!episode.isCompleted) episode.complete(true);
        } else {
          onComplete?.call();
        }
      }).catchError((Object error) {
        if (revision != _piperRevision) return;
        _piperActive = false;
        final episode = _episodeSpeech;
        if (episode != null) {
          if (!episode.isCompleted) episode.completeError(error);
        } else {
          onError?.call('Could not play Piper audio.');
        }
      }));
      narrationEngine.value = 'Playing Piper · English';
      debugPrint('Booklynn narration: Piper');
      return true;
    } catch (error) {
      if (revision != _piperRevision) return true;
      _piperActive = false;
      await player?.stop();
      debugPrint('Could not load Piper audio: $error');
      return false;
    }
  }

  Future<void> speak(String text) async {
    if (text.trim().isEmpty) return;
    if (await _tryPiper(text)) return;
    narrationEngine.value = 'Playing device voice';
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
      final result = await _tts
          .speak(text, focus: _android)
          .timeout(const Duration(seconds: 12));
      if (result != 1 && result != true && result != null) {
        throw StateError('The speech engine could not start.');
      }
    } catch (_) {
      _startupTimer?.cancel();
      rethrow;
    }
  }

  Future<void> updateMedia(
    String? title, {
    required bool playing,
    String? artwork,
    int? position,
    int? duration,
    String? sourceLabel,
    String? subtitle,
    int? positionMs,
    double? speed,
  }) async {
    if (!_isMobile || (!_mediaActive && !playing)) return;
    if (_mediaUpdateSucceeded &&
        _mediaActive &&
        _mediaPlaying == playing &&
        _mediaPosition == position &&
        _mediaArtwork == artwork) return;
    _mediaActive = true;
    _mediaUpdateSucceeded = true;
    _mediaPlaying = playing;
    _mediaPosition = position;
    _mediaArtwork = artwork;
    try {
      await _media.invokeMethod<void>('update', {
        'title': title,
        'playing': playing,
        'artwork': artwork,
        'position': positionMs ?? position,
        'duration': duration,
        'source': sourceLabel,
        'subtitle': subtitle,
        'speed': speed,
      }).timeout(const Duration(seconds: 3));
    } catch (error) {
      if (_mediaPlaying == playing &&
          _mediaPosition == position &&
          _mediaArtwork == artwork) {
        _mediaUpdateSucceeded = false;
      }
      debugPrint('Could not update Android speech controls: $error');
    }
  }

  Future<void> clearMedia() async {
    if (!_mediaActive) return;
    _mediaActive = false;
    try {
      await _media
          .invokeMethod<void>('stop')
          .timeout(const Duration(seconds: 3));
    } catch (error) {
      debugPrint('Could not dismiss Android speech controls: $error');
    }
  }

  Future<void> stop() async {
    _piperRevision++;
    _piperActive = false;
    final episode = _episodeSpeech;
    if (episode != null && !episode.isCompleted) episode.complete(false);
    _startupTimer?.cancel();
    try {
      await _piperProgress?.cancel();
      await _piperPlayer?.stop().timeout(const Duration(seconds: 3));
    } catch (error) {
      debugPrint('Could not stop Piper: $error');
    }
    try {
      await _tts.stop().timeout(const Duration(seconds: 3));
    } catch (error) {
      debugPrint('Could not stop Android speech: $error');
    }
  }

  Future<void> setSpeechRate(double rate) async {
    _rate = rate;
    // Browser speech uses 1.0 as normal. Mobile engines use 0.5.
    await _tts.setSpeechRate(kIsWeb ? rate : rate * 0.5);
  }

  Future<void> setPitch(double pitch) async {
    await _tts.setPitch(pitch);
  }

  Future<void> setVolume(double volume) async {
    _volume = volume.clamp(0.0, 1.0).toDouble();
    try {
      await _tts.setVolume(_volume);
    } catch (_) {}
    try {
      await _piperPlayer?.setVolume(_volume);
    } catch (_) {}
  }

  Map<String, String> _parseVoice(Map<dynamic, dynamic> item) => {
        'name': item['name']?.toString() ?? '',
        'locale': item['locale']?.toString() ?? '',
        'quality': item['quality']?.toString() ?? '',
        'latency': item['latency']?.toString() ?? '',
        'network_required': item['network_required']?.toString() ?? '',
        'features': item['features']?.toString() ?? '',
      };

  Future<Map<String, String>?> getDefaultVoice() async {
    if (!_android) return null;
    try {
      final dynamic raw =
          await _tts.getDefaultVoice.timeout(const Duration(seconds: 4));
      if (raw is Map && (raw['name']?.toString().isNotEmpty ?? false)) {
        return _parseVoice(raw);
      }
    } catch (e) {
      debugPrint('Error getting default TTS voice: $e');
    }
    return null;
  }

  Future<List<Map<String, String>>> getVoices() async {
    try {
      final dynamic raw =
          await _tts.getVoices.timeout(const Duration(seconds: 5));
      if (raw is List) {
        final result = <Map<String, String>>[];
        for (final item in raw) {
          if (item is Map) {
            result.add(_parseVoice(item));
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

  Future<void> clearVoice() async {
    try {
      await _tts.clearVoice().timeout(const Duration(seconds: 8));
    } catch (e) {
      debugPrint('Could not clear custom TTS voice: $e');
    }
  }

  Future<void> dispose() async {
    _piperRevision++;
    await _piperProgress?.cancel();
    await _piperPlayer?.dispose();
    narrationEngine.dispose();
    _startupTimer?.cancel();
    if (_isMobile) _media.setMethodCallHandler(null);
    await clearMedia();
    await _tts.stop();
  }
}
