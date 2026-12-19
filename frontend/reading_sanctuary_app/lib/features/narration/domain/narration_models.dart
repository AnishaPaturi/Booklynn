import 'dart:convert';

enum NarrationMode {
  standardTts('STANDARD_TTS', 'Standard TTS'),
  aiMultiVoice('AI_MULTI_VOICE', 'AI Multi-Voice');

  final String wireName;
  final String label;
  const NarrationMode(this.wireName, this.label);

  static NarrationMode fromWire(String? raw) {
    for (final m in NarrationMode.values) {
      if (m.wireName == raw || m.name == raw) return m;
    }
    return NarrationMode.standardTts;
  }
}

enum NarrationSynthChoice {
  lowCostDevice('LOW_COST', 'Device voices (low cost, offline friendly)'),
  expressiveElevenLabs('ELEVENLABS', 'Expressive cloud voices (uses credits)');

  final String wireName;
  final String label;
  const NarrationSynthChoice(this.wireName, this.label);

  static NarrationSynthChoice fromWire(String? raw) =>
      raw == 'ELEVENLABS'
          ? NarrationSynthChoice.expressiveElevenLabs
          : NarrationSynthChoice.lowCostDevice;
}

enum NarrationSegmentType {
  narration('NARRATION'),
  dialogue('DIALOGUE'),
  internalMonologue('INTERNAL_MONOLOGUE'),
  heading('HEADING'),
  academicExplanation('ACADEMIC_EXPLANATION'),
  question('QUESTION'),
  answer('ANSWER');

  final String wireName;
  const NarrationSegmentType(this.wireName);

  static NarrationSegmentType fromWire(String? raw) {
    final upper = (raw ?? '').toUpperCase();
    for (final t in NarrationSegmentType.values) {
      if (t.wireName == upper) return t;
    }
    return NarrationSegmentType.narration;
  }
}

enum NarrationAnalysisStatus { pending, analyzing, analyzed, error, cached }

class NarrationSegment {
  final String segmentId;
  final String documentId;
  final String chapterId;
  final int chapterIndex;
  final int? pageNumber;
  final String? epubAnchor;
  final int startOffset;
  final int endOffset;
  final String text;
  final String speechText;
  final NarrationSegmentType type;
  final String speakerId;
  final String speakerName;
  final String speakerGender;
  final String? voiceId;
  final String narrativePerspective;
  final String deliveryStyle;
  final double attributionConfidence;
  final int sequenceNumber;
  final bool provisional;

  const NarrationSegment({
    required this.segmentId,
    required this.documentId,
    required this.chapterId,
    required this.chapterIndex,
    this.pageNumber,
    this.epubAnchor,
    required this.startOffset,
    required this.endOffset,
    required this.text,
    required this.speechText,
    required this.type,
    required this.speakerId,
    required this.speakerName,
    required this.speakerGender,
    this.voiceId,
    required this.narrativePerspective,
    required this.deliveryStyle,
    required this.attributionConfidence,
    required this.sequenceNumber,
    this.provisional = true,
  });

  NarrationSegment copyWith({
    String? speakerId,
    String? speakerName,
    String? speakerGender,
    String? voiceId,
    NarrationSegmentType? type,
    String? deliveryStyle,
    bool? provisional,
  }) =>
      NarrationSegment(
        segmentId: segmentId,
        documentId: documentId,
        chapterId: chapterId,
        chapterIndex: chapterIndex,
        pageNumber: pageNumber,
        epubAnchor: epubAnchor,
        startOffset: startOffset,
        endOffset: endOffset,
        text: text,
        speechText: speechText,
        type: type ?? this.type,
        speakerId: speakerId ?? this.speakerId,
        speakerName: speakerName ?? this.speakerName,
        speakerGender: speakerGender ?? this.speakerGender,
        voiceId: voiceId ?? this.voiceId,
        narrativePerspective: narrativePerspective,
        deliveryStyle: deliveryStyle ?? this.deliveryStyle,
        attributionConfidence: attributionConfidence,
        sequenceNumber: sequenceNumber,
        provisional: provisional ?? this.provisional,
      );

  Map<String, dynamic> toJson() => {
        'segmentId': segmentId,
        'documentId': documentId,
        'chapterId': chapterId,
        'chapterIndex': chapterIndex,
        if (pageNumber != null) 'pageNumber': pageNumber,
        if (epubAnchor != null) 'epubAnchor': epubAnchor,
        'startOffset': startOffset,
        'endOffset': endOffset,
        'text': text,
        'speechText': speechText,
        'segmentType': type.wireName,
        'speakerId': speakerId,
        'speaker': speakerName,
        'speakerGender': speakerGender,
        if (voiceId != null) 'voiceId': voiceId,
        'narrativePerspective': narrativePerspective,
        'deliveryStyle': deliveryStyle,
        'attributionConfidence': attributionConfidence,
        'sequenceNumber': sequenceNumber,
        'provisional': provisional,
      };

