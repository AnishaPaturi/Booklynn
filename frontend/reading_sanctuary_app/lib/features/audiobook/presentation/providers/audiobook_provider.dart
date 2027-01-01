import '../../../reading_activity/activity_store.dart';
import '../../../reading_activity/audiobook_activity_sampler.dart';
import 'package:reading_sanctuary_app/features/authentication/presentation/providers/auth_provider.dart';
import 'dart:io';
import '../../../../core/account_preferences.dart';
import '../../../../core/sync/providers/sync_providers.dart';
import 'dart:convert';
import '../../../home/presentation/providers/home_reading_progress_provider.dart';
import '../../services/audiobook_metadata_service.dart';
import '../../../../core/network/api_config.dart';
import '../../../../core/network/network_providers.dart';
import '../../../../shared/services/providers.dart';
import '../../../../shared/services/http_book_repository.dart';
import 'dart:async';
import '../../../reader/application/chapter_alignment.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../data/models/audio_chapter.dart';
import '../../data/models/audio_position.dart';
import '../../data/models/audio_track.dart';
import '../../data/repositories/audiobook_repository.dart';
import '../../data/services/audio_player_service.dart';
import '../../domain/enums/audio_playback_state.dart';
import '../../domain/services/audio_position_service.dart';
import '../../../reader/presentation/providers/reader_provider.dart';
import '../../../analytics/application/analytics_providers.dart';
import '../../../analytics/data/models/activity_session.dart';
import '../../../analytics/data/services/activity_tracking_service.dart';

final audiobookRepositoryProvider = Provider<AudiobookRepository>((ref) {
  final token = ref.watch(authTokenProvider);
  return HttpAudiobookRepository(
    tokenProvider: () => token,
  );
});

final audioPositionServiceProvider = Provider<AudioPositionService>((ref) {
  final repo = ref.watch(audiobookRepositoryProvider);
  final service = AudioPositionService(
    repository: repo,
    onSaved: () => ref.invalidate(homeReadingProgressProvider),
  );
  ref.onDispose(service.dispose);
  return service;
});

final audioPlayerServiceProvider = Provider<AudioPlayerService>((ref) {
  ref.watch(authNotifierProvider.select((state) => state.user?.id));
  final service = AudioPlayerService();
  ref.onDispose(service.dispose);
  return service;
});

class AudiobookState {
  final AudioTrack? currentTrack;
  final AudioPlaybackStatus status;
  final bool isPlaying;
  final bool isLoading;
  final Duration position;
  final Duration duration;
  final double playbackSpeed;
  final List<AudioChapter> chapters;
  final int currentChapterIndex;
  final bool isCompleted;
  final String? errorMessage;
  final Duration? sleepTimerRemaining;
  final bool sleepTimerEndOfChapter;

  const AudiobookState({
    this.currentTrack,
    this.status = AudioPlaybackStatus.idle,
    this.isPlaying = false,
    this.isLoading = false,
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.playbackSpeed = 1.0,
    this.chapters = const [],
    this.currentChapterIndex = 0,
    this.isCompleted = false,
    this.errorMessage,
    this.sleepTimerRemaining,
    this.sleepTimerEndOfChapter = false,
  });

  AudioChapter? get currentChapter =>
      (currentChapterIndex >= 0 && currentChapterIndex < chapters.length)
          ? chapters[currentChapterIndex]
          : null;

  AudiobookState copyWith({
    AudioTrack? currentTrack,
    AudioPlaybackStatus? status,
    bool? isPlaying,
    bool? isLoading,
    Duration? position,
    Duration? duration,
    double? playbackSpeed,
    List<AudioChapter>? chapters,
    int? currentChapterIndex,
    bool? isCompleted,
    String? errorMessage,
    bool clearError = false,
    Duration? sleepTimerRemaining,
    bool clearSleepTimer = false,
    bool? sleepTimerEndOfChapter,
  }) {
    return AudiobookState(
      currentTrack: currentTrack ?? this.currentTrack,
      status: status ?? this.status,
      isPlaying: isPlaying ?? this.isPlaying,
      isLoading: isLoading ?? this.isLoading,
      position: position ?? this.position,
      duration: duration ?? this.duration,
      playbackSpeed: playbackSpeed ?? this.playbackSpeed,
      chapters: chapters ?? this.chapters,
      currentChapterIndex: currentChapterIndex ?? this.currentChapterIndex,
      isCompleted: isCompleted ?? this.isCompleted,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      sleepTimerRemaining: clearSleepTimer
          ? null
          : (sleepTimerRemaining ?? this.sleepTimerRemaining),
      sleepTimerEndOfChapter:
          sleepTimerEndOfChapter ?? this.sleepTimerEndOfChapter,
    );
  }
}

