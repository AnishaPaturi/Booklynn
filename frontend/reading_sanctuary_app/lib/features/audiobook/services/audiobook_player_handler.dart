import 'browser_audiobook_files.dart';
import 'dart:async';
import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import '../data/models/audio_track.dart';

class AudiobookPlayerHandler extends BaseAudioHandler with SeekHandler {
  final AudioPlayer _player;
  final AndroidLoudnessEnhancer? _loudness;
  List<AudioTrack> _tracks = [];
  int _currentTrackIndex = 0;

  factory AudiobookPlayerHandler({AudioPlayer? player}) {
    final loudness = player == null &&
            !kIsWeb &&
            defaultTargetPlatform == TargetPlatform.android
        ? AndroidLoudnessEnhancer()
        : null;
    return AudiobookPlayerHandler._(
      player ??
          AudioPlayer(
            audioPipeline: AudioPipeline(
              androidAudioEffects: [if (loudness != null) loudness],
            ),
          ),
      loudness,
    );
  }

  AudiobookPlayerHandler._(this._player, this._loudness) {
    _initStreams();
  }

  Future<void> setVolumeBoost(bool enabled) async {
    final loudness = _loudness;
    if (loudness == null) return;
    if (enabled) await loudness.setTargetGain(3);
    await loudness.setEnabled(enabled);
  }

  AudioPlayer get player => _player;
  List<AudioTrack> get tracks => List.unmodifiable(_tracks);
  int get currentTrackIndex => _currentTrackIndex;

  void _initStreams() {
    _player.playbackEventStream.listen((_) => _publishPlaybackState());
    _player.playingStream.listen((_) => _publishPlaybackState());

    _player.currentIndexStream.listen((index) {
      if (index != null && index >= 0 && index < _tracks.length) {
        _currentTrackIndex = index;
        _updateMediaItemForCurrentTrack();
      }
    });

    _player.durationStream.listen((duration) {
      final item = mediaItem.value;
      if (item != null && duration != null) {
        mediaItem.add(item.copyWith(duration: duration));
      }
    });
  }

  void _publishPlaybackState() {
    final playing = _player.playing;
    final hasNext = _player.hasNext || _currentTrackIndex < _tracks.length - 1;
    final hasPrev = _player.hasPrevious || _currentTrackIndex > 0;

    final controls = <MediaControl>[
      MediaControl.rewind,
      if (hasPrev) MediaControl.skipToPrevious,
      playing ? MediaControl.pause : MediaControl.play,
      if (hasNext) MediaControl.skipToNext,
      MediaControl.fastForward,
    ];
    playbackState.add(playbackState.value.copyWith(
      controls: controls,
      systemActions: const {
        MediaAction.seek,
        MediaAction.seekForward,
        MediaAction.seekBackward,
        MediaAction.skipToNext,
        MediaAction.skipToPrevious,
      },
      androidCompactActionIndices: [0, hasPrev ? 2 : 1, controls.length - 1],
      processingState: _mapProcessingState(_player.processingState),
      playing: playing,
      updatePosition: _player.position,
      bufferedPosition: _player.bufferedPosition,
      speed: _player.speed,
      queueIndex: _player.currentIndex ?? _currentTrackIndex,
    ));
  }

  AudioProcessingState _mapProcessingState(ProcessingState state) {
    switch (state) {
      case ProcessingState.idle:
        return AudioProcessingState.idle;
      case ProcessingState.loading:
        return AudioProcessingState.loading;
      case ProcessingState.buffering:
        return AudioProcessingState.buffering;
      case ProcessingState.ready:
        return AudioProcessingState.ready;
      case ProcessingState.completed:
        return AudioProcessingState.completed;
    }
  }

  Future<void> configureSession({
    VoidCallback? onBecomingNoisy,
    void Function(bool begin, AudioInterruptionType type)? onInterruption,
  }) async {
    try {
      final session = await AudioSession.instance;
      await session.configure(const AudioSessionConfiguration.speech());

      session.interruptionEventStream.listen((event) {
        if (onInterruption != null) {
          onInterruption(event.begin, event.type);
        } else {
          if (event.begin) {
            switch (event.type) {
              case AudioInterruptionType.duck:
                _player.setVolume(0.5);
                break;
              case AudioInterruptionType.pause:
              case AudioInterruptionType.unknown:
                pause();
                break;
            }
          } else {
            switch (event.type) {
              case AudioInterruptionType.duck:
                _player.setVolume(1.0);
                break;
              case AudioInterruptionType.pause:
                play();
                break;
              case AudioInterruptionType.unknown:
                break;
            }
          }
        }
      });

      session.becomingNoisyEventStream.listen((_) {
        if (onBecomingNoisy != null) {
          onBecomingNoisy();
        } else {
          pause();
        }
      });
    } catch (e) {
      debugPrint('AudioSession configuration notice: $e');
    }
  }

