import 'audiobook_artwork_uri.dart';
import 'browser_audiobook_files.dart';
import 'dart:async';
import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import '../data/models/audio_track.dart';
import '../data/models/audio_chapter.dart';

class AudiobookPlayerHandler extends BaseAudioHandler with SeekHandler {
  final AudioPlayer _player;
  final AndroidLoudnessEnhancer? _loudness;
  List<AudioTrack> _tracks = [];
  List<AudioChapter> _chapters = const [];
  StreamSubscription<AudioInterruptionEvent>? _interruptions;
  StreamSubscription<void>? _noisy;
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
            handleInterruptions: false,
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
    _player.positionStream.listen((_) => _updateMediaItemForCurrentTrack());

    _player.currentIndexStream.listen((index) {
      if (index != null && index >= 0 && index < _tracks.length) {
        _currentTrackIndex = index;
        _updateMediaItemForCurrentTrack();
      }
    });

    _player.durationStream.listen((_) => _updateMediaItemForCurrentTrack());
  }

  Duration _trackDuration(int index) {
    final reported = index == _currentTrackIndex ? _player.duration : null;
    if (reported != null && reported > Duration.zero) return reported;
    return Duration(milliseconds: _tracks[index].durationMs);
  }

  Duration? get _bookDuration {
    if (_tracks.isEmpty) return null;
    var duration = Duration.zero;
    for (var index = 0; index < _tracks.length; index++) {
      final length = _trackDuration(index);
      if (length <= Duration.zero) return null;
      duration += length;
    }
    return duration;
  }

  Duration get _trackOffset {
    if (_bookDuration == null) return Duration.zero;
    var offset = Duration.zero;
    for (var index = 0; index < _currentTrackIndex; index++) {
      offset += _trackDuration(index);
    }
    return offset;
  }

  void _publishPlaybackState() {
    final playing = _player.playing;
    final controls = <MediaControl>[
      MediaControl.rewind,
      playing ? MediaControl.pause : MediaControl.play,
      MediaControl.fastForward,
    ];
    playbackState.add(playbackState.value.copyWith(
      controls: controls,
      systemActions: const {
        MediaAction.seek,
        MediaAction.seekForward,
        MediaAction.seekBackward,
      },
      androidCompactActionIndices: const [0, 1, 2],
      processingState: _mapProcessingState(_player.processingState),
      playing: playing,
      updatePosition: _trackOffset + _player.position,
      bufferedPosition: _trackOffset + _player.bufferedPosition,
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

      await _interruptions?.cancel();
      await _noisy?.cancel();
      _interruptions = session.interruptionEventStream.listen((event) {
        if (onInterruption != null) {
          onInterruption(event.begin, event.type);
        } else if (event.begin && _player.playing) {
          unawaited(pause());
        }
      });

      _noisy = session.becomingNoisyEventStream.listen((_) {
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
    await pause();
    _chapters = const [];
    _tracks = List.from(tracks);
    _currentTrackIndex =
        initialTrackIndex.clamp(0, tracks.isEmpty ? 0 : tracks.length - 1);

    if (tracks.isEmpty) {
      await _player.stop();
      _releaseBrowserUrls();
      queue.add(const <MediaItem>[]);
      mediaItem.add(null);
      throw StateError('This audiobook has no playable audio tracks.');
    }
    if (_browserUrls.isNotEmpty) {
      await _player.stop();
      _releaseBrowserUrls();
    }

    final audioSources = <AudioSource>[];
    final mediaItems = <MediaItem>[];
    final artwork = await audiobookArtworkUri(coverPath);
    for (var i = 0; i < tracks.length; i++) {
      final t = tracks[i];
      final tag = MediaItem(
        id: t.id,
        album: bookTitle,
        title: t.chapterTitle ?? t.fileName,
        artist: author,
        artUri: artwork,
      );
      mediaItems.add(tag);

      if (kIsWeb && t.filePath.startsWith(browserAudioPrefix)) {
        final url = await openBrowserAudio(t.filePath, filename: t.fileName);
        _browserUrls.add(url);
        audioSources.add(AudioSource.uri(url, tag: tag));
      } else if (t.filePath.startsWith('http://') ||
          t.filePath.startsWith('https://') ||
          kIsWeb) {
        audioSources.add(
            AudioSource.uri(Uri.parse(t.filePath), headers: headers, tag: tag));
      } else if (t.filePath.startsWith('content://')) {
        audioSources.add(AudioSource.uri(Uri.parse(t.filePath), tag: tag));
      } else {
        audioSources.add(AudioSource.file(t.filePath, tag: tag));
      }
    }

    queue.add(mediaItems);

    try {
      await _player.setAudioSources(
        audioSources,
        initialIndex: _currentTrackIndex,
        initialPosition: initialPosition,
      ).timeout(const Duration(seconds: 60));
    } on TimeoutException {
      await _player.stop();
      _releaseBrowserUrls();
      throw TimeoutException('Audio could not load within 60 seconds. Check your connection and retry.');
    }

    await _player.setSpeed(initialSpeed);

    _updateMediaItemForCurrentTrack();
  }

  void setChapters(List<AudioChapter> chapters) {
    _chapters = List.unmodifiable(chapters);
    _updateMediaItemForCurrentTrack();
  }

  void _updateMediaItemForCurrentTrack() {
    if (_currentTrackIndex >= 0 &&
        _currentTrackIndex < _tracks.length &&
        _currentTrackIndex < queue.value.length &&
        queue.value[_currentTrackIndex].id == _tracks[_currentTrackIndex].id) {
      final item = queue.value[_currentTrackIndex];
      final track = _tracks[_currentTrackIndex];
      final position = _player.position;
      final chapter = _chapters
          .where((chapter) =>
              (chapter.trackId == null || chapter.trackId == track.id) &&
              position >= chapter.start &&
              position < chapter.end)
          .firstOrNull;
      final title = chapter?.title ?? item.title;
      final bookDuration = _bookDuration;
      final trackDuration = _trackDuration(_currentTrackIndex);
      final duration = bookDuration ?? trackDuration;
      final chapterStart = chapter?.start ?? Duration.zero;
      final chapterEnd = chapter?.end ?? trackDuration;
      final chapterLength = chapterEnd - chapterStart;
      final chapterPercent = chapterLength > Duration.zero
          ? ((position - chapterStart).inMilliseconds *
                  100 /
                  chapterLength.inMilliseconds)
              .floor()
              .clamp(0, 100)
          : null;
      final bookPercent = bookDuration == null
          ? null
          : ((_trackOffset + position).inMilliseconds *
                  100 /
                  bookDuration.inMilliseconds)
              .floor()
              .clamp(0, 100);
      final subtitle = [
        if (bookPercent != null) '$bookPercent% of book',
        if (chapterPercent != null) '$chapterPercent% of chapter',
      ].join(' · ');
      final artist = subtitle.isEmpty ? item.artist : subtitle;
      final previous = mediaItem.value;
      if (previous?.id != item.id ||
          previous?.title != title ||
          previous?.duration != duration ||
          previous?.displaySubtitle != subtitle ||
          previous?.artUri != item.artUri) {
        mediaItem.add(item.copyWith(
          title: title,
          duration: duration,
          artist: artist,
          displayTitle: title,
          displaySubtitle: subtitle,
          extras: {
            'author': item.artist,
            'bookProgress': bookPercent,
            'chapterProgress': chapterPercent
          },
        ));
      }
    }
  }

  @override
  Future<void> play() => _player.play();

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> seek(Duration position) async {
    final duration = _bookDuration;
    if (duration == null) return seekWithinTrack(position);
    var remaining = position < Duration.zero
        ? Duration.zero
        : position > duration
            ? duration
            : position;
    for (var index = 0; index < _tracks.length; index++) {
      final length = _trackDuration(index);
      if (remaining < length || index == _tracks.length - 1) {
        await seekTrack(index, remaining);
        return;
      }
      remaining -= length;
    }
  }

  Future<void> seekWithinTrack(Duration position) =>
      seekTrack(_currentTrackIndex, position);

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
      await seekWithinTrack(duration);
    } else {
      await seekWithinTrack(target);
    }
  }

  @override
  Future<void> rewind() async {
    final target = _player.position - const Duration(seconds: 15);
    await seekWithinTrack(target < Duration.zero ? Duration.zero : target);
  }

  @override
  Future<void> setSpeed(double speed) => _player.setSpeed(speed);

  @override
  Future<void> stop() async {
    await _player.stop();
    await super.stop();
  }

  Future<void> dispose() async {
    await _interruptions?.cancel();
    await _noisy?.cancel();
    await _player.dispose();
    _releaseBrowserUrls();
  }
}