class AudiobookNotifier extends StateNotifier<AudiobookState> {
  List<String?> _embeddedTitles = const [];
  int? _reportedChapter;

  final _activitySampler = AudiobookActivitySampler();
  final AudioPlayerService _playerService;
  final AudioPositionService _positionService;
  final Ref _ref;
  late final ActivityTrackingService _activityTracking;

  StreamSubscription? _posSub;
  StreamSubscription? _durSub;
  StreamSubscription? _statusSub;
  StreamSubscription? _speedSub;
  Timer? _sleepTimer;
  Timer? _sleepTicker;

  AudiobookNotifier({
    required AudioPlayerService playerService,
    required AudioPositionService positionService,
    required Ref ref,
  })  : _playerService = playerService,
        _positionService = positionService,
        _ref = ref,
        super(const AudiobookState()) {
    _activityTracking = _ref.read(activityTrackingServiceProvider);
  }

  void _initStreams() {
    if (_posSub != null) return;
    _posSub = _playerService.positionStream.listen((pos) {
      unawaited(_activitySampler
          .sample(
        store: _ref.read(readingActivityProvider),
        track: state.currentTrack,
        chapters: state.chapters,
        position: pos,
        speed: state.playbackSpeed,
        playing: state.isPlaying && !state.isLoading,
        now: DateTime.now(),
      )
          .catchError((Object error) {
        debugPrint(
            'Could not persist listening activity: ${error.runtimeType}');
      }));
      final chapter =
          state.chapters.lastIndexWhere((item) => pos >= item.start);
      state = state.copyWith(
          position: pos, currentChapterIndex: chapter >= 0 ? chapter : null);
      final track = state.currentTrack;
      if (track != null && state.isPlaying && !state.isLoading &&
          chapter >= 0 && chapter < _embeddedTitles.length && chapter != _reportedChapter) {
        _reportedChapter = chapter;
        final n = ChapterAlignment.number(_embeddedTitles[chapter]);
        if (n != null && ChapterAlignment.match(_embeddedTitles, n) == chapter) {
          unawaited(ChapterAlignment.record(track.bookId, 'audio', n));
        }
      }
      _checkSleepTimerEndOfChapter(pos);
      _maybeAutoSavePosition(pos);
      _ref.read(activityTrackingServiceProvider).updateProgress(
            currentLocation: 'ms=${pos.inMilliseconds}',
            playbackSpeed: state.playbackSpeed,
          );
    });

    _durSub = _playerService.durationStream.listen((dur) {
      if (dur != null) {
        state = state.copyWith(duration: dur);
      }
    });

    _speedSub = _playerService.speedStream.listen((spd) {
      state = state.copyWith(playbackSpeed: spd);
      _ref.read(activityTrackingServiceProvider).updateProgress(
            playbackSpeed: spd,
          );
    });

    _statusSub = _playerService.playbackStatusStream.listen((status) {
      final isPlaying = status == AudioPlaybackStatus.playing &&
          _playerService.player?.playing == true;
      final isLoading = status == AudioPlaybackStatus.loading;
      final isCompleted = status == AudioPlaybackStatus.completed;

      if (!isPlaying || isLoading) _activitySampler.reset();
      final wasPlaying = state.isPlaying;

      state = state.copyWith(
        status: status,
        isPlaying: isPlaying,
        isLoading: isLoading,
        isCompleted: isCompleted,
      );

      if (isPlaying && !wasPlaying) {
        unawaited(savePosition().catchError((Object error) {
          debugPrint('Could not save initial listening position: ${error.runtimeType}');
        }));
        _ref.invalidate(homeReadingProgressProvider);
        final bookId = state.currentTrack?.bookId;
        if (_ref.read(bookRepositoryProvider)
            case final HttpBookRepository repository
            when bookId != null && bookId.startsWith('local_')) {
          unawaited(repository.recordLocalReadingSession(bookId));
        }
        _ref.read(activityTrackingServiceProvider).startSession(
              activityType: ActivityType.AUDIOBOOK,
              bookId: state.currentTrack?.bookId,
              bookFileId: state.currentTrack?.fileId,
              startingLocation: 'ms=${state.position.inMilliseconds}',
              playbackSpeed: state.playbackSpeed,
            );
      } else if (!isPlaying && wasPlaying) {
        _ref.read(activityTrackingServiceProvider).closeSession();
      }
    });
  }

