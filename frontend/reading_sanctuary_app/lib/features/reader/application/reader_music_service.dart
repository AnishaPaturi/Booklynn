import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';

import '../../../../core/account_preferences.dart';
import '../../authentication/presentation/providers/auth_provider.dart';

class ReaderMusicTrack {
  final String id;
  final String title;
  final String subtitle;
  final bool isCustom;
  final String? filePath;
  final Uint8List? memoryBytes;

  const ReaderMusicTrack({
    required this.id,
    required this.title,
    required this.subtitle,
    this.isCustom = false,
    this.filePath,
    this.memoryBytes,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'subtitle': subtitle,
        'isCustom': isCustom,
        if (filePath != null) 'filePath': filePath,
      };

  factory ReaderMusicTrack.fromJson(Map<String, dynamic> json) =>
      ReaderMusicTrack(
        id: json['id']?.toString() ?? '',
        title: json['title']?.toString() ?? 'Custom Track',
        subtitle: json['subtitle']?.toString() ?? 'My Music',
        isCustom: json['isCustom'] == true,
        filePath: json['filePath']?.toString(),
      );
}

class ReaderMusicState {
  final ReaderMusicTrack? activeTrack;
  final List<ReaderMusicTrack> customTracks;
  final bool isPlaying;
  final bool isLoading;
  final bool loopEnabled;
  final double volume;
  final int? sleepMinutes;
  final DateTime? sleepEndsAt;
  final String? error;

  const ReaderMusicState({
    this.activeTrack,
    this.customTracks = const [],
    this.isPlaying = false,
    this.isLoading = false,
    this.loopEnabled = true,
    this.volume = 0.55,
    this.sleepMinutes,
    this.sleepEndsAt,
    this.error,
  });

  ReaderMusicState copyWith({
    ReaderMusicTrack? activeTrack,
    bool clearActiveTrack = false,
    List<ReaderMusicTrack>? customTracks,
    bool? isPlaying,
    bool? isLoading,
    bool? loopEnabled,
    double? volume,
    int? sleepMinutes,
    bool clearSleepTimer = false,
    DateTime? sleepEndsAt,
    String? error,
    bool clearError = false,
  }) {
    return ReaderMusicState(
      activeTrack: clearActiveTrack ? null : (activeTrack ?? this.activeTrack),
      customTracks: customTracks ?? this.customTracks,
      isPlaying: isPlaying ?? this.isPlaying,
      isLoading: isLoading ?? this.isLoading,
      loopEnabled: loopEnabled ?? this.loopEnabled,
      volume: (volume ?? this.volume).clamp(0.0, 1.0),
      sleepMinutes:
          clearSleepTimer ? null : (sleepMinutes ?? this.sleepMinutes),
      sleepEndsAt: clearSleepTimer ? null : (sleepEndsAt ?? this.sleepEndsAt),
      error: clearError ? null : (error ?? this.error),
    );
  }
}

abstract class ReaderAudioBackend {
  Future<void> setVolume(double volume);
  Future<void> setLoop(bool loop);
  Future<void> playFile(String path);
  Future<void> playWavBytes(Uint8List wavBytes, String trackId);
  Future<void> pause();
  Future<void> resume();
  Future<void> stop();
  Future<void> dispose();
}

class JustAudioReaderBackend implements ReaderAudioBackend {
  AudioPlayer? _player;
  final Map<String, String> _cachedWavPaths = {};

  AudioPlayer _ensurePlayer() => _player ??= AudioPlayer();

  @override
  Future<void> setVolume(double volume) async {
    await _ensurePlayer().setVolume(volume.clamp(0.0, 1.0));
  }

  @override
  Future<void> setLoop(bool loop) async {
    await _ensurePlayer().setLoopMode(loop ? LoopMode.one : LoopMode.off);
  }

  @override
  Future<void> playFile(String path) async {
    final player = _ensurePlayer();
    if (path.startsWith('http://') || path.startsWith('https://') || path.startsWith('data:')) {
      await player.setUrl(path);
    } else {
      await player.setFilePath(path);
    }
    unawaited(player.play());
  }

