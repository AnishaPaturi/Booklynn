import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:uuid/uuid.dart';
import 'account_preferences.dart';
import '../features/book_discovery/services/local_device_books_service.dart';

/// Exports a directory bundle, not an archive. Caller chooses a writable
/// destination and must warn that the bundle is unencrypted.
class LocalLibraryBackup {
  Future<Directory> exportTo(Directory destination) async {
    final account = await AccountPreferences.getInstance();
    final owner = account.accountId;
    if (owner == null) throw StateError('Sign in before exporting.');
    final library = LocalDeviceBooksService(
      preferences: () => AccountPreferences.forAccount(owner),
    );
    final books = await library.getAllStoredLocalBooks();
    final bundle = Directory('${destination.path}/Booklynn-${const Uuid().v4()}');
    await bundle.create(recursive: true);
    try {
      final entries = <Map<String, dynamic>>[];
      final missing = <Map<String, String>>[];
      for (final book in books) {
        final attachments = <Map<String, dynamic>>[];
        for (final attachment in book.files) {
          final source = File(attachment.id);
          if (attachment.id.startsWith('content://') || !await source.exists()) {
            missing.add({'bookId': book.id, 'name': attachment.fileName});
            continue;
          }
          final name = const Uuid().v4();
          final target = File('${bundle.path}/$name');
          await source.copy(target.path);
          final hash = (await sha256.bind(target.openRead()).first).toString();
          final expected = attachment.storageKey;
          if (expected != null && expected.startsWith('sha256:') &&
              expected.substring(7) != hash) {
            throw StateError('File changed or is corrupted.');
          }
          attachments.add({
            'originalFileId': attachment.id,
            'name': attachment.fileName,
            'entry': name,
            'sha256': hash,
            'bytes': await target.length(),
          });
        }
        entries.add({'book': book.toJson(), 'attachments': attachments});
      }
      if ((await AccountPreferences.getInstance()).accountId != owner) {
        throw StateError('Account changed during export.');
      }
      await File('${bundle.path}/manifest.json').writeAsString(jsonEncode({
        'version': 1,
        'accountId': owner,
        'createdAt': DateTime.now().toUtc().toIso8601String(),
        'books': entries,
        'missing': missing,
      }), flush: true);
      return bundle;
    } catch (_) {
      await bundle.delete(recursive: true);
      rethrow;
    }
  }
}