  final Set<Uri> _browserUrls = {};

  void _releaseBrowserUrls() {
    for (final url in _browserUrls) {
      releaseBrowserAudio(url);
    }
    _browserUrls.clear();
  }

  Future<void> loadTracks({
    required List<AudioTrack> tracks,
    required String bookTitle,
    required String author,
    String? coverPath,
    int initialTrackIndex = 0,
    Duration initialPosition = Duration.zero,
    double initialSpeed = 1.0,
    Map<String, String>? headers,
  }) async {
    _tracks = List.from(tracks);
    _currentTrackIndex =
        initialTrackIndex.clamp(0, tracks.isEmpty ? 0 : tracks.length - 1);

    if (tracks.isEmpty) return;
    if (_browserUrls.isNotEmpty) {
      await _player.stop();
      _releaseBrowserUrls();
    }

    final audioSources = <AudioSource>[];
    final mediaItems = <MediaItem>[];
    for (var i = 0; i < tracks.length; i++) {
      final t = tracks[i];
      final tag = MediaItem(
        id: t.id,
        album: bookTitle,
        title: t.chapterTitle ?? t.fileName,
        artist: author,
        artUri: coverPath != null
            ? (coverPath.startsWith('http')
                ? Uri.tryParse(coverPath)
                : (kIsWeb ? null : Uri.file(coverPath)))
            : null,
      );
      mediaItems.add(tag);

      if (kIsWeb && t.filePath.startsWith(browserAudioPrefix)) {
        final url = await openBrowserAudio(t.filePath);
        _browserUrls.add(url);
        audioSources.add(AudioSource.uri(url, tag: tag));
      } else if (t.filePath.startsWith('http://') ||
          t.filePath.startsWith('https://') ||
          kIsWeb) {
        audioSources.add(
            AudioSource.uri(Uri.parse(t.filePath), headers: headers, tag: tag));
      } else {
        audioSources.add(AudioSource.file(t.filePath, tag: tag));
      }
    }

    queue.add(mediaItems);

    await _player.setAudioSources(
      audioSources,
      initialIndex: _currentTrackIndex,
      initialPosition: initialPosition,
    );

    if (initialSpeed != 1.0) {
      await _player.setSpeed(initialSpeed);
    }

    _updateMediaItemForCurrentTrack();
  }

  void _updateMediaItemForCurrentTrack() {
    if (_currentTrackIndex >= 0 &&
        _currentTrackIndex < _tracks.length &&
        _currentTrackIndex < queue.value.length &&
        queue.value[_currentTrackIndex].id == _tracks[_currentTrackIndex].id) {
      final item = queue.value[_currentTrackIndex];
      final track = _tracks[_currentTrackIndex];
      mediaItem.add(item.copyWith(
        duration: track.durationMs > 0
            ? Duration(milliseconds: track.durationMs)
            : _player.duration,
      ));
    }
  }

  @override
  Future<void> play() => _player.play();

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  @override
  Future<void> skipToNext() async {
    if (_player.hasNext) {
      await _player.seekToNext();
    } else if (_currentTrackIndex < _tracks.length - 1) {
      await skipToQueueItem(_currentTrackIndex + 1);
    }
  }

  @override
  Future<void> skipToPrevious() async {
    if (_player.hasPrevious) {
      await _player.seekToPrevious();
    } else if (_currentTrackIndex > 0) {
      await skipToQueueItem(_currentTrackIndex - 1);
    }
  }

  @override
  Future<void> skipToQueueItem(int index) => seekTrack(index, Duration.zero);

  Future<void> seekTrack(int index, Duration position) async {
    if (index < 0 || index >= _tracks.length) return;
    await _player.seek(position, index: index);
    _currentTrackIndex = index;
    _updateMediaItemForCurrentTrack();
  }

  @override
  Future<void> fastForward() async {
    final target = _player.position + const Duration(seconds: 30);
    final duration = _player.duration;
    if (duration != null && target > duration) {
      await seek(duration);
    } else {
      await seek(target);
    }
  }

  @override
  Future<void> rewind() async {
    final target = _player.position - const Duration(seconds: 15);
    await seek(target < Duration.zero ? Duration.zero : target);
  }

  @override
  Future<void> setSpeed(double speed) => _player.setSpeed(speed);

  @override
  Future<void> stop() async {
    await _player.stop();
    await super.stop();
  }

  Future<void> dispose() async {
    await _player.dispose();
    _releaseBrowserUrls();
  }
}
