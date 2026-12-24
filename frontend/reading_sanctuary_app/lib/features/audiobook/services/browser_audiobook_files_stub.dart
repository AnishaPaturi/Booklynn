import 'dart:typed_data';
import 'audio_metadata_result.dart';

abstract class BrowserAudioFile {
  String get name;
  String get relativePath;
  int get size;
  DateTime get lastModified;
  Future<Uint8List> readRange(int start, int end);
  Future<AudioMetadataResult> readTags();
  Future<Uint8List> readBytes();
  Future<int> readDurationMs();
}

Future<List<BrowserAudioFile>?> pickBrowserAudio({
  required bool directory,
  required String accept,
  Future<void>? cancel,
}) =>
    throw UnsupportedError('Browser file picker is unavailable');

Future<void> saveBrowserAudio(Map<String, BrowserAudioFile> files) async {}

Future<void> deleteBrowserAudio(Iterable<String> paths) async {}

Future<Uri> openBrowserAudio(String path, {String? filename}) =>
    throw UnsupportedError('Browser audio storage is unavailable');

void releaseBrowserAudio(Uri uri) {}

Future<AudioMetadataResult> readStoredBrowserTags(
        String path, String filename) async =>
    const AudioMetadataResult();
Future<void> saveBrowserCover(String path, Uint8List bytes) async {}
Future<Uint8List?> readBrowserCover(String path) async => null;

Future<void> deleteBrowserAudioPrefix(String prefix) async {}
