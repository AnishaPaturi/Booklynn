import 'dart:convert';
import 'dart:typed_data';

import '../../../core/network/api_client.dart';
import '../domain/narration_models.dart';

class NarrationChunkResponse {
  final List<NarrationSegment> segments;
  final List<NarrationCastMember> characters;
  final String documentType;
  final String perspective;
  final String analysisSource;
  final bool provisional;
  final bool cacheHit;
  final bool aiFallback;
  final bool persisted;
  final String? message;

  const NarrationChunkResponse({
    required this.segments,
    required this.characters,
    required this.documentType,
    required this.perspective,
    required this.analysisSource,
    this.provisional = true,
    this.cacheHit = false,
    this.aiFallback = false,
    this.persisted = false,
    this.message,
  });
}

class NarrationDocumentAnalysis {
  final String documentType;
  final String narrativeStyle;
  final List<NarrationCastMember> characters;
  final List<String> povCharacters;
  final String analysisSource;
  final bool aiUsed;
  final bool persisted;
  final String? message;

  const NarrationDocumentAnalysis({
    required this.documentType,
    required this.narrativeStyle,
    required this.characters,
    this.povCharacters = const [],
    this.analysisSource = 'DETERMINISTIC',
    this.aiUsed = false,
    this.persisted = false,
    this.message,
  });
}

class SynthesizedNarrationAudio {
  final Uint8List bytes;
  final List<Map<String, dynamic>> wordTimings;
  final int durationMs;
  final bool cacheHit;
  final int costCharacters;
  final String? message;

  const SynthesizedNarrationAudio({
    required this.bytes,
    this.wordTimings = const [],
    this.durationMs = 0,
    this.cacheHit = false,
    this.costCharacters = 0,
    this.message,
  });
}

/// Thin client for the backend narration API. All methods fail soft so the
/// reader can fall back to deterministic/offline narration.
class NarrationRemoteService {
  final ApiClient client;
  NarrationRemoteService({required this.client});

  Future<NarrationDocumentAnalysis?> analyzeDocument({
    required String bookId,
    required String fileId,
    required String documentId,
    required String title,
    required List<ExtractedNarrationChapter> chapters,
    String? documentType,
    bool consentGranted = false,
  }) async {
    try {
      final res = await client.post('/narration/documents/analyze', body: {
        'bookId': bookId,
        'fileId': fileId,
        'documentId': documentId,
        'title': title,
        if (documentType != null) 'documentType': documentType,
        'consentGranted': consentGranted,
        'chapters': [
          for (final c in chapters)
            {
              'chapterIndex': c.chapterIndex,
              'chapterId': c.chapterId,
              'title': c.title,
              if (c.pageNumber != null) 'pageNumber': c.pageNumber,
              if (c.epubAnchor != null) 'epubAnchor': c.epubAnchor,
              'text': c.text,
            }
        ],
      });
      if (res is! Map) return null;
      final map = Map<String, dynamic>.from(res);
      return NarrationDocumentAnalysis(
        documentType: map['documentType']?.toString() ?? 'UNKNOWN',
        narrativeStyle: map['narrativeStyle']?.toString() ?? 'THIRD_PERSON',
        characters: ((map['characters'] as List?) ?? const [])
            .whereType<Map>()
            .map((m) =>
                NarrationCastMember.fromJson(Map<String, dynamic>.from(m)))
            .toList(),
        povCharacters: ((map['povCharacters'] as List?) ?? const [])
            .map((e) => e.toString())
            .toList(),
        analysisSource: map['analysisSource']?.toString() ?? 'DETERMINISTIC',
        aiUsed: map['aiUsed'] == true,
        persisted: map['persisted'] == true,
        message: map['message']?.toString(),
      );
    } catch (_) {
      return null;
    }
  }

