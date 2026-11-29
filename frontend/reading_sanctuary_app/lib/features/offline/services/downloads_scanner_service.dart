import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';
import '../domain/models/download_task.dart';
import 'download_manager.dart';

enum DownloadsScanStatus {
  success,
  directoryNotFound,
  permissionDenied,
  error,
}

class DownloadsScanResult {
  final DownloadsScanStatus status;
  final List<DownloadTask> discoveredTasks;
  final String? scannedPath;
  final String? errorMessage;

  const DownloadsScanResult({
    required this.status,
    this.discoveredTasks = const [],
    this.scannedPath,
    this.errorMessage,
  });

  bool get isSuccess => status == DownloadsScanStatus.success;
  bool get isPermissionDenied => status == DownloadsScanStatus.permissionDenied;
  int get count => discoveredTasks.length;
}

class DownloadsScannerService extends ChangeNotifier {
  static const Uuid _uuid = Uuid();

  static const Set<String> defaultSupportedFormats = {
    'epub',
    'pdf',
    'mobi',
    'azw3',
    'fb2',
    'txt',
    'doc',
    'docx',
    'rtf',
    'mp3',
    'm4b',
    'm4a',
  };

  final DownloadManager downloadManager;
  final Set<String> supportedFormats;
  final String? customDownloadsPath;

  bool _isScanning = false;
  DownloadsScanResult? _lastResult;

  DownloadsScannerService({
    required this.downloadManager,
    this.supportedFormats = defaultSupportedFormats,
    this.customDownloadsPath,
  });

  bool get isScanning => _isScanning;
  DownloadsScanResult? get lastResult => _lastResult;

  /// Resolves the device's Downloads directory path across platforms.
  Future<String?> resolveDownloadsDirectoryPath() async {
    if (customDownloadsPath != null && customDownloadsPath!.isNotEmpty) {
      return customDownloadsPath;
    }

    // Direct environment paths checked first to avoid platform channel delays
    if (!kIsWeb && Platform.isWindows) {
      final userProfile = Platform.environment['USERPROFILE'];
      if (userProfile != null) {
        final d = Directory('$userProfile\\Downloads');
        if (d.existsSync()) {
          return d.path;
        }
      }
    }

    if (!kIsWeb && (Platform.isMacOS || Platform.isLinux)) {
      final home = Platform.environment['HOME'];
      if (home != null) {
        final d = Directory('$home/Downloads');
        if (d.existsSync()) {
          return d.path;
        }
      }
    }

    if (!kIsWeb && Platform.isAndroid) {
      final candidates = [
        '/storage/emulated/0/Download',
        '/sdcard/Download',
        '/storage/emulated/0/Downloads',
        ..._discoverSdCardDownloadPaths(),
      ];
      for (final p in candidates) {
        try {
          final d = Directory(p);
          if (d.existsSync()) {
            return d.path;
          }
        } catch (_) {}
      }
    }

    try {
      final dir = await getDownloadsDirectory().timeout(const Duration(milliseconds: 300));
      if (dir != null && await dir.exists()) {
        return dir.path;
      }
    } catch (_) {}

    return null;
  }

  /// Resolves all accessible Download folders (primary + removable SD card volumes).
  Future<List<String>> resolveAllDownloadsDirectoryPaths({
    String? overridePath,
  }) async {
    if (overridePath != null && overridePath.trim().isNotEmpty) {
      return [overridePath];
    }
    if (customDownloadsPath != null && customDownloadsPath!.isNotEmpty) {
      return [customDownloadsPath!];
    }

    final paths = <String>[];
    final seen = <String>{};

    final primary = await resolveDownloadsDirectoryPath();
    if (primary != null && seen.add(primary.toLowerCase())) {
      paths.add(primary);
    }

    if (!kIsWeb && Platform.isAndroid) {
      for (final sdPath in _discoverSdCardDownloadPaths()) {
        if (seen.add(sdPath.toLowerCase())) {
          paths.add(sdPath);
        }
      }
    }

    return paths;
  }

  List<String> _discoverSdCardDownloadPaths() {
    final results = <String>[];
    try {
      final storageRoot = Directory('/storage');
      if (!storageRoot.existsSync()) return results;
      for (final entry in storageRoot.listSync(followLinks: false)) {
        if (entry is! Directory) continue;
        final name = entry.uri.pathSegments.where((s) => s.isNotEmpty).lastOrNull ?? '';
        if (name.isEmpty || name == 'emulated' || name == 'self') continue;
        for (final sub in const ['Download', 'Downloads']) {
          final candidate = Directory('${entry.path}/$sub');
          try {
            if (candidate.existsSync()) {
              results.add(candidate.path);
            }
          } catch (_) {}
        }
      }
    } catch (_) {}
    return results;
  }

