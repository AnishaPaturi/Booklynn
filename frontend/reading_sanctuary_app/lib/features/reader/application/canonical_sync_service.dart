import 'dart:async';
import 'dart:convert';

import '../../../core/account_preferences.dart';
import '../../../core/network/api_client.dart';

enum SyncReadingMode {
  pdf('PDF'),
  epub('EPUB'),
  audiobook('AUDIOBOOK'),
  tts('TTS'),
  aiMultiVoice('AI_MULTI_VOICE');

  final String wireName;
  const SyncReadingMode(this.wireName);

  static SyncReadingMode fromWire(String? raw) {
    final upper = raw?.toUpperCase() ?? '';
    for (final m in SyncReadingMode.values) {
      if (m.wireName == upper) return m;
    }
    return SyncReadingMode.epub;
  }
}

class CanonicalReadingPosition {
  final String bookId;
  final String? editionId;
  final String? readingSessionId;
  final String? chapterId;
  final int chapterIndex;
  final String? paragraphId;
  final String? sentenceId;
  final int wordOffset;
  final String? textAnchor;
  final int? pdfPage;
  final String? epubCfi;
  final int audioTimestampMs;
  final String? ttsSegmentId;
  final String? multivoiceSegmentId;
  final double overallPercentage;
  final double furthestPercentage;
  final SyncReadingMode lastActiveMode;
  final String? deviceId;
  final double alignmentConfidence;
  final String compatibilityStatus;
  final int version;

  const CanonicalReadingPosition({
    required this.bookId,
    this.editionId,
    this.readingSessionId,
    this.chapterId,
    this.chapterIndex = 0,
    this.paragraphId,
    this.sentenceId,
    this.wordOffset = 0,
    this.textAnchor,
    this.pdfPage,
    this.epubCfi,
    this.audioTimestampMs = 0,
    this.ttsSegmentId,
    this.multivoiceSegmentId,
    this.overallPercentage = 0.0,
    this.furthestPercentage = 0.0,
    this.lastActiveMode = SyncReadingMode.epub,
    this.deviceId,
    this.alignmentConfidence = 1.0,
    this.compatibilityStatus = 'ALIGNED',
    this.version = 0,
  });

  CanonicalReadingPosition copyWith({
    String? chapterId,
    int? chapterIndex,
    String? paragraphId,
    String? sentenceId,
    int? wordOffset,
    String? textAnchor,
    int? pdfPage,
    String? epubCfi,
    int? audioTimestampMs,
    String? ttsSegmentId,
    String? multivoiceSegmentId,
    double? overallPercentage,
    double? furthestPercentage,
    SyncReadingMode? lastActiveMode,
    double? alignmentConfidence,
    String? compatibilityStatus,
    int? version,
  }) =>
      CanonicalReadingPosition(
        bookId: bookId,
        editionId: editionId,
        readingSessionId: readingSessionId,
        chapterId: chapterId ?? this.chapterId,
        chapterIndex: chapterIndex ?? this.chapterIndex,
        paragraphId: paragraphId ?? this.paragraphId,
        sentenceId: sentenceId ?? this.sentenceId,
        wordOffset: wordOffset ?? this.wordOffset,
        textAnchor: textAnchor ?? this.textAnchor,
        pdfPage: pdfPage ?? this.pdfPage,
        epubCfi: epubCfi ?? this.epubCfi,
        audioTimestampMs: audioTimestampMs ?? this.audioTimestampMs,
        ttsSegmentId: ttsSegmentId ?? this.ttsSegmentId,
        multivoiceSegmentId: multivoiceSegmentId ?? this.multivoiceSegmentId,
        overallPercentage: overallPercentage ?? this.overallPercentage,
        furthestPercentage: furthestPercentage ?? this.furthestPercentage,
        lastActiveMode: lastActiveMode ?? this.lastActiveMode,
        deviceId: deviceId,
        alignmentConfidence: alignmentConfidence ?? this.alignmentConfidence,
        compatibilityStatus: compatibilityStatus ?? this.compatibilityStatus,
        version: version ?? this.version,
      );

