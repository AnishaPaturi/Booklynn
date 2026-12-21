import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:uuid/uuid.dart';

import '../../models/discovered_file.dart';
import '../../models/scan_folder.dart';
import 'platform_book_scanner.dart';

class IosBookScanner implements PlatformBookScanner {
  IosBookScanner({MethodChannel? channel})
      : _channel = channel ?? const MethodChannel('reading_sanctuary/saf');

  static const Uuid _uuid = Uuid();
  final MethodChannel _channel;

  @override
  String get platformCapabilitiesDescription =>
      'iOS folder access uses a persistent security-scoped folder bookmark. '
      'Booklynn can scan and import files inside folders you explicitly select.';

  @override
  Future<ScanFolder?> pickFolder() async {
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>('pickFolder');
      if (raw == null) return null;
      return ScanFolder(
        id: raw['id']?.toString() ?? _uuid.v4(),
        name: raw['name']?.toString() ?? 'Books',
        pathOrUri: raw['pathOrUri']?.toString() ?? '',
        isDefault: false,
        folderType: FolderType.custom,
        status: FolderAccessStatus.active,
      );
    } on MissingPluginException {
      throw StateError('Native iOS folder picker is unavailable.');
    } on PlatformException catch (error) {
      debugPrint('iOS folder picker failed: ${error.message}');
      rethrow;
    }
  }

  @override
  Future<List<DiscoveredFile>> scanFolder(
    ScanFolder folder, {
    Set<String> supportedExtensions = const {
      'pdf',
      'epub',
      'docx',
      'txt',
      'mp3',
      'm4b',
      'm4a'
    },
  }) async {
    final results = <DiscoveredFile>[];
    await for (final file in scanFolderStream(
      folder,
      supportedExtensions: supportedExtensions,
    )) {
      results.add(file);
    }
    return results;
  }

  @override
  Stream<DiscoveredFile> scanFolderStream(
    ScanFolder folder, {
    Set<String> supportedExtensions = const {
      'pdf',
      'epub',
      'docx',
      'txt',
      'mp3',
      'm4b',
      'm4a'
    },
  }) async* {
    final folderId = Uri.tryParse(folder.pathOrUri)?.host;
    if (folderId == null || folderId.isEmpty) {
      throw StateError('Invalid iOS folder reference. Reconnect the folder.');
    }
    try {
      final raw = await _channel.invokeListMethod<dynamic>('scanFolder', {
        'folderId': folderId,
        'extensions': supportedExtensions.toList(),
      });
      if (raw == null) {
        throw StateError('iOS folder scan returned no response. Reconnect the folder.');
      }
      for (final item in raw) {
        if (item is! Map) continue;
        final map = item.cast<String, dynamic>();
        final modifiedMs = (map['lastModifiedMs'] as num?)?.toInt() ??
            DateTime.now().millisecondsSinceEpoch;
        yield DiscoveredFile(
          id: map['id']?.toString() ?? _uuid.v4(),
          name: map['name']?.toString() ?? 'Untitled',
          pathOrUri: map['pathOrUri']?.toString() ?? '',
          extension: (map['extension']?.toString() ?? '').toLowerCase(),
          sizeBytes: (map['sizeBytes'] as num?)?.toInt() ?? 0,
          lastModified: DateTime.fromMillisecondsSinceEpoch(modifiedMs),
          parentFolderIdentifier:
              map['parentFolderIdentifier']?.toString() ?? folder.pathOrUri,
          hasReliableMetadata: map['hasReliableMetadata'] == true,
        );
      }
    } on MissingPluginException {
      throw StateError('Native iOS folder scanner is unavailable.');
    } on PlatformException catch (error) {
      debugPrint('iOS folder scan failed: ${error.message}');
      rethrow;
    }
  }

  @override
  Future<bool> verifyPermission(ScanFolder folder) async {
    final folderId = Uri.tryParse(folder.pathOrUri)?.host;
    if (folderId == null || folderId.isEmpty) return false;
    try {
      return await _channel.invokeMethod<bool>('verifyFolder', {
            'folderId': folderId,
          }) ??
          false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> releasePermission(ScanFolder folder) async {
    final folderId = Uri.tryParse(folder.pathOrUri)?.host;
    if (folderId == null || folderId.isEmpty) return true;
    try {
      return await _channel.invokeMethod<bool>('releaseFolder', {
            'folderId': folderId,
          }) ??
          true;
    } catch (_) {
      return true;
    }
  }

  @override
  Future<Uint8List?> readFileHeader(
    String pathOrUri, {
    int maxBytes = 12,
  }) async {
    try {
      final result = await _channel.invokeMethod<Uint8List>(
        'readFileHeader',
        {'uri': pathOrUri, 'length': maxBytes},
      );
      return result;
    } catch (_) {
      return null;
    }
  }
}