  /// Scans the device's Downloads directories (including accessible SD card Download folders)
  /// off the UI thread for supported ebooks and audiobooks.
  /// Automatically registers discovered files in [DownloadManager] while avoiding duplicates.
  /// Never moves or modifies the original files.
  /// Never fabricates download dates for discovered files.
  Future<DownloadsScanResult> scanDownloadsFolder({
    String? overridePath,
  }) async {
    if (_isScanning) {
      return _lastResult ??
          const DownloadsScanResult(status: DownloadsScanStatus.error);
    }

    _isScanning = true;
    notifyListeners();

    try {
      final targetPaths =
          await resolveAllDownloadsDirectoryPaths(overridePath: overridePath);

      if (targetPaths.isEmpty) {
        _lastResult = const DownloadsScanResult(
          status: DownloadsScanStatus.directoryNotFound,
          errorMessage: 'Downloads directory could not be located on this device.',
        );
        return _lastResult!;
      }

      final targetPath = targetPaths.first;
      final existingPaths = <String>[];
      bool anyPermissionDenied = false;
      String? lastPermError;

      for (final p in targetPaths) {
        final dir = Directory(p);
        if (!await dir.exists()) continue;
        try {
          dir.listSync(followLinks: false);
          existingPaths.add(p);
        } on FileSystemException catch (e) {
          anyPermissionDenied = true;
          lastPermError = e.message;
        }
      }

      if (existingPaths.isEmpty) {
        if (anyPermissionDenied) {
          _lastResult = DownloadsScanResult(
            status: DownloadsScanStatus.permissionDenied,
            scannedPath: targetPath,
            errorMessage: 'Storage access denied: $lastPermError',
          );
          return _lastResult!;
        }
        _lastResult = DownloadsScanResult(
          status: DownloadsScanStatus.directoryNotFound,
          scannedPath: targetPath,
          errorMessage: 'Directory "$targetPath" does not exist.',
        );
        return _lastResult!;
      }

      final normalizedExts = supportedFormats
          .map((e) => e.toLowerCase().replaceAll('.', ''))
          .toSet();

      final rawItems = kIsWeb
          ? _traverseDownloadsDirectories(existingPaths, normalizedExts)
          : await Isolate.run(
              () => _traverseDownloadsDirectories(existingPaths, normalizedExts),
            );

      final now = DateTime.now();
      final discovered = <DownloadTask>[
        for (final item in rawItems)
          DownloadTask(
            fileId: _uuid.v5(
              Namespace.url.value,
              'downloads:${item.path.replaceAll('\\', '/')}',
            ),
            bookId: _uuid.v5(
              Namespace.url.value,
              'downloads:${item.path.replaceAll('\\', '/')}',
            ),
            bookTitle: _cleanTitleFromFileName(item.name, item.ext),
            fileName: item.name,
            format: item.ext.toUpperCase(),
            localPath: item.path,
            totalBytes: item.size,
            downloadedBytes: item.size,
            status: DownloadStatus.downloaded,
            source: DownloadSource.folderDiscovered,
            isDiscovered: true,
            discoveredAt: now,
            fileLastModified: item.modified,
            downloadedAt: null, // Never fabricate download dates!
          ),
      ];

      // Register with DownloadManager to merge and prevent duplicates
      await downloadManager.registerDiscoveredBooks(discovered);

      _lastResult = DownloadsScanResult(
        status: DownloadsScanStatus.success,
        discoveredTasks: discovered,
        scannedPath: targetPath,
      );

      return _lastResult!;
    } catch (e) {
      debugPrint('DownloadsScannerService scan error: $e');
      _lastResult = DownloadsScanResult(
        status: DownloadsScanStatus.error,
        errorMessage: e.toString(),
      );
      return _lastResult!;
    } finally {
      _isScanning = false;
      notifyListeners();
    }
  }

  static List<_DiscoveredRawDownload> _traverseDownloadsDirectories(
    List<String> rootPaths,
    Set<String> normalizedExts,
  ) {
    const ignoredFolders = {
      'node_modules',
      '.git',
      'build',
      'appdata',
      'programs',
      'temp',
      'cache',
      'windows',
      'system32',
    };
    const maxDepth = 6;
    const maxDiscoveredFiles = 5000;

    final discovered = <_DiscoveredRawDownload>[];
    final visited = <String>{};

    for (final root in rootPaths) {
      if (discovered.length >= maxDiscoveredFiles) break;
      final queue = <Directory>[Directory(root)];
      int depth = 0;

      while (queue.isNotEmpty &&
          depth < maxDepth &&
          discovered.length < maxDiscoveredFiles) {
        final currentLevel = List<Directory>.from(queue);
        queue.clear();
        depth++;

        for (final currentDir in currentLevel) {
          if (!visited.add(currentDir.path.toLowerCase())) continue;
          if (discovered.length >= maxDiscoveredFiles) break;

          try {
            final entities = currentDir.listSync(followLinks: false);
            for (final entity in entities) {
              if (discovered.length >= maxDiscoveredFiles) break;

              final basename = entity.uri.pathSegments
                      .where((s) => s.isNotEmpty)
                      .lastOrNull ??
                  '';

              if (basename.startsWith('.') ||
                  ignoredFolders.contains(basename.toLowerCase())) {
                continue;
              }

              if (entity is Directory) {
                queue.add(entity);
              } else if (entity is File) {
                final dotIndex = basename.lastIndexOf('.');
                if (dotIndex > 0 && dotIndex < basename.length - 1) {
                  final ext = basename.substring(dotIndex + 1).toLowerCase();
                  if (normalizedExts.contains(ext)) {
                    try {
                      final stat = entity.statSync();
                      if (stat.size <= 0) continue;
                      discovered.add(
                        _DiscoveredRawDownload(
                          path: entity.path,
                          name: basename,
                          ext: ext,
                          size: stat.size,
                          modified: stat.modified,
                        ),
                      );
                    } catch (_) {}
                  }
                }
              }
            }
          } catch (_) {}
        }
      }
    }

    return discovered;
  }

  String _cleanTitleFromFileName(String fileName, String ext) {
    var title = fileName.substring(0, fileName.length - (ext.length + 1));
    title = title.replaceAll(RegExp(r'[_\-]+'), ' ').trim();
    if (title.isEmpty) return fileName;
    // Capitalize words
    return title.split(' ').map((word) {
      if (word.isEmpty) return '';
      return word[0].toUpperCase() + word.substring(1);
    }).join(' ');
  }
}

class _DiscoveredRawDownload {
  final String path;
  final String name;
  final String ext;
  final int size;
  final DateTime modified;

  const _DiscoveredRawDownload({
    required this.path,
    required this.name,
    required this.ext,
    required this.size,
    required this.modified,
  });
}