  @override
  Future<void> playWavBytes(Uint8List wavBytes, String trackId) async {
    final player = _ensurePlayer();
    if (kIsWeb) {
      final dataUri =
          'data:audio/wav;base64,${base64Encode(wavBytes)}';
      await player.setUrl(dataUri);
    } else {
      var filePath = _cachedWavPaths[trackId];
      if (filePath == null || !File(filePath).existsSync()) {
        final dir = await getTemporaryDirectory();
        final file = File('${dir.path}/booklynn_reader_music_$trackId.wav');
        await file.writeAsBytes(wavBytes, flush: true);
        filePath = file.path;
        _cachedWavPaths[trackId] = filePath;
      }
      await player.setFilePath(filePath);
    }
    unawaited(player.play());
  }

  @override
  Future<void> pause() async {
    await _player?.pause();
  }

  @override
  Future<void> resume() async {
    if (_player != null) {
      unawaited(_player!.play());
    }
  }

  @override
  Future<void> stop() async {
    await _player?.stop();
  }

  @override
  Future<void> dispose() async {
    await _player?.dispose();
    _player = null;
  }
}

class ReaderMusicSynth {
  static const List<ReaderMusicTrack> presets = [
    ReaderMusicTrack(
      id: 'lofi_keys',
      title: 'Midnight Lo-Fi Keys',
      subtitle: 'Warm electric piano chords',
    ),
    ReaderMusicTrack(
      id: 'acoustic_harp',
      title: 'Moonlit Harp',
      subtitle: 'Gentle fantasy arpeggios',
    ),
    ReaderMusicTrack(
      id: 'piano_rain',
      title: 'Rain & Soft Piano',
      subtitle: 'Cozy rainfall with sparse notes',
    ),
    ReaderMusicTrack(
      id: 'fireplace_strings',
      title: 'Hearth & Warm Strings',
      subtitle: 'Soft ember crackle + harmonic pad',
    ),
    ReaderMusicTrack(
      id: 'forest_chimes',
      title: 'Forest Breeze & Chimes',
      subtitle: 'Calm wind swell + bell tones',
    ),
    ReaderMusicTrack(
      id: 'cozy_cafe',
      title: 'Quiet Study Room',
      subtitle: 'Gentle warm room ambience',
    ),
  ];

  static final Map<String, Uint8List> _cache = {};

  static Uint8List buildPresetWav(String presetId) {
    return _cache.putIfAbsent(presetId, () => _synthesizeWav(presetId));
  }

