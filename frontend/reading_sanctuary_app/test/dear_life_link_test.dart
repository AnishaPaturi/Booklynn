import 'package:flutter_test/flutter_test.dart';
import 'package:reading_sanctuary_app/features/settings/presentation/screens/dear_life_screen.dart';

void main() {
  test('normalizes one-time codes copied from Dear, Life', () {
    expect(normalizeDearLifeCode('  ABCD1234abcd1234abcd\n'),
        'abcd1234abcd1234abcd');
  });
  test('rejects short, oversized and non-hex credentials', () {
    for (final value in [
      '',
      '123',
      'abcd1234abcd1234abcde',
      'abcd1234abcd1234abcz',
      'abcd1234 abcd1234abcd'
    ]) {
      expect(normalizeDearLifeCode(value), isNull);
    }
  });
}
