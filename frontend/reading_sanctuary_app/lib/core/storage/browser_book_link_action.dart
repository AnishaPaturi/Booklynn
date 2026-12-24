import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import '../../shared/models/book.dart';
import '../account_preferences.dart';
import 'local_book_store.dart';
import 'local_book_store_factory.dart';
import 'local_book_linker.dart';

/// Returns null when the user cancels. Never uploads book bytes.
Future<LocalBookLinkResult?> linkBrowserDocument(BookFile file) async {
  if (!kIsWeb || !AccountPreferences.isScoped || file.format.isAudio) {
    throw StateError('Browser document linking is unavailable.');
  }
  final account = (await AccountPreferences.getInstance()).accountId;
  if (account == null || account.isEmpty) throw StateError('Account unavailable.');
  final store = createBrowserBookStore();
  if (store == null || file.id.trim().isEmpty) {
    throw StateError('Local storage or file identity is unavailable.');
  }
  final hash = file.verifiedSha256;
  if (hash == null) return LocalBookLinkResult.verificationUnavailable;
  final selection = await FilePicker.platform.pickFiles(
    type: FileType.custom,
    allowedExtensions: [file.format.name],
    allowMultiple: false,
    withData: true,
  );
  if (selection == null || selection.files.isEmpty) return null;
  final selected = selection.files.single;
  final bytes = selected.bytes;
  if (bytes == null) throw StateError('Selected file could not be read.');
  if (!AccountPreferences.isScoped ||
      (await AccountPreferences.getInstance()).accountId != account) {
    throw StateError('Account changed during file selection.');
  }
  Stream<Uint8List> openStream() async* {
    const size = 1024 * 1024;
    for (var i = 0; i < bytes.length; i += size) {
      final end = i + size < bytes.length ? i + size : bytes.length;
      yield Uint8List.sublistView(bytes, i, end);
    }
  }
  return LocalBookLinker(store).link(
    key: LocalBookKey(accountId: account, editionId: file.id),
    openStream: openStream,
    fileName: selected.name,
    byteLength: bytes.length,
    expectedSha256: hash,
    expectedByteLength: file.fileSize > 0 ? file.fileSize : null,
  );
}
