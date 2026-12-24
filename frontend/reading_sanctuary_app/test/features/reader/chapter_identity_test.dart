import 'package:flutter_test/flutter_test.dart';
import '../../../lib/features/reader/application/chapter_identity.dart';

void main() {
  test('projects halfway through a 90 second chapter', () {
    final fraction = ChapterIdentity.fraction(45000, 0, 90000);
    expect(fraction, 0.5);
    expect(ChapterIdentity.project(fraction!, 300, 320), 310);
    expect(ChapterIdentity.project(0.5, 120000, 210000), 165000);
  });
  test('rejects invalid chapter intervals and fractions', () {
    expect(ChapterIdentity.fraction(90000, 0, 90000), isNull);
    expect(ChapterIdentity.fraction(0, 0, 0), isNull);
    expect(ChapterIdentity.project(double.nan, 0, 10), isNull);
    expect(ChapterIdentity.project(1, 0, 10), isNull);
  });
  test('normalizes explicit chapter numbers', () {
    expect(ChapterIdentity.key('Chapter Thirty-Nine'), 'chapter:39');
    expect(ChapterIdentity.key('Chapter 039'), 'chapter:39');
    expect(ChapterIdentity.key('Chapter 39: Arrival'), 'chapter:39');
  });
  test('matches unique chapter across editions', () {
    expect(ChapterIdentity.uniqueMatch('Chapter 39',
        ['Prologue', 'Chapter Thirty-Nine', 'Chapter 40']), 1);
  });
  test('rejects ambiguous or unknown chapters', () {
    expect(ChapterIdentity.uniqueMatch('Chapter 39',
        ['Chapter 39', 'Chapter Thirty-Nine']), isNull);
    expect(ChapterIdentity.key('Track 39'), isNull);
  });
}