  static Uint8List _synthesizeWav(String presetId) {
    const sampleRate = 22050;
    const durationSeconds = 8;
    const totalSamples = sampleRate * durationSeconds;
    final pcm = Int16List(totalSamples);
    final rng = math.Random(presetId.hashCode);
    var lpState = 0.0;

    // Chord frequencies (Hz) for gentle 8-second loop (4 chords * 2s each)
    final chords = switch (presetId) {
      'acoustic_harp' => const [
          [293.66, 369.99, 440.00, 587.33], // Dmaj
          [246.94, 293.66, 369.99, 493.88], // Bm
          [196.00, 246.94, 293.66, 392.00], // Gmaj
          [220.00, 277.18, 329.63, 440.00], // Amaj
        ],
      'forest_chimes' => const [
          [261.63, 392.00, 523.25, 659.25],
          [293.66, 440.00, 587.33, 783.99],
          [220.00, 329.63, 440.00, 659.25],
          [196.00, 293.66, 392.00, 587.33],
        ],
      _ => const [
          [174.61, 220.00, 261.63, 329.63], // Fmaj7
          [164.81, 196.00, 246.94, 293.66], // Em7
          [146.83, 174.61, 220.00, 261.63], // Dm7
          [130.81, 164.81, 196.00, 246.94], // Cmaj7
        ],
    };

    for (var i = 0; i < totalSamples; i++) {
      final t = i / sampleRate;
      final chordIdx = (t / 2.0).floor() % chords.length;
      final localT = t % 2.0;
      final chord = chords[chordIdx];

      // Smooth fade at chord & loop boundaries to avoid clicks
      final chordEnv = math.sin((localT / 2.0) * math.pi).clamp(0.0, 1.0);
      final loopFade = t < 0.04
          ? t / 0.04
          : (t > durationSeconds - 0.04
              ? (durationSeconds - t) / 0.04
              : 1.0);

      double signal = 0.0;
      final white = rng.nextDouble() * 2.0 - 1.0;

      if (presetId == 'lofi_keys') {
        for (var n = 0; n < chord.length; n++) {
          final f = chord[n];
          signal += math.sin(2 * math.pi * f * t) * 0.16 +
              math.sin(2 * math.pi * f * 2 * t) * 0.03;
        }
        signal *= (0.45 + 0.55 * math.exp(-localT * 1.1)) * chordEnv;
        lpState = (lpState + 0.03 * white) / 1.03;
        signal += lpState * 0.05; // soft vinyl warmth
      } else if (presetId == 'acoustic_harp') {
        for (var n = 0; n < chord.length; n++) {
          final noteStart = n * 0.35;
          if (localT >= noteStart) {
            final nt = localT - noteStart;
            final env = math.exp(-nt * 2.4);
            signal += math.sin(2 * math.pi * chord[n] * t) * 0.24 * env;
          }
        }
      } else if (presetId == 'piano_rain') {
        lpState = (lpState + 0.07 * white) / 1.07;
        signal = lpState * 0.38 + white * 0.025;
        final noteIdx = (t * 1.0).floor() % chord.length;
        final nt = t % 1.0;
        final pianoEnv = math.exp(-nt * 2.1);
        signal += math.sin(2 * math.pi * chord[noteIdx] * t) * 0.18 * pianoEnv;
      } else if (presetId == 'fireplace_strings') {
        lpState = (lpState + 0.035 * white) / 1.035;
        final crackle = rng.nextDouble() < 0.002 ? white * 0.35 : 0.0;
        final pad = (math.sin(2 * math.pi * chord[0] * t) * 0.14 +
                math.sin(2 * math.pi * chord[2] * t) * 0.10) *
            chordEnv;
        signal = lpState * 0.32 + crackle + pad;
      } else if (presetId == 'forest_chimes') {
        final breeze = 0.55 + 0.45 * math.sin(2 * math.pi * 0.25 * t);
        lpState = (lpState + 0.04 * white) / 1.04;
        signal = lpState * 0.28 * breeze;
        if (localT < 1.2) {
          final bellEnv = math.exp(-localT * 3.0);
          signal += math.sin(2 * math.pi * chord[3] * t) * 0.13 * bellEnv;
        }
      } else {
        // cozy_cafe
        lpState = (lpState + 0.045 * white) / 1.045;
        final pad = math.sin(2 * math.pi * chord[1] * t) * 0.06 * chordEnv;
        signal = lpState * 0.25 + pad;
      }

      final clamped = (signal * loopFade).clamp(-0.92, 0.92);
      pcm[i] = (clamped * 32767).round();
    }

    return _encodeWav(pcm, sampleRate);
  }

  static Uint8List _encodeWav(Int16List samples, int sampleRate) {
    final dataSize = samples.length * 2;
    final header = ByteData(44);
    // RIFF header
    header.setUint8(0, 0x52); // R
    header.setUint8(1, 0x49); // I
    header.setUint8(2, 0x46); // F
    header.setUint8(3, 0x46); // F
    header.setUint32(4, 36 + dataSize, Endian.little);
    header.setUint8(8, 0x57); // W
    header.setUint8(9, 0x41); // A
    header.setUint8(10, 0x56); // V
    header.setUint8(11, 0x45); // E
    // fmt chunk
    header.setUint8(12, 0x66); // f
    header.setUint8(13, 0x6D); // m
    header.setUint8(14, 0x74); // t
    header.setUint8(15, 0x20); // ' '
    header.setUint32(16, 16, Endian.little);
    header.setUint16(20, 1, Endian.little); // PCM
    header.setUint16(22, 1, Endian.little); // mono
    header.setUint32(24, sampleRate, Endian.little);
    header.setUint32(28, sampleRate * 2, Endian.little);
    header.setUint16(32, 2, Endian.little);
    header.setUint16(34, 16, Endian.little);
    // data chunk
    header.setUint8(36, 0x64); // d
    header.setUint8(37, 0x61); // a
    header.setUint8(38, 0x74); // t
    header.setUint8(39, 0x61); // a
    header.setUint32(40, dataSize, Endian.little);

    final bytes = Uint8List(44 + dataSize);
    bytes.setRange(0, 44, header.buffer.asUint8List());
    bytes.setRange(44, 44 + dataSize, samples.buffer.asUint8List());
    return bytes;
  }
}

class ReaderMusicNotifier extends StateNotifier<ReaderMusicState> {
  static const _customTracksKey = 'booklynn_reader_custom_music_v1';
  static const _prefsKey = 'booklynn_reader_music_prefs_v1';

