import 'chapter_identity.dart';

/// Coordinates are edition-local (pages, generated EPUB locations, or ms).
class EditionChapterRange {
  final String title;
  final int start;
  final int endExclusive;
  const EditionChapterRange(this.title, this.start, this.endExclusive);
}

/// Candidate anchors are not proof that two editions contain identical text.
class EditionChapterAlignment {
  /// Convert ordered chapter starts into bounded edition-local intervals.
  /// Reject ambiguous destinations rather than silently inventing ranges.
  static List<EditionChapterRange> fromStarts(
    List<(String, int)> starts, int endExclusive,
  ) {
    if (starts.isEmpty || endExclusive <= 0) return [];
    final ranges = <EditionChapterRange>[];
    for (var i = 0; i < starts.length; i++) {
      final (title, start) = starts[i];
      final end = i + 1 < starts.length ? starts[i + 1].$2 : endExclusive;
      if (start < 0 || end <= start || end > endExclusive) return [];
      ranges.add(EditionChapterRange(title, start, end));
    }
    return ranges;
  }

  static bool _valid(List<EditionChapterRange> ranges) {
    var end = 0;
    for (final range in ranges) {
      if (range.start < end || range.endExclusive <= range.start) return false;
      end = range.endExclusive;
    }
    return ranges.isNotEmpty;
  }

  static List<Map<String, dynamic>> candidates(
    List<EditionChapterRange> source,
    List<EditionChapterRange> target,
  ) {
    if (!_valid(source) || !_valid(target)) return [];
    final sourceTitles = source.map((c) => c.title).toList();
    final targetTitles = target.map((c) => c.title).toList();
    final anchors = <Map<String, dynamic>>[];
    var lastTarget = -1;
    for (var i = 0; i < source.length; i++) {
      final chapter = source[i];
      final key = ChapterIdentity.key(chapter.title);
      if (key == null ||
          ChapterIdentity.uniqueMatch(chapter.title, sourceTitles) != i) continue;
      final j = ChapterIdentity.uniqueMatch(chapter.title, targetTitles);
      if (j == null) continue;
      if (j <= lastTarget) return [];
      lastTarget = j;
      anchors.add({
        'chapterId': key,
        'sourceStart': chapter.start,
        'sourceEndExclusive': chapter.endExclusive,
        'targetStart': target[j].start,
        'targetEndExclusive': target[j].endExclusive,
      });
    }
    // A single coincidentally matching chapter is insufficient evidence.
    return anchors.length >= 2 ? anchors : [];
  }
}
