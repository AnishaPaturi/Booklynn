import 'package:flutter/services.dart';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:reading_sanctuary_app/core/account_preferences.dart';
import '../../../../core/network/api_config.dart';
import '../../../../core/services/ios_widget_service.dart';
import '../models/reader_annotations.dart';
import '../models/reader_position.dart';

abstract class ReaderRepository {
  Future<void> saveLocalPosition({
    required String bookId,
    required String fileId,
    required ReaderPosition position,
  }) async {}

  Future<ReaderPosition?> getPosition({
    required String bookId,
    required String fileId,
  });

  Future<ReaderPosition> savePosition({
    required String bookId,
    required String fileId,
    required ReaderPosition position,
  });

  Future<void> resetPosition({
    required String bookId,
    required String fileId,
  });

  Future<List<ReaderBookmark>> getBookmarks({required String bookId});

  Future<ReaderBookmark> createBookmark({
    required String bookId,
    required String bookFileId,
    required String locationType,
    required String locationValue,
    int? pageNumber,
    String? label,
    String? note,
  });

  Future<void> deleteBookmark({
    required String bookId,
    required String bookmarkId,
  });

  Future<List<ReaderHighlight>> getHighlights({required String bookId});

  Future<ReaderHighlight> createHighlight({
    required String bookId,
    required String bookFileId,
    required String selectedText,
    required String locationType,
    required String startLocation,
    required String endLocation,
    int? pageNumber,
    ReaderHighlightColor color = ReaderHighlightColor.yellow,
    String? annotationNote,
  });

  Future<void> deleteHighlight({
    required String bookId,
    required String highlightId,
  });

  Future<List<ReaderBookNote>> getNotes({required String bookId});

  Future<ReaderBookNote> createNote({
    required String bookId,
    required String title,
    required String content,
  });

  Future<void> deleteNote({
    required String bookId,
    required String noteId,
  });
}

class HttpReaderRepository implements ReaderRepository {
  final String baseUrl;
  final String? Function() tokenProvider;

  HttpReaderRepository({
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

  static const String _localProgressPrefix = 'sanctuary_reader_pos_';

  @override
  Future<void> saveLocalPosition({
    required String bookId,
    required String fileId,
    required ReaderPosition position,
  }) async {
    try {
      final prefs = await AccountPreferences.getInstance();
      await prefs.setString(
          '$_localProgressPrefix$fileId', jsonEncode(position.toJson()));
      await prefs.setString(
        '$_localProgressPrefix${fileId}_ts',
        DateTime.now().millisecondsSinceEpoch.toString(),
      );
      if (!kIsWeb &&
          defaultTargetPlatform == TargetPlatform.android &&
          (fileId.startsWith('/') || fileId.startsWith('content://')) &&
          position.locationType == 'PDF_PAGE') {
        await const MethodChannel('booklynn/launcher_widgets')
            .invokeMethod<void>('refreshPdf');
      }
    } catch (e) {
      debugPrint('Error saving local position: $e');
    }
  }

  Future<ReaderPosition?> _mergeIosWidgetPosition(
    String fileId,
    ReaderPosition? basePosition,
    int localUpdatedAtMs,
  ) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.iOS) {
      return basePosition;
    }
    final widgetPos = await IOSWidgetService.getWidgetReaderPosition(fileId);
    if (widgetPos == null) return basePosition;
    final page = (widgetPos['page'] as num?)?.toInt();
    if (page == null || page < 1) return basePosition;
    final updatedAtMs = (widgetPos['updatedAtMs'] as num?)?.toInt() ?? 0;
    if (basePosition != null && localUpdatedAtMs >= updatedAtMs) {
      return basePosition;
    }
    final totalPages =
        (widgetPos['totalPages'] as num?)?.toInt() ?? basePosition?.totalPages;
    final format = (widgetPos['format'] as String? ?? 'PDF').toUpperCase();
    final progress = (widgetPos['progress'] as num?)?.toDouble() ??
        (totalPages != null && totalPages > 0
            ? (page * 100.0 / totalPages).clamp(0.0, 100.0)
            : basePosition?.progressPercentage ?? 0.0);
    return ReaderPosition(
      spineIndex: (widgetPos['spineIndex'] as num?)?.toInt(),
      textAnchor: widgetPos['textAnchor'] as String?,
      locationType: format == 'EPUB' ? 'EPUB_WIDGET_ANCHOR' : 'PDF_PAGE',
      locationValue: format == 'EPUB' ? 'widget:${page - 1}' : 'page=$page',
      pageNumber: page,
      totalPages: totalPages,
      progressPercentage: progress,
    );
  }