  final ReaderAudioBackend _backend;
  final Future<AccountPreferences> Function() _prefsFactory;
  Timer? _sleepTimer;

  ReaderMusicNotifier({
    ReaderAudioBackend? backend,
    Future<AccountPreferences> Function()? prefsFactory,
  })  : _backend = backend ?? JustAudioReaderBackend(),
        _prefsFactory = prefsFactory ?? AccountPreferences.getInstance,
        super(const ReaderMusicState()) {
    _loadSaved();
  }

  Future<void> _loadSaved() async {
    try {
      final prefs = await _prefsFactory();
      final customRaw = prefs.getString(_customTracksKey);
      var custom = <ReaderMusicTrack>[];
      if (customRaw != null && customRaw.isNotEmpty) {
        final decoded = jsonDecode(customRaw);
        if (decoded is List) {
          custom = decoded
              .whereType<Map<String, dynamic>>()
              .map(ReaderMusicTrack.fromJson)
              .where((t) => t.id.isNotEmpty)
              .toList();
        }
      }
      double vol = state.volume;
      bool loop = state.loopEnabled;
      final prefRaw = prefs.getString(_prefsKey);
      if (prefRaw != null && prefRaw.isNotEmpty) {
        final p = jsonDecode(prefRaw);
        if (p is Map) {
          vol = (p['volume'] as num?)?.toDouble() ?? vol;
          loop = p['loopEnabled'] != false;
        }
      }
      if (!mounted) return;
      state = state.copyWith(
        customTracks: custom,
        volume: vol,
        loopEnabled: loop,
      );
    } catch (_) {}
  }

  Future<void> _savePrefs() async {
    try {
      final prefs = await _prefsFactory();
      await prefs.setString(
        _customTracksKey,
        jsonEncode(state.customTracks.map((t) => t.toJson()).toList()),
      );
      await prefs.setString(
        _prefsKey,
        jsonEncode({'volume': state.volume, 'loopEnabled': state.loopEnabled}),
      );
    } catch (_) {}
  }

  Future<void> playTrack(ReaderMusicTrack track) async {
    state = state.copyWith(
      activeTrack: track,
      isLoading: true,
      clearError: true,
    );
    try {
      await _backend.setVolume(state.volume);
      await _backend.setLoop(state.loopEnabled);
      if (track.isCustom) {
        if (track.filePath != null && track.filePath!.isNotEmpty) {
          await _backend.playFile(track.filePath!);
        } else if (track.memoryBytes != null) {
          await _backend.playWavBytes(track.memoryBytes!, track.id);
        } else {
          throw StateError('Selected music file is no longer accessible.');
        }
      } else {
        final wavBytes = ReaderMusicSynth.buildPresetWav(track.id);
        await _backend.playWavBytes(wavBytes, track.id);
      }
      if (!mounted) return;
      state = state.copyWith(isPlaying: true, isLoading: false);
    } catch (e) {
      if (!mounted) return;
      state = state.copyWith(
        isPlaying: false,
        isLoading: false,
        error: 'Could not play "${track.title}": $e',
      );
    }
  }

  Future<void> togglePlayPause() async {
    final track = state.activeTrack;
    if (track == null) {
      await playTrack(ReaderMusicSynth.presets.first);
      return;
    }
    if (state.isPlaying) {
      await _backend.pause();
      if (mounted) state = state.copyWith(isPlaying: false);
    } else {
      await _backend.resume();
      if (mounted) state = state.copyWith(isPlaying: true);
    }
  }