  Timer? _ticketRenewal;
  DateTime? _ticketExpires;
  bool _renewingTicket = false;

  Future<String> _requestPlaybackUrl(AudioTrack track) async {
    final path = '/books/${Uri.encodeComponent(track.bookId)}/files/${Uri.encodeComponent(track.fileId)}';
    final response = await _ref.read(apiClientProvider).post(
      '$path/playback-ticket', body: <String, dynamic>{},
    );
    final ticket = response is Map ? response['ticket'] : null;
    final expires = response is Map ? response['expiresAt'] : null;
    final expiry = expires is String ? DateTime.tryParse(expires) : null;
    if (ticket is! String || !RegExp(r'^[A-Za-z0-9_-]{43}$').hasMatch(ticket) ||
        expiry == null || !expiry.isAfter(DateTime.now())) {
      throw StateError('Could not authorize audiobook playback');
    }
    if (mounted && state.currentTrack?.fileId == track.fileId &&
        state.currentTrack?.bookId == track.bookId) {
      _ticketExpires = expiry;
    }
    return Uri.parse('${ApiConfig.baseUrl}$path/stream')
        .replace(queryParameters: {'ticket': ticket}).toString();
  }

  void _scheduleTicketRenewal() {
    _ticketRenewal?.cancel();
    final expires = _ticketExpires;
    if (!kIsWeb || expires == null) return;
    final delay = expires.difference(DateTime.now()) - const Duration(minutes: 5);
    _ticketRenewal = Timer(delay.isNegative ? Duration.zero : delay, () {
      if (mounted && state.isPlaying) unawaited(_renewPlaybackTicket());
    });
  }

  Future<void> _renewPlaybackTicket() async {
    final track = state.currentTrack;
    if (!kIsWeb || track == null || _renewingTicket || state.isLoading) return;
    _renewingTicket = true;
    try {
      final url = await _requestPlaybackUrl(track);
      if (!mounted || state.currentTrack != track) return;
      final position = state.position;
      final speed = state.playbackSpeed;
      final resume = state.isPlaying;
      await _playerService.pause();
      if (!mounted || state.currentTrack != track) return;
      _activitySampler.reset();
      await _playerService.loadAudio(audioUrl: url, headers: const <String, String>{},
          track: track, initialPosition: position, initialSpeed: speed);
      if (!mounted || state.currentTrack != track) return;
      _playerService.setChapters(state.chapters);
      _scheduleTicketRenewal();
      if (resume) await _playerService.play();
    } catch (_) {
      if (mounted && state.currentTrack == track) {
        state = state.copyWith(isLoading: false, isPlaying: false,
            status: AudioPlaybackStatus.error,
            errorMessage: 'Playback authorization expired. Reopen the audiobook to retry.');
      }
    } finally {
      _renewingTicket = false;
    }
  }

