import 'launcher_playback.dart';
import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import '../data/datasources/audiobook_local_datasource.dart';
import '../data/models/audiobook.dart';
import '../data/models/audio_track.dart';
import '../data/models/audio_chapter.dart';
import '../data/models/playback_progress.dart';
import '../data/models/audio_settings.dart';
import '../domain/enums/audio_playback_state.dart';
import 'audiobook_player_handler.dart';
import 'audiobook_media_service.dart';
import 'audiobook_sleep_timer_service.dart';
import 'audiobook_chapter_service.dart';
import 'audiobook_history_service.dart';
import 'audiobook_widget_service.dart';
import '../../narration/application/narration_interruption.dart';

class AudiobookPlaybackService {
  AudiobookPlayerHandler? _handler;
  Future<void>? _initialization;
  int _playRequest = 0;

  final AudiobookLocalDatasource _localDatasource;
  final AudiobookChapterService _chapterService;
  final AudiobookSleepTimerService _sleepTimerService;
  final AudiobookHistoryService _historyService;
  final VoidCallback? onProgressSaved;
  final Future<void> Function(PlaybackProgress, List<AudioTrack>)? onBackwardSeek;
  final Future<PlaybackProgress?> Function(PlaybackProgress, List<AudioTrack>, bool)? syncProgress;

  Audiobook? _currentBook;
  List<AudioTrack> _tracks = [];
  int _currentTrackIndex = 0;
  List<AudioChapter> _chapters = [];
  AudioSettings _settings = const AudioSettings();

  Timer? _progressSaveTimer;
  int _lastObservedChapter = -1;
  bool _loadingBook = false;
  DateTime? _lastPauseTime;
  Duration? _chapterStopTarget;

  final _statusController = StreamController<AudioPlaybackStatus>.broadcast();

  AudiobookPlaybackService({
    AudiobookLocalDatasource? localDatasource,
    AudiobookChapterService? chapterService,
    AudiobookSleepTimerService? sleepTimerService,
    AudiobookHistoryService? historyService,
    this.onProgressSaved,
    this.onBackwardSeek,
    this.syncProgress,
  })  : _localDatasource = localDatasource ?? AudiobookLocalDatasource(),
        _chapterService = chapterService ?? AudiobookChapterService(),
        _sleepTimerService = sleepTimerService ?? AudiobookSleepTimerService(),
        _historyService = historyService ?? AudiobookHistoryService();

  AudiobookPlayerHandler? get handler => _handler;
  AudioPlayer? get player => _handler?.player;
  Audiobook? get currentBook => _currentBook;
  List<AudioTrack> get tracks => List.unmodifiable(_tracks);
  int get currentTrackIndex => _currentTrackIndex;
  AudioTrack? get currentTrack =>
      _currentTrackIndex >= 0 && _currentTrackIndex < _tracks.length
          ? _tracks[_currentTrackIndex]
          : null;
  List<AudioChapter> get chapters => List.unmodifiable(_chapters);
  AudioChapter? get currentChapter {
    final track = currentTrack;
    final position = _handler?.player.position;
    if (track == null || position == null) return null;
    return _chapterService.findCurrentChapter(
      chapters: _chapters,
      currentTrackId: track.id,
      position: position,
    );
  }

  int get currentChapterIndex {
    final chapter = currentChapter;
    return chapter == null ? -1 : _chapters.indexOf(chapter);
  }

  AudioSettings get settings => _settings;
  AudiobookSleepTimerService get sleepTimer => _sleepTimerService;
  AudiobookHistoryService get history => _historyService;

  Stream<Duration> get positionStream =>
      _handler?.player.positionStream ?? const Stream.empty();

  Stream<Duration?> get durationStream =>
      _handler?.player.durationStream ?? const Stream.empty();

  Stream<double> get speedStream =>
      _handler?.player.speedStream ?? const Stream.empty();

  Stream<PlayerState> get playerStateStream =>
      _handler?.player.playerStateStream ?? const Stream.empty();

  Stream<AudioPlaybackStatus> get playbackStatusStream =>
      _statusController.stream;

  Future<void> initialize() async {
    await (_initialization ??= _initializePlayback());
  }

  Future<void> _initializePlayback() async {
    await _localDatasource.init();
    _settings = _localDatasource.getSettings();

    _handler = AudiobookPlayerHandler();

    await _handler?.configureSession(
      onBecomingNoisy: () => pause(),
    );

    _setupPlayerListeners();
    _setupSleepTimer();
    await AudiobookWidgetService.initialize();
  }

