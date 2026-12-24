import 'package:flutter_test/flutter_test.dart';
import '../../../lib/features/reader/application/chapter_identity.dart';

void main() {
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
