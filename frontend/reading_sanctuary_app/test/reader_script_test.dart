import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:reading_sanctuary_app/core/account_preferences.dart';
import 'package:reading_sanctuary_app/features/reader/application/reader_script.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('speaker attribution rejects skipped, changed and partial prose', () {
    for (final text in ['world', 'Hello', 'Goodbye world']) {
      expect(
          () => alignScript('Hello world', [
                {'text': text}
              ]),
          throwsFormatException);
    }
  });
  test('long passages retain all characters including split emoji', () {
    final text = 'abc😀' * 4000;
    final parts = splitProse(text, 3200);
    expect(parts.map((part) => utf8.decode(utf8.encode(part))).join(), text);
  });
  test('replay reuses analysis only within this book, account and exact text',
      () async {
    SharedPreferences.setMockInitialValues({});
    final a = AccountPreferences(await SharedPreferences.getInstance(), 'A');
    final b = AccountPreferences(await SharedPreferences.getInstance(), 'B');
    var calls = 0;
    Future<String> analyze(String part) async {
      calls++;
      return jsonEncode({
        'segments': [
          {'speaker': 'Lou', 'text': part}
        ]
      });
    }

    final text = 'Hello. ' * 2200;
    final first = await readerScript(text, '1', a, analyze);
    expect(first.length, greaterThan(4));
    final count = calls;
    expect(await readerScript(text, '1', a, analyze), first);
    expect(calls, count);
    await readerScript(text, '2', a, analyze);
    await readerScript(text, '1', b, analyze);
    await readerScript('Updated', '1', a, analyze);
    expect(calls, 3 * count + 1);
  });
}
