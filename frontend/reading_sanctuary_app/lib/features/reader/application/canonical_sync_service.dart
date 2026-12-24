import 'dart:async';
import 'dart:convert';
import 'edition_chapter_alignment.dart';

import '../../../core/account_preferences.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';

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
  final double? chapterFraction;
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
    this.chapterFraction,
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
    double? chapterFraction,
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
        chapterFraction: chapterFraction ?? this.chapterFraction,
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
    final fraction = j['chapter_fraction'] ?? j['chapterFraction'];
    return CanonicalReadingPosition(
      bookId: bookId,
      chapterFraction: fraction is num && fraction.isFinite &&
              fraction >= 0 && fraction < 1 ? fraction.toDouble() : null,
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
        'chapterFraction': chapterFraction != null && chapterFraction!.isFinite &&
                chapterFraction! >= 0 && chapterFraction! < 1 ? chapterFraction : null,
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
  static final Map<(String?, String), Future<void> Function()> _pendingPushes = {};

  static final Set<(String?, String)> _inFlight = {};
  static final Map<(String?, String), Timer> _retryTimers = {};

  CanonicalSyncService({this.apiClient});

  String _alignmentCacheKey(String bookId) => 'booklynn_alignment_v1:$bookId';

  /// Return cached evidence offline; refresh only within the original account.
  Future<List<Map<String, dynamic>>> loadAlignments(String bookId) async {
    final client = apiClient;
    final prefs = await AccountPreferences.getInstance();
    final owner = prefs.accountId;
    if (owner == null || bookId.startsWith('local')) return [];
    List<Map<String, dynamic>> decode(Object? value) {
      if (value is! List) throw StateError('Invalid alignment response');
      return value.map((row) => Map<String, dynamic>.from(row as Map)).toList();
    }
    var cached = <Map<String, dynamic>>[];
    try {
      final raw = prefs.getString(_alignmentCacheKey(bookId));
      if (raw != null) cached = decode(jsonDecode(raw));
    } catch (_) {}
    if (client == null) return cached;
    try {
      final response = await client.get('/sync/canonical/$bookId/alignment')
          .timeout(const Duration(seconds: 2));
      if ((await AccountPreferences.getInstance()).accountId != owner) return [];
      final rows = decode(response);
      await prefs.setString(_alignmentCacheKey(bookId), jsonEncode(rows));
      return rows;
    } catch (_) {
      if ((await AccountPreferences.getInstance()).accountId != owner) return [];
      return cached;
    }
  }

  /// Generate and persist candidates only for explicitly paired editions.
  /// Matching chapter labels alone never establishes verified compatibility.
  Future<bool> saveChapterCandidates(String bookId, {
    required SyncReadingMode source,
    required SyncReadingMode target,
    required List<EditionChapterRange> sourceRanges,
    required List<EditionChapterRange> targetRanges,
  }) async {
    final anchors = EditionChapterAlignment.candidates(sourceRanges, targetRanges);
    if (anchors.isEmpty) return false;
    await saveAlignment(bookId, source: source, target: target,
        status: 'UNALIGNED', confidence: 0.0, anchors: anchors);
    return true;
  }

  /// Store explicit alignment evidence; never infer confidence from a chapter number.
  Future<void> saveAlignment(String bookId, {
    required SyncReadingMode source,
    required SyncReadingMode target,
    required String status,
    required double confidence,
    required List<Map<String, dynamic>> anchors,
    int manualOffsetMs = 0,
  }) async {
    final client = apiClient;
    final owner = (await AccountPreferences.getInstance()).accountId;
    if (client == null || owner == null || bookId.startsWith('local')) {
      throw StateError('Alignment storage unavailable');
    }
    if (source == target || !confidence.isFinite || confidence < 0 || confidence > 1) {
      throw ArgumentError('Invalid alignment metadata');
    }
    final response = await client.put('/sync/canonical/$bookId/alignment', body: {
      'sourceFormat': source.wireName,
      'targetFormat': target.wireName,
      'status': status,
      'confidence': confidence,
      'anchorsJson': jsonEncode(anchors),
      'manualOffsetMs': manualOffsetMs,
    }).timeout(const Duration(seconds: 10));
    if ((await AccountPreferences.getInstance()).accountId != owner ||
        response is! Map || response['saved'] != true) {
      throw StateError('Alignment acknowledgement unavailable');
    }
  }

  String _outboxKey(String bookId) => 'booklynn_canonical_outbox_v1:$bookId';

  Future<void> flushPending(String bookId, {int attempt = 0}) async {
    final client = apiClient;
    if (client == null || bookId.startsWith('local')) return;
    final prefs = await AccountPreferences.getInstance();
    final key = (prefs.accountId, bookId);
    if (prefs.accountId == null || !_inFlight.add(key)) return;
    final raw = prefs.getString(_outboxKey(bookId));
    if (raw == null || raw.isEmpty) {
      _inFlight.remove(key);
      return;
    }
    var failed = false;
    var conflicted = false;
    try {
      final payload = jsonDecode(raw) as Map<String, dynamic>;
      if ((await AccountPreferences.getInstance()).accountId != prefs.accountId) return;
      final response = await client.put('/sync/canonical/$bookId', body: payload)
          .timeout(const Duration(seconds: 10));
      if (response is! Map<String, dynamic> || response['exists'] != true) {
        throw StateError('Canonical acknowledgement missing');
      }
      if ((await AccountPreferences.getInstance()).accountId != prefs.accountId) return;
      final newerRaw = prefs.getString(_outboxKey(bookId));
      if (newerRaw != null && newerRaw.isNotEmpty && newerRaw != raw) {
        final newer = jsonDecode(newerRaw) as Map<String, dynamic>;
        if (newer['expectedVersion'] == payload['expectedVersion'] &&
            response['version'] is num &&
            (response['version'] as num).toInt() == ((payload['expectedVersion'] as num?)?.toInt() ?? -2) + 1 &&
            prefs.getString(_outboxKey(bookId)) == newerRaw) {
          newer['expectedVersion'] = response['version'];
          await prefs.setString(_outboxKey(bookId), jsonEncode(newer));
        }
      }
      if (prefs.getString(_outboxKey(bookId)) == raw) {
        final accepted = CanonicalReadingPosition.fromJson(bookId, response);
        final cached = prefs.getString(_cacheKey(bookId));
        if (cached != null) {
          final local = CanonicalReadingPosition.fromJson(
              bookId, jsonDecode(cached) as Map<String, dynamic>);
          // Record server version without lowering the local high-water mark.
          final reconciled = accepted.copyWith(
            furthestPercentage: accepted.furthestPercentage > local.furthestPercentage
                ? accepted.furthestPercentage : local.furthestPercentage,
          );
          if (prefs.getString(_outboxKey(bookId)) == raw &&
              prefs.getString(_cacheKey(bookId)) == cached) {
            await prefs.setString(_cacheKey(bookId), jsonEncode({
              ...reconciled.toPayload(),
              'version': reconciled.version,
              'furthestPercentage': reconciled.furthestPercentage,
            }));
          }
        }
        if (prefs.getString(_outboxKey(bookId)) == raw) {
          await prefs.setString(_outboxKey(bookId), '');
        }
      }
    } on ConflictException {
      // Rebase only demonstrably forward progress in the same known edition.
      // Ambiguous or intentional backward conflicts remain in the durable outbox.
      conflicted = true;
      try {
        final remote = await client.get('/sync/canonical/$bookId')
            .timeout(const Duration(seconds: 2));
        if ((await AccountPreferences.getInstance()).accountId == prefs.accountId &&
            prefs.getString(_outboxKey(bookId)) == raw &&
            remote is Map<String, dynamic> && remote['exists'] == true) {
          final queued = jsonDecode(raw) as Map<String, dynamic>;
          final local = CanonicalReadingPosition.fromJson(bookId, queued);
          final server = CanonicalReadingPosition.fromJson(bookId, remote);
          if (queued['intentionalBackward'] != true &&
              local.editionId != null && local.editionId == server.editionId &&
              local.lastActiveMode == server.lastActiveMode &&
              local.overallPercentage > server.overallPercentage &&
              server.version > ((queued['expectedVersion'] as num?)?.toInt() ?? -1)) {
            queued['expectedVersion'] = server.version;
            await prefs.setString(_outboxKey(bookId), jsonEncode(queued));
            conflicted = false;
          }
        }
      } catch (_) {
        // Preserve the queued write if reconciliation cannot be completed.
      }
    } catch (_) {
      failed = true;
    } finally {
      _inFlight.remove(key);
      final pending = prefs.getString(_outboxKey(bookId));
      if (!conflicted && pending != null && pending.isNotEmpty &&
          (await AccountPreferences.getInstance()).accountId == prefs.accountId) {
        final delay = failed ? (attempt >= 5 ? 60 : 2 << attempt) : 1;
        _retryTimers.remove(key)?.cancel();
        _retryTimers[key] = Timer(Duration(seconds: delay), () {
          _retryTimers.remove(key);
          unawaited(() async {
            if ((await AccountPreferences.getInstance()).accountId == key.$1) {
              await flushPending(bookId, attempt: failed ? attempt + 1 : 0);
            }
          }());
        });
      }
    }
  }

  String _cacheKey(String bookId) => 'booklynn_canonical_pos_v1:$bookId';

  Future<CanonicalReadingPosition> load(String bookId, {bool localFirst = false}) async {
    final prefs = await AccountPreferences.getInstance();
    CanonicalReadingPosition local = CanonicalReadingPosition(bookId: bookId);
    final raw = prefs.getString(_cacheKey(bookId));
    if (raw != null) {
      try {
        local = CanonicalReadingPosition.fromJson(
            bookId, jsonDecode(raw) as Map<String, dynamic>);
      } catch (_) {}
    }

    final pending = prefs.getString(_outboxKey(bookId));
    if (pending != null && pending.isNotEmpty) {
      unawaited(flushPending(bookId));
      if (raw != null) return local;
    }
    if (localFirst && raw != null) {
      if (apiClient != null && !bookId.startsWith('local')) {
        unawaited(load(bookId).then<void>((_) {}, onError: (Object _) {}));
      }
      return local;
    }
    final client = apiClient;
    if (client != null && !bookId.startsWith('local')) {
      try {
        final remote = await client.get('/sync/canonical/$bookId')
            .timeout(const Duration(seconds: 2));
        if (remote is Map<String, dynamic> && remote['exists'] == true) {
          final parsed = CanonicalReadingPosition.fromJson(bookId, remote);
          if ((await AccountPreferences.getInstance()).accountId != prefs.accountId) return local;
          final queued = prefs.getString(_outboxKey(bookId));
          if (queued != null && queued.isNotEmpty) return local;
          // Do not replace a position saved while the request was in flight.
          if (prefs.getString(_cacheKey(bookId)) != raw) {
            final latest = prefs.getString(_cacheKey(bookId));
            return latest == null ? local : CanonicalReadingPosition.fromJson(
                bookId, jsonDecode(latest) as Map<String, dynamic>);
          }
          if (parsed.version > local.version ||
              (parsed.version == local.version &&
               parsed.overallPercentage >= local.overallPercentage)) {
            await prefs.setString(
                _cacheKey(bookId), jsonEncode({
                  ...parsed.toPayload(),
                  'version': parsed.version,
                  'furthestPercentage': parsed.furthestPercentage,
                }));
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
    if (prior != null && !intentionalBackward &&
        compareProgress(next, prior) < 0) {
      return prior;
    }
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
    await prefs.setString(
        _cacheKey(next.bookId),
        jsonEncode({
          ...updated.toPayload(),
          'furthestPercentage': updated.furthestPercentage,
          'version': updated.version
        }));

    if (prefs.accountId != null && !next.bookId.startsWith('local')) {
      await prefs.setString(_outboxKey(next.bookId),
          jsonEncode({
            ...updated.toPayload(intentionalBackward: intentionalBackward),
            'expectedVersion': updated.version,
          }));
    }
    final client = apiClient;
    if (client != null && !next.bookId.startsWith('local')) {
      Future<void> push() async {
        try {
          if ((await AccountPreferences.getInstance()).accountId !=
              prefs.accountId) return;
          await flushPending(next.bookId);
        } catch (_) {}
      }

      if (immediateCloudSync) {
        _debounceTimers.remove(key)?.cancel();
        _pendingPushes.remove(key);
        unawaited(push());
      } else {
        _pendingPushes[key] = push;
        _debounceTimers.putIfAbsent(key, () =>
            Timer(const Duration(seconds: 4), () {
          _debounceTimers.remove(key);
          final pending = _pendingPushes.remove(key);
          if (pending != null) unawaited(pending());
        }));
      }
    }
    return updated;
  }

  /// Compare chapter coordinates only when both positions are explicitly aligned.
  static int compareProgress(CanonicalReadingPosition next, CanonicalReadingPosition prior) {
    if (next.compatibilityStatus == 'ALIGNED' &&
        prior.compatibilityStatus == 'ALIGNED' &&
        next.alignmentConfidence >= 0.9 && prior.alignmentConfidence >= 0.9) {
      final pattern = RegExp(r'^chapter:([1-9][0-9]*)$');
      final a = int.tryParse(pattern.firstMatch(next.chapterId ?? '')?.group(1) ?? '');
      final b = int.tryParse(pattern.firstMatch(prior.chapterId ?? '')?.group(1) ?? '');
      if (a != null && b != null) {
        if (a != b) return a.compareTo(b);
        final x = next.chapterFraction;
        final y = prior.chapterFraction;
        if (x != null && y != null && x.isFinite && y.isFinite &&
            x >= 0 && x < 1 && y >= 0 && y < 1) return x.compareTo(y);
      }
    }
    return next.overallPercentage.compareTo(prior.overallPercentage);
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
    // Queues are account/book scoped and shared across reader instances.
    // Closing one reader must not cancel another reader's pending upload.
  }
}