  Future<void> loadAudio({
    required AudioTrack track,
    bool autoPlay = false,
  }) async {
    final current = state.currentTrack;
    if (current?.fileId == track.fileId &&
        current?.bookId == track.bookId &&
        state.errorMessage == null &&
        (state.isLoading || _playerService.currentTrack != null)) {
      if (autoPlay && !state.isLoading && !state.isPlaying) await play();
      return;
    }
    _ticketRenewal?.cancel();
    _ticketExpires = null;
    try {
      if (current != null && !state.isLoading) {
        await _playerService.pause();
        await savePosition();
      }
      if (!mounted) return;
      state = state.copyWith(
          currentTrack: track,
          isLoading: true,
          isPlaying: false,
          clearError: true,
          position: Duration.zero,
          duration: Duration(milliseconds: track.durationMs),
          chapters: const [],
          currentChapterIndex: 0,
          isCompleted: false);
      final token = _ref.read(authTokenProvider);
      final isLocalReference = !kIsWeb &&
          (track.bookId.startsWith('local_') ||
              track.fileId.startsWith('/') ||
              track.fileId.startsWith('content://') ||
              track.fileId.startsWith('ios-folder://'));
      String? localPath;
      if (!kIsWeb) {
        final owner = _ref.read(authNotifierProvider).user?.id;
        final prefs = await AccountPreferences.forAccount(owner);
        if (isLocalReference) {
          final reference = await prefs.resolveMediaPath(track.fileId);
          if (reference.startsWith('content://') ||
              reference.startsWith('ios-folder://') ||
              await File(reference).exists()) {
            localPath = reference;
          }
        } else {
          try {
            final downloads = _ref.read(downloadManagerProvider);
            await downloads.init().timeout(const Duration(seconds: 2));
            localPath = downloads.getLocalFilePath(track.fileId);
          } catch (_) {
            // A slow/offline download index must not block cloud playback.
          }
        }
        if (!mounted ||
            _ref.read(authNotifierProvider).user?.id != owner ||
            state.currentTrack?.fileId != track.fileId ||
            state.currentTrack?.bookId != track.bookId) return;
        if (isLocalReference && localPath == null) {
          throw const FileSystemException(
              'The local audiobook file is missing. Relink the original file in Settings → Local Library Recovery.');
        }
      }
      final isLocal = localPath != null;
      final filePath = '/books/${Uri.encodeComponent(track.bookId)}/files/${Uri.encodeComponent(track.fileId)}';
      var audioUrl = localPath ?? '${ApiConfig.baseUrl}$filePath';
      final headers = <String, String>{
        if (!kIsWeb && !isLocal && token != null && token.isNotEmpty)
          'Authorization': 'Bearer $token',
      };
      if (kIsWeb && !isLocal) {
        audioUrl = await _requestPlaybackUrl(track);
        if (!mounted || state.currentTrack?.fileId != track.fileId ||
            state.currentTrack?.bookId != track.bookId) return;
      }
      // Position restoration and local metadata extraction are independent.
      final (saved, meta) = await (
        _positionService.getPosition(bookId: track.bookId, fileId: track.fileId),
        isLocal
            ? AudiobookMetadataService().readMetadata(localPath)
                .then<AudioMetadataResult?>((value) => value, onError: (Object _) => null)
                .timeout(const Duration(seconds: 8), onTimeout: () => null)
            : Future.value(null),
      ).wait;
      final titles = meta?.chapters.map((c) => c.title).toList() ?? const <String?>[];
      final target = titles.isEmpty ? null :
          await ChapterAlignment.target(track.bookId, 'audio');
      final index = target == null ? null : ChapterAlignment.match(titles, target);
      final ms = saved?.positionMs ?? 0;
      final previous = meta?.chapters.lastIndexWhere((c) => c.startMs <= ms);
      final initialPosition = Duration(milliseconds:
          index == null || previous == index ? ms : meta!.chapters[index].startMs);
      if (!mounted || state.currentTrack?.fileId != track.fileId) return;
      _embeddedTitles = titles;
      _reportedChapter = null;
      final speed = saved?.playbackSpeed ?? 1.0;
      final artwork = meta?.pictureBytes;
      final loaded = track.copyWith(
        fileName: meta?.album ?? meta?.title,
        author: meta?.albumArtist ?? meta?.artist,
        durationMs: meta?.durationMs,
        coverUrl: artwork == null
            ? null
            : 'data:${meta?.mimeType ?? 'image/jpeg'};base64,${base64Encode(artwork)}',
      );
      if (!mounted || state.currentTrack?.fileId != track.fileId) return;
      state = state.copyWith(currentTrack: loaded);
      await _playerService.initialize();
      if (!mounted || state.currentTrack?.fileId != track.fileId) return;
      _initStreams();
      await _playerService.loadAudio(
        audioUrl: audioUrl,
        headers: headers,
        track: loaded,
        initialPosition: initialPosition,
        initialSpeed: speed,
      );
      if (!mounted || state.currentTrack?.fileId != track.fileId) return;
      final duration = _playerService.player?.duration ??
          Duration(milliseconds: loaded.durationMs);
      final chapters = meta?.chapters ?? const [];
      // Embedded markers are available for imported local audio. Cloud
      // attachments currently expose a duration but not embedded chapter
      // markers, so represent the file as one navigable part rather than
      // showing an empty chapter sheet or inventing chapter boundaries.
      setChapters([
        if (chapters.isEmpty)
          AudioChapter(
            id: 'track:${track.id}',
            audiobookId: track.bookId,
            trackId: track.id,
            title: track.chapterTitle ?? track.title,
            start: Duration.zero,
            end: duration,
          )
        else
          for (var i = 0; i < chapters.length; i++)
            AudioChapter(
              id: '${track.id}:$i',
              audiobookId: track.bookId,
              trackId: track.id,
              title: chapters[i].title ?? 'Chapter ${i + 1}',
              start: Duration(milliseconds: chapters[i].startMs),
              end: Duration(
                  milliseconds: chapters[i].endMs ??
                      (i + 1 < chapters.length
                          ? chapters[i + 1].startMs
                          : duration.inMilliseconds)),
            ),
      ]);
      state = state.copyWith(
          isLoading: false,
          playbackSpeed: speed,
          duration: duration,
          position: _playerService.player?.position ?? initialPosition,
          currentChapterIndex: state.chapters.isEmpty
              ? 0
              : state.chapters
                  .lastIndexWhere((chapter) => initialPosition >= chapter.start)
                  .clamp(0, state.chapters.length - 1));
      _scheduleTicketRenewal();
      if (autoPlay) unawaited(play());
    } catch (e) {
      if (!mounted ||
          (state.currentTrack != null &&
              state.currentTrack?.fileId != track.fileId)) {
        return;
      }
      debugPrint('Error loading audiobook: ${e.runtimeType}');
      state = state.copyWith(
        isLoading: false,
        isPlaying: false,
        status: AudioPlaybackStatus.error,
        errorMessage: e is FileSystemException
            ? e.message
            : 'Failed to load audio. Please retry playback.',
      );
    }
  }