  factory NarrationSegment.fromJson(Map<String, dynamic> j) {
    final segmentType = NarrationSegmentType.fromWire(
        (j['segmentType'] ?? j['type'])?.toString());
    final text = j['text']?.toString() ?? '';
    final speech = j['speechText']?.toString();
    final speakerName =
        (j['speaker'] ?? j['speakerName'])?.toString() ?? 'Narrator';
    final speakerId = (j['speakerId']?.toString().trim().isNotEmpty ?? false)
        ? j['speakerId'].toString()
        : _slug(speakerName);
    return NarrationSegment(
      segmentId: j['segmentId']?.toString() ?? '',
      documentId: j['documentId']?.toString() ?? '',
      chapterId: j['chapterId']?.toString() ?? '',
      chapterIndex: (j['chapterIndex'] as num?)?.toInt() ?? 0,
      pageNumber: (j['pageNumber'] as num?)?.toInt(),
      epubAnchor: j['epubAnchor']?.toString(),
      startOffset: (j['startOffset'] as num?)?.toInt() ?? 0,
      endOffset: (j['endOffset'] as num?)?.toInt() ?? text.length,
      text: text,
      speechText: (speech == null || speech.trim().isEmpty) ? text : speech,
      type: segmentType,
      speakerId: speakerId,
      speakerName: speakerName,
      speakerGender: _normalizeGender(j['speakerGender']?.toString()),
      voiceId: j['voiceId']?.toString(),
      narrativePerspective:
          j['narrativePerspective']?.toString() ?? 'THIRD_PERSON',
      deliveryStyle:
          (j['deliveryStyle'] ?? j['emotion'])?.toString() ?? 'NEUTRAL',
      attributionConfidence:
          ((j['attributionConfidence'] ?? j['confidence']) as num?)
                  ?.toDouble() ??
              1.0,
      sequenceNumber: (j['sequenceNumber'] as num?)?.toInt() ?? 0,
      provisional: j['provisional'] != false,
    );
  }

  static String _normalizeGender(String? raw) {
    final g = (raw ?? '').toUpperCase();
    if (g.startsWith('F')) return 'FEMALE';
    if (g.startsWith('M')) return 'MALE';
    return 'NEUTRAL';
  }

  static String _slug(String value) {
    final s = value
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    return s.isEmpty ? 'narrator' : s;
  }
}

class NarrationChapter {
  final int chapterIndex;
  final String chapterId;
  final String title;
  final int? pageNumber;
  final String? epubAnchor;
  final String text;
  final int startOffset;
  final List<NarrationSegment> segments;
  final NarrationAnalysisStatus status;
  final String analysisSource;
  final String? error;

  const NarrationChapter({
    required this.chapterIndex,
    required this.chapterId,
    required this.title,
    this.pageNumber,
    this.epubAnchor,
    required this.text,
    required this.startOffset,
    this.segments = const [],
    this.status = NarrationAnalysisStatus.pending,
    this.analysisSource = 'DETERMINISTIC',
    this.error,
  });

  bool get isAnalyzed => segments.isNotEmpty;
  int get endOffset => startOffset + text.length;

  NarrationChapter copyWith({
    List<NarrationSegment>? segments,
    NarrationAnalysisStatus? status,
    String? analysisSource,
    String? error,
  }) =>
      NarrationChapter(
        chapterIndex: chapterIndex,
        chapterId: chapterId,
        title: title,
        pageNumber: pageNumber,
        epubAnchor: epubAnchor,
        text: text,
        startOffset: startOffset,
        segments: segments ?? this.segments,
        status: status ?? this.status,
        analysisSource: analysisSource ?? this.analysisSource,
        error: error,
      );

  Map<String, dynamic> toJson() => {
        'chapterIndex': chapterIndex,
        'chapterId': chapterId,
        'title': title,
        if (pageNumber != null) 'pageNumber': pageNumber,
        if (epubAnchor != null) 'epubAnchor': epubAnchor,
        'text': text,
        'startOffset': startOffset,
        'segments': segments.map((s) => s.toJson()).toList(),
        'status': status.name,
        'analysisSource': analysisSource,
      };