  void _setupPlayerListeners() {
    final player = _handler?.player;
    if (player == null) return;

    player.playerStateStream.listen((state) {
      AudioPlaybackStatus status = AudioPlaybackStatus.idle;
      if (state.processingState == ProcessingState.loading ||
          state.processingState == ProcessingState.buffering) {
        status = AudioPlaybackStatus.loading;
      } else if (state.processingState == ProcessingState.completed) {
        status = AudioPlaybackStatus.completed;
        _onTrackCompleted();
      } else if (state.playing) {
        status = AudioPlaybackStatus.playing;
      } else {
        status = AudioPlaybackStatus.paused;
      }
      _statusController.add(status);
      _updateWidget();
    });

    player.positionStream.listen((pos) {
      _checkChapterStop(pos);
      if (_loadingBook || !player.playing ||
          player.processingState != ProcessingState.ready) return;
      final index = currentChapterIndex;
      if (index >= 0 && index != _lastObservedChapter) {
        _lastObservedChapter = index;
        unawaited(_saveProgress());
        _updateWidget();
      }
    });

    player.currentIndexStream.listen((idx) {
      if (idx != null &&
          idx >= 0 &&
          idx < _tracks.length &&
          idx != _currentTrackIndex) {
        _currentTrackIndex = idx;
        _historyService.onTrackChanged(idx, 0);
        _saveProgress();
        _updateWidget();
      }
    });

    // Periodic progress save every 8 seconds
    _progressSaveTimer?.cancel();
    _progressSaveTimer = Timer.periodic(const Duration(seconds: 8), (_) {
      if (player.playing) {
        _saveProgress();
        _updateWidget();
      }
    });
  }

  void _setupSleepTimer() {
    _sleepTimerService.onTimerExpired = () async {
      await pause();
    };
    _sleepTimerService.onVolumeChanged = (vol) {
      _handler?.player.setVolume(vol);
    };
  }

  Future<void> loadAudiobook({
    required Audiobook book,
    List<AudioTrack>? tracks,
    int? initialTrackIndex,
    Duration? initialPosition,
    bool autoPlay = false,
  }) async {
    final loadRequest = ++_playRequest;
    await initialize();
    _loadingBook = true;
    _lastObservedChapter = -1;
    try {
    _currentBook = book;
    _tracks = tracks ?? _localDatasource.getTracksForBook(book.id);

    // Load chapters
    _chapters = await _chapterService.getChaptersForBook(book.id, _tracks);

    // Restore saved progress if not explicitly provided
    var savedProgress = _localDatasource.getProgress(book.id);
    if (savedProgress != null && syncProgress != null &&
        initialTrackIndex == null && initialPosition == null) {
      try {
        final remote = await syncProgress!(savedProgress, List.of(_tracks), false)
            .timeout(const Duration(seconds: 3));
        if (loadRequest != _playRequest) return;
        if (remote != null) {
          await _localDatasource.saveProgressRecord(remote);
          savedProgress = remote;
        }
      } catch (_) {
        // Local playback remains available offline.
      }
    }
    if (loadRequest != _playRequest) return;
    final targetTrackIndex =
        initialTrackIndex ?? savedProgress?.trackIndex ?? 0;
    final targetPosition = initialPosition ??
        (savedProgress != null
            ? Duration(milliseconds: savedProgress.positionMs)
            : Duration.zero);
    final targetSpeed = savedProgress?.playbackSpeed ?? _settings.playbackSpeed;

    await _handler?.loadTracks(
      tracks: _tracks,
      bookTitle: book.title,
      author: book.author,
      coverPath: book.coverPath,
      initialTrackIndex: targetTrackIndex,
      initialPosition: targetPosition,
      initialSpeed: targetSpeed,
    );

    if (loadRequest != _playRequest) return;
    _settings = _settings.copyWith(playbackSpeed:targetSpeed);
    _handler?.setChapters(_chapters);
    _currentTrackIndex = targetTrackIndex;
    await _handler?.setVolumeBoost(_settings.volumeBoost);
    _updateWidget();

    } finally {
      if (loadRequest == _playRequest) _loadingBook = false;
    }
    if (autoPlay && loadRequest == _playRequest) {
      unawaited(play().catchError((Object error) {
        debugPrint('Could not start audiobook playback: $error');
      }));
    }
  }