  Future<void> play() async {
    if (state.isLoading || state.errorMessage != null) return;
    try {
      if (kIsWeb && _ticketExpires != null &&
          _ticketExpires!.difference(DateTime.now()) < const Duration(minutes: 5)) {
        await _renewPlaybackTicket();
        if (!mounted || state.errorMessage != null) return;
      }
      await _playerService.play();
    } catch (error) {
      if (mounted) {
        state = state.copyWith(
            isPlaying: false, isLoading: false, status: AudioPlaybackStatus.error, errorMessage: 'Could not start playback: $error');
      }
    }
  }

  Future<void> pause() async {
    await _playerService.pause();
    await savePosition();
  }

  Future<void> togglePlayPause() async {
    if (_playerService.player?.playing == true) {
      await pause();
    } else {
      await play();
    }
  }

  Future<void> seek(Duration position) async {
    _activitySampler.reset();
    await _playerService.seek(position);
    await savePosition();
  }

  Future<void> skipForward() async {
    _activitySampler.reset();
    await _playerService.skipForward();
  }

  Future<void> skipBackward() async {
    _activitySampler.reset();
    await _playerService.skipBackward();
  }

  Future<void> setSpeed(double speed) async {
    await _playerService.setSpeed(speed);
    state = state.copyWith(playbackSpeed: speed);
    await savePosition();
  }

  Future<void> playChapter(int index) async {
    _activitySampler.reset();
    if (index < 0 || index >= state.chapters.length) return;
    await _playerService.playChapter(index);
    state = state.copyWith(
      currentChapterIndex: _playerService.currentChapterIndex,
      position: _playerService.player?.position ?? state.position,
    );
    await savePosition();
  }