  Future<NarrationChunkResponse?> analyzeChunk({
    required String bookId,
    required String fileId,
    required String documentId,
    required int chapterIndex,
    required String chapterId,
    required String? title,
    required int? pageNumber,
    required String? epubAnchor,
    required String text,
    required int offset,
    required int chunkIndex,
    String? documentType,
    List<NarrationCastMember> cast = const [],
    String? priorContext,
    bool consentGranted = false,
    bool useAi = true,
  }) async {
    try {
      final res = await client.post('/narration/chunks/analyze', body: {
        'bookId': bookId,
        'fileId': fileId,
        'documentId': documentId,
        'chapterIndex': chapterIndex,
        'chapterId': chapterId,
        if (title != null) 'title': title,
        if (pageNumber != null) 'pageNumber': pageNumber,
        if (epubAnchor != null) 'epubAnchor': epubAnchor,
        'text': text,
        'offset': offset,
        'chunkIndex': chunkIndex,
        if (documentType != null) 'documentType': documentType,
        'cast': cast.map((c) => c.toJson()).toList(),
        if (priorContext != null) 'priorContext': priorContext,
        'consentGranted': consentGranted,
        'useAi': useAi,
      });
      if (res is! Map) return null;
      final map = Map<String, dynamic>.from(res);
      if (map['status']?.toString() == 'EMPTY') return null;
      final segments = ((map['segments'] as List?) ?? const [])
          .whereType<Map>()
          .map((m) =>
              NarrationSegment.fromJson(Map<String, dynamic>.from(m)))
          .toList();
      return NarrationChunkResponse(
        segments: segments,
        characters: ((map['characters'] as List?) ?? const [])
            .whereType<Map>()
            .map((m) =>
                NarrationCastMember.fromJson(Map<String, dynamic>.from(m)))
            .toList(),
        documentType: map['documentType']?.toString() ?? 'UNKNOWN',
        perspective:
            map['narrativePerspective']?.toString() ?? 'THIRD_PERSON',
        analysisSource: map['analysisSource']?.toString() ?? 'DETERMINISTIC',
        provisional: map['provisional'] != false,
        cacheHit: map['cacheHit'] == true,
        aiFallback: map['aiFallback'] == true,
        persisted: map['persisted'] == true,
        message: map['message']?.toString(),
      );
    } catch (_) {
      return null;
    }
  }

