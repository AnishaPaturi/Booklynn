import 'dart:convert';
import 'package:crypto/crypto.dart';
import '../../../core/account_preferences.dart';

typedef SpeechLine = ({String speaker, String text});

/// Keep the model out of the speech path. It may identify speakers only.
List<SpeechLine> alignScript(String source, List segments) {
  final output = <SpeechLine>[];
  var at = 0;
  for (final segment in segments) {
    final text = (segment['text'] as String).trim();
    if (text.isEmpty) continue;
    final start = source.indexOf(text, at);
    if (start < 0 || source.substring(at, start).trim().isNotEmpty) {
      throw const FormatException('Analysis changed or skipped book text.');
    }
    final speaker = (segment['speaker'] as String?)?.trim() ?? '';
    final end = start + text.length;
    output.add((
      speaker: speaker.isEmpty ? 'Narrator' : speaker,
      text: source.substring(at, end)
    ));
    at = end;
  }
  if (output.isEmpty || source.substring(at).trim().isNotEmpty) {
    throw const FormatException('Incomplete speaker analysis.');
  }
  return output;
}

Iterable<String> splitProse(String source, int limit) sync* {
  var at = 0;
  while (at < source.length) {
    var end = at + limit;
    if (end >= source.length) {
      yield source.substring(at);
      return;
    }
    for (final marker in ['\n', '. ', ' ']) {
      final boundary = source.lastIndexOf(marker, end - 2);
      if (boundary > at + limit ~/ 2) {
        end = boundary + 1;
        break;
      }
    }
    if (source.codeUnitAt(end) & 0xfc00 == 0xdc00) end--;
    yield source.substring(at, end);
    at = end;
  }
}

Future<List<SpeechLine>> readerScript(String source, String book,
    AccountPreferences prefs, Future<String> Function(String) analyze) async {
  final result = <SpeechLine>[];
  for (final part in splitProse(source, 3200)) {
    if (part.trim().isEmpty) continue;
    final key = 'reader.cast.v1.${sha256.convert(utf8.encode(jsonEncode([
          book,
          part
        ])))}';
    final saved = prefs.getString(key);
    if (saved != null) {
      try {
        var cursor = 0;
        final cached = <SpeechLine>[];
        for (final row in jsonDecode(saved) as List) {
          final end = cursor + (row[1] as int);
          cached.add(
              (speaker: row[0] as String, text: part.substring(cursor, end)));
          cursor = end;
        }
        if (cached.isNotEmpty && part.substring(cursor).trim().isEmpty) {
          result.addAll(cached);
          continue;
        }
      } catch (_) {
        await prefs.remove(key);
      }
    }
    final data = jsonDecode(await analyze(part));
    final lines = alignScript(part, data['segments'] as List);
    await prefs.setString(
        key,
        jsonEncode([
          for (final line in lines) [line.speaker, line.text.length]
        ]));
    result.addAll(lines);
  }
  return result;
}
