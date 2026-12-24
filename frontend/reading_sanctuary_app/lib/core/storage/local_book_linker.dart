import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'local_book_store.dart';

enum LocalBookLinkResult { linked, incompatible, verificationUnavailable }

/// A fresh stream must be returned for each invocation.
typedef LocalBookStream = Stream<Uint8List> Function();

class LocalBookLinker {
  const LocalBookLinker(this.store);
  final LocalBookStore store;

  /// Links only a verified edition. No cloud record is created or changed.
  Future<LocalBookLinkResult> link({
    required LocalBookKey key,
    required LocalBookStream openStream,
    required String fileName,
    required int byteLength,
    required String? expectedSha256,
    int? expectedByteLength,
  }) async {
    final expected = expectedSha256?.trim().toLowerCase();
    if (expected == null || !RegExp(r'^[a-f0-9]{64}$').hasMatch(expected)) {
      return LocalBookLinkResult.verificationUnavailable;
    }
    if (byteLength <= 0 ||
        (expectedByteLength != null && expectedByteLength != byteLength)) {
      return LocalBookLinkResult.incompatible;
    }
    var count = 0;
    final digest = await sha256.bind(openStream().map((chunk) {
      count += chunk.length;
      return chunk;
    })).single;
    if (count != byteLength || digest.toString() != expected) {
      return LocalBookLinkResult.incompatible;
    }
    // The caller must supply a stable file snapshot for both stream reads.
    await store.importFile(key,
        chunks: openStream(), fileName: fileName, byteLength: byteLength);
    return LocalBookLinkResult.linked;
  }
}
