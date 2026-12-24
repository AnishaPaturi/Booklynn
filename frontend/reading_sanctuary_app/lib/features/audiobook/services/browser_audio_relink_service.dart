import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'browser_audiobook_files.dart';

/// Account-scoped key for a verified canonical audio edition.
String browserLinkedAudioPath(String accountId, String fileId) =>
    '$browserAudioPrefix' +
    base64Url.encode(utf8.encode(accountId)) + ':' +
    base64Url.encode(utf8.encode(fileId));

Future<bool> linkVerifiedBrowserAudio({
  required String accountId,
  required String fileId,
  required BrowserAudioFile file,
  required String expectedSha256,
  int? expectedSize,
}) async {
  final hash = expectedSha256.trim().toLowerCase();
  if (accountId.isEmpty || fileId.isEmpty ||
      !RegExp(r'^[a-f0-9]{64}$').hasMatch(hash) ||
      file.size <= 0 ||
      (expectedSize != null && expectedSize != file.size)) return false;
  Stream<List<int>> chunks() async* {
    const chunkSize = 1024 * 1024;
    for (var offset = 0; offset < file.size; offset += chunkSize) {
      final end = offset + chunkSize < file.size
          ? offset + chunkSize : file.size;
      final chunk = await file.readRange(offset, end);
      if (chunk.length != end - offset) {
        throw StateError('Incomplete audio file read.');
      }
      yield chunk;
    }
  }
  final digest = await sha256.bind(chunks()).single;
  if (digest.toString() != hash) return false;
  await saveBrowserAudio({browserLinkedAudioPath(accountId, fileId): file});
  return true;
}
