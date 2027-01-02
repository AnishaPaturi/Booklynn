import 'package:flutter_test/flutter_test.dart';
import 'package:reading_sanctuary_app/features/reader/application/epub_progress.dart';

void main() {
  test('EPUB progress uses whole-book positions, with a safe pre-index fallback', () {
    expect(epubWholeBookProgress(fallbackFraction: .375), 37.5);
    expect(epubWholeBookProgress(fallbackFraction: 0, ordinal: 40, count: 101), 40);
    expect(epubWholeBookProgress(fallbackFraction: 0, ordinal: 0, count: 101), 0);
    expect(epubWholeBookProgress(fallbackFraction: 0, ordinal: 100, count: 101), 99.9);
    expect(epubWholeBookProgress(fallbackFraction: 0, atEnd: true), 100);
    expect(epubWholeBookProgress(fallbackFraction: double.nan), isNull);
    expect(epubWholeBookProgress(fallbackFraction: 0, locationsReady: false), isNull);
    expect(epubWholeBookProgress(fallbackFraction: .75, locationsReady: false), isNull);
    expect(epubWholeBookProgress(fallbackFraction: 0, ordinal: 40, count: 101,
        locationsReady: false), 40);
    expect(epubWholeBookProgress(fallbackFraction: 0, locationsReady: true), 0);
  });
}
