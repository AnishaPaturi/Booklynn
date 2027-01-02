import 'package:reading_sanctuary_app/core/account_preferences.dart';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../../../../core/network/api_config.dart';
import '../models/audio_position.dart';

abstract class AudiobookRepository {
  Future<AudioPosition?> getPosition({
    required String bookId,
    required String fileId,
  });

  Future<AudioPosition> savePosition({
    required String bookId,
    required String fileId,
    required AudioPosition position,
    required bool isCompleted,
  });

  Future<void> resetPosition({
    required String bookId,
    required String fileId,
  });
}

String localAudioPositionKey(String fileId) =>
    'booklynn_audio_position_$fileId';

class HttpAudiobookRepository implements AudiobookRepository {
  final String baseUrl;
  final String? Function() tokenProvider;

  HttpAudiobookRepository({
    String? baseUrl,
    required this.tokenProvider,
  }) : baseUrl = baseUrl ?? _resolveBaseUrl();

  static String _resolveBaseUrl() => ApiConfig.baseUrl;

  Map<String, String> _headers() {
    final token = tokenProvider();
    return {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
  }

  @override
  Future<AudioPosition?> getPosition({
    required String bookId,
    required String fileId,
  }) async {
    if ((bookId.startsWith('local_') || fileId.startsWith('/') ||
        fileId.startsWith('content://') || fileId.startsWith('ios-folder://'))) {
      final prefs = await AccountPreferences.getInstance();
      final value = prefs.getString(localAudioPositionKey(fileId));
      return value == null
          ? null
          : AudioPosition.fromJson(jsonDecode(value) as Map<String, dynamic>);
    }
    try {
      final res = await http.get(
        Uri.parse('$baseUrl/books/$bookId/files/$fileId/audio-position'),
        headers: _headers(),
      );
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        return AudioPosition.fromJson(data);
      }
      return null;
    } catch (e) {
      debugPrint('Error fetching audio position: $e');
      return null;
    }
  }

  @override
  Future<AudioPosition> savePosition({
    required String bookId,
    required String fileId,
    required AudioPosition position,
    required bool isCompleted,
  }) async {
    final payload = {
      'positionMs': position.positionMs,
      'durationMs': position.durationMs,
      'playbackSpeed': position.playbackSpeed,
      'isCompleted': isCompleted,
    };
    if ((bookId.startsWith('local_') || fileId.startsWith('/') ||
        fileId.startsWith('content://') || fileId.startsWith('ios-folder://'))) {
      final prefs = await AccountPreferences.getInstance();
      await prefs.setString(
          localAudioPositionKey(fileId), jsonEncode(position.toJson()));
      return position;
    }
    final res = await http.put(
      Uri.parse('$baseUrl/books/$bookId/files/$fileId/audio-position'),
      headers: _headers(),
      body: jsonEncode(payload),
    );
    if (res.statusCode >= 200 && res.statusCode < 300) {
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      return AudioPosition.fromJson(data);
    }
    throw Exception('Failed to save audio position (HTTP ${res.statusCode})');
  }

  @override
  Future<void> resetPosition({
    required String bookId,
    required String fileId,
  }) async {
    if ((bookId.startsWith('local_') || fileId.startsWith('/') ||
        fileId.startsWith('content://') || fileId.startsWith('ios-folder://'))) {
      final prefs = await AccountPreferences.getInstance();
      await prefs.remove(localAudioPositionKey(fileId));
      return;
    }
    final res = await http.delete(
      Uri.parse('$baseUrl/books/$bookId/files/$fileId/audio-position'),
      headers: _headers(),
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception(
          'Failed to reset audio position (HTTP ${res.statusCode})');
    }
  }
}