  factory NarrationChapter.fromJson(Map<String, dynamic> j) => NarrationChapter(
        chapterIndex: (j['chapterIndex'] as num?)?.toInt() ?? 0,
        chapterId: j['chapterId']?.toString() ?? '',
        title: j['title']?.toString() ?? '',
        pageNumber: (j['pageNumber'] as num?)?.toInt(),
        epubAnchor: j['epubAnchor']?.toString(),
        text: j['text']?.toString() ?? '',
        startOffset: (j['startOffset'] as num?)?.toInt() ?? 0,
        segments: ((j['segments'] as List?) ?? const [])
            .whereType<Map>()
            .map((m) => NarrationSegment.fromJson(
                Map<String, dynamic>.from(m)))
            .toList(),
        status: NarrationAnalysisStatus.values.firstWhere(
          (s) => s.name == j['status'],
          orElse: () => NarrationAnalysisStatus.pending,
        ),
        analysisSource: j['analysisSource']?.toString() ?? 'DETERMINISTIC',
      );
}

class NarrationCastMember {
  final String speakerId;
  final String displayName;
  final String roleType;
  final String gender;
  final String voiceProvider;
  final String? voiceId;
  final String? voiceName;
  final String? accent;
  final double pitch;
  final double speed;
  final bool isUserOverride;
  final String? previewUrl;
  final List<String> aliases;

  const NarrationCastMember({
    required this.speakerId,
    required this.displayName,
    this.roleType = 'CHARACTER',
    this.gender = 'NEUTRAL',
    this.voiceProvider = 'DEVICE',
    this.voiceId,
    this.voiceName,
    this.accent,
    this.pitch = 1.0,
    this.speed = 1.0,
    this.isUserOverride = false,
    this.previewUrl,
    this.aliases = const [],
  });

  NarrationCastMember copyWith({
    String? displayName,
    String? roleType,
    String? gender,
    String? voiceProvider,
    String? voiceId,
    String? voiceName,
    String? accent,
    double? pitch,
    double? speed,
    bool? isUserOverride,
    String? previewUrl,
    List<String>? aliases,
  }) =>
      NarrationCastMember(
        speakerId: speakerId,
        displayName: displayName ?? this.displayName,
        roleType: roleType ?? this.roleType,
        gender: gender ?? this.gender,
        voiceProvider: voiceProvider ?? this.voiceProvider,
        voiceId: voiceId ?? this.voiceId,
        voiceName: voiceName ?? this.voiceName,
        accent: accent ?? this.accent,
        pitch: pitch ?? this.pitch,
        speed: speed ?? this.speed,
        isUserOverride: isUserOverride ?? this.isUserOverride,
        previewUrl: previewUrl ?? this.previewUrl,
        aliases: aliases ?? this.aliases,
      );

  Map<String, dynamic> toJson() => {
        'speakerId': speakerId,
        'displayName': displayName,
        'roleType': roleType,
        'gender': gender,
        'voiceProvider': voiceProvider,
        if (voiceId != null) 'voiceId': voiceId,
        if (voiceName != null) 'voiceName': voiceName,
        if (accent != null) 'accent': accent,
        'pitch': pitch,
        'speed': speed,
        'isUserOverride': isUserOverride,
        if (previewUrl != null) 'previewUrl': previewUrl,
        'aliases': aliases,
      };

  factory NarrationCastMember.fromJson(Map<String, dynamic> j) =>
      NarrationCastMember(
        speakerId: j['speakerId']?.toString() ??
            NarrationSegment._slug(j['name']?.toString() ?? ''),
        displayName:
            (j['displayName'] ?? j['name'])?.toString() ?? 'Narrator',
        roleType: j['roleType']?.toString() ?? 'CHARACTER',
        gender: NarrationSegment._normalizeGender(
            (j['gender'] ?? j['speakerGender'])?.toString()),
        voiceProvider: j['voiceProvider']?.toString() ?? 'DEVICE',
        voiceId: j['voiceId']?.toString(),
        voiceName: j['voiceName']?.toString(),
        accent: j['accent']?.toString(),
        pitch: (j['pitch'] as num?)?.toDouble() ?? 1.0,
        speed: (j['speed'] as num?)?.toDouble() ?? 1.0,
        isUserOverride: j['isUserOverride'] == true,
        previewUrl: j['previewUrl']?.toString(),
        aliases: ((j['aliases'] as List?) ?? const [])
            .map((e) => e.toString())
            .toList(),
      );
}

/// Extracted chapter before analysis. Offsets are relative to the full document
/// for book-wide progress and relative to [text] for segment anchors.
class ExtractedNarrationChapter {
  final int chapterIndex;
  final String chapterId;
  final String title;
  final int? pageNumber;
  final String? epubAnchor;
  final String text;

  const ExtractedNarrationChapter({
    required this.chapterIndex,
    required this.chapterId,
    required this.title,
    this.pageNumber,
    this.epubAnchor,
    required this.text,
  });
}

class ExtractedNarrationDocument {
  final String documentId;
  final String bookId;
  final String fileId;
  final String title;
  final String format;
  final List<ExtractedNarrationChapter> chapters;
  final List<int> pagesWithoutText;
  final String? warning;

