import 'package:flutter_test/flutter_test.dart';
import 'package:reading_sanctuary_app/features/audiobook/data/models/audio_chapter.dart';
import 'package:reading_sanctuary_app/features/audiobook/data/models/audio_track.dart';
import 'package:reading_sanctuary_app/features/reading_activity/activity_store.dart';
import 'package:reading_sanctuary_app/features/reading_activity/audiobook_activity_sampler.dart';

class _ActivityRecorder implements ReadingActivityStore {
  final ranges = <(String, int, int)>[];
  int intervals = 0;

  @override
  Future<void> listen(
      {required String book,
      required String title,
      required String chapter,
      required String chapterTitle,
      required int start,
      required int end,
      required int duration,
      required DateTime observed,
      required String? cloudChapter}) async {
    ranges.add((chapter, start, end));
  }

  @override
  Future<void> time(
      {required String book,
      required String title,
      required bool audio,
      required DateTime from,
      required DateTime to}) async {
    intervals++;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test(
      'playing across a chapter boundary records adjacent coverage, a seek does not',
      () async {
    const track = AudioTrack(id: 'track', bookId: 'book', format: 'M4B');
    const chapters = [
      AudioChapter(
          id: 'first',
          title: 'One',
          start: Duration.zero,
          end: Duration(seconds: 10)),
      AudioChapter(
          id: 'second',
          title: 'Two',
          start: Duration(seconds: 10),
          end: Duration(seconds: 30)),
    ];
    final now = DateTime(2026, 12, 5);
    final recorder = _ActivityRecorder();
    final sampler = AudiobookActivitySampler();
    Future<void> tick(int chronological, int position, {bool playing = true}) =>
        sampler.sample(
            store: recorder,
            track: track,
            chapters: chapters,
            position: Duration(seconds: position),
            speed: 1,
            playing: playing,
            now: now.add(Duration(seconds: chronological)));

    await tick(0, 9);
    await tick(2, 11);
    await tick(3, 29);
    await tick(4, 30, playing: false);

    expect(recorder.ranges, [('first', 9000, 10000), ('second', 0, 1000)]);
    expect(recorder.intervals, 1);
  });
}