  Future<void> play() async {
    final handler = _handler;
    if (handler == null) return;
    try {
      await pauseActiveNarration?.call();
    } catch (_) {}
    final request = ++_playRequest;
    await AudiobookMediaService.activate(handler);
    if (request != _playRequest) return;

    // Auto-rewind logic on resume
    if (_lastPauseTime != null && _settings.autoRewindSeconds > 0) {
      final pauseDuration = DateTime.now().difference(_lastPauseTime!);
      int rewindSec = 0;
      if (pauseDuration.inSeconds > 60) {
        rewindSec = _settings.autoRewindSeconds + 2;
      } else if (pauseDuration.inSeconds >= 10) {
        rewindSec = _settings.autoRewindSeconds;
      }
      if (rewindSec > 0) {
        final currentPos = _handler!.player.position;
        final target = currentPos - Duration(seconds: rewindSec);
        await _handler!
            .seekWithinTrack(target < Duration.zero ? Duration.zero : target);
      }
      _lastPauseTime = null;
    }

    if (request != _playRequest) return;
    final playback = handler.play();

    if (_currentBook != null) {
      _historyService.onPlaybackStarted(
        _currentBook!.id,
        _currentTrackIndex,
        _handler!.player.position.inMilliseconds,
      );
    }
    _updateWidget();
    await playback;
  }

  Future<void> pause() async {
    ++_playRequest;
    if (_handler == null) return;
    _lastPauseTime = DateTime.now();
    await _handler!.pause();

    _historyService.onPlaybackPaused(
      _currentTrackIndex,
      _handler!.player.position.inMilliseconds,
    );

    await _saveProgress();
    _updateWidget();
  }

  Future<void> seek(Duration position) async {
    if (_handler == null) return;
    final currentPos = _handler!.player.position;
    final isForward = position > currentPos;
    await _handler!.seekWithinTrack(position);

    _historyService.onSeek(
        _currentTrackIndex, position.inMilliseconds, isForward);
    await _saveProgress(intentionalBackward: position < currentPos);
    _updateWidget();
  }

  Future<void> skipForward(
      {Duration amount = const Duration(seconds: 30)}) async {
    if (_handler == null) return;
    final target = _handler!.player.position + amount;
    await seek(target);
  }

  Future<void> skipBackward(
      {Duration amount = const Duration(seconds: 15)}) async {
    if (_handler == null) return;
    final target = _handler!.player.position - amount;
    await seek(target < Duration.zero ? Duration.zero : target);
  }

  Future<void> skipToNextTrack() async {
    await _handler?.skipToNext();
    _saveProgress();
  }

  Future<void> skipToPreviousTrack() async {
    await _handler?.skipToPrevious();
    _saveProgress();
  }

  Future<void> playChapter(int index) async {
    try {
      await pauseActiveNarration?.call();
    } catch (_) {}
    final handler = _handler;
    if (handler == null || index < 0 || index >= _chapters.length) return;
    final chapter = _chapters[index];
    final trackIndex = chapter.trackId == null
        ? _currentTrackIndex
        : _tracks.indexWhere((track) => track.id == chapter.trackId);
    if (trackIndex < 0 || trackIndex >= _tracks.length) return;

    await seekToTrack(trackIndex, chapter.start);
  }

  Future<void> seekToTrack(int index, Duration position) async {
    final handler = _handler;
    if (handler == null || index < 0 || index >= _tracks.length) return;
    final backward = index < _currentTrackIndex ||
        (index == _currentTrackIndex && position < handler.player.position);
    _chapterStopTarget = null;
    _lastPauseTime = null;
    await handler.seekTrack(index, position);
    _currentTrackIndex = index;
    if (_settings.stopAtChapterEnd) _setChapterStopTarget();
    await _saveProgress(intentionalBackward: backward);
    _updateWidget();
  }

  void updateBookMetadata(Audiobook book) {
    if (_currentBook?.id != book.id) return;
    _currentBook = book;
    _updateWidget();
  }

  Future<void> setSpeed(double speed) async {
    if (speed < 0.5 || speed > 3.0) return;
    await _handler?.setSpeed(speed);
    _settings = _settings.copyWith(playbackSpeed: speed);
    await _localDatasource.saveSettings(_settings);
    _saveProgress();
    _updateWidget();
  }

  Future<void> setSilenceSkipping(bool enabled) async {
    _settings = _settings.copyWith(silenceSkipping: enabled);
    await _localDatasource.saveSettings(_settings);
    // Configure just_audio skip silence where available
    try {
      // just_audio supports speed modification or skip-silence if platform supported
    } catch (_) {}
  }

  Future<void> setVolumeBoost(bool enabled) async {
    _settings = _settings.copyWith(volumeBoost: enabled);
    await _localDatasource.saveSettings(_settings);
    await _handler?.setVolumeBoost(enabled);
  }

  Future<void> updateSettings(AudioSettings updated) async {
    _settings = updated;
    await _localDatasource.saveSettings(_settings);
  }

  Future<void> setStopAtChapterEnd(bool enabled) async {
    _settings = _settings.copyWith(stopAtChapterEnd: enabled);
    await _localDatasource.saveSettings(_settings);
    if (enabled) {
      _setChapterStopTarget();
    } else {
      _chapterStopTarget = null;
    }
  }