  Future<List<NarrationCastMember>> fetchCast(String documentId) async {
    try {
      final res =
          await client.get('/narration/cast', queryParameters: {'documentId': documentId});
      if (res is! Map) return const [];
      return ((res['cast'] as List?) ?? const [])
          .whereType<Map>()
          .map((m) =>
              NarrationCastMember.fromJson(Map<String, dynamic>.from(m)))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<Map<String, dynamic>?> saveCast({
    required String bookId,
    required String fileId,
    required String documentId,
    required NarrationCastMember member,
  }) async {
    try {
      final res = await client.post('/narration/cast', body: {
        'bookId': bookId,
        'fileId': fileId,
        'documentId': documentId,
        ...member.toJson(),
      });
      return res is Map ? Map<String, dynamic>.from(res) : null;
    } catch (_) {
      return null;
    }
  }

  Future<List<String>?> mergeCast({
    required String bookId,
    required String fileId,
    required String documentId,
    required String sourceSpeakerId,
    required String targetSpeakerId,
    required String targetDisplayName,
  }) async {
    try {
      final res = await client.post('/narration/cast/merge', body: {
        'bookId': bookId,
        'fileId': fileId,
        'documentId': documentId,
        'sourceSpeakerId': sourceSpeakerId,
        'targetSpeakerId': targetSpeakerId,
        'targetDisplayName': targetDisplayName,
      });
      if (res is! Map) return null;
      return ((res['affectedSegmentIds'] as List?) ?? const [])
          .map((e) => e.toString())
          .toList();
    } catch (_) {
      return null;
    }
  }

  Future<bool> correctSegmentSpeaker({
    required String bookId,
    required String fileId,
    required String segmentId,
    required String speakerId,
    required String displayName,
  }) async {
    try {
      final res = await client.post('/narration/segments/speaker', body: {
        'bookId': bookId,
        'fileId': fileId,
        'segmentId': segmentId,
        'speakerId': speakerId,
        'displayName': displayName,
      });
      return res is Map && res['status'] == 'COMPLETED';
    } catch (_) {
      return false;
    }
  }

  Future<Map<String, dynamic>?> getPreferences({
    required String bookId,
    required String fileId,
  }) async {
    try {
      final res = await client.get('/narration/preferences',
          queryParameters: {'bookId': bookId, 'fileId': fileId});
      return res is Map ? Map<String, dynamic>.from(res) : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> savePreferences({
    required String bookId,
    required String fileId,
    required NarrationPreferences preferences,
  }) async {
    try {
      await client.put('/narration/preferences', body: {
        'bookId': bookId,
        'fileId': fileId,
        ...preferences.toJson(),
      });
    } catch (_) {}
  }

  Future<List<PronunciationRule>> fetchPronunciations() async {
    try {
      final res = await client.get('/narration/pronunciations');
      if (res is! Map) return const [];
      return ((res['pronunciations'] as List?) ?? const [])
          .whereType<Map>()
          .map((m) =>
              PronunciationRule.fromJson(Map<String, dynamic>.from(m)))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> savePronunciation(PronunciationRule rule) async {
    try {
      await client.post('/narration/pronunciations', body: rule.toJson());
    } catch (_) {}
  }

  Future<void> deletePronunciation(String pattern) async {
    try {
      await client.delete('/narration/pronunciations',
          queryParameters: {'pattern': pattern});
    } catch (_) {}
  }

  Future<void> saveOfflineManifest({
    required String bookId,
    required String fileId,
    int? chapterIndex,
    required int preparedSegments,
    required int totalSegments,
    required int estimatedBytes,
    required bool complete,
  }) async {
    try {
      await client.post('/narration/offline-manifest', body: {
        'bookId': bookId,
        'fileId': fileId,
        if (chapterIndex != null) 'chapterIndex': chapterIndex,
        'status': complete ? 'COMPLETE' : 'IN_PROGRESS',
        'segmentsPrepared': preparedSegments,
        'segmentsTotal': totalSegments,
        'estimatedBytes': estimatedBytes,
      });
    } catch (_) {}
  }

  Future<List<Map<String, dynamic>>> fetchElevenLabsVoices() async {
    try {
      final res = await client.get('/ai-gateway/elevenlabs/voices');
      if (res is! Map) return const [];
      return ((res['voices'] as List?) ?? const [])
          .whereType<Map>()
          .map((m) => Map<String, dynamic>.from(m))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<SynthesizedNarrationAudio?> synthesize({
    required String bookId,
    required String documentId,
    required String segmentId,
    required int chapterIndex,
    required int segmentIndex,
    required String characterName,
    required String deliveryStyle,
    required String voiceId,
    required String text,
    bool approvedCost = true,
  }) async {
    try {
      final res = await client.post('/ai-gateway/elevenlabs/synthesize', body: {
        'bookId': bookId,
        'documentKey': documentId,
        'narrationSegmentId': segmentId,
        'chapterIndex': chapterIndex,
        'segmentIndex': segmentIndex,
        'characterName': characterName,
        'emotion': deliveryStyle,
        'deliveryStyle': deliveryStyle,
        'voiceId': voiceId,
        'text': text,
        'approvedCost': approvedCost,
      });
      if (res is! Map) return null;
      final map = Map<String, dynamic>.from(res);
      final status = map['status']?.toString();
      if (status == 'COMPLETED' && map['audioBase64'] != null) {
        final raw = map['audioBase64'].toString();
        Uint8List bytes;
        try {
          bytes = base64Decode(raw);
        } catch (_) {
          return null;
        }
        final timings = ((map['wordTimings'] as List?) ??
                (() {
                  final rawTimings = map['wordTimingsJson']?.toString();
                  if (rawTimings == null || rawTimings.isEmpty) return const [];
                  try {
                    final decoded = jsonDecode(rawTimings);
                    return decoded is List ? decoded : const [];
                  } catch (_) {
                    return const [];
                  }
                })())
            .whereType<Map>()
            .map((m) => Map<String, dynamic>.from(m))
            .toList();
        return SynthesizedNarrationAudio(
          bytes: bytes,
          wordTimings: timings,
          durationMs: (map['durationMs'] as num?)?.toInt() ??
              (timings.isEmpty
                  ? 0
                  : (timings.last['endMs'] as num?)?.toInt() ?? 0),
          cacheHit: map['cacheHit'] == true,
          costCharacters: (map['costCharacters'] as num?)?.toInt() ?? 0,
        );
      }
      return SynthesizedNarrationAudio(
        bytes: Uint8List(0),
        message: map['message']?.toString() ?? 'Synthesis unavailable ($status).',
      );
    } catch (error) {
      return SynthesisFailure('Audio generation failed: $error');
    }
  }
}

class SynthesisFailure extends SynthesizedNarrationAudio {
  final String error;
  SynthesisFailure(this.error)
      : super(bytes: Uint8List(0), message: error);
}