  const ExtractedNarrationDocument({
    required this.documentId,
    required this.bookId,
    required this.fileId,
    required this.title,
    required this.format,
    required this.chapters,
    this.pagesWithoutText = const [],
    this.warning,
  });

  int get totalCharacters =>
      chapters.fold<int>(0, (sum, c) => sum + c.text.length);
}

class PronunciationRule {
  final String pattern;
  final String replacement;
  final bool matchCase;

  const PronunciationRule({
    required this.pattern,
    required this.replacement,
    this.matchCase = false,
  });

  Map<String, dynamic> toJson() => {
        'pattern': pattern,
        'replacement': replacement,
        'matchCase': matchCase,
      };

  factory PronunciationRule.fromJson(Map<String, dynamic> j) =>
      PronunciationRule(
        pattern: j['pattern']?.toString() ?? '',
        replacement: j['replacement']?.toString() ?? '',
        matchCase: j['matchCase'] == true,
      );
}

class NarrationPreferences {
  final NarrationMode mode;
  final double speed;
  final double pitch;
  final String? deviceVoiceName;
  final String? deviceVoiceLocale;
  final int? sleepTimerMinutes;
  final bool skipFootnotes;
  final bool skipHeadersFooters;
  final bool skipReferences;
  final bool consentAiAnalysis;
  final NarrationSynthChoice synthChoice;

  const NarrationPreferences({
    this.mode = NarrationMode.standardTts,
    this.speed = 1.0,
    this.pitch = 1.0,
    this.deviceVoiceName,
    this.deviceVoiceLocale,
    this.sleepTimerMinutes,
    this.skipFootnotes = false,
    this.skipHeadersFooters = true,
    this.skipReferences = false,
    this.consentAiAnalysis = false,
    this.synthChoice = NarrationSynthChoice.lowCostDevice,
  });

  NarrationPreferences copyWith({
    NarrationMode? mode,
    double? speed,
    double? pitch,
    String? deviceVoiceName,
    String? deviceVoiceLocale,
    int? sleepTimerMinutes,
    bool clearSleepTimer = false,
    bool? skipFootnotes,
    bool? skipHeadersFooters,
    bool? skipReferences,
    bool? consentAiAnalysis,
    NarrationSynthChoice? synthChoice,
  }) =>
      NarrationPreferences(
        mode: mode ?? this.mode,
        speed: speed ?? this.speed,
        pitch: pitch ?? this.pitch,
        deviceVoiceName: deviceVoiceName ?? this.deviceVoiceName,
        deviceVoiceLocale: deviceVoiceLocale ?? this.deviceVoiceLocale,
        sleepTimerMinutes:
            clearSleepTimer ? null : (sleepTimerMinutes ?? this.sleepTimerMinutes),
        skipFootnotes: skipFootnotes ?? this.skipFootnotes,
        skipHeadersFooters: skipHeadersFooters ?? this.skipHeadersFooters,
        skipReferences: skipReferences ?? this.skipReferences,
        consentAiAnalysis: consentAiAnalysis ?? this.consentAiAnalysis,
        synthChoice: synthChoice ?? this.synthChoice,
      );

  Map<String, dynamic> toJson() => {
        'mode': mode.wireName,
        'speed': speed,
        'pitch': pitch,
        if (deviceVoiceName != null) 'deviceVoiceName': deviceVoiceName,
        if (deviceVoiceLocale != null) 'deviceVoiceLocale': deviceVoiceLocale,
        if (sleepTimerMinutes != null) 'sleepTimerMinutes': sleepTimerMinutes,
        'skipFootnotes': skipFootnotes,
        'skipHeadersFooters': skipHeadersFooters,
        'skipReferences': skipReferences,
        'consentAiAnalysis': consentAiAnalysis,
        'synthMode': synthChoice.wireName,
      };

  factory NarrationPreferences.fromJson(Map<String, dynamic> j) =>
      NarrationPreferences(
        mode: NarrationMode.fromWire(j['mode']?.toString()),
        speed: ((j['speed'] as num?)?.toDouble() ?? 1.0).clamp(0.5, 2.0),
        pitch: ((j['pitch'] as num?)?.toDouble() ?? 1.0).clamp(0.5, 1.5),
        deviceVoiceName: j['deviceVoiceName']?.toString(),
        deviceVoiceLocale: j['deviceVoiceLocale']?.toString(),
        sleepTimerMinutes: (j['sleepTimerMinutes'] as num?)?.toInt(),
        skipFootnotes: j['skipFootnotes'] == true,
        skipHeadersFooters: j['skipHeadersFooters'] != false,
        skipReferences: j['skipReferences'] == true,
        consentAiAnalysis: j['consentAiAnalysis'] == true,
        synthChoice: NarrationSynthChoice.fromWire(j['synthMode']?.toString()),
      );

  String encode() => jsonEncode(toJson());
}