  Future<void> playNextChapter() async {
    _activitySampler.reset();
    await _playerService.playNextChapter();
    state = state.copyWith(
      currentChapterIndex: _playerService.currentChapterIndex,
    );
  }

  Future<void> playPreviousChapter() async {
    _activitySampler.reset();
    await _playerService.playPreviousChapter();
    state = state.copyWith(
      currentChapterIndex: _playerService.currentChapterIndex,
    );
  }

  void setChapters(List<AudioChapter> chapters) {
    _playerService.setChapters(chapters);
    state = state.copyWith(
      chapters: chapters,
      currentChapterIndex: 0,
    );
  }

  void setSleepTimer(Duration? duration, {bool endOfChapter = false}) {
    _sleepTimer?.cancel();
    _sleepTicker?.cancel();

    if (duration == null && !endOfChapter) {
      state = state.copyWith(
        clearSleepTimer: true,
        sleepTimerEndOfChapter: false,
      );
      return;
    }

    if (endOfChapter) {
      state = state.copyWith(
        clearSleepTimer: true,
        sleepTimerEndOfChapter: true,
      );
      return;
    }

    state = state.copyWith(
      sleepTimerRemaining: duration,
      sleepTimerEndOfChapter: false,
    );

    var remaining = duration!;
    _sleepTicker = Timer.periodic(const Duration(seconds: 1), (timer) {
      remaining -= const Duration(seconds: 1);
      if (remaining <= Duration.zero) {
        timer.cancel();
        pause();
        state = state.copyWith(
          clearSleepTimer: true,
          sleepTimerEndOfChapter: false,
        );
      } else {
        state = state.copyWith(sleepTimerRemaining: remaining);
      }
    });
  }

  void _checkSleepTimerEndOfChapter(Duration currentPosition) {
    if (!state.sleepTimerEndOfChapter || state.chapters.isEmpty) return;

    final curChapter = state.currentChapter;
    if (curChapter != null && currentPosition >= curChapter.end) {
      pause();
      state = state.copyWith(
        clearSleepTimer: true,
        sleepTimerEndOfChapter: false,
      );
    }
  }

  DateTime _lastSaveTime = DateTime.now();
  void _maybeAutoSavePosition(Duration currentPosition) {
    final now = DateTime.now();
    if (now.difference(_lastSaveTime).inSeconds >= 10 && state.isPlaying) {
      _lastSaveTime = now;
      savePosition();
    }
  }

  Future<void> savePosition() async {
    final track = state.currentTrack;
    if (track == null) return;

    final pos = AudioPosition(
      positionMs: state.position.inMilliseconds,
      durationMs: state.duration.inMilliseconds,
      playbackSpeed: state.playbackSpeed,
      isCompleted: state.isCompleted,
      updatedAt: DateTime.now(),
    );

    if (track.bookId.startsWith('local_')) {
      await _positionService.saveImmediately(
        bookId: track.bookId,
        fileId: track.fileId,
        position: pos,
        isCompleted: state.isCompleted,
      );
      return;
    }
    _positionService.scheduleSave(
      bookId: track.bookId,
      fileId: track.fileId,
      position: pos,
      isCompleted: state.isCompleted,
    );
  }

  Future<void> stop() async {
    _ticketRenewal?.cancel();
    _sleepTimer?.cancel();
    _sleepTicker?.cancel();
    await savePosition();
    _ref.read(activityTrackingServiceProvider).closeSession();
    await _playerService.stop();
  }

  @override
  void dispose() {
    _ticketRenewal?.cancel();
    _posSub?.cancel();
    _durSub?.cancel();
    _statusSub?.cancel();
    _speedSub?.cancel();
    _sleepTimer?.cancel();
    _sleepTicker?.cancel();
    _activityTracking.closeSession();
    super.dispose();
  }
}

final audiobookProvider =
    StateNotifierProvider<AudiobookNotifier, AudiobookState>((ref) {
  final playerService = ref.watch(audioPlayerServiceProvider);
  final positionService = ref.watch(audioPositionServiceProvider);
  return AudiobookNotifier(
    playerService: playerService,
    positionService: positionService,
    ref: ref,
  );
});
