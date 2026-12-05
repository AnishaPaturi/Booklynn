import 'dart:math' as math;

import '../audiobook/data/models/audio_chapter.dart';
import '../audiobook/data/models/audio_track.dart';
import 'activity_store.dart';

class AudiobookActivitySampler {
  DateTime? _at;
  int? _position;
  String? _track;
  ReadingActivityStore? _store;

  void reset() {
    _at = null;
    _position = null;
    _track = null;
    _store = null;
  }

  Future<void> sample({
    required ReadingActivityStore? store,
    required AudioTrack? track,
    required List<AudioChapter> chapters,
    required Duration position,
    required double speed,
    required bool playing,
    required DateTime now,
  }) async {
    if (!playing || store == null || track == null || track.bookId.isEmpty) {
      reset();
      return;
    }
    final previousTime = _at;
    final previous = _position;
    final current = position.inMilliseconds;
    if (previousTime != null &&
        _track == track.id &&
        identical(store, _store) &&
        now.difference(previousTime).inMilliseconds < 1000 &&
        previous != null &&
        current >= previous) return;
    final sameTrack = _track == track.id && identical(store, _store);
    _at = now;
    _position = current;
    _track = track.id;
    _store = store;
    if (!sameTrack || previous == null || previousTime == null) return;
    final elapsed = now.difference(previousTime).inMilliseconds;
    final delta = current - previous;
    if (elapsed <= 0 ||
        elapsed > 120000 ||
        delta <= 0 ||
        delta > elapsed * speed + 250) return;
    final activeMs = math.min(elapsed, (delta / speed).round());
    final title = track.fileName.isEmpty ? track.title : track.fileName;
    await store.time(
        book: track.bookId,
        title: title,
        audio: true,
        from: now.subtract(Duration(milliseconds: activeMs)),
        to: now);
    for (final chapter in chapters) {
      final start = chapter.start.inMilliseconds;
      final end = chapter.end.inMilliseconds;
      if (end <= previous || start >= current) continue;
      await store.listen(
          book: track.bookId,
          title: title,
          chapter: chapter.id,
          chapterTitle: chapter.title,
          start: math.max(previous, start) - start,
          end: math.min(current, end) - start,
          duration: end - start,
          observed: now,
          cloudChapter: chapter.id);
    }
  }
}
