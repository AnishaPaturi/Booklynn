import 'dart:typed_data';

import 'package:uuid/uuid.dart';

import '../../../audiobook/services/browser_audiobook_files.dart';
import '../../models/discovered_file.dart';
import '../../models/scan_folder.dart';
import 'platform_book_scanner.dart';

class WebBookScanner implements PlatformBookScanner {
  static const _uuid = Uuid();
  static const _extensions = {'pdf', 'epub', 'docx', 'txt', 'mp3', 'm4b', 'm4a'};
  static final _files = <String, BrowserAudioFile>{};
  final _folders = <String, List<DiscoveredFile>>{};

  @override
  String get platformCapabilitiesDescription =>
      'The browser sandbox prevents background scans of Downloads. Choose a folder to scan now, and reconnect it after a reload.';

  @override
  Future<ScanFolder?> pickFolder() async {
    final selected = await pickBrowserAudio(directory: true, accept: '');
    if (selected == null || selected.isEmpty) return null;

    final id = _uuid.v4();
    final folderUri = 'web-folder://$id';
    final discovered = <DiscoveredFile>[];
    for (final file in selected) {
      final name = file.name;
      final extension = name.split('.').last.toLowerCase();
      if (file.size <= 0 || !_extensions.contains(extension)) continue;
      final fileId = _uuid.v4();
      final uri = 'web://$id/$fileId';
      final header = await file.readRange(0, file.size.clamp(0, 12));
      _files[uri] = file;
      discovered.add(DiscoveredFile(
        id: fileId,
        name: name,
        pathOrUri: uri,
        extension: extension,
        sizeBytes: file.size,
        lastModified: file.lastModified,
        parentFolderIdentifier: folderUri,
        headerBytes: header,
      ));
    }
    _folders[folderUri] = discovered;
    return ScanFolder(
      id: id,
      name: selected.first.relativePath.split('/').first,
      pathOrUri: folderUri,
      isDefault: false,
      folderType: FolderType.custom,
      status: FolderAccessStatus.active,
      discoveredCount: discovered.length,
    );
  }

  static Stream<List<int>> openFile(String uri) async* {
    final file = _files[uri];
    if (file == null) {
      throw StateError('Reconnect the folder to access this file.');
    }
    const chunkSize = 256 * 1024;
    for (var offset = 0; offset < file.size; offset += chunkSize) {
      yield await file.readRange(
          offset, (offset + chunkSize).clamp(0, file.size));
    }
  }

  @override
  Future<List<DiscoveredFile>> scanFolder(
    ScanFolder folder, {
    Set<String> supportedExtensions = _extensions,
  }) =>
      scanFolderStream(folder, supportedExtensions: supportedExtensions)
          .toList();

  @override
  Stream<DiscoveredFile> scanFolderStream(
    ScanFolder folder, {
    Set<String> supportedExtensions = _extensions,
  }) async* {
    final files = _folders[folder.pathOrUri];
    if (files == null) throw StateError('Reconnect this folder to scan it.');
    yield* Stream.fromIterable(
        files.where((file) => supportedExtensions.contains(file.extension)));
  }

  @override
  Future<bool> verifyPermission(ScanFolder folder) async =>
      _folders.containsKey(folder.pathOrUri);

  @override
  Future<bool> releasePermission(ScanFolder folder) async {
    for (final file
        in _folders.remove(folder.pathOrUri) ?? const <DiscoveredFile>[]) {
      _files.remove(file.pathOrUri);
    }
    return true;
  }

  @override
  Future<Uint8List?> readFileHeader(String pathOrUri,
      {int maxBytes = 12}) async {
    final file = _files[pathOrUri];
    return file == null
        ? null
        : file.readRange(0, maxBytes.clamp(0, file.size));
  }
}
