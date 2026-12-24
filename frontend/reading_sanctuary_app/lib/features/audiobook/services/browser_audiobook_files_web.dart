import 'browser_audio_mime.dart';
import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'audio_metadata_result.dart';
import 'browser_audio_tags.dart';

class BrowserAudioFile {
  final web.File _file;

  BrowserAudioFile._(this._file);

  String get name => _file.name;
  String get relativePath => _file.webkitRelativePath;
  int get size => _file.size;

  DateTime get lastModified =>
      DateTime.fromMillisecondsSinceEpoch(_file.lastModified);

  Future<Uint8List> readRange(int start, int end) async =>
      (await _file.slice(start, end).arrayBuffer().toDart).toDart.asUint8List();

  Future<Uint8List> readBytes() async =>
      (await _file.arrayBuffer().toDart).toDart.asUint8List();

  Future<AudioMetadataResult> readTags() => _readTags(_file, name);

  Future<int> readDurationMs() async {
    final audio = web.HTMLAudioElement()..preload = 'metadata';
    final url = web.URL.createObjectURL(_playableBlob(_file, name));
    final duration = Completer<int>();
    void complete(int value) {
      if (!duration.isCompleted) duration.complete(value);
    }

    audio.onloadedmetadata = ((web.Event _) {
      final seconds = audio.duration;
      complete(seconds.isFinite && seconds > 0 ? (seconds * 1000).round() : 0);
    }).toJS;
    audio.onerror = ((web.Event _) => complete(0)).toJS;
    try {
      audio.src = url;
      return await duration.future.timeout(
        const Duration(seconds: 4),
        onTimeout: () => 0,
      );
    } finally {
      audio.onloadedmetadata = null;
      audio.onerror = null;
      audio.removeAttribute('src');
      audio.load();
      web.URL.revokeObjectURL(url);
    }
  }
}

Future<List<BrowserAudioFile>?> pickBrowserAudio({
  required bool directory,
  required String accept,
  Future<void>? cancel,
}) async {
  final input = web.HTMLInputElement()
    ..type = 'file'
    ..multiple = true
    ..accept = accept
    ..webkitdirectory = directory;
  final result = Completer<List<BrowserAudioFile>?>();
  input.onchange = ((web.Event _) {
    final files = input.files;
    result.complete([
      if (files != null)
        for (var index = 0; index < files.length; index++)
          BrowserAudioFile._(files.item(index)!),
    ]);
  }).toJS;
  input.oncancel = ((web.Event _) => result.complete(null)).toJS;
  input.style.display = 'none';
  web.document.body!.append(input);
  try {
    input.click();
    if (cancel == null) return await result.future;
    return await Future.any([
      result.future,
      cancel.then<List<BrowserAudioFile>?>((_) => null),
    ]);
  } finally {
    input.onchange = null;
    input.oncancel = null;
    input.remove();
  }
}

const _storeName = 'tracks';

Future<JSAny?> _requestResult(web.IDBRequest request) {
  final result = Completer<JSAny?>();
  request.onsuccess = ((web.Event _) => result.complete(request.result)).toJS;
  request.onerror = ((web.Event _) {
    result.completeError(
        StateError(request.error?.message ?? 'Audio storage failed'));
  }).toJS;
  return result.future;
}

Future<web.IDBDatabase> _openDatabase() async {
  final request = web.window.indexedDB.open('sanctuary-audiobook-audio', 1);
  request.onupgradeneeded = ((web.Event _) {
    (request.result as web.IDBDatabase).createObjectStore(_storeName);
  }).toJS;
  return (await _requestResult(request)) as web.IDBDatabase;
}

Future<void> _write(void Function(web.IDBObjectStore) update) async {
  final database = await _openDatabase();
  try {
    final transaction = database.transaction(_storeName.toJS, 'readwrite');
    final done = Completer<void>();
    transaction.oncomplete = ((web.Event _) => done.complete()).toJS;
    transaction.onabort = ((web.Event _) {
      done.completeError(StateError(
          transaction.error?.message ?? 'Could not save browser audio'));
    }).toJS;
    update(transaction.objectStore(_storeName));
    await done.future;
  } finally {
    database.close();
  }
}

Future<void> saveBrowserAudio(Map<String, BrowserAudioFile> files) =>
    _write((store) {
      for (final entry in files.entries) {
        store.put(entry.value._file, entry.key.toJS);
      }
    });

Future<void> deleteBrowserAudio(Iterable<String> paths) => _write((store) {
      for (final path in paths) {
        store.delete(path.toJS);
      }
    });

Future<web.Blob?> _readBlob(String path) async {
  final database = await _openDatabase();
  try {
    final store = database.transaction(_storeName.toJS).objectStore(_storeName);
    return (await _requestResult(store.get(path.toJS))) as web.Blob?;
  } finally {
    database.close();
  }
}

Future<AudioMetadataResult> _readTags(web.Blob blob, String filename) =>
    readBrowserAudioTags(
      (start, end) async => (await blob.slice(start, end).arrayBuffer().toDart)
          .toDart
          .asUint8List(),
      blob.size,
      filename,
    );

Future<AudioMetadataResult> readStoredBrowserTags(
    String path, String filename) async {
  final blob = await _readBlob(path);
  if (blob == null) return const AudioMetadataResult();
  return _readTags(blob, filename);
}

Future<void> saveBrowserCover(String path, Uint8List bytes) => _write((store) {
      store.put(web.Blob(<JSAny>[bytes.toJS].toJS), path.toJS);
    });

Future<Uint8List?> readBrowserCover(String path) async {
  final blob = await _readBlob(path);
  return (await blob?.arrayBuffer().toDart)?.toDart.asUint8List();
}

Future<Uri> openBrowserAudio(String path, {String? filename}) async {
  final blob = await _readBlob(path);
  if (blob == null) {
    throw StateError(
        'This audio file is missing from browser storage. Import it again.');
  }
  return Uri.parse(web.URL.createObjectURL(_playableBlob(blob, filename)));
}

void releaseBrowserAudio(Uri uri) => web.URL.revokeObjectURL(uri.toString());

web.Blob _playableBlob(web.Blob blob, String? filename) {
  final type = playableAudioMime(filename, blob.type);
  // A Blob slice changes the declared type without reading the track into Dart.
  return type == blob.type ? blob : blob.slice(0, blob.size, type);
}

Future<void> deleteBrowserAudioPrefix(String prefix) => _write((store) {
  if (prefix.isEmpty) throw ArgumentError('Empty audio prefix');
  store.delete(web.IDBKeyRange.bound(prefix.toJS, (prefix + '\uFFFF').toJS));
});
