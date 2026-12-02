import 'package:audio_service/audio_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:reading_sanctuary_app/features/audiobook/data/models/audio_chapter.dart';
import 'package:reading_sanctuary_app/features/audiobook/data/models/audio_track.dart';
import 'package:reading_sanctuary_app/features/audiobook/services/audiobook_player_handler.dart';

class _Player extends Fake implements AudioPlayer {
  int playCalls = 0;
  bool running = true;
  Duration currentPosition = Duration.zero;

  @override
  bool get playing => running;
  @override
  Duration get position => currentPosition;
  @override
  Duration? get duration => const Duration(minutes: 2);
  @override
  Stream<PlaybackEvent> get playbackEventStream => const Stream.empty();
  @override
  Stream<bool> get playingStream => const Stream.empty();
  @override
  Stream<int?> get currentIndexStream => const Stream.empty();
  @override
  Stream<Duration?> get durationStream => const Stream.empty();
  @override
  Stream<Duration> get positionStream => const Stream.empty();

  @override
  Future<void> pause() async => running = false;
  @override
  Future<void> play() async {
    playCalls++;
    running = true;
  }

  @override
  Future<Duration?> setAudioSources(
    List<AudioSource> audioSources, {
    bool preload = true,
    int? initialIndex,
    Duration? initialPosition,
    ShuffleOrder? shuffleOrder,
  }) async {
    currentPosition = initialPosition ?? Duration.zero;
    return duration;
  }

  @override
  Future<void> setSpeed(double speed) async {}
  @override
  Future<void> seek(Duration? position, {int? index}) async =>
      currentPosition = position ?? Duration.zero;
  @override
  Future<void> dispose() async {}
}

void main() {
  test(
      'loading a different book pauses playback and chapter labels follow seeks',
      () async {
    final player = _Player();
    final handler = AudiobookPlayerHandler(player: player);
    addTearDown(handler.dispose);

    await handler.loadTracks(
      tracks: const [
        AudioTrack(id: 'track', filePath: '/book.m4b', format: 'M4B'),
      ],
      bookTitle: 'Test audiobook',
      author: 'Test author',
    );
    handler.setChapters(const [
      AudioChapter(
        id: 'one',
        trackId: 'track',
        title: 'First chapter',
        start: Duration.zero,
        end: Duration(minutes: 1),
      ),
      AudioChapter(
        id: 'two',
        trackId: 'track',
        title: 'Second chapter',
        start: Duration(minutes: 1),
        end: Duration(minutes: 2),
      ),
    ]);
    expect(player.playing, isFalse);
    expect(handler.mediaItem.value, isA<MediaItem>());
    expect(handler.mediaItem.value?.title, 'First chapter');

    await handler.seekTrack(0, const Duration(seconds: 72));
    expect(handler.mediaItem.value?.title, 'Second chapter');
    expect(player.playCalls, 0);

    await handler.play();
    expect(player.playCalls, 1);
  });
  test('media scrubber seeks on the complete book and reports chapter progress',
      () async {
    final player = _Player();
    final handler = AudiobookPlayerHandler(player: player);
    addTearDown(handler.dispose);
    await handler.loadTracks(
      tracks: const [
        AudioTrack(
            id: 'first',
            filePath: '/first.mp3',
            format: 'MP3',
            durationMs: 120000),
        AudioTrack(
            id: 'second',
            filePath: '/second.mp3',
            format: 'MP3',
            durationMs: 120000),
      ],
      bookTitle: 'Two tracks',
      author: 'An author',
    );
    handler.setChapters(const [
      AudioChapter(
          id: 'two',
          trackId: 'second',
          title: 'Chapter Two',
          start: Duration(seconds: 20),
          end: Duration(seconds: 100)),
    ]);
    await handler.seek(const Duration(seconds: 180));
    expect(handler.currentTrackIndex, 1);
    expect(player.position, const Duration(seconds: 60));
    expect(handler.mediaItem.value?.duration, const Duration(minutes: 4));
    expect(handler.mediaItem.value?.displaySubtitle,
        '75% of book · 50% of chapter');
  });
}
