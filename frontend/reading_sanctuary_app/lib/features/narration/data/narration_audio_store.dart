import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

class NarrationAudioEntry {
  final String segmentId;
  final String voiceId;
  final String filePath;
  final int durationMs;
  final List<Map<String, dynamic>> wordTimings;

  const NarrationAudioEntry({
    required this.segmentId,
    required this.voiceId,
    required this.filePath,
    required this.durationMs,
    this.wordTimings = const [],
  });

  Map<String, dynamic> toJson() => {
        'segmentId': segmentId,
        'voiceId': voiceId,
        'filePath': filePath,
        'durationMs': durationMs,
        'wordTimings': wordTimings,
      };

  factory NarrationAudioEntry.fromJson(Map<String, dynamic> json) =>
      NarrationAudioEntry(
        segmentId: json['segmentId']?.toString() ?? '',
        voiceId: json['voiceId']?.toString() ?? '',
        filePath: json['filePath']?.toString() ?? '',
        durationMs: (json['durationMs'] as num?)?.toInt() ?? 0,
        wordTimings: ((json['wordTimings'] as List?) ?? const [])
            .whereType<Map>()
            .map((m) => Map<String, dynamic>.from(m))
            .toList(),
      );
}

class NarrationOfflineStatus {
  final int preparedSegments;
  final int totalSegments;
  final int estimatedBytes;

  const NarrationOfflineStatus({
    this.preparedSegments = 0,
    this.totalSegments = 0,
    this.estimatedBytes = 0,
  });

  bool get hasPrepared => preparedSegments > 0;
  bool get complete => totalSegments > 0 && preparedSegments >= totalSegments;
}

/// Account-scoped device audio cache for prepared AI Multi-Voice narration.
/// Audio stays on the user's device; PostgreSQL only stores metadata.
class NarrationAudioStore {
  final String accountId;

  NarrationAudioStore({String? accountId}) : accountId = accountId ?? 'local';

  Future<Directory?> _documentDirectory(String documentId) async {
    if (kIsWeb) return null;
    try {
      final root = await getApplicationSupportDirectory();
      final safeAccount =
          accountId.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
      final safeDoc = documentId.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
      final dir = Directory(
          '${root.path}/narration_cache/$safeAccount/$safeDoc');
      if (!await dir.exists()) await dir.create(recursive: true);
      return dir;
    } catch (_) {
      return null;
    }
  }

  String _fileKey(String segmentId, String voiceId) {
    final safeSeg = segmentId.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
    final voiceHash = voiceId.hashCode.toUnsigned(32).toRadixString(16);
    return '${safeSeg}_$voiceHash.mp3';
  }

  Future<File?> _indexFile(String documentId) async {
    final dir = await _documentDirectory(documentId);
    if (dir == null) return null;
    return File('${dir.path}/index.json');
  }

  Future<Map<String, NarrationAudioEntry>> _readIndex(
      String documentId) async {
    final file = await _indexFile(documentId);
    if (file == null || !await file.exists()) return {};
    try {
      final raw = jsonDecode(await file.readAsString());
      if (raw is! Map) return {};
      final out = <String, NarrationAudioEntry>{};
      for (final entry in raw.entries) {
        if (entry.value is Map) {
          out[entry.key.toString()] = NarrationAudioEntry.fromJson(
              Map<String, dynamic>.from(entry.value as Map));
        }
      }
      return out;
    } catch (_) {
      return {};
    }
  }

  Future<void> _writeIndex(
    String documentId,
    Map<String, NarrationAudioEntry> index,
  ) async {
    final file = await _indexFile(documentId);
    if (file == null) return;
    try {
      await file.writeAsString(jsonEncode(
        index.map((key, value) => MapEntry(key, value.toJson())),
      ));
    } catch (_) {}
  }

  String _key(String segmentId, String voiceId) => '$segmentId|$voiceId';

  Future<NarrationAudioEntry?> get(String documentId, String segmentId,
      String voiceId) async {
    if (kIsWeb) return null;
    final index = await _readIndex(documentId);
    final entry = index[_key(segmentId, voiceId)];
    if (entry == null) return null;
    if (!await File(entry.filePath).exists()) return null;
    return entry;
  }

