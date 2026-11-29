import 'package:flutter_test/flutter_test.dart';
import 'package:reading_sanctuary_app/features/text_to_speech/domain/services/narration_skip.dart';

void main() {
  test('smooths PDF line wraps without changing offsets or paragraph breaks',
      () {
    const raw = 'When it\nreturns, this is\na line.\n\nNew paragraph.';
    final result = smoothPdfNarration(raw);
    expect(result, 'When it returns, this is a line.\n\nNew paragraph.');
    expect(result.length, raw.length);
    expect(result.indexOf('New'), raw.indexOf('New'));
  });

  test('masks selected content while preserving text offsets', () {
    const sample =
        'Book title\nAn argument [3].\n[1] A note.\nA | B | C\nPage 3';
    final result = maskNarration(sample, [
      'Book title\nDifferent content'
    ], {
      NarrationSkip.headers,
      NarrationSkip.citations,
      NarrationSkip.footnotes,
      NarrationSkip.tables,
      NarrationSkip.footers,
    });

    expect(result.length, sample.length);
    expect(result.indexOf('An argument'), sample.indexOf('An argument'));
    for (final excluded in ['Book title', '[3]', 'A note', 'A | B', 'Page 3']) {
      expect(result, isNot(contains(excluded)));
    }
  });

  test('leaves categories that were not selected in narration', () {
    const sample = 'Reading text [2].\n[1] My note.\nA | B | C';
    final result = maskNarration(sample, [], {NarrationSkip.tables});

    expect(result, contains('Reading text [2].\n[1] My note.'));
    expect(result, isNot(contains('A | B')));
    expect(maskNarration(sample, [], {}), sample);
  });
}
