import 'dart:convert';
import 'package:reading_sanctuary_app/core/account_preferences.dart';
import 'dart:io';
import 'audiobook_storage_interface.dart';

class IoAudiobookStorageBackend implements AudiobookStorageBackend {
  final String? customDirectoryPath;
  Directory? _baseDir;
  static final _pendingWrites = <String, Future<void>>{};

  IoAudiobookStorageBackend({this.customDirectoryPath});

  @override
  Future<void> init() async {
    if (_baseDir != null) return;
    try {
      final dir = customDirectoryPath != null
          ? Directory(customDirectoryPath!)
          : await AccountPreferences.documentsDirectory();

      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      _baseDir = dir;
    } catch (e) {
      throw AudiobookStorageException(
          'Failed to initialize filesystem audiobook storage', e);
    }
  }

  File _getFile(String key) {
    final dir = _baseDir;
    if (dir == null) {
      throw const AudiobookStorageException(
          'Audiobook storage has not been initialized.');
    }
    return File('${dir.path}/$key.json');
  }

  @override
  Future<String?> readStore(String key) async {
    await init();
    try {
      final file = _getFile(key);
      if (!await file.exists()) {
        return null;
      }
      final raw = await file.readAsString();
      if (key != 'sanctuary_audio_tracks' ||
          customDirectoryPath != null ||
          !AccountPreferences.isScoped) return raw;
      final owner =
          _baseDir!.uri.pathSegments.where((part) => part.isNotEmpty).last;
      final docs = _baseDir!.parent.parent.path;
      final tracks = jsonDecode(raw) as List;
      for (final row in tracks) {
        final path = row['filePath'];
        if (path is String && path.contains('/booklynn-accounts/')) {
          row['filePath'] =
              AccountPreferences.relocateMedia(path, owner, '', docs);
        }
      }
      return jsonEncode(tracks);
    } catch (e) {
      if (e is AudiobookStorageException) rethrow;
      throw AudiobookStorageException(
          'Failed to read audiobook store "$key"', e);
    }
  }

  @override
  Future<void> writeStore(String key, String value) async {
    await init();
    try {
      final file = _getFile(key);
      final previous = _pendingWrites[file.path];
      final write = () async {
        if (previous != null) {
          try {
            await previous;
          } catch (_) {
            // A failed write does not block the following snapshot.
          }
        }
        final staging = await file.parent.createTemp('.audiobook-write-');
        try {
          final snapshot = File('${staging.path}/snapshot.json');
          await snapshot.writeAsString(value, flush: true);
          await snapshot.rename(file.path);
        } finally {
          if (await staging.exists()) await staging.delete(recursive: true);
        }
      }();
      _pendingWrites[file.path] = write;
      try {
        await write;
      } finally {
        if (identical(_pendingWrites[file.path], write)) {
          _pendingWrites.remove(file.path);
        }
      }
    } catch (e) {
      if (e is AudiobookStorageException) rethrow;
      throw AudiobookStorageException(
          'Failed to write audiobook store "$key"', e);
    }
  }
}

AudiobookStorageBackend createPlatformAudiobookStorage(
    {String? customDirectoryPath}) {
  return IoAudiobookStorageBackend(customDirectoryPath: customDirectoryPath);
}