  Future<NarrationAudioEntry?> save({
    required String documentId,
    required String segmentId,
    required String voiceId,
    required Uint8List bytes,
    required int durationMs,
    List<Map<String, dynamic>> wordTimings = const [],
  }) async {
    if (kIsWeb) return null;
    final dir = await _documentDirectory(documentId);
    if (dir == null) return null;
    try {
      final file = File('${dir.path}/${_fileKey(segmentId, voiceId)}');
      await file.writeAsBytes(bytes, flush: true);
      final entry = NarrationAudioEntry(
        segmentId: segmentId,
        voiceId: voiceId,
        filePath: file.path,
        durationMs: durationMs,
        wordTimings: wordTimings,
      );
      final index = await _readIndex(documentId);
      index[_key(segmentId, voiceId)] = entry;
      await _writeIndex(documentId, index);
      return entry;
    } catch (_) {
      return null;
    }
  }

  Future<void> invalidateSegment(String documentId, String segmentId) async {
    if (kIsWeb) return;
    final index = await _readIndex(documentId);
    final keys = index.keys
        .where((k) => k.startsWith('$segmentId|'))
        .toList(growable: false);
    if (keys.isEmpty) return;
    for (final key in keys) {
      final entry = index.remove(key);
      if (entry == null) continue;
      try {
        final file = File(entry.filePath);
        if (await file.exists()) await file.delete();
      } catch (_) {}
    }
    await _writeIndex(documentId, index);
  }

  Future<void> invalidateSpeaker(
    String documentId,
    Iterable<String> segmentIds,
  ) async {
    for (final id in segmentIds) {
      await invalidateSegment(documentId, id);
    }
  }

  Future<NarrationOfflineStatus> status(
    String documentId,
    List<String> segmentIds,
    String Function(String segmentId) voiceFor,
  ) async {
    if (kIsWeb) {
      return NarrationOfflineStatus(totalSegments: segmentIds.length);
    }
    final index = await _readIndex(documentId);
    var prepared = 0;
    var bytes = 0;
    for (final id in segmentIds) {
      final entry = index[_key(id, voiceFor(id))];
      if (entry == null) continue;
      try {
        final file = File(entry.filePath);
        if (!await file.exists()) continue;
        prepared++;
        bytes += await file.length();
      } catch (_) {}
    }
    return NarrationOfflineStatus(
      preparedSegments: prepared,
      totalSegments: segmentIds.length,
      estimatedBytes: bytes,
    );
  }

  Future<void> removeDocument(String documentId) async {
    if (kIsWeb) return;
    try {
      final dir = await _documentDirectory(documentId);
      if (dir != null && await dir.exists()) {
        await dir.delete(recursive: true);
      }
    } catch (_) {}
  }

  Future<void> removePreparedAudio(String documentId) async {
    if (kIsWeb) return;
    try {
      final dir = await _documentDirectory(documentId);
      if (dir == null) return;
      for (final entity in await dir.list().toList()) {
        if (entity is File && entity.path.endsWith('.mp3')) {
          await entity.delete();
        }
      }
      final index = File('${dir.path}/index.json');
      if (await index.exists()) await index.delete();
    } catch (_) {}
  }

  /// Offline analysis cache: extracted chapters, validated segments and cast.
  Future<void> saveDocumentCache(
    String documentId,
    Map<String, dynamic> data,
  ) async {
    if (kIsWeb) return;
    final dir = await _documentDirectory(documentId);
    if (dir == null) return;
    try {
      await File('${dir.path}/document.json')
          .writeAsString(jsonEncode(data), flush: true);
    } catch (_) {}
  }

  Future<Map<String, dynamic>?> loadDocumentCache(String documentId) async {
    if (kIsWeb) return null;
    try {
      final dir = await _documentDirectory(documentId);
      if (dir == null) return null;
      final file = File('${dir.path}/document.json');
      if (!await file.exists()) return null;
      final raw = jsonDecode(await file.readAsString());
      return raw is Map ? Map<String, dynamic>.from(raw) : null;
    } catch (_) {
      return null;
    }
  }
}
