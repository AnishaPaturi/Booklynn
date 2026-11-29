import 'dart:math';

import '../data/models/audio_chapter.dart';
import '../data/models/audio_track.dart';
import '../utils/audiobook_grouping_utils.dart';
import 'audio_metadata_result.dart';

List<AudioChapter> buildEmbeddedChapters(
  String bookId,
  List<AudioTrack> tracks,
  Map<String, List<EmbeddedAudioChapter>> markers, {
  List<AudioChapter> existing = const [],
}) {
  final result = <AudioChapter>[];
  for (final track in tracks) {
    final duration = track.durationMs;
    final starts = <int, EmbeddedAudioChapter>{};
    for (final marker in markers[track.id] ?? const <EmbeddedAudioChapter>[]) {
      if (marker.startMs >= 0 && (duration <= 0 || marker.startMs < duration)) {
        starts.putIfAbsent(marker.startMs, () => marker);
      }
    }
    final ordered = starts.keys.toList()..sort();
    final previous = existing.where((chapter) => chapter.trackId == track.id);
    if (ordered.isEmpty) {
      result.addAll(previous.isEmpty
          ? [
              AudioChapter(
                id: 'track:${track.id}',
                audiobookId: bookId,
                trackId: track.id,
                title: track.title,
                start: Duration.zero,
                end: Duration(milliseconds: duration),
              ),
            ]
          : previous);
      continue;
    }
    final chapters = <AudioChapter>[
      ...previous.where((chapter) =>
          !chapter.id.startsWith('embedded:') &&
          !(chapter.start == Duration.zero &&
              chapter.end.inMilliseconds == duration &&
              (chapter.title == track.title ||
                  chapter.title == track.fileName ||
                  chapter.title ==
                      AudiobookGroupingUtils.cleanTrackTitle(track.fileName)))),
    ];
    for (var i = 0; i < ordered.length; i++) {
      final start = ordered[i];
      final marker = starts[start]!;
      final explicitEnd = marker.endMs;
      final boundary = i + 1 < ordered.length ? ordered[i + 1] : duration;
      final end = explicitEnd == null || explicitEnd <= start
          ? max(start, boundary)
          : boundary > start
              ? min(boundary, explicitEnd)
              : explicitEnd;
      final title = marker.title?.trim();
      chapters.add(AudioChapter(
        id: 'embedded:${track.id}:$start',
        audiobookId: bookId,
        trackId: track.id,
        title: title == null || title.isEmpty
            ? 'Chapter ${result.length + i + 1}'
            : title,
        start: Duration(milliseconds: start),
        end: Duration(milliseconds: end),
      ));
    }
    chapters.sort((a, b) => a.start.compareTo(b.start));
    result.addAll(chapters);
  }
  result.addAll(existing.where((chapter) =>
      chapter.trackId == null ||
      !tracks.any((track) => track.id == chapter.trackId)));
  return result;
}
