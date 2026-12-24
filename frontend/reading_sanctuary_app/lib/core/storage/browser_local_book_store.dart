import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';
import 'package:web/web.dart' as web;
import 'local_book_store.dart';

/// Browser-only adapter. Import through a conditional platform entry point.
class BrowserLocalBookStore implements LocalBookStore {
  String _safe(String value) => base64Url.encode(utf8.encode(value));
  Future<web.FileSystemDirectoryHandle> _root() async =>
      (await web.window.navigator.storage.getDirectory().toDart)
          .getDirectoryHandle('booklynn-local-v1',
              web.FileSystemGetDirectoryOptions(create: true)).toDart;
  Future<web.FileSystemDirectoryHandle> _account(String id,
      {bool create = false}) async =>
      (await _root()).getDirectoryHandle(_safe(id),
          web.FileSystemGetDirectoryOptions(create: create)).toDart;

  Future<web.FileSystemFileHandle> _handle(LocalBookKey key) async =>
      (await _account(key.accountId)).getFileHandle(_safe(key.editionId)).toDart;

  @override
  Future<LocalBookAvailability> availability(LocalBookKey key) async {
    try {
      final file = await (await _handle(key)).getFile().toDart;
      return file.size > 0
          ? LocalBookAvailability.available
          : LocalBookAvailability.missing;
    } catch (error) {
      final message = error.toString();
      if (message.contains('NotFoundError')) {
        return LocalBookAvailability.metadataOnly;
      }
      return LocalBookAvailability.permissionRequired;
    }
  }

  @override
  Future<void> importFile(LocalBookKey key, {
    required Stream<Uint8List> chunks,
    required String fileName,
    required int byteLength,
  }) async {
    if (byteLength <= 0) throw ArgumentError.value(byteLength);
    final directory = await _account(key.accountId, create: true);
    final handle = await directory.getFileHandle(_safe(key.editionId),
        web.FileSystemGetFileOptions(create: true)).toDart;
    final writer = await handle.createWritable().toDart;
    var written = 0;
    try {
      await for (final chunk in chunks) {
        written += chunk.length;
        if (written > byteLength) throw StateError('File length mismatch');
        await writer.write(chunk.toJS).toDart;
      }
      if (written != byteLength) throw StateError('File length mismatch');
      await writer.close().toDart;
    } catch (_) {
      try { await writer.abort().toDart; } catch (_) {}
      rethrow;
    }
  }

  @override
  Stream<Uint8List> read(LocalBookKey key, {int start = 0, int? end}) async* {
    final file = await (await _handle(key)).getFile().toDart;
    final stop = end ?? file.size;
    if (start < 0 || stop < start || stop > file.size) {
      throw RangeError('Invalid local file range');
    }
    const chunkSize = 1024 * 1024;
    for (var offset = start; offset < stop; offset += chunkSize) {
      final next = offset + chunkSize < stop ? offset + chunkSize : stop;
      final buffer = await file.slice(offset, next).arrayBuffer().toDart;
      yield buffer.toDart.asUint8List();
    }
  }

  @override
  Future<void> remove(LocalBookKey key) async {
    try {
      await (await _account(key.accountId))
          .removeEntry(_safe(key.editionId)).toDart;
    } catch (error) {
      if (!error.toString().contains('NotFoundError')) rethrow;
    }
  }

  @override
  Future<void> clearAccount(String accountId) async {
    try {
      await (await _root()).removeEntry(_safe(accountId),
          web.FileSystemRemoveOptions(recursive: true)).toDart;
    } catch (error) {
      if (!error.toString().contains('NotFoundError')) rethrow;
    }
  }
}