  Future<void> stop() async {
    _sleepTimer?.cancel();
    _sleepTimer = null;
    await _backend.stop();
    if (!mounted) return;
    state = state.copyWith(
      isPlaying: false,
      isLoading: false,
      clearSleepTimer: true,
    );
  }

  Future<void> setVolume(double volume) async {
    final clamped = volume.clamp(0.0, 1.0);
    state = state.copyWith(volume: clamped);
    await _backend.setVolume(clamped);
    unawaited(_savePrefs());
  }

  Future<void> toggleLoop() async {
    final next = !state.loopEnabled;
    state = state.copyWith(loopEnabled: next);
    await _backend.setLoop(next);
    unawaited(_savePrefs());
  }

  void setSleepTimer(int? minutes) {
    _sleepTimer?.cancel();
    _sleepTimer = null;
    if (minutes == null || minutes <= 0) {
      state = state.copyWith(clearSleepTimer: true);
      return;
    }
    final endsAt = DateTime.now().add(Duration(minutes: minutes));
    state = state.copyWith(sleepMinutes: minutes, sleepEndsAt: endsAt);
    _sleepTimer = Timer(Duration(minutes: minutes), () {
      unawaited(stop());
    });
  }

  Future<ReaderMusicTrack?> pickAndAddCustomTrack() async {
    try {
      final picked = await FilePicker.platform.pickFiles(
        type: FileType.audio,
        withData: kIsWeb,
      );
      if (picked == null || picked.files.isEmpty) return null;
      final file = picked.files.single;
      final cleanTitle = file.name.replaceFirst(RegExp(r'\.[^.]+$'), '');
      String? resolvedPath = kIsWeb ? null : file.path;

      if (kIsWeb && file.bytes != null) {
        final ext = (file.extension ?? 'mp3').toLowerCase();
        final mime = switch (ext) {
          'wav' => 'audio/wav',
          'm4a' => 'audio/mp4',
          'ogg' => 'audio/ogg',
          'flac' => 'audio/flac',
          _ => 'audio/mpeg',
        };
        resolvedPath = 'data:$mime;base64,${base64Encode(file.bytes!)}';
      }

      if (resolvedPath == null || resolvedPath.isEmpty) {
        if (mounted) {
          state = state.copyWith(
            error: 'Could not read the selected audio file.',
          );
        }
        return null;
      }

      final track = ReaderMusicTrack(
        id: 'custom_${DateTime.now().millisecondsSinceEpoch}',
        title: cleanTitle.isEmpty ? 'My Track' : cleanTitle,
        subtitle: 'Custom Audio (${file.extension?.toUpperCase() ?? 'AUDIO'})',
        isCustom: true,
        filePath: resolvedPath,
      );

      if (!mounted) return null;
      final nextCustom = [track, ...state.customTracks];
      state = state.copyWith(customTracks: nextCustom, clearError: true);
      if (!kIsWeb) {
        unawaited(_savePrefs());
      }
      await playTrack(track);
      return track;
    } catch (e) {
      if (mounted) {
        state = state.copyWith(error: 'Could not pick audio file: $e');
      }
      return null;
    }
  }

  Future<void> removeCustomTrack(String id) async {
    final next = state.customTracks.where((t) => t.id != id).toList();
    final wasActive = state.activeTrack?.id == id;
    state = state.copyWith(
      customTracks: next,
      clearActiveTrack: wasActive,
    );
    if (wasActive) {
      await stop();
    }
    unawaited(_savePrefs());
  }

  @override
  void dispose() {
    _sleepTimer?.cancel();
    unawaited(_backend.dispose());
    super.dispose();
  }
}

final readerMusicProvider =
    StateNotifierProvider<ReaderMusicNotifier, ReaderMusicState>((ref) {
  final owner =
      ref.watch(authNotifierProvider.select((state) => state.user?.id));
  return ReaderMusicNotifier(
    prefsFactory: () => AccountPreferences.forAccount(owner),
  );
});