  factory CanonicalReadingPosition.fromJson(
      String bookId, Map<String, dynamic> j) {
    final overall =
        ((j['overall_percentage'] ?? j['overallPercentage']) as num?)
                ?.toDouble() ??
            0.0;
    final furthest =
        ((j['furthest_percentage'] ?? j['furthestPercentage']) as num?)
                ?.toDouble() ??
            overall;
    return CanonicalReadingPosition(
      bookId: bookId,
      editionId: (j['edition_id'] ?? j['editionId'])?.toString(),
      chapterId: (j['chapter_id'] ?? j['chapterId'])?.toString(),
      chapterIndex:
          ((j['chapter_index'] ?? j['chapterIndex']) as num?)?.toInt() ?? 0,
      paragraphId: (j['paragraph_id'] ?? j['paragraphId'])?.toString(),
      sentenceId: (j['sentence_id'] ?? j['sentenceId'])?.toString(),
      wordOffset: ((j['word_offset'] ?? j['wordOffset']) as num?)?.toInt() ?? 0,
      textAnchor: (j['text_anchor'] ?? j['textAnchor'])?.toString(),
      pdfPage: ((j['pdf_page'] ?? j['pdfPage']) as num?)?.toInt(),
      epubCfi: (j['epub_cfi'] ?? j['epubCfi'])?.toString(),
      audioTimestampMs:
          ((j['audio_timestamp_ms'] ?? j['audioTimestampMs']) as num?)
                  ?.toInt() ??
              0,
      ttsSegmentId: (j['tts_segment_id'] ?? j['ttsSegmentId'])?.toString(),
      multivoiceSegmentId:
          (j['multivoice_segment_id'] ?? j['multivoiceSegmentId'])?.toString(),
      overallPercentage: overall,
      furthestPercentage: furthest < overall ? overall : furthest,
      lastActiveMode: SyncReadingMode.fromWire(
          (j['last_active_mode'] ?? j['lastActiveMode'])?.toString()),
      alignmentConfidence:
          ((j['alignment_confidence'] ?? j['alignmentConfidence']) as num?)
                  ?.toDouble() ??
              1.0,
      compatibilityStatus:
          (j['compatibility_status'] ?? j['compatibilityStatus'])?.toString() ??
              'ALIGNED',
      version: (j['version'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toPayload({bool intentionalBackward = false}) => {
        'editionId': editionId,
        'chapterId': chapterId,
        'chapterIndex': chapterIndex,
        'paragraphId': paragraphId,
        'sentenceId': sentenceId,
        'wordOffset': wordOffset,
        'textAnchor': textAnchor,
        'pdfPage': pdfPage,
        'epubCfi': epubCfi,
        'audioTimestampMs': audioTimestampMs,
        'ttsSegmentId': ttsSegmentId,
        'multivoiceSegmentId': multivoiceSegmentId,
        'overallPercentage': overallPercentage,
        'intentionalBackward': intentionalBackward,
        'lastActiveMode': lastActiveMode.wireName,
        'alignmentConfidence': alignmentConfidence,
        'compatibilityStatus': compatibilityStatus,
      };
}

/// Manages unified 5-mode canonical reading positions across PDF, EPUB,
/// Original Audiobook, Standard TTS, and AI Multi-Voice with immediate local
/// persistence + debounced Railway cloud synchronization.
class CanonicalSyncService {
  final ApiClient? apiClient;
  static final Map<(String?, String), Timer> _debounceTimers = {};

  static final Map<(String?, String), Future<void> Function()> _pending = {};

  static final Map<(String?, String), Future<void>> _writes = {};
  static final Map<(String?, String), int> _acknowledged = {};

  CanonicalSyncService({this.apiClient});

  String _encode(CanonicalReadingPosition position) => jsonEncode({
        ...position.toPayload(),
        'furthestPercentage': position.furthestPercentage,
        'version': position.version,
      });

  String _cacheKey(String bookId) => 'booklynn_canonical_pos_v1:$bookId';

  Future<CanonicalReadingPosition> load(String bookId) async {
    final prefs = await AccountPreferences.getInstance();
    CanonicalReadingPosition local = CanonicalReadingPosition(bookId: bookId);
    final raw = prefs.getString(_cacheKey(bookId));
    if (raw != null) {
      try {
        local = CanonicalReadingPosition.fromJson(
            bookId, jsonDecode(raw) as Map<String, dynamic>);
      } catch (_) {}
    }

    final client = apiClient;
    if (client != null && !bookId.startsWith('local')) {
      try {
        final remote = await client.get('/sync/canonical/$bookId');
        if (remote is Map<String, dynamic> && remote['exists'] == true) {
          final parsed = CanonicalReadingPosition.fromJson(bookId, remote);
          if (prefs.getString(_cacheKey(bookId)) != raw) {
            final newer = prefs.getString(_cacheKey(bookId));
            if (newer == null) return CanonicalReadingPosition(bookId: bookId);
            return CanonicalReadingPosition.fromJson(bookId, jsonDecode(newer));
          }
          if (parsed.version > local.version || raw == null) {
            await prefs.setString(
                _cacheKey(bookId), _encode(parsed));
            return parsed;
          }
        }
      } catch (_) {}
    }
    return local;
  }

  /// Persists canonical position locally immediately, then debounces network
  /// sync so continuous audio/scroll/word progress never floods Railway.
  Future<CanonicalReadingPosition> updatePosition(
    CanonicalReadingPosition next, {
    bool immediateCloudSync = false,
    bool intentionalBackward = false,
  }) async {
    final prefs = await AccountPreferences.getInstance();
    final key = (prefs.accountId, next.bookId);
    CanonicalReadingPosition? prior;
    try {
      final raw = prefs.getString(_cacheKey(next.bookId));
      if (raw != null)
        prior = CanonicalReadingPosition.fromJson(
            next.bookId, jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {}
    final reading = next.lastActiveMode == SyncReadingMode.pdf ||
        next.lastActiveMode == SyncReadingMode.epub;
    final updated = next.copyWith(
      pdfPage: next.pdfPage ?? prior?.pdfPage,
      epubCfi: next.epubCfi ?? prior?.epubCfi,
      ttsSegmentId: next.ttsSegmentId ?? prior?.ttsSegmentId,
      multivoiceSegmentId:
          next.multivoiceSegmentId ?? prior?.multivoiceSegmentId,
      audioTimestampMs:
          reading ? prior?.audioTimestampMs : next.audioTimestampMs,
      wordOffset: reading ? prior?.wordOffset : next.wordOffset,
      version: prior?.version ?? next.version,
      furthestPercentage: [
        next.overallPercentage,
        next.furthestPercentage,
        prior?.furthestPercentage ?? 0.0
      ].reduce((a, b) => a > b ? a : b),
    );
    final encoded = _encode(updated);
    await prefs.setString(_cacheKey(next.bookId), encoded);
    if (prefs.getString(_cacheKey(next.bookId)) != encoded) return updated;

    final client = apiClient;
    if (client != null && !next.bookId.startsWith('local')) {
      Future<void> send() async {
        try {
          if ((await AccountPreferences.getInstance()).accountId !=
              prefs.accountId) return;
          if (prefs.getString(_cacheKey(next.bookId)) != encoded) return;
          final version = _acknowledged[key] ?? 0;
          final expected = version > updated.version ? version : updated.version;
          final result = await client.put(
            '/sync/canonical/${next.bookId}',
            body: {
              ...updated.toPayload(intentionalBackward: intentionalBackward),
              if (expected > 0) 'expectedVersion': expected,
            },
          );
          if (result is Map<String, dynamic> && result['exists'] == true) {
            final ack = CanonicalReadingPosition.fromJson(next.bookId, result);
            _acknowledged[key] = ack.version;
            if (prefs.getString(_cacheKey(next.bookId)) != encoded) return;
            if (ack.version > updated.version) {
              await prefs.setString(_cacheKey(next.bookId), _encode(updated.copyWith(
                version: ack.version,
                furthestPercentage: ack.furthestPercentage > updated.furthestPercentage
                    ? ack.furthestPercentage : updated.furthestPercentage,
              )));
            }
          }
        } catch (_) {}
      }

      Future<void> push() async {
        final previous = _writes[key] ?? Future<void>.value();
        final write = previous.then((_) => send());
        _writes[key] = write;
        await write;
        if (identical(_writes[key], write)) _writes.remove(key);
      }

      if (immediateCloudSync) {
        _debounceTimers.remove(key)?.cancel();
        _pending.remove(key);
        await push();
      } else {
        _pending[key] = push;
        _debounceTimers[key] ??= Timer(const Duration(seconds: 4), () {
          _debounceTimers.remove(key);
          final latest = _pending.remove(key);
          if (latest != null) unawaited(latest());
        });
      }
    }
    return updated;
  }

  /// Maps canonical progress onto an audio timestamp or page number when switching modes.
  static int mapPercentageToPage(double percentage, int totalPages) {
    if (totalPages <= 0) return 1;
    return ((percentage / 100.0) * totalPages).round().clamp(1, totalPages);
  }

  static int mapPercentageToAudioMs(double percentage, int totalDurationMs) {
    if (totalDurationMs <= 0) return 0;
    return ((percentage / 100.0) * totalDurationMs)
        .round()
        .clamp(0, totalDurationMs);
  }

  void dispose() {
    for (final t in _debounceTimers.values) {
      t.cancel();
    }
    _debounceTimers.clear();
    _pending.clear();
    _acknowledged.clear();
  }
}
