import 'package:flutter/foundation.dart';
import '../../../core/account_preferences.dart';
import '../../../shared/models/book.dart';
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

enum BrowserAudioLinkResult { linked, cancelled, incompatible, verificationUnavailable }

Future<BrowserAudioLinkResult> pickAndLinkBrowserAudio(BookFile edition) async {
  if (!kIsWeb || !AccountPreferences.isScoped || !edition.format.isAudio) {
    throw StateError('Browser audio linking is unavailable.');
  }
  final account = (await AccountPreferences.getInstance()).accountId;
  if (account == null || account.isEmpty) throw StateError('Account unavailable.');
  final hash = edition.verifiedSha256;
  if (hash == null) return BrowserAudioLinkResult.verificationUnavailable;
  final files = await pickBrowserAudio(
    directory: false, accept: '.${edition.format.extensionName}',
  );
  if (files == null || files.isEmpty) return BrowserAudioLinkResult.cancelled;
  if (files.length != 1) return BrowserAudioLinkResult.incompatible;
  if (!AccountPreferences.isScoped ||
      (await AccountPreferences.getInstance()).accountId != account) {
    throw StateError('Account changed during selection.');
  }
  final linked = await linkVerifiedBrowserAudio(
    accountId: account, fileId: edition.id, file: files.single,
    expectedSha256: hash,
    expectedSize: edition.fileSize > 0 ? edition.fileSize : null,
  );
  return linked ? BrowserAudioLinkResult.linked : BrowserAudioLinkResult.incompatible;
}