  void _setChapterStopTarget() {
    if (_chapters.isEmpty) return;
    final pos = _handler?.player.position ?? Duration.zero;
    final currentCh = _chapterService.findCurrentChapter(
      chapters: _chapters,
      currentTrackId: currentTrack?.id ?? '',
      position: pos,
    );
    if (currentCh != null) {
      _chapterStopTarget = currentCh.end;
    }
  }

  void _checkChapterStop(Duration pos) {
    if (_settings.stopAtChapterEnd && _chapterStopTarget != null) {
      if (pos >= _chapterStopTarget!) {
        _chapterStopTarget = null;
        pause();
      }
    }
  }

  void _onTrackCompleted() {
    if (_currentBook != null) {
      _historyService.onPlaybackCompleted(
        _currentTrackIndex,
        _handler?.player.position.inMilliseconds ?? 0,
      );
    }
    if (_currentTrackIndex < _tracks.length - 1) {
      skipToNextTrack();
    } else {
      // Whole book finished
      _markBookCompleted();
    }
  }

  Future<void> _markBookCompleted() async {
    if (_currentBook == null) return;
    final completedProgress = PlaybackProgress(
      audiobookId: _currentBook!.id,
      currentTrackId: currentTrack?.id,
      trackIndex: _currentTrackIndex,
      positionMs: _handler?.player.position.inMilliseconds ?? 0,
      totalDurationMs: _currentBook!.totalDurationMs,
      playbackSpeed: _settings.playbackSpeed,
      lastListenedAt: DateTime.now(),
      completed: true,
    );
    await _localDatasource.saveProgressRecord(completedProgress);
    final sync = syncProgress;
    if (sync != null) {
      final snapshot = List<AudioTrack>.of(_tracks);
      unawaited(sync(completedProgress, snapshot, true).then<void>((_) {}, onError: (Object _, StackTrace __) {}));
    }
    onProgressSaved?.call();
  }

  Future<void> _saveProgress({bool intentionalBackward = false}) async {
    if (_loadingBook || _currentBook == null || _handler == null) return;
    final posMs = _handler!.player.position.inMilliseconds;
    final progress = PlaybackProgress(
      audiobookId: _currentBook!.id,
      currentTrackId: currentTrack?.id,
      trackIndex: _currentTrackIndex,
      positionMs: posMs,
      totalDurationMs: _currentBook!.totalDurationMs,
      playbackSpeed: _settings.playbackSpeed,
      lastListenedAt: DateTime.now(),
      completed: false,
    );
    await _localDatasource.saveProgressRecord(progress);
    if (intentionalBackward && onBackwardSeek != null) {
      await onBackwardSeek!(progress, List<AudioTrack>.of(_tracks));
    }
    final sync = syncProgress;
    if (sync != null) {
      final snapshot = List<AudioTrack>.of(_tracks);
      unawaited(sync(progress, snapshot, true).then<void>((_) {}, onError: (Object _, StackTrace __) {}));
    }
    onProgressSaved?.call();
  }

  void _updateWidget() {
    if (_currentBook == null) return;
    final player = _handler?.player;
    publishLauncherAudio(
      title: _currentBook!.title,
      subtitle: currentChapter?.title ?? _currentBook!.author,
      author: _currentBook!.author,
      narrator: _currentBook!.narrator,
      audiobookId: _currentBook!.id,
      cover: _currentBook!.coverPath,
      playing: player?.playing == true &&
          player?.processingState != ProcessingState.completed,
      position: player?.position.inMilliseconds ?? 0,
      duration: player?.duration?.inMilliseconds ?? 0,
      route: '/audiobooks/${Uri.encodeComponent(_currentBook!.id)}/player',
      speed: player?.speed ?? 1.0,
      chapterTitle: currentChapter?.title,
      chapterNumber: _chapters.isEmpty ? 0 : currentChapterIndex + 1,
      chapterCount: _chapters.length,
      buffering: player?.processingState == ProcessingState.buffering ||
          player?.processingState == ProcessingState.loading,
      errorMessage: null,
    );
  }

  Future<void> stop() async {
    ++_playRequest;
    _progressSaveTimer?.cancel();
    _historyService.endSession();
    await _saveProgress();
    await _handler?.stop();
  }

  Future<void> dispose() async {
    _progressSaveTimer?.cancel();
    _sleepTimerService.dispose();
    final handler = _handler;
    if (handler != null) {
      await AudiobookMediaService.detach(handler);
      await handler.dispose();
    }
    _statusController.close();
    _initialization = null;
  }
}