  @override
  Future<ReaderPosition?> getPosition({
    required String bookId,
    required String fileId,
  }) async {
    ReaderPosition? localPosition;
    var localUpdatedAtMs = 0;
    try {
      final prefs = await AccountPreferences.getInstance();
      if ((fileId.startsWith('/') || fileId.startsWith('content://')))
        await prefs.reload();
      final str = prefs.getString('$_localProgressPrefix$fileId');
      if (str != null && str.isNotEmpty) {
        localPosition =
            ReaderPosition.fromJson(jsonDecode(str) as Map<String, dynamic>);
      }
      localUpdatedAtMs = int.tryParse(
              prefs.getString('$_localProgressPrefix${fileId}_ts') ?? '') ??
          0;
    } catch (_) {}

    if (bookId.startsWith('local_') || fileId.startsWith('/') ||
        fileId.startsWith('content://')) {
      return _mergeIosWidgetPosition(fileId, localPosition, localUpdatedAtMs);
    }

    try {
      // 1. Try unified reading-progress endpoint
      final progressRes = await http.get(
        Uri.parse('$baseUrl/reading-progress/$fileId'),
        headers: _headers(),
      ).timeout(const Duration(seconds: 3));
      if (progressRes.statusCode == 200 && progressRes.body.isNotEmpty) {
        final data = jsonDecode(progressRes.body) as Map<String, dynamic>;
        final remoteTime = DateTime.tryParse(
                    (data['clientUpdatedAt'] ?? data['updatedAt'] ?? '')
                        .toString())
                ?.millisecondsSinceEpoch ??
            0;
        if (localPosition != null &&
            (localUpdatedAtMs > remoteTime ||
                (localPosition.locationType == 'EPUB_CFI' &&
                    !(data['epubCfi']?.toString().startsWith('epubcfi(') ??
                        false)))) {
          return await _mergeIosWidgetPosition(
              fileId, localPosition, localUpdatedAtMs);
        }
        final rp = ReaderPosition(
          locationType: data['format'] == 'EPUB' ? 'EPUB_CFI' : 'PDF_PAGE',
          locationValue:
              data['epubCfi']?.toString() ?? 'page=${data['currentPage'] ?? 1}',
          pageNumber: (data['currentPage'] as num?)?.toInt(),
          totalPages: (data['totalPages'] as num?)?.toInt(),
          progressPercentage:
              (data['progressPercentage'] as num?)?.toDouble() ?? 0.0,
        );
        await saveLocalPosition(bookId: bookId, fileId: fileId, position: rp);
        return await _mergeIosWidgetPosition(fileId, rp, remoteTime);
      }

      // 2. Fallback to books/.../reading-position endpoint
      final res = await http.get(
        Uri.parse('$baseUrl/books/$bookId/files/$fileId/reading-position'),
        headers: _headers(),
      );
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        final rp = ReaderPosition.fromJson(data);
        await saveLocalPosition(bookId: bookId, fileId: fileId, position: rp);
        return await _mergeIosWidgetPosition(fileId, rp, localUpdatedAtMs);
      }
    } catch (e) {
      debugPrint('Error fetching position: $e');
    }

