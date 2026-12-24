import 'package:flutter_test/flutter_test.dart';
import '../../../lib/features/reader/application/edition_chapter_alignment.dart';
import '../../../lib/features/reader/application/chapter_identity.dart';

void main() {
  const pdf = [
    EditionChapterRange('Chapter 38', 280, 300),
    EditionChapterRange('Chapter 39', 300, 320),
    EditionChapterRange('Chapter 40', 320, 340),
  ];
  const audio = [
    EditionChapterRange('Chapter Thirty-Eight', 0, 120000),
    EditionChapterRange('Chapter Thirty-Nine', 120000, 210000),
    EditionChapterRange('Chapter Forty', 210000, 400000),
  ];
  test('maps short audio chapters to PDF ranges in both directions', () {
    final anchors = EditionChapterAlignment.candidates(audio, pdf);
    expect(anchors.length, 3);
    final anchor = anchors[1];
    expect(anchor['chapterId'], 'chapter:39');
    final fraction = ChapterIdentity.fraction(165000,
        anchor['sourceStart'] as int, anchor['sourceEndExclusive'] as int)!;
    expect(ChapterIdentity.project(fraction, anchor['targetStart'] as int,
        anchor['targetEndExclusive'] as int), 310);
    final reverse = EditionChapterAlignment.candidates(pdf, audio)[1];
    expect(ChapterIdentity.project(fraction, reverse['targetStart'] as int,
        reverse['targetEndExclusive'] as int), 165000);
  });
  test('missing chapter does not shift other identities', () {
    final anchors = EditionChapterAlignment.candidates(pdf, [audio[0], audio[2]]);
    expect(anchors.map((a) => a['chapterId']), ['chapter:38', 'chapter:40']);
  });
  test('duplicate identity is excluded', () {
    final anchors = EditionChapterAlignment.candidates(pdf, [
      ...audio, const EditionChapterRange('Chapter 39', 400000, 410000),
    ]);
    expect(anchors.map((a) => a['chapterId']), ['chapter:38', 'chapter:40']);
  });
  test('rejects reversed chapter ordering', () {
    expect(EditionChapterAlignment.candidates(pdf, const [
      EditionChapterRange('Chapter 40', 0, 100),
      EditionChapterRange('Chapter 39', 100, 200),
      EditionChapterRange('Chapter 38', 200, 300),
    ]), isEmpty);
  });
  test('rejects overlapping ranges and insufficient evidence', () {
    expect(EditionChapterAlignment.candidates(pdf, const [
      EditionChapterRange('Chapter 38', 0, 100),
      EditionChapterRange('Chapter 39', 90, 200),
    ]), isEmpty);
    expect(EditionChapterAlignment.candidates(pdf, [audio[1]]), isEmpty);
  });
}