    return _mergeIosWidgetPosition(fileId, localPosition, localUpdatedAtMs);
  }

  @override
  Future<ReaderPosition> savePosition({
    required String bookId,
    required String fileId,
    required ReaderPosition position,
  }) async {
    // 1. Save local immediately
    await saveLocalPosition(bookId: bookId, fileId: fileId, position: position);

    if (bookId.startsWith('local_')) {
      if (!kIsWeb &&
          defaultTargetPlatform == TargetPlatform.android &&
          position.locationType == 'EPUB_CFI') {
        try {
          await const MethodChannel('booklynn/launcher_widgets')
              .invokeMethod<void>('refreshPdf');
        } on PlatformException catch (_) {
          // The saved location remains available even when refresh fails.
        } on MissingPluginException catch (_) {}
      }
      return position;
    }

    // 2. Call unified /reading-progress endpoint
    try {
      final format = switch (position.locationType) {
        'EPUB_CFI' => 'EPUB',
        'DOCX_ANCHOR' => 'DOCX',
        'TXT_ANCHOR' => 'TXT',
        _ => 'PDF',
      };
      final progressPayload = {
        'format': format,
        'currentPage': position.pageNumber,
        'totalPages': position.totalPages,
        'epubCfi':
            position.locationType == 'EPUB_CFI' ? position.locationValue : null,
        'progressPercentage': position.progressPercentage,
        'positionData': '{}',
        'clientUpdatedAt': DateTime.now().toUtc().toIso8601String(),
      };
      await http.put(
        Uri.parse('$baseUrl/reading-progress/$fileId'),
        headers: _headers(),
        body: jsonEncode(progressPayload),
      );
    } catch (_) {}

    // 3. Call legacy reading-position endpoint
    try {
      final res = await http.put(
        Uri.parse('$baseUrl/books/$bookId/files/$fileId/reading-position'),
        headers: _headers(),
        body: jsonEncode(position.toJson()),
      );
      if (res.statusCode >= 200 && res.statusCode < 300) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        return ReaderPosition.fromJson(data);
      }
    } catch (_) {}

    return position;
  }

  @override
  Future<void> resetPosition({
    required String bookId,
    required String fileId,
  }) async {
    try {
      final prefs = await AccountPreferences.getInstance();
      await prefs.remove('$_localProgressPrefix$fileId');
    } catch (_) {}
    if (bookId.startsWith('local_')) return;

    try {
      await http.delete(
        Uri.parse('$baseUrl/reading-progress/$fileId'),
        headers: _headers(),
      );
    } catch (_) {}

    try {
      await http.delete(
        Uri.parse('$baseUrl/books/$bookId/files/$fileId/reading-position'),
        headers: _headers(),
      );
    } catch (_) {}
  }

  @override
  Future<List<ReaderBookmark>> getBookmarks({required String bookId}) async {
    try {
      final res = await http.get(
        Uri.parse('$baseUrl/books/$bookId/bookmarks'),
        headers: _headers(),
      );
      if (res.statusCode == 200) {
        final list = jsonDecode(res.body) as List<dynamic>;
        return list
            .map((e) => ReaderBookmark.fromJson(e as Map<String, dynamic>))
            .toList();
      }
      return [];
    } catch (_) {
      return [];
    }
  }

  @override
  Future<ReaderBookmark> createBookmark({
    required String bookId,
    required String bookFileId,
    required String locationType,
    required String locationValue,
    int? pageNumber,
    String? label,
    String? note,
  }) async {
    final body = {
      'bookFileId': bookFileId,
      'locationType': locationType,
      'locationValue': locationValue,
      if (pageNumber != null) 'pageNumber': pageNumber,
      if (label != null) 'label': label,
      if (note != null) 'note': note,
    };
    final res = await http.post(
      Uri.parse('$baseUrl/books/$bookId/bookmarks'),
      headers: _headers(),
      body: jsonEncode(body),
    );
    if (res.statusCode == 201 || res.statusCode == 200) {
      return ReaderBookmark.fromJson(
          jsonDecode(res.body) as Map<String, dynamic>);
    }
    throw Exception('Failed to create bookmark (HTTP ${res.statusCode})');
  }

  @override
  Future<void> deleteBookmark(
      {required String bookId, required String bookmarkId}) async {
    await http.delete(
      Uri.parse('$baseUrl/books/$bookId/bookmarks/$bookmarkId'),
      headers: _headers(),
    );
  }

  @override
  Future<List<ReaderHighlight>> getHighlights({required String bookId}) async {
    try {
      final res = await http.get(
        Uri.parse('$baseUrl/books/$bookId/highlights'),
        headers: _headers(),
      );
      if (res.statusCode == 200) {
        final list = jsonDecode(res.body) as List<dynamic>;
        return list
            .map((e) => ReaderHighlight.fromJson(e as Map<String, dynamic>))
            .toList();
      }
      return [];
    } catch (_) {
      return [];
    }
  }

  @override
  Future<ReaderHighlight> createHighlight({
    required String bookId,
    required String bookFileId,
    required String selectedText,
    required String locationType,
    required String startLocation,
    required String endLocation,
    int? pageNumber,
    ReaderHighlightColor color = ReaderHighlightColor.yellow,
    String? annotationNote,
  }) async {
    final body = {
      'bookFileId': bookFileId,
      'selectedText': selectedText,
      'locationType': locationType,
      'startLocation': startLocation,
      'endLocation': endLocation,
      if (pageNumber != null) 'pageNumber': pageNumber,
      'color': color.nameUpper,
      if (annotationNote != null) 'annotationNote': annotationNote,
    };
    final res = await http.post(
      Uri.parse('$baseUrl/books/$bookId/highlights'),
      headers: _headers(),
      body: jsonEncode(body),
    );
    if (res.statusCode == 201 || res.statusCode == 200) {
      return ReaderHighlight.fromJson(
          jsonDecode(res.body) as Map<String, dynamic>);
    }
    throw Exception('Failed to create highlight (HTTP ${res.statusCode})');
  }

  @override
  Future<void> deleteHighlight(
      {required String bookId, required String highlightId}) async {
    await http.delete(
      Uri.parse('$baseUrl/books/$bookId/highlights/$highlightId'),
      headers: _headers(),
    );
  }

  @override
  Future<List<ReaderBookNote>> getNotes({required String bookId}) async {
    try {
      final res = await http.get(
        Uri.parse('$baseUrl/books/$bookId/notes'),
        headers: _headers(),
      );
      if (res.statusCode == 200) {
        final list = jsonDecode(res.body) as List<dynamic>;
        return list
            .map((e) => ReaderBookNote.fromJson(e as Map<String, dynamic>))
            .toList();
      }
      return [];
    } catch (_) {
      return [];
    }
  }

  @override
  Future<ReaderBookNote> createNote({
    required String bookId,
    required String title,
    required String content,
  }) async {
    final body = {
      'title': title,
      'content': content,
    };
    final res = await http.post(
      Uri.parse('$baseUrl/books/$bookId/notes'),
      headers: _headers(),
      body: jsonEncode(body),
    );
    if (res.statusCode == 201 || res.statusCode == 200) {
      return ReaderBookNote.fromJson(
          jsonDecode(res.body) as Map<String, dynamic>);
    }
    throw Exception('Failed to create note (HTTP ${res.statusCode})');
  }

  @override
  Future<void> deleteNote(
      {required String bookId, required String noteId}) async {
    await http.delete(
      Uri.parse('$baseUrl/books/$bookId/notes/$noteId'),
      headers: _headers(),
    );
  }
}
