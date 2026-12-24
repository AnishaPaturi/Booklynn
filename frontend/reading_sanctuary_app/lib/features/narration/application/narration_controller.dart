import 'dart:async';
import 'dart:convert';

import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';

import '../../../../core/account_preferences.dart';
import '../../../../core/network/network_providers.dart';
import '../../analytics/application/analytics_providers.dart';
import '../../analytics/data/models/activity_session.dart';
import '../../audiobook/domain/enums/audio_playback_state.dart';
import '../../audiobook/services/audiobook_artwork_uri.dart';
import '../../../shared/services/providers.dart' show booksProvider;
import '../../audiobook/presentation/providers/audiobook_providers.dart';
import '../../authentication/presentation/providers/auth_provider.dart';
import '../../reader/application/canonical_sync_service.dart';
import '../../reader/application/chapter_identity.dart';
import '../../reader/data/models/reader_document.dart';
import '../../text_to_speech/data/models/tts_document.dart';
import '../../text_to_speech/data/services/tts_service.dart';
import '../../text_to_speech/presentation/providers/tts_provider.dart';
import '../data/narration_audio_store.dart';
import '../data/narration_document_extractor.dart';
import '../data/narration_remote_service.dart';
import '../domain/narration_models.dart';
import '../domain/narration_segmenter.dart';
import '../domain/scientific_pronunciation.dart';
import 'narration_interruption.dart';

class NarrationScope {
  final String bookId;
  final String fileId;
  const NarrationScope(this.bookId, this.fileId);

  @override
  bool operator ==(Object other) =>
      other is NarrationScope &&
      other.bookId == bookId &&
      other.fileId == fileId;

  @override
  int get hashCode => Object.hash(bookId, fileId);
}

class NarrationHighlight {
  final int sourceOffset;
  final String? segmentId;
  final String text;
  final String speechText;
  final int wordStart;
  final int wordEnd;
  final String speakerName;
  final String? voiceName;
  final bool isDialogue;
  final int chapterIndex;
  final int? pageNumber;
  final String? epubAnchor;
  final double confidence;
  final String deliveryStyle;

  const NarrationHighlight({
    this.sourceOffset = 0,
    this.segmentId,
    required this.text,
    required this.speechText,
    this.wordStart = 0,
    this.wordEnd = 0,
    this.speakerName = 'Narrator',
    this.voiceName,
    this.isDialogue = false,
    this.chapterIndex = 0,
    this.pageNumber,
    this.epubAnchor,
    this.confidence = 1.0,
    this.deliveryStyle = 'NEUTRAL',
  });

  String get spokenWord {
    if (wordEnd <= wordStart || wordStart < 0 || wordEnd > speechText.length) {
      return '';
    }
    return speechText.substring(wordStart, wordEnd);
  }
}

class NarrationHost {
  final Future<void> Function(int page)? goToPdfPage;
  final Future<void> Function(String cfi)? goToEpubCfi;
  final void Function(NarrationHighlight? highlight)? onHighlight;
  final int? Function()? currentPdfPage;
  final String? Function()? currentEpubCfi;

  const NarrationHost({
    this.goToPdfPage,
    this.goToEpubCfi,
    this.onHighlight,
    this.currentPdfPage,
    this.currentEpubCfi,
  });
}

enum NarrationStage {
  idle,
  extracting,
  analyzingStructure,
  analyzingChunks,
  ready,
  error,
}

class NarrationState {
  final String bookId;
  final String fileId;
  final String title;
  final String format;
  final String documentId;
  final NarrationMode? mode;
  final NarrationPreferences prefs;
  final NarrationStage stage;
  final String statusMessage;
  final List<NarrationChapter> chapters;
  final List<NarrationSegment> units;
  final int currentIndex;
  final bool playing;
  final bool paused;
  final bool buffering;
  final int wordStart;
  final int wordEnd;
  final String? spokenWord;
  final NarrationHighlight? highlight;
  final List<NarrationCastMember> cast;
  final List<Map<String, String>> availableVoices;
  final Map<String, String>? selectedVoice;
  final List<PronunciationRule> pronunciations;
  final String? errorMessage;
  final String? notice;
  final bool provisional;
  final String analysisSource;
  final int analyzedChunks;
  final int totalChunks;
  final int preparedUnits;
  final int totalPreparedUnits;
  final bool preparing;
  final double preparationProgress;
  final bool expressiveCostApproved;
  final bool followEnabled;
  final NarrationOfflineStatus offline;
  final String documentType;
  final String narrativePerspective;
  final double volume;
  final DateTime? sleepTimerEndsAt;
  final int sleepRemainingSeconds;
  final bool usingAiProvider;

  const NarrationState({
    required this.bookId,
    required this.fileId,
    this.title = '',
    this.format = '',
    this.documentId = '',
    this.mode,
    this.prefs = const NarrationPreferences(),
    this.stage = NarrationStage.idle,
    this.statusMessage = '',
    this.chapters = const [],
    this.units = const [],
    this.currentIndex = 0,
    this.playing = false,
    this.paused = false,
    this.buffering = false,
    this.wordStart = 0,
    this.wordEnd = 0,
    this.spokenWord,
    this.highlight,
    this.cast = const [],
    this.availableVoices = const [],
    this.selectedVoice,
    this.pronunciations = const [],
    this.errorMessage,
    this.notice,
    this.provisional = true,
    this.analysisSource = 'DETERMINISTIC',
    this.analyzedChunks = 0,
    this.totalChunks = 0,
    this.preparedUnits = 0,
    this.totalPreparedUnits = 0,
    this.preparing = false,
    this.preparationProgress = 0,
    this.expressiveCostApproved = false,
    this.followEnabled = true,
    this.offline = const NarrationOfflineStatus(),
    this.documentType = 'UNKNOWN',
    this.narrativePerspective = 'THIRD_PERSON',
    this.volume = 1.0,
    this.sleepTimerEndsAt,
    this.sleepRemainingSeconds = 0,
    this.usingAiProvider = false,
  });

  bool get hasSession => mode != null;
  bool get hasUnits => units.isNotEmpty;
  bool get isBusy =>
      stage == NarrationStage.extracting ||
      stage == NarrationStage.analyzingStructure ||
      stage == NarrationStage.analyzingChunks;
  bool get isPaused => paused && !playing;

  NarrationSegment? get currentUnit =>
      currentIndex >= 0 && currentIndex < units.length
          ? units[currentIndex]
          : null;

  double get progressPercentage {
    if (units.isEmpty) return 0;
    final unit = currentUnit;
    final within = unit == null || unit.speechText.isEmpty
        ? 0.0
        : (wordEnd / unit.speechText.length).clamp(0.0, 1.0);
    return (((currentIndex + within) / units.length) * 100).clamp(0.0, 100.0);
  }

  String get sourceLabel => switch (mode) {
        NarrationMode.standardTts => 'Standard TTS narration',
        NarrationMode.aiMultiVoice => 'AI Multi-Voice narration',
        null => 'Booklynn narration',
      };

  String get currentChapterLabel {
    final unit = currentUnit;
    if (unit == null) return '';
    if (chapters.isNotEmpty) {
      final match = chapters
          .where((c) => c.chapterIndex == unit.chapterIndex)
          .firstOrNull;
      if (match != null && match.title.trim().isNotEmpty) return match.title;
    }
    return unit.pageNumber != null
        ? 'Page ${unit.pageNumber}'
        : 'Section ${unit.chapterIndex + 1}';
  }

  NarrationState copyWith({
    String? title,
    String? format,
    String? documentId,
    NarrationMode? mode,
    bool clearMode = false,
    NarrationPreferences? prefs,
    NarrationStage? stage,
    String? statusMessage,
    List<NarrationChapter>? chapters,
    List<NarrationSegment>? units,
    int? currentIndex,
    bool? playing,
    bool? paused,
    bool? buffering,
    int? wordStart,
    int? wordEnd,
    String? spokenWord,
    bool clearSpokenWord = false,
    NarrationHighlight? highlight,
    bool clearHighlight = false,
    List<NarrationCastMember>? cast,
    List<Map<String, String>>? availableVoices,
    Map<String, String>? selectedVoice,
    bool clearVoice = false,
    List<PronunciationRule>? pronunciations,
    String? errorMessage,
    bool clearError = false,
    String? notice,
    bool clearNotice = false,
    bool? provisional,
    String? analysisSource,
    int? analyzedChunks,
    int? totalChunks,
    int? preparedUnits,
    int? totalPreparedUnits,
    bool? preparing,
    double? preparationProgress,
    bool? expressiveCostApproved,
    bool? followEnabled,
    NarrationOfflineStatus? offline,
    String? documentType,
    String? narrativePerspective,
    double? volume,
    DateTime? sleepTimerEndsAt,
    bool clearSleepTimer = false,
    int? sleepRemainingSeconds,
    bool? usingAiProvider,
  }) {
    return NarrationState(
      bookId: bookId,
      fileId: fileId,
      title: title ?? this.title,
      format: format ?? this.format,
      documentId: documentId ?? this.documentId,
      mode: clearMode ? null : (mode ?? this.mode),
      prefs: prefs ?? this.prefs,
      stage: stage ?? this.stage,
      statusMessage: statusMessage ?? this.statusMessage,
      chapters: chapters ?? this.chapters,
      units: units ?? this.units,
      currentIndex: currentIndex ?? this.currentIndex,
      playing: playing ?? this.playing,
      paused: paused ?? this.paused,
      buffering: buffering ?? this.buffering,
      wordStart: wordStart ?? this.wordStart,
      wordEnd: wordEnd ?? this.wordEnd,
      spokenWord: clearSpokenWord ? null : (spokenWord ?? this.spokenWord),
      highlight: clearHighlight ? null : (highlight ?? this.highlight),
      cast: cast ?? this.cast,
      availableVoices: availableVoices ?? this.availableVoices,
      selectedVoice: clearVoice ? null : (selectedVoice ?? this.selectedVoice),
      pronunciations: pronunciations ?? this.pronunciations,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      notice: clearNotice ? null : (notice ?? this.notice),
      provisional: provisional ?? this.provisional,
      analysisSource: analysisSource ?? this.analysisSource,
      analyzedChunks: analyzedChunks ?? this.analyzedChunks,
      totalChunks: totalChunks ?? this.totalChunks,
      preparedUnits: preparedUnits ?? this.preparedUnits,
      totalPreparedUnits: totalPreparedUnits ?? this.totalPreparedUnits,
      preparing: preparing ?? this.preparing,
      preparationProgress: preparationProgress ?? this.preparationProgress,
      expressiveCostApproved:
          expressiveCostApproved ?? this.expressiveCostApproved,
      followEnabled: followEnabled ?? this.followEnabled,
      offline: offline ?? this.offline,
      documentType: documentType ?? this.documentType,
      narrativePerspective: narrativePerspective ?? this.narrativePerspective,
      volume: volume ?? this.volume,
      sleepTimerEndsAt:
          clearSleepTimer ? null : (sleepTimerEndsAt ?? this.sleepTimerEndsAt),
      sleepRemainingSeconds:
          sleepRemainingSeconds ?? this.sleepRemainingSeconds,
      usingAiProvider: usingAiProvider ?? this.usingAiProvider,
    );
  }
}

class NarrationController extends StateNotifier<NarrationState> {
  final Ref _ref;
  final NarrationScope scope;

  NarrationController({required Ref ref, required this.scope})
      : _ref = ref,
        super(NarrationState(bookId: scope.bookId, fileId: scope.fileId)) {}

  final NarrationDocumentExtractor _extractor = NarrationDocumentExtractor();
  final _synthesis = <(String, String, String), Future<NarrationAudioEntry?>>{};
  bool _ownsSpeech = false;
  bool _awaitingSpeech = false;
  Duration? _resumeAudio;
  int _saveGeneration = 0;
  int _playToken = 0;
  AudioPlayer? _player;
  StreamSubscription<PlayerState>? _playerStateSub;
  StreamSubscription<Duration>? _positionSub;
  StreamSubscription<AudioPlaybackStatus>? _audiobookSub;
  Timer? _sleepTimerTick;
  Timer? _prefetchTimer;
  Timer? _mediaThrottle;
  DateTime? _lastMediaPublish;
  int _mediaPublishRevision = 0;
  String? _mediaArtworkSource;
  Future<Uri?>? _mediaArtwork;

  ReaderDocument? _document;
  NarrationHost? _host;
  List<Map<String, String>> _deviceVoices = const [];
  final Map<String, Map<String, String>> _deviceVoiceForCast = {};
  final Map<String, int> _castDeviceIndex = {};
  List<Map<String, dynamic>> _elevenLabsVoices = const [];
  List<Map<String, dynamic>> _currentWordTimings = const [];
  NarrationAudioEntry? _currentAudioEntry;
  bool _usingExpressivePlayer = false;
  bool _expressiveApproved = false;
  // ignore: unused_field
  bool _ttsSpeaking = false;
  int _revision = 0;
  int _preparationRevision = 0;
  int _utteranceBaseOffset = 0;
  // ignore: unused_field
  int _lastPublishedProgress = -1;
  int? _restoredPage;
  String? _restoredCfi;
  int? _restoredChapterIndex;
  String? _canonicalResumeChapter;
  double? _canonicalResumeFraction;
  int? _restoredOffset;
  String? _restoredSegmentId;
  bool _disposed = false;
  DateTime? _lastProgressSave;
  List<ExtractedNarrationChapter> _extractedChaptersCache = const [];
  bool _extractionInProgress = false;
  bool _autoStartPending = false;
  bool _upgradeToAiPending = false;

  NarrationAudioStore get _store => _ref.read(narrationAudioStoreProvider);
  NarrationRemoteService get _remote =>
      _ref.read(narrationRemoteServiceProvider);
  TtsService get _tts => _ref.read(ttsServiceProvider);

  /// Provider reads throw once the owning container is disposing, which
  /// happens when teardown runs while a reader screen is being unmounted.
  TtsService? get _ttsIfAlive {
    try {
      return _ref.read(ttsServiceProvider);
    } catch (_) {
      return null;
    }
  }

  NarrationState get currentState => state;

  String _prefsKey() => 'narration_prefs:${scope.bookId}:${scope.fileId}';
  String _positionKey() =>
      'narration_last_position:${scope.bookId}:${scope.fileId}';

  String? _artwork;
  Future<void> configure({
    String? artwork,
    required String title,
    required String format,
    required ReaderDocument document,
    NarrationHost? host,
    int? initialPage,
    String? initialCfi,
    int? initialChapterIndex,
    int? initialOffset,
  }) async {
    _artwork = artwork;
    if (artwork != null && artwork.startsWith('data:image/')) {
      unawaited(audiobookArtworkUri(artwork).then((uri) {
        if (mounted && uri != null && _artwork == artwork)
          _artwork = uri.toString();
      }));
    }
    final sameDoc = state.documentId.isNotEmpty &&
        state.bookId == scope.bookId &&
        state.fileId == scope.fileId;
    if (host != null) _host = host;
    if (sameDoc && _document != null && state.hasSession) {
      // Keep the running session; just refresh the reader bridge.
      if (state.highlight != null) _host?.onHighlight?.call(state.highlight);
      return;
    }
    _document = document;
    _restoredPage = initialPage;
    _restoredCfi = initialCfi;
    _restoredChapterIndex = initialChapterIndex;
    _canonicalResumeChapter = null;
    _canonicalResumeFraction = null;
    _restoredOffset = initialOffset;
    state = state.copyWith(
      title: title,
      format: format,
      stage: NarrationStage.idle,
      statusMessage: '',
      clearError: true,
      clearNotice: true,
    );
    await _loadPreferencesAndCache()
        .timeout(const Duration(seconds: 2), onTimeout: () {});
    if (_disposed) return;
    await _bindAudioMonitoring()
        .timeout(const Duration(seconds: 4), onTimeout: () {});
  }

  @override
  void dispose() {
    _disposed = true;
    if (_ownsSpeech) pauseActiveNarration = null;
    _teardown();
    super.dispose();
  }

  void detachHost() {
    _host = null;
  }

  Future<void> _teardown() async {
    _revision++;
    _sleepTimerTick?.cancel();
    _prefetchTimer?.cancel();
    _mediaThrottle?.cancel();
    await _audiobookSub?.cancel();
    _audiobookSub = null;
    await _positionSub?.cancel();
    _positionSub = null;
    await _playerStateSub?.cancel();
    _playerStateSub = null;
    try {
      await _player?.stop();
    } catch (_) {}
    final tts = _ownsSpeech ? _ttsIfAlive : null;
    tts?.onStart = null;
    tts?.onComplete = null;
    tts?.onProgress = null;
    tts?.onError = null;
    tts?.onTransport = null;
    try {
      await tts?.stop();
      await tts?.clearMedia();
    } catch (_) {}
    try {
      _ref.read(activityTrackingServiceProvider).closeSession();
    } catch (_) {}
  }

  Future<void> _bindAudioMonitoring() async {
    try {
      await _tts.initialize();
    } catch (error) {
      debugPrint('Narration TTS init warning: $error');
    }
    try {
      _deviceVoices = await _tts.getVoices()
          .timeout(const Duration(seconds: 3), onTimeout: () => []);
    } catch (error) {
      debugPrint('Narration voice discovery failed: $error');
    }
    if (!mounted) return;
    state = state.copyWith(availableVoices: _deviceVoices);
    _audiobookSub ??= _ref
        .read(audiobookPlaybackServiceProvider)
        .playbackStatusStream
        .listen((status) {
      if (status == AudioPlaybackStatus.playing && state.playing) {
        unawaited(pause());
      }
    });
    if (_player == null) {
      try {
        final session =
            await AudioSession.instance.timeout(const Duration(seconds: 2));
        await session
            .configure(const AudioSessionConfiguration.speech())
            .timeout(const Duration(seconds: 2));
      } catch (_) {}
      _player = AudioPlayer();
      _playerStateSub = _player!.playerStateStream.listen((playerState) {
        if (_disposed || !mounted) return;
        if (playerState.processingState == ProcessingState.completed &&
            state.playing &&
            _usingExpressivePlayer) {
          _usingExpressivePlayer = false;
          unawaited(_onUnitComplete());
        } else if (playerState.processingState == ProcessingState.buffering ||
            playerState.processingState == ProcessingState.loading) {
          if (state.buffering != true && state.playing) {
            state = state.copyWith(buffering: true);
          }
        } else if (state.buffering && _usingExpressivePlayer) {
          state = state.copyWith(buffering: false);
        }
      });
      _positionSub = _player!.positionStream.listen(_onExpressivePosition);
    }
  }

  void _bindTtsCallbacks() {
    _tts.onStart = () {
      if (!_awaitingSpeech || !mounted || !state.playing) return;
      _ttsSpeaking = true;
      if (!mounted || !state.playing) return;
      if (state.buffering) state = state.copyWith(buffering: false);
    };
    _tts.onComplete = () {
      if (!_awaitingSpeech || !_ttsSpeaking || _usingExpressivePlayer) return;
      _awaitingSpeech = false;
      _ttsSpeaking = false;
      if (!mounted || !state.playing) return;
      unawaited(_onUnitComplete());
    };
    _tts.onProgress = (progress) {
      if (!_awaitingSpeech) return;
      _ttsSpeaking = true;
      if (!mounted || !state.playing || _usingExpressivePlayer) return;
      _applyTtsProgress(progress);
    };
    _tts.onError = (message) {
      if (!_awaitingSpeech) return;
      _awaitingSpeech = false;
      _ttsSpeaking = false;
      if (!mounted || !state.playing) return;
      debugPrint('Narration speech error: $message');
      _handlePlaybackFailure(
          'The speech engine could not read this segment. Check that a device voice is installed, then tap Retry.');
    };
    _tts.onTransport = (action) async {
      switch (action) {
        case 'play':
          if (!state.playing) await play();
        case 'pause':
          if (state.playing) await pause();
        case 'stop':
          await stop();
        case 'previous':
          await previousSentence();
        case 'next':
          await nextSentence();
      }
    };
  }

  Future<void> _loadPreferencesAndCache() async {
    var prefs = const NarrationPreferences();
    var pronunciations = const <PronunciationRule>[];
    try {
      final store = await AccountPreferences.getInstance()
          .timeout(const Duration(seconds: 2));
      final raw = store.getString(_prefsKey());
      if (raw != null) {
        prefs = NarrationPreferences.fromJson(
            jsonDecode(raw) as Map<String, dynamic>);
      }
      final rawPron = store.getString('narration_pronunciations');
      if (rawPron != null) {
        final decoded = jsonDecode(rawPron);
        if (decoded is List) {
          pronunciations = decoded
              .whereType<Map>()
              .map((m) =>
                  PronunciationRule.fromJson(Map<String, dynamic>.from(m)))
              .where((r) => r.pattern.isNotEmpty)
              .toList();
        }
      }
      final rawPos = store.getString(_positionKey());
      if (rawPos != null) {
        final map = jsonDecode(rawPos);
        if (map is Map) {
          final pos = Map<String, dynamic>.from(map);
          final updated = DateTime.tryParse(pos['updatedAt']?.toString() ?? '');
          final fresh = updated == null ||
              DateTime.now().difference(updated) < const Duration(days: 120);
          if (fresh) {
            _restoredPage ??= (pos['pageNumber'] as num?)?.toInt();
            _restoredCfi ??= pos['epubAnchor']?.toString();
            _restoredChapterIndex ??= (pos['chapterIndex'] as num?)?.toInt();
            _restoredOffset ??= (pos['textOffset'] as num?)?.toInt();
            _restoredSegmentId ??= pos['segmentId']?.toString();
          }
        }
      }
    } catch (error) {
      debugPrint('Could not restore narration preferences: $error');
    }
    final matchedVoice = prefs.deviceVoiceName == null
        ? null
        : _deviceVoices
            .where((v) =>
                v['name'] == prefs.deviceVoiceName &&
                v['locale'] == prefs.deviceVoiceLocale)
            .firstOrNull;
    if (!mounted) return;
    state = state.copyWith(
      prefs: prefs,
      pronunciations: pronunciations,
      selectedVoice: matchedVoice,
    );
    _expressiveApproved = false;
    state = state.copyWith(expressiveCostApproved: false);
    try {
      final remotePron = await _remote.fetchPronunciations();
      if (remotePron.isNotEmpty && mounted) {
        final merged = <String, PronunciationRule>{
          for (final r in pronunciations) r.pattern: r,
          for (final r in remotePron) r.pattern: r,
        };
        state = state.copyWith(pronunciations: merged.values.toList());
      }
    } catch (_) {}
    try {
      final canonical =
          await CanonicalSyncService(apiClient: _ref.read(apiClientProvider))
              .load(scope.bookId, localFirst: true);
      if (!mounted) return;
      if (canonical.lastActiveMode == SyncReadingMode.pdf ||
          canonical.lastActiveMode == SyncReadingMode.epub ||
          canonical.lastActiveMode == SyncReadingMode.audiobook) {
        _canonicalResumeChapter = ChapterIdentity.key(canonical.chapterId ?? '') ??
            ChapterIdentity.key(canonical.textAnchor ?? '');
        _canonicalResumeFraction = canonical.chapterFraction;
        // Cross-edition locators are not interchangeable.
        return;
      }
      if (_restoredPage == null && canonical.pdfPage != null) {
        _restoredPage = canonical.pdfPage;
      }
      if (_restoredCfi == null && canonical.epubCfi != null) {
        _restoredCfi = canonical.epubCfi;
      }
      if (_restoredChapterIndex == null &&
          (canonical.chapterIndex > 0 || canonical.pdfPage != null)) {
        _restoredChapterIndex = canonical.chapterIndex;
      }
      if (_restoredOffset == null && canonical.wordOffset > 0) {
        _restoredOffset = canonical.wordOffset;
      }
      _restoredSegmentId ??=
          canonical.multivoiceSegmentId ?? canonical.ttsSegmentId;
    } catch (_) {}
  }

  Future<void> _savePreferences() async {
    try {
      final store = await AccountPreferences.getInstance()
          .timeout(const Duration(seconds: 2));
      await store
          .setString(_prefsKey(), state.prefs.encode())
          .timeout(const Duration(seconds: 2));
      await store
          .setString(
            'narration_pronunciations',
            jsonEncode(state.pronunciations.map((r) => r.toJson()).toList()),
          )
          .timeout(const Duration(seconds: 2));
    } catch (_) {}
    unawaited(_remote.savePreferences(
      bookId: scope.bookId,
      fileId: scope.fileId,
      preferences: state.prefs,
    ));
  }

  Future<void> _updatePrefs(NarrationPreferences prefs) async {
    state = state.copyWith(prefs: prefs);
    await _savePreferences();
  }

  // ------------------------------------------------------------------
  // Mode selection and document preparation
  // ------------------------------------------------------------------

  Future<void> selectStandardTts({bool startPlayback = true}) async {
    if (_document == null) return;
    _autoStartPending = startPlayback;
    await _updatePrefs(state.prefs.copyWith(mode: NarrationMode.standardTts));
    final revision = ++_revision;
    await _stopEngines();
    if (!mounted || revision != _revision) return;
    state = state.copyWith(
      mode: NarrationMode.standardTts,
      clearError: true,
      clearNotice: true,
      playing: false,
      paused: false,
      buffering: false,
      stage: NarrationStage.extracting,
      statusMessage: 'Extracting document text…',
    );
    try {
      final doc = await _ensureExtraction();
      if (!mounted || revision != _revision) return;
      final chapters = _chaptersFromExtracted(doc);
      final units = _standardUnits(chapters);
      if (units.isEmpty) {
        throw const NarrationExtractionException(
            'No readable text was found in this document.');
      }
      await _applyStandardVoice();
      if (!mounted || revision != _revision) return;
      final startIndex = _resolveStartIndex(units);
      state = state.copyWith(
        documentId: doc.documentId,
        chapters: chapters,
        units: units,
        currentIndex: startIndex,
        stage: NarrationStage.ready,
        statusMessage: doc.warning ?? '',
        notice: doc.warning,
        provisional: false,
        analysisSource: 'STANDARD',
        usingAiProvider: false,
        cast: const [
          NarrationCastMember(
            speakerId: 'narrator',
            displayName: 'Narrator',
            roleType: 'NARRATOR',
            gender: 'NEUTRAL',
          )
        ],
      );
      await _updateOfflineStatus();
      if (_autoStartPending) {
        _autoStartPending = false;
        await play();
      }
    } on NarrationExtractionException catch (error) {
      if (!mounted || revision != _revision) return;
      state = state.copyWith(
        stage: NarrationStage.error,
        errorMessage: error.message,
        statusMessage: '',
      );
    } catch (error) {
      if (!mounted || revision != _revision) return;
      state = state.copyWith(
        stage: NarrationStage.error,
        errorMessage: 'Could not prepare narration: $error',
        statusMessage: '',
      );
    }
  }

  Future<void> selectMultiVoice({bool startPlayback = true}) async {
    if (_document == null) return;
    _autoStartPending = startPlayback;
    await _updatePrefs(state.prefs.copyWith(mode: NarrationMode.aiMultiVoice));
    final revision = ++_revision;
    await _stopEngines();
    if (!mounted || revision != _revision) return;
    state = state.copyWith(
      mode: NarrationMode.aiMultiVoice,
      clearError: true,
      clearNotice: true,
      playing: false,
      paused: false,
      buffering: false,
    );
    await _runMultiVoicePipeline(revision);
  }

  Future<void> grantAiConsentAndUpgrade() async {
    await _updatePrefs(state.prefs.copyWith(consentAiAnalysis: true));
    if (state.mode != NarrationMode.aiMultiVoice || _document == null) return;
    _upgradeToAiPending = true;
    final wasPlaying = state.playing;
    final resumeIndex = state.currentIndex;
    _autoStartPending = wasPlaying;
    final revision = ++_revision;
    await _stopEngines();
    if (!mounted || revision != _revision) return;
    state = state.copyWith(
      chapters: state.chapters
          .map((c) => c.copyWith(
              segments: const [], status: NarrationAnalysisStatus.pending))
          .toList(),
      units: const [],
      currentIndex: resumeIndex,
      analyzedChunks: 0,
      totalChunks: 0,
      playing: false,
      paused: false,
    );
    await _runMultiVoicePipeline(revision);
    _upgradeToAiPending = false;
  }

  Future<ExtractedNarrationDocument> _ensureExtraction() async {
    final cached = await _loadCachedDocument()
        .timeout(const Duration(seconds: 2), onTimeout: () => null);
    if (cached != null) return cached;
    if (_extractedChaptersCache.isNotEmpty) {
      return ExtractedNarrationDocument(
        documentId: state.documentId,
        bookId: scope.bookId,
        fileId: scope.fileId,
        title: state.title,
        format: state.format,
        chapters: _extractedChaptersCache,
      );
    }
    if (_extractionInProgress) {
      throw const NarrationExtractionException(
          'Extraction is already running.');
    }
    _extractionInProgress = true;
    try {
      final extracted = await _extractor
          .extract(
            document: _document!,
            skipHeadersFooters: state.prefs.skipHeadersFooters,
            skipFootnotes: state.prefs.skipFootnotes,
            skipReferences: state.prefs.skipReferences,
          )
          .timeout(const Duration(minutes: 2));
      _extractedChaptersCache = extracted.chapters;
      state = state.copyWith(documentId: extracted.documentId);
      return extracted;
    } finally {
      _extractionInProgress = false;
    }
  }

  Future<ExtractedNarrationDocument?> _loadCachedDocument() async {
    final doc = _document;
    if (doc == null) return null;
    final tempDocId =
        'nar-${_fnv1a('${doc.bookId}:${doc.fileId}:${doc.fileFormat.trim().toUpperCase()}')}';
    final cached = await _store
        .loadDocumentCache(tempDocId)
        .timeout(const Duration(seconds: 2), onTimeout: () => null);
    if (cached == null) return null;
    try {
      final chaptersRaw = (cached['chapters'] as List?) ?? const [];
      final chapters = chaptersRaw
          .whereType<Map>()
          .map((m) => ExtractedNarrationChapter(
                chapterIndex: (m['chapterIndex'] as num?)?.toInt() ?? 0,
                chapterId: m['chapterId']?.toString() ?? '',
                title: m['title']?.toString() ?? '',
                pageNumber: (m['pageNumber'] as num?)?.toInt(),
                epubAnchor: m['epubAnchor']?.toString(),
                text: m['text']?.toString() ?? '',
              ))
          .where((c) => c.text.trim().isNotEmpty)
          .toList();
      if (chapters.isEmpty) return null;
      _extractedChaptersCache = chapters;
      state = state.copyWith(
          documentId: cached['documentId']?.toString() ?? tempDocId);
      return ExtractedNarrationDocument(
        documentId: cached['documentId']?.toString() ?? tempDocId,
        bookId: scope.bookId,
        fileId: scope.fileId,
        title: state.title,
        format: state.format,
        chapters: chapters,
        warning: cached['warning']?.toString(),
      );
    } catch (_) {
      return null;
    }
  }

  List<NarrationChapter> _chaptersFromExtracted(
      ExtractedNarrationDocument doc) {
    var offset = 0;
    final chapters = <NarrationChapter>[];
    for (final c in doc.chapters) {
      chapters.add(NarrationChapter(
        chapterIndex: c.chapterIndex,
        chapterId: c.chapterId,
        title: c.title,
        pageNumber: c.pageNumber,
        epubAnchor: c.epubAnchor,
        text: c.text,
        startOffset: offset,
      ));
      offset += c.text.length;
    }
    return chapters;
  }

  List<NarrationSegment> _standardUnits(List<NarrationChapter> chapters) {
    final docId = state.documentId;
    final units = <NarrationSegment>[];
    var seq = 0;
    for (final chapter in chapters) {
      final text = chapter.text;
      // Split into sentences while keeping exact source offsets.
      final spans = <List<int>>[];
      var start = 0;
      for (var i = 0; i < text.length; i++) {
        final c = text[i];
        final terminator = c == '.' || c == '!' || c == '?' || c == '…';
        if (terminator) {
          var end = i + 1;
          while (end < text.length &&
              (text[end] == '.' ||
                  text[end] == '!' ||
                  text[end] == '?' ||
                  text[end] == '…')) {
            end++;
          }
          while (end < text.length &&
              (text[end] == '"' || text[end] == '”' || text[end] == '’')) {
            end++;
          }
          spans.add([start, end]);
          start = end;
          i = end - 1;
        } else if (c == '\n' && i - start > 0) {
          spans.add([start, i]);
          start = i + 1;
        }
      }
      if (start < text.length) spans.add([start, text.length]);
      for (final span in spans) {
        var s = span[0];
        var e = span[1];
        while (s < e && text[s].trim().isEmpty) {
          s++;
        }
        while (e > s && text[e - 1].trim().isEmpty) {
          e--;
        }
        while (s < e) {
          var partEnd = e;
          if (partEnd - s > 420) {
            final cut = _chunkBoundary(text.substring(s, e), 420);
            partEnd = s + cut;
            while (partEnd > s && text[partEnd - 1].trim().isEmpty) {
              partEnd--;
            }
          }
          if (partEnd <= s) break;
          final actual = text.substring(s, partEnd);
          if (actual.trim().isNotEmpty) {
            units.add(NarrationSegment(
              segmentId: 'ch${chapter.chapterIndex}-std-${seq + 1}',
              documentId: docId,
              chapterId: chapter.chapterId,
              chapterIndex: chapter.chapterIndex,
              pageNumber: chapter.pageNumber,
              epubAnchor: chapter.epubAnchor,
              startOffset: s,
              endOffset: partEnd,
              text: actual,
              speechText: actual,
              type: NarrationSegmentType.narration,
              speakerId: 'narrator',
              speakerName: 'Narrator',
              speakerGender: 'NEUTRAL',
              narrativePerspective: 'THIRD_PERSON',
              deliveryStyle: 'NEUTRAL',
              attributionConfidence: 1.0,
              sequenceNumber: seq++,
              provisional: false,
            ));
          }
          s = partEnd;
          while (s < e && text[s].trim().isEmpty) {
            s++;
          }
        }
      }
    }
    return units;
  }

  static int _chunkBoundary(String text, int limit) {
    final end = limit.clamp(1, text.length);
    final sentence = text.lastIndexOf(RegExp(r'[.!?,;]\s'), end);
    if (sentence > end ~/ 2) return sentence + 1;
    final space = text.lastIndexOf(' ', end);
    return space > end ~/ 2 ? space : end;
  }

  /// Playback units for multi-voice are rebuilt from chapter segments so cast
  /// changes apply without re-analyzing the document.
  List<NarrationSegment> _multiVoiceUnits() {
    final castById = {for (final c in state.cast) c.speakerId: c};
    final units = <NarrationSegment>[];
    for (final chapter in state.chapters) {
      if (chapter.segments.isEmpty) continue;
      final sorted = [...chapter.segments]
        ..sort((a, b) => a.startOffset.compareTo(b.startOffset));
      for (final seg in sorted) {
        final member = castById[seg.speakerId];
        units.add(seg.copyWith(
          speakerName: member?.displayName ?? seg.speakerName,
          speakerGender: member?.gender ?? seg.speakerGender,
          voiceId: member?.voiceId ?? seg.voiceId,
        ));
      }
    }
    return units;
  }

  Future<void> _runMultiVoicePipeline(int revision) async {
    final consent = state.prefs.consentAiAnalysis;
    state = state.copyWith(
      stage: NarrationStage.extracting,
      statusMessage: 'Extracting complete document…',
    );
    try {
      final extracted = await _ensureExtraction();
      if (!mounted || revision != _revision) return;
      final existingChapters = _chaptersFromExtracted(extracted);

      // Reuse device-cached analysis for offline playback and to avoid re-billing.
      if (!_upgradeToAiPending) {
        final cached =
            await _restoreCachedAnalysis(existingChapters, extracted);
        if (cached != null && mounted && revision == _revision) {
          state = state.copyWith(
            chapters: cached,
            documentId: extracted.documentId,
            stage: NarrationStage.ready,
            statusMessage: extracted.warning ?? '',
            notice: extracted.warning,
          );
          await _ensureCastAndVoices(forceAuto: false);
          if (!mounted || revision != _revision) return;
          final units = _multiVoiceUnits();
          final startIndex = _resolveStartIndex(units);
          state = state.copyWith(
            units: units,
            currentIndex: startIndex,
            provisional: cached.any((c) => c.segments.isEmpty),
          );
          await _updateOfflineStatus();
          if (_autoStartPending) {
            _autoStartPending = false;
            await play();
          }
          return;
        }
      }

      state = state.copyWith(
        chapters: existingChapters,
        documentId: extracted.documentId,
        stage: NarrationStage.analyzingStructure,
        statusMessage: 'Analyzing document structure…',
        analyzedChunks: 0,
        totalChunks: 0,
        provisional: true,
      );

      // Stage 2: whole-document structure.
      String documentType = 'UNKNOWN';
      String perspective = 'THIRD_PERSON';
      var analysisSource = 'DETERMINISTIC';
      final castMap = <String, NarrationCastMember>{};
      final structure = await _remote.analyzeDocument(
        bookId: scope.bookId,
        fileId: scope.fileId,
        documentId: extracted.documentId,
        title: state.title,
        chapters: extracted.chapters,
        documentType: null,
        consentGranted: consent,
      );
      if (structure != null) {
        documentType = structure.documentType;
        perspective = structure.narrativeStyle;
        analysisSource = structure.analysisSource;
        for (final member in structure.characters) {
          castMap[member.speakerId] = member;
        }
      } else {
        // Deterministic whole-document structure.
        final sample = extracted.chapters.map((c) => c.text).join('\n\n');
        documentType = NarrationSegmenter.detectDocumentType(sample, null);
        final seed = NarrationSegmenter.segment(
          documentId: extracted.documentId,
          chapterIndex: 0,
          chapterId: 'structure',
          sourceText:
              sample.length > 24000 ? sample.substring(0, 24000) : sample,
          documentType: documentType,
        );
        perspective = seed.narrativePerspective;
        for (final member in seed.characters) {
          castMap[member.speakerId] = member;
        }
      }
      if (!mounted || revision != _revision) return;
      state = state.copyWith(
        documentType: documentType,
        narrativePerspective: perspective,
        analysisSource: analysisSource,
        usingAiProvider: analysisSource == 'GEMINI',
        cast: castMap.values.toList(),
      );
      castMap.addAll({for (final c in state.cast) c.speakerId: c});

      // Plan chunks (bounded analysis units).
      final plan = <_ChunkPlan>[];
      for (final chapter in extracted.chapters) {
        if (chapter.text.trim().isEmpty) continue;
        final chunks = NarrationSegmenter.splitIntoChunks(chapter.text, 6000);
        for (var ci = 0; ci < chunks.length; ci++) {
          plan.add(_ChunkPlan(chapter, ci, chunks[ci]));
        }
      }
      if (plan.isEmpty) {
        throw const NarrationExtractionException(
            'No readable text was found in this document.');
      }
      if (!mounted || revision != _revision) return;
      state = state.copyWith(
        stage: NarrationStage.analyzingChunks,
        totalChunks: plan.length,
        analyzedChunks: 0,
        statusMessage: 'Analyzing speakers and dialogue…',
      );

      final chapterSegments = <int, List<NarrationSegment>>{};
      final chapterSource = <int, String>{};
      var processed = 0;
      String priorContext = '';
      // Publish a complete sequence once. Starting a partial sequence changes
      // the playback revision and used to cancel analysis of later chapters.
      var aiReachable = consent;
      _autoStartPending = _autoStartPending || state.playing;

      for (final chunk in plan) {
        if (!mounted || revision != _revision) return;
        final chapter = chunk.chapter;
        if (chapterSource[chapter.chapterIndex] == 'DETERMINISTIC' &&
            !aiReachable) {
          processed++;
          continue;
        }
        NarrationChunkResponse? response;
        if (aiReachable) {
          response = await _remote.analyzeChunk(
            bookId: scope.bookId,
            fileId: scope.fileId,
            documentId: extracted.documentId,
            chapterIndex: chapter.chapterIndex,
            chapterId: chapter.chapterId,
            title: chapter.title,
            pageNumber: chapter.pageNumber,
            epubAnchor: chapter.epubAnchor,
            text: chunk.chunk.text,
            offset: chunk.chunk.offset,
            chunkIndex: chunk.chunkIndex,
            documentType: documentType,
            cast: castMap.values.toList(),
            priorContext: priorContext,
            consentGranted: consent,
            useAi: true,
          );
          if (!mounted || revision != _revision) return;
          if (response == null || response.segments.isEmpty)
            aiReachable = false;
        }
        List<NarrationSegment> chunkSegments;
        if (response != null && response.segments.isNotEmpty) {
          chunkSegments = _shiftChunkSegments(
            response.segments,
            chapter,
            chunk.chunkIndex,
            chunk.chunk.offset,
          );
          for (final member in response.characters) {
            castMap.putIfAbsent(member.speakerId, () => member);
          }
          if (response.documentType.isNotEmpty &&
              response.documentType != 'UNKNOWN') {
            documentType = response.documentType;
          }
          if (response.analysisSource == 'GEMINI') {
            analysisSource = 'GEMINI';
          }
        } else {
          // Deterministic offline/local fallback for the whole chapter.
          final local = NarrationSegmenter.segment(
            documentId: extracted.documentId,
            chapterIndex: chapter.chapterIndex,
            chapterId: chapter.chapterId,
            pageNumber: chapter.pageNumber,
            epubAnchor: chapter.epubAnchor,
            sourceText: chapter.text,
            documentType: documentType,
            cast: castMap.values.toList(),
            chapterTitle: chapter.title,
          );
          for (final member in local.characters) {
            castMap.putIfAbsent(member.speakerId, () => member);
          }
          chapterSegments[chapter.chapterIndex] = local.segments;
          chapterSource[chapter.chapterIndex] = 'DETERMINISTIC';
          processed++;
          priorContext = local.segments.isEmpty ? '' : local.segments.last.text;
          state = state.copyWith(
            analyzedChunks: processed,
            statusMessage:
                'Analyzed ${chapter.title} (${processed}/${plan.length} parts)',
          );
          continue;
        }
        final existingList = chapterSegments[chapter.chapterIndex] ?? [];
        final combined = [...existingList, ...chunkSegments];
        chapterSegments[chapter.chapterIndex] = combined;
        chapterSource[chapter.chapterIndex] = analysisSource;
        priorContext = chunk.chunk.text.length > 800
            ? chunk.chunk.text.substring(chunk.chunk.text.length - 800)
            : chunk.chunk.text;
        processed++;
        if (processed >= plan.length ||
            plan[processed].chapter.chapterIndex != chapter.chapterIndex) {
          // Chapter complete: validate combined segments against full source.
          final validation = _validateAndCompleteChapter(
            chapter,
            combined,
            extracted.documentId,
            castMap,
          );
          if (validation == null) {
            final local = NarrationSegmenter.segment(
              documentId: extracted.documentId,
              chapterIndex: chapter.chapterIndex,
              chapterId: chapter.chapterId,
              pageNumber: chapter.pageNumber,
              epubAnchor: chapter.epubAnchor,
              sourceText: chapter.text,
              documentType: documentType,
              cast: castMap.values.toList(),
              chapterTitle: chapter.title,
            );
            for (final member in local.characters) {
              castMap.putIfAbsent(member.speakerId, () => member);
            }
            chapterSegments[chapter.chapterIndex] = local.segments;
            chapterSource[chapter.chapterIndex] = 'DETERMINISTIC';
          } else {
            chapterSegments[chapter.chapterIndex] = validation;
          }
        }
        state = state.copyWith(
          analyzedChunks: processed,
          statusMessage:
              'Analyzed ${chapter.title} (${processed}/${plan.length} parts)',
        );
      }

      if (!mounted || revision != _revision) return;
      final finalChapters = _mergeChapterSegments(
        existingChapters,
        chapterSegments,
        castMap,
      );
      state = state.copyWith(
        chapters: finalChapters,
        cast: castMap.values.toList(),
        documentType: documentType,
        narrativePerspective: perspective,
        analysisSource: analysisSource,
        usingAiProvider: analysisSource == 'GEMINI',
        stage: NarrationStage.ready,
        provisional: false,
        analyzedChunks: processed,
        totalChunks: plan.length,
        statusMessage: extracted.warning ?? '',
        notice: analysisSource == 'GEMINI'
            ? null
            : 'AI analysis is off or unavailable. Rule-based speaker analysis is used and marked provisional voice assignments may change.',
      );
      await _ensureCastAndVoices(forceAuto: false);
      if (!mounted || revision != _revision) return;
      final finalUnits = _multiVoiceUnits();
      final startIndex = _resolveStartIndex(finalUnits);
      state = state.copyWith(units: finalUnits, currentIndex: startIndex);
      await _cacheAnalysis();
      await _updateOfflineStatus();
      if (_autoStartPending && finalUnits.isNotEmpty) {
        _autoStartPending = false;
        await play();
      }
    } on NarrationExtractionException catch (error) {
      if (!mounted || revision != _revision) return;
      state = state.copyWith(
        stage: NarrationStage.error,
        errorMessage: error.message,
        statusMessage: '',
        provisional: false,
      );
    } catch (error) {
      if (!mounted || revision != _revision) return;
      state = state.copyWith(
        stage: NarrationStage.error,
        errorMessage: 'Could not analyze this document: $error',
        statusMessage: '',
        provisional: false,
      );
    }
  }

  List<NarrationSegment> _shiftChunkSegments(
    List<NarrationSegment> segments,
    ExtractedNarrationChapter chapter,
    int chunkIndex,
    int chunkOffset,
  ) {
    return segments.map((s) {
      final uniqueId = 'ch${chapter.chapterIndex}-c$chunkIndex-${s.segmentId}';
      return NarrationSegment(
        segmentId: uniqueId,
        documentId: state.documentId,
        chapterId: chapter.chapterId,
        chapterIndex: chapter.chapterIndex,
        pageNumber: chapter.pageNumber,
        epubAnchor: chapter.epubAnchor,
        startOffset: s.startOffset + chunkOffset,
        endOffset: s.endOffset + chunkOffset,
        text: s.text,
        speechText: s.speechText,
        type: s.type,
        speakerId: s.speakerId,
        speakerName: s.speakerName,
        speakerGender: s.speakerGender,
        voiceId: s.voiceId,
        narrativePerspective: s.narrativePerspective,
        deliveryStyle: s.deliveryStyle,
        attributionConfidence: s.attributionConfidence,
        sequenceNumber: s.sequenceNumber,
        provisional: s.provisional,
      );
    }).toList();
  }

  List<NarrationSegment>? _validateAndCompleteChapter(
    ExtractedNarrationChapter chapter,
    List<NarrationSegment> segments,
    String documentId,
    Map<String, NarrationCastMember> cast,
  ) {
    final normalized = segments
        .map((s) => NarrationSegment(
              segmentId: s.segmentId,
              documentId: documentId,
              chapterId: chapter.chapterId,
              chapterIndex: chapter.chapterIndex,
              pageNumber: chapter.pageNumber,
              epubAnchor: chapter.epubAnchor,
              startOffset: s.startOffset,
              endOffset: s.endOffset,
              text: s.text,
              speechText: s.speechText,
              type: s.type,
              speakerId: s.speakerId,
              speakerName: cast[s.speakerId]?.displayName ?? s.speakerName,
              speakerGender: cast[s.speakerId]?.gender ?? s.speakerGender,
              voiceId: cast[s.speakerId]?.voiceId ?? s.voiceId,
              narrativePerspective: s.narrativePerspective,
              deliveryStyle: s.deliveryStyle,
              attributionConfidence: s.attributionConfidence,
              sequenceNumber: s.sequenceNumber,
              provisional: true,
            ))
        .toList();
    return NarrationSegmenter.validateServerSegments(chapter.text, normalized);
  }

  List<NarrationChapter> _mergeChapterSegments(
    List<NarrationChapter> chapters,
    Map<int, List<NarrationSegment>> segmentsByChapter,
    Map<String, NarrationCastMember> cast,
  ) {
    return chapters.map((chapter) {
      final segments = segmentsByChapter[chapter.chapterIndex];
      if (segments == null) return chapter;
      final applied = segments.map((s) {
        final member = cast[s.speakerId];
        return s.copyWith(
          speakerName: member?.displayName ?? s.speakerName,
          speakerGender: member?.gender ?? s.speakerGender,
          voiceId: member?.voiceId ?? s.voiceId,
          provisional: true,
        );
      }).toList();
      return chapter.copyWith(
        segments: applied,
        status: NarrationAnalysisStatus.analyzed,
        analysisSource: 'ANALYZED',
      );
    }).toList();
  }

  List<NarrationSegment> _multiVoiceUnitsFrom(
    List<NarrationChapter> chapters,
    Map<String, NarrationCastMember> cast,
  ) {
    final units = <NarrationSegment>[];
    for (final chapter in chapters) {
      final sorted = [...chapter.segments]
        ..sort((a, b) => a.startOffset.compareTo(b.startOffset));
      for (final seg in sorted) {
        final member = cast[seg.speakerId];
        units.add(seg.copyWith(
          speakerName: member?.displayName ?? seg.speakerName,
          speakerGender: member?.gender ?? seg.speakerGender,
          voiceId: member?.voiceId ?? seg.voiceId,
        ));
      }
    }
    return units;
  }

  Future<List<NarrationChapter>?> _restoreCachedAnalysis(
    List<NarrationChapter> base,
    ExtractedNarrationDocument extracted,
  ) async {
    final cached = await _store
        .loadDocumentCache(extracted.documentId)
        .timeout(const Duration(seconds: 2), onTimeout: () => null);
    if (cached == null) return null;
    if (cached['textSignature'] != null &&
        (cached['textSignature'] as num?)?.toInt() !=
            extracted.totalCharacters) {
      return null;
    }
    try {
      final rawChapters = (cached['chapters'] as List?) ?? const [];
      final loaded = rawChapters
          .whereType<Map>()
          .map((m) => NarrationChapter.fromJson(Map<String, dynamic>.from(m)))
          .where((c) => c.segments.isNotEmpty)
          .toList();
      if (loaded.length != base.length || loaded.isEmpty) return null;
      if (base.any((chapter) => !loaded.any((c) =>
          c.chapterIndex == chapter.chapterIndex &&
          c.chapterId == chapter.chapterId &&
          c.text == chapter.text &&
          c.epubAnchor == chapter.epubAnchor))) return null;
      final byIndex = {for (final c in loaded) c.chapterIndex: c};
      final merged = base.map((c) => byIndex[c.chapterIndex] ?? c).toList();
      final cachedCast = ((cached['cast'] as List?) ?? const [])
          .whereType<Map>()
          .map(
              (m) => NarrationCastMember.fromJson(Map<String, dynamic>.from(m)))
          .toList();
      if (cachedCast.isNotEmpty) {
        state = state.copyWith(
          cast: cachedCast,
          documentType:
              cached['documentType']?.toString() ?? state.documentType,
          narrativePerspective: cached['narrativePerspective']?.toString() ??
              state.narrativePerspective,
          analysisSource:
              cached['analysisSource']?.toString() ?? 'DETERMINISTIC',
          usingAiProvider: cached['analysisSource'] == 'GEMINI',
          analyzedChunks: (cached['totalChunks'] as num?)?.toInt() ?? 1,
          totalChunks: (cached['totalChunks'] as num?)?.toInt() ?? 1,
        );
      }
      return merged;
    } catch (_) {
      return null;
    }
  }

  Future<void> _cacheAnalysis() async {
    final docId = state.documentId;
    if (docId.isEmpty) return;
    final totalChars =
        state.chapters.fold<int>(0, (sum, c) => sum + c.text.length);
    await _store.saveDocumentCache(docId, {
      'documentId': docId,
      'textSignature': totalChars,
      'documentType': state.documentType,
      'narrativePerspective': state.narrativePerspective,
      'analysisSource': state.analysisSource,
      'totalChunks': state.totalChunks,
      'cast': state.cast.map((c) => c.toJson()).toList(),
      'chapters': state.chapters.map((c) => c.toJson()).toList(),
      'savedAt': DateTime.now().toIso8601String(),
    }).timeout(const Duration(seconds: 2), onTimeout: () {});
  }

  // ------------------------------------------------------------------
  // Cast and voice assignment
  // ------------------------------------------------------------------

  Future<void> _ensureCastAndVoices({required bool forceAuto}) async {
    if (_deviceVoices.isEmpty) {
      try {
        _deviceVoices = await _tts
            .getVoices()
            .timeout(const Duration(seconds: 3), onTimeout: () => []);
      } catch (_) {}
    }
    var cast = [...state.cast];
    if (cast.isEmpty) {
      cast = [
        for (final c in NarrationSegmenter.segment(
          documentId: state.documentId,
          chapterIndex: 0,
          chapterId: 'cast',
          sourceText: state.chapters.isEmpty
              ? ''
              : state.chapters.first.text.substring(
                  0, state.chapters.first.text.length.clamp(0, 4000)),
          documentType: state.documentType,
        ).characters)
          c
      ];
      if (cast.isEmpty) {
        cast = const [
          NarrationCastMember(
            speakerId: 'narrator',
            displayName: 'Narrator',
            roleType: 'NARRATOR',
          )
        ];
      }
    }
    // Merge server-saved overrides when online.
    try {
      final remoteCast = await _remote.fetchCast(state.documentId);
      for (final remote in remoteCast) {
        final idx = cast.indexWhere((c) => c.speakerId == remote.speakerId);
        if (idx >= 0) {
          if (remote.isUserOverride) cast[idx] = remote;
        } else {
          cast.add(remote);
        }
      }
    } catch (_) {}
    if (!mounted) return;

    final expressive =
        state.prefs.synthChoice == NarrationSynthChoice.expressiveElevenLabs;
    if (expressive && _elevenLabsVoices.isEmpty) {
      final voices = await _remote.fetchElevenLabsVoices();
      if (!mounted) return;
      _elevenLabsVoices = voices;
    }
    if (expressive && _elevenLabsVoices.isEmpty) {
      state = state.copyWith(
        notice:
            'Expressive cloud voices are unavailable. AI Multi-Voice will use device voices until cloud voices are configured.',
      );
    }
    final useExpressive =
        expressive && _elevenLabsVoices.isNotEmpty && _expressiveApproved;
    _castDeviceIndex.clear();
    _deviceVoiceForCast.clear();
    var nextDeviceIndex = 0;
    final assignedCloud = <String>{};
    var nextCloudIndex = 0;
    final updated = <NarrationCastMember>[];
    final ordered = [...cast]..sort((a, b) {
        final aNarr = a.roleType == 'NARRATOR' ? 0 : 1;
        final bNarr = b.roleType == 'NARRATOR' ? 0 : 1;
        return aNarr.compareTo(bNarr);
      });
    for (final member in ordered) {
      var next = member;
      final missingVoice = (member.voiceId == null || member.voiceId!.isEmpty);
      if (forceAuto ||
          missingVoice ||
          (!member.isUserOverride && _upgradeToAiPending)) {
        if (useExpressive) {
          final pool = _elevenLabsVoices;
          final wanted = member.gender.toLowerCase();
          final gendered = pool.where((v) {
            final g = (v['gender'] ?? '').toString().toLowerCase();
            return wanted.isNotEmpty && wanted != 'neutral' && g == wanted;
          }).toList();
          final source = gendered.isNotEmpty ? gendered : pool;
          final chosen = source
                  .where((v) => !assignedCloud.contains(v['voiceId']))
                  .firstOrNull ??
              pool
                  .where((v) => !assignedCloud.contains(v['voiceId']))
                  .firstOrNull ??
              source[nextCloudIndex % source.length];
          assignedCloud.add(chosen['voiceId'].toString());
          nextCloudIndex++;
          next = next.copyWith(
            voiceProvider: 'ELEVENLABS',
            voiceId: chosen['voiceId']?.toString(),
            voiceName: (chosen['name'] ?? chosen['voiceId'])?.toString(),
            accent: chosen['accent']?.toString(),
            gender: member.gender == 'NEUTRAL'
                ? ((chosen['gender'] ?? '')
                        .toString()
                        .toLowerCase()
                        .contains('female')
                    ? 'FEMALE'
                    : (chosen['gender'] ?? '')
                            .toString()
                            .toLowerCase()
                            .contains('male')
                        ? 'MALE'
                        : 'NEUTRAL')
                : member.gender,
            pitch: member.pitch,
            isUserOverride: false,
          );
        } else {
          Map<String, String>? voice;
          if (_deviceVoices.isNotEmpty) {
            voice = _deviceVoices[nextDeviceIndex % _deviceVoices.length];
            nextDeviceIndex++;
          }
          _castDeviceIndex[member.speakerId] = _deviceVoices.isEmpty
              ? 0
              : (nextDeviceIndex - 1) % _deviceVoices.length;
          if (voice != null) _deviceVoiceForCast[member.speakerId] = voice;
          final basePitch = switch (member.gender) {
            'FEMALE' => 1.12,
            'MALE' => 0.88,
            _ => member.roleType == 'NARRATOR' ? 1.0 : 1.0,
          };
          next = next.copyWith(
            voiceProvider: 'DEVICE',
            voiceId: voice == null
                ? null
                : 'device:${voice['name']}|${voice['locale']}',
            voiceName: voice?['name'] ?? member.voiceName,
            pitch: member.isUserOverride ? member.pitch : basePitch,
            isUserOverride: member.isUserOverride,
          );
        }
      } else if (member.voiceProvider == 'DEVICE' && member.voiceId != null) {
        final voice = _deviceVoices
            .where(
                (v) => 'device:${v['name']}|${v['locale']}' == member.voiceId)
            .firstOrNull;
        if (voice != null) {
          _deviceVoiceForCast[member.speakerId] = voice;
        }
      }
      updated.add(next);
    }
    // Restore original ordering (Narrator first, then discovery order).
    final byId = {for (final c in updated) c.speakerId: c};
    final finalCast = [
      for (final c in cast) byId[c.speakerId] ?? c,
    ];
    if (!mounted) return;
    state = state.copyWith(cast: finalCast, notice: state.notice);
    final rebuilt = _multiVoiceUnits();
    final idx = await _preserveCurrentPosition(rebuilt, _revision);
    if (!mounted) return;
    state = state.copyWith(units: rebuilt, currentIndex: idx);
  }

  Future<void> _applyStandardVoice() async {
    try {
      final voice = state.selectedVoice;
      if (voice != null &&
          (_deviceVoices.any((v) => v['name'] == voice['name']))) {
        await _tts.setVoice(voice);
      } else {
        await _tts.clearVoice();
      }
      await _tts.setSpeechRate(state.prefs.speed);
      await _tts.setPitch(state.prefs.pitch);
      await _tts.setVolume(state.volume);
    } catch (error) {
      debugPrint('Could not apply standard TTS voice: $error');
      state = state.copyWith(
        notice:
            'This device voice could not be loaded. Another installed voice or engine may work.',
      );
    }
  }

  Future<void> _applyCastVoiceForUnit(NarrationSegment unit) async {
    try {
      Map<String, String>? voice;
      double pitch = state.prefs.pitch;
      if (unit.speakerId == 'narrator' || unit.speakerId == 'uncertain') {
        voice = _deviceVoices
            .where((v) =>
                state.prefs.deviceVoiceName == null ||
                (v['name'] == state.prefs.deviceVoiceName &&
                    v['locale'] == state.prefs.deviceVoiceLocale))
            .firstOrNull;
      }
      voice ??= _deviceVoiceForCast[unit.speakerId];
      final member =
          state.cast.where((c) => c.speakerId == unit.speakerId).firstOrNull;
      if (member != null) {
        if (member.isUserOverride &&
            _deviceVoiceForCast.containsKey(unit.speakerId)) {
          voice = _deviceVoiceForCast[unit.speakerId];
        }
        if (voice == null && _deviceVoices.isNotEmpty) {
          final index = state.cast.indexOf(member);
          voice = _deviceVoices[index % _deviceVoices.length];
        }
        pitch = (member.pitch * state.prefs.pitch).clamp(0.5, 2.0);
      }
      if (voice != null) {
        await _tts.setVoice(voice);
      } else {
        await _tts.clearVoice();
      }
      await _tts.setSpeechRate(state.prefs.speed);
      await _tts.setPitch(pitch);
      await _tts.setVolume(state.volume);
    } catch (error) {
      debugPrint('Could not apply cast voice: $error');
    }
  }

  // ------------------------------------------------------------------
  // Playback
  // ------------------------------------------------------------------

  Future<void> play() async {
    if (!mounted || state.isBusy || state.units.isEmpty || state.playing)
      return;
    if (!state.paused && state.progressPercentage >= 100) {
      _utteranceBaseOffset = 0;
      state = state.copyWith(currentIndex: 0, wordStart: 0, wordEnd: 0);
    }
    _lastMediaPublish = null;
    final revision = ++_revision;
    final previous = _ref.read(activeNarrationScopeProvider);
    if (previous != null && previous != scope) {
      final old = _ref.read(narrationControllerProvider(previous).notifier);
      await old.pause();
      old._ownsSpeech = false;
      if (!mounted || revision != _revision) return;
    }
    _ownsSpeech = true;
    _ref.read(activeNarrationScopeProvider.notifier).state = scope;
    pauseActiveNarration = () async {
      if (mounted && state.playing) await pause();
    };
    try {
      await _tts.initialize().timeout(const Duration(seconds: 5));
    } catch (error) {
      if (mounted && !_disposed && revision == _revision) {
        _handlePlaybackFailure('Could not initialize narration: $error');
      }
      return;
    }
    if (!mounted || _disposed || revision != _revision) return;
    _bindTtsCallbacks();
    try {
      await _ref.read(audiobookPlaybackServiceProvider).pause();
    } catch (_) {}
    if (!mounted || revision != _revision) return;
    final unit = state.currentUnit;
    if (unit == null) return;
    if (state.mode == NarrationMode.standardTts) {
      await _applyStandardVoice();
    }
    if (!mounted || revision != _revision) return;
    state = state.copyWith(
      playing: true,
      paused: false,
      clearError: true,
      clearNotice: false,
    );
    _trackActivityStart();
    _publishMedia(playing: true);
    await _playCurrentUnit(revision);
  }

  Future<void> _playCurrentUnit(int revision) async {
    if (!mounted || revision != _revision || !state.playing) return;
    final unit = state.currentUnit;
    if (unit == null) return;
    final token = ++_playToken;
    _publishedHighlightForUnit(
        unit, _utteranceBaseOffset, _utteranceBaseOffset);
    if (_shouldUseExpressive()) {
      try {
        await _playExpressiveUnit(unit, revision);
        return;
      } catch (_) {
        if (!mounted ||
            token != _playToken ||
            revision != _revision ||
            !state.playing) return;
        await _fallbackVoice(unit, revision);
        return;
      }
    }
    await _playDeviceUnit(unit, revision);
  }

  Future<void> _fallbackVoice(NarrationSegment unit, int revision) async {
    _usingExpressivePlayer = false;
    _resumeAudio = null;
    try {
      await _player?.pause();
    } catch (_) {}
    if (!mounted ||
        revision != _revision ||
        !state.playing ||
        state.currentUnit?.segmentId != unit.segmentId) return;
    state = state.copyWith(
        buffering: false,
        statusMessage: '',
        notice:
            'Cloud audio unavailable. Using a device voice for this passage.');
    await _playDeviceUnit(unit, revision);
  }

  bool _shouldUseExpressive() =>
      state.mode == NarrationMode.aiMultiVoice &&
      state.prefs.synthChoice == NarrationSynthChoice.expressiveElevenLabs &&
      _elevenLabsVoices.isNotEmpty &&
      _expressiveApproved &&
      unitVoiceId(state.currentUnit)?.isNotEmpty == true &&
      !unitVoiceId(state.currentUnit)!.startsWith('device:');

  String? unitVoiceId(NarrationSegment? unit) {
    if (unit == null) return null;
    final member =
        state.cast.where((c) => c.speakerId == unit.speakerId).firstOrNull;
    return member?.voiceId ?? unit.voiceId;
  }

  Future<void> _playDeviceUnit(NarrationSegment unit, int revision) async {
    if (state.mode == NarrationMode.aiMultiVoice) {
      await _applyCastVoiceForUnit(unit);
    }
    if (!mounted || revision != _revision) return;
    _usingExpressivePlayer = false;
    final speech = unit.speechText.trim();
    if (speech.isEmpty) {
      await _onUnitComplete();
      return;
    }
    final baseOffset = _utteranceBaseOffset.clamp(0, speech.length);
    final remainder = speech.substring(baseOffset).trimLeft();
    if (remainder.isEmpty) {
      _utteranceBaseOffset = 0;
      await _onUnitComplete();
      return;
    }
    final leading = speech.substring(baseOffset).length - remainder.length;
    _utteranceBaseOffset = baseOffset + leading;
    final spoken = _prepareSpeech(remainder, unit);
    try {
      _ttsSpeaking = false;
      _awaitingSpeech = true;
      await _tts.speak(spoken);
    } catch (error) {
      if (!mounted || revision != _revision) return;
      _handlePlaybackFailure('Could not start narration: $error');
    }
  }

  String _prepareSpeech(String speechText, NarrationSegment unit) {
    final normalized = ScientificPronunciation.normalize(speechText,
        custom: state.pronunciations);
    final style = unit.deliveryStyle.toUpperCase();
    final trimmed = normalized.trim();
    if (trimmed.isEmpty) return trimmed;
    switch (style) {
      case 'QUESTION':
        return trimmed.endsWith('?') ? trimmed : '$trimmed?';
      case 'SHOUTING':
      case 'ANGRY':
      case 'EXCITED':
      case 'FEAR':
        // Express the delivery with natural pacing, never by adding words.
        return '$trimmed!';
      case 'WHISPER':
      case 'INTERNAL_THOUGHT':
      case 'SAD':
        return '... $trimmed ...';
      case 'SERIOUS':
      case 'CALM':
        return trimmed;
      default:
        return trimmed;
    }
  }

  Future<void> _playExpressiveUnit(NarrationSegment unit, int revision) async {
    final store = _store;
    final voiceId = unitVoiceId(unit) ?? 'default';
    var entry = await store.get(state.documentId, unit.segmentId, voiceId);
    if (!mounted || revision != _revision || !state.playing) return;
    if (entry == null) {
      if (!mounted || revision != _revision) return;
      state =
          state.copyWith(buffering: true, statusMessage: 'Preparing voice…');
      final synthesized = await _synthesizeUnit(unit, voiceId);
      if (!mounted || revision != _revision) return;
      if (synthesized == null) {
        throw StateError('Cloud audio unavailable');
      }
      entry = synthesized;
    }
    _currentAudioEntry = entry;
    _currentWordTimings = entry.wordTimings;
    final player = _player;
    if (player == null) throw StateError('Audio player unavailable');
    try {
      _usingExpressivePlayer = false;
      final duration = await player.setFilePath(entry.filePath);
      if (!mounted || revision != _revision || !state.playing) return;
      await player.setSpeed(state.prefs.speed.clamp(0.5, 2.0));
      await player.setVolume(state.volume);
      if (!mounted || revision != _revision || !state.playing) return;
      final target = _resumeAudio ??
          (duration != null && unit.speechText.isNotEmpty
              ? duration *
                  (_utteranceBaseOffset / unit.speechText.length)
                      .clamp(0.0, 0.999)
              : Duration.zero);
      _resumeAudio = null;
      await player.seek(target);
      if (!mounted || revision != _revision || !state.playing) return;
      _usingExpressivePlayer = true;
      state = state.copyWith(buffering: false, statusMessage: '');
      final token = _playToken;
      unawaited(player.play().catchError((Object error) async {
        if (mounted &&
            token == _playToken &&
            revision == _revision &&
            state.playing &&
            _usingExpressivePlayer) {
          _utteranceBaseOffset = _currentWordStartApprox();
          await _fallbackVoice(unit, revision);
        }
      }));
      _schedulePrefetch();
    } catch (error) {
      rethrow;
    }
  }

  Future<NarrationAudioEntry?> _synthesizeUnit(
      NarrationSegment unit, String voiceId) async {
    final key = (state.documentId, unit.segmentId, voiceId);
    final pending = _synthesis[key];
    if (pending != null) return pending;
    final future = _generateAudio(unit, voiceId, state.documentId);
    _synthesis[key] = future;
    try {
      return await future;
    } finally {
      _synthesis.remove(key);
    }
  }

  Future<NarrationAudioEntry?> _generateAudio(
      NarrationSegment unit, String voiceId, String documentId) async {
    try {
      final member =
          state.cast.where((c) => c.speakerId == unit.speakerId).firstOrNull;
      final spoken = _prepareSpeech(unit.speechText, unit);
      final result = await _remote
          .synthesize(
            bookId: scope.bookId,
            documentId: documentId,
            segmentId: unit.segmentId,
            chapterIndex: unit.chapterIndex,
            segmentIndex: unit.sequenceNumber,
            characterName: member?.displayName ?? unit.speakerName,
            deliveryStyle: unit.deliveryStyle,
            voiceId: voiceId,
            text: spoken,
            approvedCost: true,
          )
          .timeout(const Duration(seconds: 30));
      if (!mounted || documentId != state.documentId) return null;
      if (result == null || result.bytes.isEmpty) {
        if (result?.message != null && mounted) {
          state = state.copyWith(notice: result!.message);
        }
        return null;
      }
      return await _store.save(
        documentId: documentId,
        segmentId: unit.segmentId,
        voiceId: voiceId,
        bytes: result.bytes,
        durationMs: result.durationMs,
        wordTimings: result.wordTimings,
      );
    } catch (_) {
      return null;
    }
  }

  void _schedulePrefetch() {
    if (state.mode != NarrationMode.aiMultiVoice) return;
    if (state.prefs.synthChoice != NarrationSynthChoice.expressiveElevenLabs) {
      return;
    }
    if (state.preparing) return;
    _prefetchTimer?.cancel();
    _prefetchTimer = Timer(const Duration(milliseconds: 300), () {
      unawaited(_prefetchUpcoming().catchError((Object _) {}));
    });
  }

  Future<void> _prefetchUpcoming() async {
    if (!mounted || state.preparing || !state.playing) return;
    if (!_shouldUseExpressive()) return;
    final start = state.currentIndex + 1;
    var generated = 0;
    for (var i = start; i < state.units.length && generated < 2; i++) {
      if (!mounted || !state.playing || !_shouldUseExpressive()) break;
      final unit = state.units[i];
      final voiceId = unitVoiceId(unit);
      if (voiceId == null || voiceId.startsWith('device:')) break;
      final existing =
          await _store.get(state.documentId, unit.segmentId, voiceId);
      if (existing != null) continue;
      if (!mounted) return;
      final entry = await _synthesizeUnit(unit, voiceId);
      if (entry == null) break;
      generated++;
    }
  }

  void _applyTtsProgress(TtsProgress progress) {
    final unit = state.currentUnit;
    if (unit == null) return;
    final spokenLength = progress.text.length;
    if (spokenLength <= 0) return;
    final speechLength = unit.speechText.length;
    final remaining =
        (speechLength - _utteranceBaseOffset).clamp(0, speechLength);
    final fractionStart = (progress.start / spokenLength).clamp(0.0, 1.0);
    final fractionEnd = (progress.end / spokenLength).clamp(0.0, 1.0);
    final start = (_utteranceBaseOffset + fractionStart * remaining)
        .round()
        .clamp(0, speechLength);
    final end = (_utteranceBaseOffset + fractionEnd * remaining)
        .round()
        .clamp(start, speechLength);
    state = state.copyWith(
      wordStart: start,
      wordEnd: end,
      spokenWord: progress.word,
      buffering: false,
    );
    _publishedHighlightForUnit(unit, start, end);
    _maybePersistProgress();
    unawaited(_publishMedia(playing: true));
  }

  void _onExpressivePosition(Duration position) {
    if (_disposed || !mounted || !state.playing || !_usingExpressivePlayer) {
      return;
    }
    final unit = state.currentUnit;
    if (unit == null) return;
    final ms = position.inMilliseconds;
    var start = 0;
    var end = 0;
    if (_currentWordTimings.isNotEmpty) {
      var timingIndex = -1;
      for (var i = 0; i < _currentWordTimings.length; i++) {
        final st = (_currentWordTimings[i]['startMs'] as num?)?.toInt() ?? 0;
        final en =
            (_currentWordTimings[i]['endMs'] as num?)?.toInt() ?? st + 200;
        if (ms >= st && ms <= en) {
          timingIndex = i;
          break;
        }
      }
      if (timingIndex >= 0) {
        final words = RegExp(r'\S+').allMatches(unit.speechText).toList();
        if (words.isNotEmpty) {
          final mapped =
              (timingIndex * words.length / _currentWordTimings.length)
                  .floor()
                  .clamp(0, words.length - 1);
          start = words[mapped].start;
          end = words[mapped].end;
        }
      }
    }
    if (end == 0) {
      if (_currentWordTimings.isNotEmpty) return;
      final duration = _player?.duration?.inMilliseconds ??
          _currentAudioEntry?.durationMs ??
          0;
      if (duration <= 0) return;
      final words = RegExp(r'\S+').allMatches(unit.speechText).toList();
      if (words.isEmpty) return;
      final word =
          words[(ms * words.length ~/ duration).clamp(0, words.length - 1)];
      start = word.start;
      end = word.end;
    }
    if (state.wordStart == start && state.wordEnd == end) return;
    state = state.copyWith(
      wordStart: start,
      wordEnd: end,
      spokenWord: end > start ? unit.speechText.substring(start, end) : '',
    );
    _publishedHighlightForUnit(unit, start, end);
    _maybePersistProgress();
    unawaited(_publishMedia(playing: true));
  }

  void _publishedHighlightForUnit(
    NarrationSegment unit,
    int start,
    int end,
  ) {
    final member =
        state.cast.where((c) => c.speakerId == unit.speakerId).firstOrNull;
    final highlight = NarrationHighlight(
      sourceOffset: unit.startOffset,
      segmentId: unit.segmentId,
      text: unit.text,
      speechText: unit.speechText,
      wordStart: start,
      wordEnd: end,
      speakerName: member?.displayName ?? unit.speakerName,
      voiceName: member?.voiceName,
      isDialogue: unit.type == NarrationSegmentType.dialogue ||
          unit.type == NarrationSegmentType.question ||
          unit.type == NarrationSegmentType.answer,
      chapterIndex: unit.chapterIndex,
      pageNumber: unit.pageNumber,
      epubAnchor: unit.epubAnchor,
      confidence: unit.attributionConfidence,
      deliveryStyle: unit.deliveryStyle,
    );
    state = state.copyWith(highlight: highlight);
    if (state.followEnabled) {
      unawaited(_followNarrationHighlight(highlight));
    }
    _lastPublishedProgress = state.progressPercentage.round();
  }

  bool _followingNavigation = false;

  Future<void> _followNarrationHighlight(NarrationHighlight highlight) async {
    final host = _host;
    if (host == null || _followingNavigation) return;
    final page = highlight.pageNumber;
    final cfi = highlight.epubAnchor;
    _followingNavigation = true;
    try {
      if (page != null && host.currentPdfPage?.call() != page) {
        await host.goToPdfPage?.call(page);
      } else if (page == null && cfi != null &&
          !(host.currentEpubCfi?.call() ?? '').startsWith(_cfiPrefix(cfi))) {
        await host.goToEpubCfi?.call(cfi);
      }
    } catch (error) {
      debugPrint('Narration reader navigation failed: $error');
      return;
    } finally {
      _followingNavigation = false;
    }
    if (!mounted || _host != host || !state.followEnabled || !state.playing) return;
    final latest = state.highlight;
    if (latest == null) return;
    if (latest.pageNumber != page || latest.epubAnchor != cfi) {
      unawaited(_followNarrationHighlight(latest));
      return;
    }
    host.onHighlight?.call(latest);
  }

  static String _cfiPrefix(String cfi) {
    final match = RegExp(r'epubcfi\(/6/\d+').firstMatch(cfi);
    return match?.group(0) ?? cfi;
  }

  void _maybePersistProgress() {
    final now = DateTime.now();
    if (_lastProgressSave == null ||
        now.difference(_lastProgressSave!) >= const Duration(seconds: 3)) {
      _lastProgressSave = now;
      unawaited(_savePosition());
    }
  }

  Future<void> _onUnitComplete() async {
    if (!mounted || !state.playing) return;
    _utteranceBaseOffset = 0;
    _resumeAudio = null;
    _playToken++;
    if (state.currentIndex + 1 >= state.units.length) {
      _host?.onHighlight?.call(null);
      state = state.copyWith(
        clearHighlight: true,
        playing: false,
        paused: false,
        buffering: false,
        currentIndex: state.units.isEmpty ? 0 : state.units.length - 1,
        wordStart: state.currentUnit?.speechText.length ?? 0,
        wordEnd: state.currentUnit?.speechText.length ?? 0,
        clearSpokenWord: true,
      );
      await _stopEngines();
      try {
        _ref.read(activityTrackingServiceProvider).closeSession();
      } catch (_) {}
      await _savePosition(immediateCloudSync: true);
      await _tts.clearMedia();
      return;
    }
    final next = state.currentIndex + 1;
    state = state.copyWith(
      currentIndex: next,
      wordStart: 0,
      wordEnd: 0,
      clearSpokenWord: true,
      buffering: false,
    );
    _maybePersistProgress();
    final revision = _revision;
    await _playCurrentUnit(revision);
  }

  void _handlePlaybackFailure(String message) {
    _ttsSpeaking = false;
    state = state.copyWith(
      playing: false,
      paused: true,
      buffering: false,
      errorMessage: message,
    );
    try {
      _ref.read(activityTrackingServiceProvider).closeSession();
    } catch (_) {}
    unawaited(_stopEngines());
    unawaited(_savePosition(immediateCloudSync: true));
  }

  Future<void> pause() async {
    if (!state.playing) return;
    final revision = ++_revision;
    _resumeAudio = _usingExpressivePlayer ? _player?.position : null;
    _utteranceBaseOffset = _currentWordStartApprox();
    state = state.copyWith(
      playing: false,
      paused: true,
      buffering: false,
      clearSpokenWord: true,
      wordStart: _utteranceBaseOffset,
      wordEnd: _utteranceBaseOffset,
    );
    await _stopEngines();
    if (!mounted || revision != _revision) return;
    try {
      _ref.read(activityTrackingServiceProvider).closeSession();
    } catch (_) {}
    await _publishMedia(playing: false);
    if (mounted && revision == _revision)
      unawaited(_savePosition(immediateCloudSync: true));
  }

  Future<void> resume() async {
    if (!state.paused || state.playing) return;
    await play();
  }

  Future<void> stop() async {
    final revision = ++_revision;
    _resumeAudio = null;
    _sleepTimerTick?.cancel();
    _sleepTimerTick = null;
    _autoStartPending = false;
    _utteranceBaseOffset = 0;
    state = state.copyWith(
      playing: false,
      paused: false,
      buffering: false,
      wordStart: 0,
      wordEnd: 0,
      clearSpokenWord: true,
      clearHighlight: true,
      clearSleepTimer: true,
      clearError: true,
    );
    _host?.onHighlight?.call(null);
    await _stopEngines();
    if (!mounted || revision != _revision) return;
    try {
      _ref.read(activityTrackingServiceProvider).closeSession();
    } catch (_) {}
    await _savePosition(immediateCloudSync: true);
    await _tts.clearMedia();
  }

  Future<void> togglePlayPause() async {
    if (state.playing) {
      await pause();
    } else if (state.paused) {
      await resume();
    } else {
      await play();
    }
  }

  Future<void> _stopEngines() async {
    _awaitingSpeech = false;
    _playToken++;
    _usingExpressivePlayer = false;
    _ttsSpeaking = false;
    _prefetchTimer?.cancel();
    try {
      if (_ownsSpeech) await _tts.stop();
    } catch (_) {}
    try {
      await _player?.pause();
    } catch (_) {}
  }

  Future<void> nextSentence() async {
    if (state.currentIndex + 1 >= state.units.length) return;
    await _jumpToIndex(state.currentIndex + 1);
  }

  Future<void> previousSentence() async {
    if (state.currentIndex <= 0) return;
    await _jumpToIndex(state.currentIndex - 1);
  }

  Future<void> skipBackward() async {
    if (_usingExpressivePlayer && state.mode == NarrationMode.aiMultiVoice) {
      final pos = _player?.position ?? Duration.zero;
      if (pos > const Duration(seconds: 4)) {
        await _player?.seek(pos - const Duration(seconds: 10) < Duration.zero
            ? Duration.zero
            : pos - const Duration(seconds: 10));
        return;
      }
    }
    await _jumpToIndex(
        (state.currentIndex - 2).clamp(0, state.units.length - 1));
  }

  Future<void> skipForward() async {
    if (_usingExpressivePlayer && state.mode == NarrationMode.aiMultiVoice) {
      final pos = _player?.position ?? Duration.zero;
      final dur = _player?.duration ?? Duration.zero;
      final target = pos + const Duration(seconds: 10);
      if (dur > Duration.zero && target < dur) {
        await _player?.seek(target);
        return;
      }
    }
    await _jumpToIndex(
        (state.currentIndex + 2).clamp(0, state.units.length - 1));
  }

  Future<void> nextChapter() async {
    final unit = state.currentUnit;
    if (unit == null) return;
    final next =
        state.units.indexWhere((u) => u.chapterIndex > unit.chapterIndex);
    if (next >= 0) await _jumpToIndex(next);
  }

  Future<void> previousChapter() async {
    final unit = state.currentUnit;
    if (unit == null) return;
    final earlier =
        state.units.where((u) => u.chapterIndex < unit.chapterIndex).toList();
    if (earlier.isEmpty) return;
    final targetChapter = earlier.last.chapterIndex;
    final first =
        state.units.indexWhere((u) => u.chapterIndex == targetChapter);
    if (first >= 0) await _jumpToIndex(first);
  }

  Future<void> seekToUnit(int index, {bool autoPlay = true}) async {
    if (index < 0 || index >= state.units.length) return;
    if (state.isBusy) return;
    final backward = index < state.currentIndex ||
        (index == state.currentIndex && state.wordStart > 0);
    _utteranceBaseOffset = 0;
    _resumeAudio = null;
    if (state.playing && !autoPlay) await pause();
    if (!mounted) return;
    _resumeAudio = null;
    _utteranceBaseOffset = 0;
    if (state.playing) {
      _autoStartPending = autoPlay;
      final rev = ++_revision;
      await _stopEngines();
      if (!mounted || rev != _revision) return;
      state = state.copyWith(
        currentIndex: index,
        wordStart: 0,
        wordEnd: 0,
        clearSpokenWord: true,
        buffering: false,
      );
      _utteranceBaseOffset = 0;
      _trackActivityStart();
      await _playCurrentUnit(rev);
    } else {
      state = state.copyWith(
        currentIndex: index,
        wordStart: 0,
        wordEnd: 0,
        clearSpokenWord: true,
      );
    }
    await _savePosition(immediateCloudSync: true, intentionalBackward: backward);
    final unit = state.currentUnit;
    if (unit != null && state.followEnabled) {
      _publishedHighlightForUnit(unit, 0, 0);
    }
  }

  Future<void> _jumpToIndex(int index) async {
    if (index < 0 || index >= state.units.length) return;
    if (index == state.currentIndex && state.playing) return;
    await seekToUnit(index);
  }

  // ------------------------------------------------------------------
  // Audio settings
  // ------------------------------------------------------------------

  Future<void> setSpeed(double speed) async {
    final clamped = speed.clamp(0.5, 2.0).toDouble();
    final wasPlaying = state.playing;
    final beforeChange = _revision;
    final resumeOffset = _currentWordStartApprox();
    await _updatePrefs(state.prefs.copyWith(speed: clamped));
    if (!mounted || beforeChange != _revision) return;
    if (_usingExpressivePlayer) {
      // Pitch-preserving time stretching; playback does not restart.
      try {
        await _player?.setSpeed(clamped);
      } catch (_) {}
      _publishMedia(playing: state.playing);
      return;
    }
    if (wasPlaying) {
      final rev = ++_revision;
      await _stopEngines();
      if (!mounted || rev != _revision) return;
      if (state.mode == NarrationMode.standardTts) await _applyStandardVoice();
      if (!mounted || rev != _revision) return;
      _utteranceBaseOffset = resumeOffset;
      state = state.copyWith(playing: true, paused: false);
      await _playCurrentUnit(rev);
    } else if (state.mode == NarrationMode.standardTts) {
      await _applyStandardVoice();
    }
  }

  Future<void> setPitch(double pitch) async {
    final clamped = pitch.clamp(0.5, 1.5).toDouble();
    final wasPlaying = state.playing;
    final beforeChange = _revision;
    final resumeOffset = _currentWordStartApprox();
    await _updatePrefs(state.prefs.copyWith(pitch: clamped));
    if (!mounted || beforeChange != _revision) return;
    if (state.mode == NarrationMode.aiMultiVoice) {
      if (wasPlaying) {
        final rev = ++_revision;
        await _stopEngines();
        if (!mounted || rev != _revision) return;
        if (state.mode == NarrationMode.standardTts)
          await _applyStandardVoice();
        if (!mounted || rev != _revision) return;
        _utteranceBaseOffset = resumeOffset;
        state = state.copyWith(playing: true, paused: false);
        await _playCurrentUnit(rev);
      }
      return;
    }
    if (wasPlaying) {
      final rev = ++_revision;
      await _stopEngines();
      if (!mounted || rev != _revision) return;
      if (state.mode == NarrationMode.standardTts) await _applyStandardVoice();
      if (!mounted || rev != _revision) return;
      _utteranceBaseOffset = resumeOffset;
      state = state.copyWith(playing: true, paused: false);
      await _playCurrentUnit(rev);
    } else {
      await _applyStandardVoice();
    }
  }

  Future<void> setVolume(double volume) async {
    final clamped = volume.clamp(0.0, 1.0).toDouble();
    state = state.copyWith(volume: clamped);
    await _tts.setVolume(clamped);
    try {
      await _player?.setVolume(clamped);
    } catch (_) {}
  }

  int _currentWordStartApprox() {
    final unit = state.currentUnit;
    if (unit == null) return 0;
    if (state.wordStart > 0) return state.wordStart;
    if (_usingExpressivePlayer) {
      final pos = _player?.position.inMilliseconds ?? 0;
      final dur = _currentAudioEntry?.durationMs ?? 0;
      if (dur > 0) {
        return ((pos / dur).clamp(0.0, 1.0) * unit.speechText.length).round();
      }
    }
    return 0;
  }

  Future<void> setStandardVoice(Map<String, String>? voice) async {
    if (voice != null && !TtsService.isVoiceInstalled(voice)) return;
    final wasPlaying = state.playing;
    final beforeChange = _revision;
    final resumeOffset = _currentWordStartApprox();
    state = state.copyWith(selectedVoice: voice, clearVoice: voice == null);
    await _updatePrefs(state.prefs.copyWith(
      deviceVoiceName: voice?['name'],
      deviceVoiceLocale: voice?['locale'],
    ));
    if (!mounted || beforeChange != _revision) return;
    if (wasPlaying) {
      final rev = ++_revision;
      await _stopEngines();
      if (!mounted || rev != _revision) return;
      if (state.mode == NarrationMode.standardTts) await _applyStandardVoice();
      if (!mounted || rev != _revision) return;
      _utteranceBaseOffset = resumeOffset;
      state = state.copyWith(playing: true, paused: false);
      await _playCurrentUnit(rev);
    } else {
      await _applyStandardVoice();
    }
  }

  Future<void> previewStandardVoice() async {
    final wasPlaying = state.playing;
    if (wasPlaying) await pause();
    try {
      await _applyStandardVoice();
      await _tts.speak('This is how your narration voice sounds in Booklynn.');
      await Future<void>.delayed(const Duration(seconds: 3));
    } catch (_) {}
  }

  Future<void> previewCastVoice(String speakerId) async {
    if (state.playing) await pause();
    final member =
        state.cast.where((c) => c.speakerId == speakerId).firstOrNull;
    if (member == null) return;
    try {
      await _tts.stop();
      final voice = _deviceVoiceForCast[speakerId];
      if (voice != null) await _tts.setVoice(voice);
      await _tts.setPitch((member.pitch * state.prefs.pitch).clamp(0.5, 2.0));
      await _tts.setSpeechRate(state.prefs.speed);
      await _tts.speak(
          'Hello, I am ${member.displayName}. This is my narration voice.');
      await Future<void>.delayed(const Duration(seconds: 3));
    } catch (_) {}
  }

  Future<void> setSynthChoice(NarrationSynthChoice choice) async {
    if (choice == NarrationSynthChoice.expressiveElevenLabs &&
        !_expressiveApproved) {
      state = state.copyWith(
        notice:
            'Cloud voice synthesis uses ElevenLabs credits. Approve the cost before generating audio.',
      );
      return;
    }
    await _updatePrefs(state.prefs.copyWith(synthChoice: choice));
    if (!mounted) return;
    _elevenLabsVoices = const [];
    await _ensureCastAndVoices(forceAuto: true);
    if (!mounted) return;
    if (state.mode == NarrationMode.aiMultiVoice && state.playing) {
      // Restart the current sentence with the new voice provider.
      final rev = ++_revision;
      await _stopEngines();
      if (!mounted || rev != _revision) return;
      _utteranceBaseOffset = 0;
      state = state.copyWith(playing: true, paused: false);
      await _playCurrentUnit(rev);
    }
  }

  Future<void> approveExpressiveCost() async {
    _expressiveApproved = true;
    state = state.copyWith(expressiveCostApproved: true, clearNotice: true);
    await _updatePrefs(state.prefs
        .copyWith(synthChoice: NarrationSynthChoice.expressiveElevenLabs));
    if (!mounted) return;
    _elevenLabsVoices = const [];
    await _ensureCastAndVoices(forceAuto: true);
  }

  // ------------------------------------------------------------------
  // Cast customization
  // ------------------------------------------------------------------

  Future<void> changeCastVoice(
    String speakerId, {
    required String voiceId,
    String? voiceName,
    String? accent,
    String voiceProvider = 'DEVICE',
  }) async {
    final idx = state.cast.indexWhere((c) => c.speakerId == speakerId);
    if (idx < 0) return;
    final updated = [...state.cast];
    final deviceVoice = _deviceVoices.where((v) {
      return 'device:${v['name']}|${v['locale']}' == voiceId ||
          v['name'] == voiceName;
    }).firstOrNull;
    if (deviceVoice != null) {
      _deviceVoiceForCast[speakerId] = deviceVoice;
    }
    updated[idx] = updated[idx].copyWith(
      voiceProvider: voiceProvider,
      voiceId: voiceId,
      voiceName: voiceName,
      accent: accent,
      isUserOverride: true,
    );
    final changed = updated[idx];
    final castById = {for (final c in updated) c.speakerId: c};
    final affectedIds = <String>[];
    final newChapters = state.chapters.map((chapter) {
      final segs = chapter.segments.map((s) {
        if (s.speakerId != speakerId) return s;
        affectedIds.add(s.segmentId);
        return s.copyWith(voiceId: changed.voiceId);
      }).toList();
      return chapter.copyWith(segments: segs);
    }).toList();
    state = state.copyWith(
      cast: updated,
      chapters: newChapters,
      units: _multiVoiceUnitsFrom(newChapters, castById),
    );
    await _cacheAnalysis();
    await _store.invalidateSpeaker(state.documentId, affectedIds);
    final result = await _remote.saveCast(
      bookId: scope.bookId,
      fileId: scope.fileId,
      documentId: state.documentId,
      member: changed,
    );
    if (result != null && mounted) {
      final serverAffected =
          ((result['affectedSegmentIds'] as List?) ?? const [])
              .map((e) => e.toString())
              .toList();
      if (serverAffected.isNotEmpty) {
        await _store.invalidateSpeaker(state.documentId, serverAffected);
      }
      state = state.copyWith(
        notice:
            'Updated ${changed.displayName}. Only this character’s segments will be regenerated.',
      );
    }
    await _updateOfflineStatus();
  }

  Future<void> resetCast() async {
    final doc = _document;
    if (doc == null) return;
    final wasPlaying = state.playing;
    if (wasPlaying) await pause();
    for (final member in state.cast) {
      if (member.isUserOverride) {
        await _store.invalidateSpeaker(
            state.documentId,
            state.units
                .where((u) => u.speakerId == member.speakerId)
                .map((u) => u.segmentId));
      }
    }
    final fresh = <String, NarrationCastMember>{};
    for (final chapter in state.chapters) {
      final result = NarrationSegmenter.segment(
        documentId: state.documentId,
        chapterIndex: chapter.chapterIndex,
        chapterId: chapter.chapterId,
        pageNumber: chapter.pageNumber,
        epubAnchor: chapter.epubAnchor,
        sourceText: chapter.text,
        documentType: state.documentType,
        chapterTitle: chapter.title,
      );
      for (final member in result.characters) {
        fresh[member.speakerId] = member;
      }
    }
    state = state.copyWith(cast: fresh.values.toList());
    _upgradeToAiPending = false;
    await _ensureCastAndVoices(forceAuto: true);
    if (mounted) {
      state = state.copyWith(
        notice: 'Automatic voice assignment was restored.',
      );
    }
  }

  Future<void> mergeCharacters(
      String sourceSpeakerId, String targetSpeakerId) async {
    if (sourceSpeakerId == targetSpeakerId) return;
    final target =
        state.cast.where((c) => c.speakerId == targetSpeakerId).firstOrNull;
    if (target == null) return;
    final affected = state.units
        .where((u) => u.speakerId == sourceSpeakerId)
        .map((u) => u.segmentId)
        .toList();
    final newChapters = state.chapters.map((chapter) {
      final segs = chapter.segments.map((s) {
        if (s.speakerId != sourceSpeakerId) return s;
        return s.copyWith(
          speakerId: target.speakerId,
          speakerName: target.displayName,
          speakerGender: target.gender,
          voiceId: target.voiceId,
        );
      }).toList();
      return chapter.copyWith(segments: segs);
    }).toList();
    final newCast =
        state.cast.where((c) => c.speakerId != sourceSpeakerId).toList();
    final castById = {for (final c in newCast) c.speakerId: c};
    state = state.copyWith(
      cast: newCast,
      chapters: newChapters,
      units: _multiVoiceUnitsFrom(newChapters, castById),
    );
    await _store.invalidateSpeaker(state.documentId, affected);
    final serverAffected = await _remote.mergeCast(
      bookId: scope.bookId,
      fileId: scope.fileId,
      documentId: state.documentId,
      sourceSpeakerId: sourceSpeakerId,
      targetSpeakerId: targetSpeakerId,
      targetDisplayName: target.displayName,
    );
    if (serverAffected != null && serverAffected.isNotEmpty) {
      await _store.invalidateSpeaker(state.documentId, serverAffected);
    }
    if (mounted) {
      state = state.copyWith(
        notice: 'Merged characters into ${target.displayName}.',
      );
    }
    await _updateOfflineStatus();
  }

  Future<void> correctSpeaker(String segmentId, String speakerId) async {
    final member =
        state.cast.where((c) => c.speakerId == speakerId).firstOrNull;
    if (member == null) return;
    final newChapters = state.chapters.map((chapter) {
      final segs = chapter.segments.map((s) {
        if (s.segmentId != segmentId) return s;
        return s.copyWith(
          speakerId: member.speakerId,
          speakerName: member.displayName,
          speakerGender: member.gender,
          voiceId: member.voiceId,
        );
      }).toList();
      return chapter.copyWith(segments: segs);
    }).toList();
    final castById = {for (final c in state.cast) c.speakerId: c};
    state = state.copyWith(
      chapters: newChapters,
      units: _multiVoiceUnitsFrom(newChapters, castById),
    );
    await _store.invalidateSegment(state.documentId, segmentId);
    await _remote.correctSegmentSpeaker(
      bookId: scope.bookId,
      fileId: scope.fileId,
      segmentId: segmentId,
      speakerId: speakerId,
      displayName: member.displayName,
    );
    if (mounted) {
      state = state.copyWith(
        notice: 'Corrected speaker. Only that segment will be regenerated.',
      );
    }
  }

  // ------------------------------------------------------------------
  // Pronunciation, skip options, sleep timer
  // ------------------------------------------------------------------

  Future<void> addPronunciation(PronunciationRule rule) async {
    if (rule.pattern.trim().isEmpty || rule.replacement.trim().isEmpty) return;
    final updated = [
      ...state.pronunciations.where((r) => r.pattern != rule.pattern),
      rule,
    ];
    state = state.copyWith(pronunciations: updated);
    await _savePreferences();
    unawaited(_remote.savePronunciation(rule));
  }

  Future<void> removePronunciation(String pattern) async {
    state = state.copyWith(
      pronunciations:
          state.pronunciations.where((r) => r.pattern != pattern).toList(),
    );
    await _savePreferences();
    unawaited(_remote.deletePronunciation(pattern));
  }

  Future<void> setSkipOptions({
    bool? skipFootnotes,
    bool? skipHeadersFooters,
    bool? skipReferences,
  }) async {
    await _updatePrefs(state.prefs.copyWith(
      skipFootnotes: skipFootnotes,
      skipHeadersFooters: skipHeadersFooters,
      skipReferences: skipReferences,
    ));
    // The next extraction re-applies the new options.
    _extractedChaptersCache = const [];
    if (state.documentId.isNotEmpty) {
      final cached = await _store
          .loadDocumentCache(state.documentId)
          .timeout(const Duration(seconds: 2), onTimeout: () => null);
      if (cached != null) {
        await _store
            .removeDocument(state.documentId)
            .timeout(const Duration(seconds: 2), onTimeout: () {});
      }
    }
    state = state.copyWith(
      notice:
          'Skip options saved. Re-select the narration mode to apply them to this document.',
    );
  }

  Future<void> setSleepTimer(int? minutes) async {
    _sleepTimerTick?.cancel();
    _sleepTimerTick = null;
    if (minutes == null || minutes <= 0) {
      state = state.copyWith(clearSleepTimer: true, sleepRemainingSeconds: 0);
      return;
    }
    final end = DateTime.now().add(Duration(minutes: minutes));
    state = state.copyWith(
      sleepTimerEndsAt: end,
      sleepRemainingSeconds: minutes * 60,
    );
    _sleepTimerTick = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      final remaining = end.difference(DateTime.now()).inSeconds;
      if (remaining <= 0) {
        timer.cancel();
        _sleepTimerTick = null;
        state = state.copyWith(
          clearSleepTimer: true,
          sleepRemainingSeconds: 0,
          notice: 'Sleep timer ended. Narration paused.',
        );
        unawaited(pause());
      } else {
        state = state.copyWith(sleepRemainingSeconds: remaining);
      }
    });
  }

  // ------------------------------------------------------------------
  // Offline preparation
  // ------------------------------------------------------------------

  Future<void> _updateOfflineStatus() async {
    if (state.units.isEmpty) {
      state = state.copyWith(offline: const NarrationOfflineStatus());
      return;
    }
    final expressive =
        state.prefs.synthChoice == NarrationSynthChoice.expressiveElevenLabs;
    if (!expressive) {
      // Low-cost multi-voice and standard TTS only need cached document text.
      final cached = await _store
          .loadDocumentCache(state.documentId)
          .timeout(const Duration(seconds: 2), onTimeout: () => null);
      final prepared = cached != null &&
              state.chapters.any((c) =>
                  c.segments.isNotEmpty ||
                  state.mode == NarrationMode.standardTts)
          ? state.units.length
          : 0;
      if (!mounted) return;
      state = state.copyWith(
        preparedUnits: prepared,
        totalPreparedUnits: state.units.length,
        offline: NarrationOfflineStatus(
          preparedSegments: prepared,
          totalSegments: state.units.length,
        ),
      );
      return;
    }
    final status = await _store.status(
      state.documentId,
      state.units.map((u) => u.segmentId).toList(),
      (id) {
        final unit = state.units.where((u) => u.segmentId == id).firstOrNull;
        return unitVoiceId(unit) ?? 'default';
      },
    ).timeout(
      const Duration(seconds: 2),
      onTimeout: () =>
          NarrationOfflineStatus(totalSegments: state.units.length),
    );
    if (!mounted) return;
    state = state.copyWith(
      preparedUnits: status.preparedSegments,
      totalPreparedUnits: status.totalSegments,
      offline: status,
    );
  }

  Future<void> prepareOffline({int? chapterIndex, bool whole = false}) async {
    if (state.preparing) return;
    final revision = ++_preparationRevision;
    if (state.mode != NarrationMode.aiMultiVoice) {
      // Standard/low-cost device voices work offline once text is extracted.
      await _cacheAnalysis();
      if (!mounted || revision != _preparationRevision) return;
      await _updateOfflineStatus();
      if (mounted && revision == _preparationRevision) {
        state = state.copyWith(
          notice:
              'This narration uses device voices. Document text is saved and Standard TTS can play offline with installed voices.',
        );
      }
      return;
    }
    if (state.prefs.synthChoice != NarrationSynthChoice.expressiveElevenLabs) {
      await _cacheAnalysis();
      if (!mounted || revision != _preparationRevision) return;
      await _updateOfflineStatus();
      if (mounted && revision == _preparationRevision) {
        state = state.copyWith(
          notice:
              'Low-cost Multi-Voice uses device voices and works offline once the document analysis is saved.',
        );
      }
      return;
    }
    if (!_expressiveApproved) {
      state = state.copyWith(
        notice:
            'Approve cloud voice generation before downloading narration audio for offline use.',
      );
      return;
    }
    final targets = state.units.where((u) {
      if (chapterIndex == null || whole) return true;
      return u.chapterIndex == chapterIndex;
    }).toList();
    if (targets.isEmpty) return;
    state = state.copyWith(
      preparing: true,
      preparationProgress: 0,
      clearNotice: true,
    );
    var completed = 0;

    try {
      for (final unit in targets) {
        if (!mounted || revision != _preparationRevision) {
          return;
        }
        final voiceId = unitVoiceId(unit);
        if (voiceId == null || voiceId.startsWith('device:')) continue;
        final existing =
            await _store.get(state.documentId, unit.segmentId, voiceId);
        if (!mounted || revision != _preparationRevision) return;
        if (existing == null) {
          final entry = await _synthesizeUnit(unit, voiceId);
          if (entry == null) {
            if (mounted && revision == _preparationRevision) {
              state = state.copyWith(
                preparing: false,
                errorMessage:
                    'Could not generate audio for ${unit.speakerName}. Check the connection or provider limit, then retry.',
              );
            }
            return;
          }
        }
        completed++;
        if (mounted && revision == _preparationRevision) {
          state = state.copyWith(
            preparationProgress: completed / targets.length,
            preparedUnits: state.preparedUnits + 1,
          );
        }
      }
      if (!mounted || revision != _preparationRevision) return;
      await _updateOfflineStatus();
      if (!mounted || revision != _preparationRevision) return;
      final status = state.offline;
      await _remote.saveOfflineManifest(
        bookId: scope.bookId,
        fileId: scope.fileId,
        chapterIndex: whole ? null : chapterIndex,
        preparedSegments: status.preparedSegments,
        totalSegments: status.totalSegments,
        estimatedBytes: status.estimatedBytes,
        complete: status.complete,
      );
      if (mounted && revision == _preparationRevision) {
        state = state.copyWith(
          preparing: false,
          notice: status.complete
              ? 'Narration is ready for offline listening.'
              : 'Prepared ${status.preparedSegments} of ${status.totalSegments} segments for offline listening.',
        );
      }
    } finally {
      if (mounted && revision == _preparationRevision) {
        state = state.copyWith(preparing: false);
      }
    }
  }

  void cancelPreparation() {
    if (!state.preparing) return;
    _preparationRevision++;
    state = state.copyWith(
      preparing: false,
      notice: 'Offline preparation cancelled.',
    );
  }

  Future<void> removeOfflineAudio() async {
    await _store.removePreparedAudio(state.documentId);
    await _updateOfflineStatus();
    if (mounted) {
      state = state.copyWith(
        notice: 'Downloaded narration audio was removed from this device.',
      );
    }
  }

  Future<void> retryCurrent() async {
    state = state.copyWith(clearError: true, clearNotice: true);
    final unit = state.currentUnit;
    if (unit == null || state.stage == NarrationStage.error) {
      if (state.mode == NarrationMode.aiMultiVoice)
        await selectMultiVoice();
      else
        await selectStandardTts();
      return;
    }
    if (_usingExpressivePlayer) {
      final voiceId = unitVoiceId(unit);
      if (voiceId != null) {
        await _store.invalidateSegment(state.documentId, unit.segmentId);
      }
    }
    await play();
  }

  // ------------------------------------------------------------------
  // Reader follow, position and media integration
  // ------------------------------------------------------------------

  void notifyUserNavigation({int? pageNumber, String? cfi}) {
    final highlight = state.highlight;
    if (!state.playing || highlight == null || !state.followEnabled) return;
    var movedAway = false;
    if (pageNumber != null &&
        highlight.pageNumber != null &&
        pageNumber != highlight.pageNumber) {
      movedAway = true;
    } else if (cfi != null && highlight.epubAnchor != null) {
      movedAway = !cfi.startsWith(_cfiPrefix(highlight.epubAnchor!));
    }
    if (movedAway) {
      _host?.onHighlight?.call(null);
      state = state.copyWith(followEnabled: false);
    }
  }

  Future<void> resumeFollowing() async {
    state = state.copyWith(followEnabled: true);
    final highlight = state.highlight;
    if (highlight == null) return;
    if (highlight.pageNumber != null) {
      await _host?.goToPdfPage?.call(highlight.pageNumber!);
    } else if (highlight.epubAnchor != null && _host?.onHighlight == null) {
      await _host?.goToEpubCfi?.call(highlight.epubAnchor!);
    }
    _host?.onHighlight?.call(highlight);
  }

  void jumpReaderToNarration() {
    unawaited(resumeFollowing());
  }

  int _resolveStartIndex(List<NarrationSegment> units) {
    if (units.isEmpty) return 0;
    final resumeChapter = _canonicalResumeChapter;
    if (resumeChapter != null) {
      final match = ChapterIdentity.uniqueMatch(
          resumeChapter, state.chapters.map((chapter) => chapter.title));
      if (match != null) {
        final chapter = state.chapters[match].chapterIndex;
        var target = units.indexWhere((unit) => unit.chapterIndex == chapter);
        final fraction = _canonicalResumeFraction;
        if (target >= 0 && fraction != null) {
          final chapterUnits = units.where((unit) => unit.chapterIndex == chapter);
          final length = chapterUnits.fold<int>(0, (sum, unit) => sum + unit.speechText.length);
          var remaining = ChapterIdentity.project(fraction, 0, length);
          if (remaining != null) {
            for (var i = target; i < units.length && units[i].chapterIndex == chapter; i++) {
              final size = units[i].speechText.length;
              if (remaining! < size) {
                target = i;
                break;
              }
              remaining = remaining - size;
            }
          }
        }
        final saved = units.indexWhere((unit) => unit.segmentId == _restoredSegmentId);
        final currentChapter = saved >= 0
            ? units[saved].chapterIndex : _restoredChapterIndex;
        if (target >= 0 && currentChapter != null &&
            (chapter > currentChapter || (chapter == currentChapter && saved >= 0 && target > saved))) {
          _utteranceBaseOffset = 0;
          _canonicalResumeChapter = null;
          _canonicalResumeFraction = null;
          return target;
        }
      }
    }
    final savedId = _restoredSegmentId;
    if (savedId != null) {
      final exact = units.indexWhere((u) => u.segmentId == savedId);
      if (exact >= 0) {
        final unit = units[exact];
        _utteranceBaseOffset =
            ((_restoredOffset ?? unit.startOffset) - unit.startOffset)
                .clamp(0, unit.speechText.length);
        return exact;
      }
    }
    final chapterIndex = _restoredChapterIndex;
    final page = _restoredPage;
    final cfi = _restoredCfi;
    final offset = _restoredOffset ?? 0;
    int? targetChapter;
    if (cfi != null) {
      final match = RegExp(r'/6/(\d+)').firstMatch(cfi);
      if (match != null) {
        final spine = (int.tryParse(match.group(1)!) ?? 0) ~/ 2;
        final byAnchor = units.indexWhere((u) =>
            u.epubAnchor != null &&
            _cfiPrefix(u.epubAnchor!).endsWith('/6/${spine * 2}'));
        if (byAnchor >= 0) targetChapter = units[byAnchor].chapterIndex;
        if (targetChapter == null) {
          final byId =
              units.indexWhere((u) => u.chapterId == 'epub-spine-$spine');
          if (byId >= 0) targetChapter = units[byId].chapterIndex;
        }
      }
    }
    if (targetChapter == null && page != null) {
      final byPage = units.indexWhere((u) => u.pageNumber == page);
      if (byPage >= 0) targetChapter = units[byPage].chapterIndex;
    }
    if (targetChapter == null && chapterIndex != null) {
      if (units.any((u) => u.chapterIndex == chapterIndex)) {
        targetChapter = chapterIndex;
      } else if (units.any((u) => u.chapterIndex == chapterIndex - 1)) {
        targetChapter = chapterIndex - 1;
      }
    }
    if (targetChapter == null) return 0;
    final candidates = <int>[];
    for (var i = 0; i < units.length; i++) {
      if (units[i].chapterIndex == targetChapter) candidates.add(i);
    }
    if (candidates.isEmpty) return 0;
    if (offset <= 0) return candidates.first;
    var chosen = candidates.first;
    for (final index in candidates) {
      if (units[index].startOffset <= offset) {
        chosen = index;
      } else {
        break;
      }
    }
    return chosen;
  }

  Future<int> _preserveCurrentPosition(
      List<NarrationSegment> units, int revision) async {
    if (units.isEmpty) return 0;
    final previous = state.currentUnit;
    if (previous != null) {
      final exact = units.indexWhere((u) => u.segmentId == previous.segmentId);
      if (exact >= 0) return exact;
      final sameChapter =
          units.where((u) => u.chapterIndex == previous.chapterIndex);
      if (sameChapter.isNotEmpty) {
        var chosen = units.indexOf(sameChapter.first);
        for (final unit in sameChapter) {
          if (unit.startOffset <= previous.startOffset) {
            chosen = units.indexOf(unit);
          } else {
            break;
          }
        }
        return chosen;
      }
    }
    return _resolveStartIndex(units);
  }

  double? _currentChapterFraction() {
    final current = state.currentUnit;
    if (current == null) return null;
    final matches = state.chapters.where(
        (chapter) => chapter.chapterIndex == current.chapterIndex).toList();
    if (matches.length != 1 ||
        ChapterIdentity.uniqueMatch(matches.single.title,
            state.chapters.map((chapter) => chapter.title)) == null) return null;
    var total = 0;
    var before = 0;
    for (var i = 0; i < state.units.length; i++) {
      final unit = state.units[i];
      if (unit.chapterIndex != current.chapterIndex) continue;
      total += unit.speechText.length;
      if (i < state.currentIndex) before += unit.speechText.length;
    }
    final offset = state.wordStart.clamp(0, current.speechText.length).toInt();
    return ChapterIdentity.fraction(before + offset, 0, total);
  }

  Future<void> _savePosition({bool immediateCloudSync = false, bool intentionalBackward = false}) async {
    final unit = state.currentUnit;
    if (unit == null) return;
    final generation = ++_saveGeneration;
    final now = DateTime.now();
    final offset =
        unit.startOffset + state.wordStart.clamp(0, unit.speechText.length);
    final payload = {
      'bookId': scope.bookId,
      'fileId': scope.fileId,
      'chapterIndex': unit.chapterIndex,
      'chapterId': unit.chapterId,
      'pageNumber': unit.pageNumber,
      'epubAnchor': unit.epubAnchor,
      'textOffset': offset,
      'segmentId': unit.segmentId,
      'sentenceId': unit.segmentId,
      'audioTimestampMs': _usingExpressivePlayer
          ? (_player?.position.inMilliseconds ?? 0)
          : (state.progressPercentage / 100 * unit.speechText.length * 65)
              .round(),
      'mode': state.mode?.wireName,
      'speed': state.prefs.speed,
      'pitch': state.prefs.pitch,
      'updatedAt': now.toUtc().toIso8601String(),
    };
    try {
      final prefs = await AccountPreferences.getInstance()
          .timeout(const Duration(seconds: 2));
      await prefs
          .setString(_positionKey(), jsonEncode(payload))
          .timeout(const Duration(seconds: 2));
    } catch (_) {}
    if (!mounted || generation != _saveGeneration) return;
    _restoredSegmentId = unit.segmentId;
    _restoredPage = unit.pageNumber;
    _restoredCfi = unit.epubAnchor;
    _restoredChapterIndex = unit.chapterIndex;
    _restoredOffset = offset;
    try {
      await CanonicalSyncService(apiClient: _ref.read(apiClientProvider))
          .updatePosition(
        CanonicalReadingPosition(
          bookId: scope.bookId,
          chapterId: state.chapters
                  .where((chapter) => chapter.chapterIndex == unit.chapterIndex)
                  .map((chapter) => ChapterIdentity.key(chapter.title))
                  .firstOrNull ??
              unit.chapterId,
          chapterIndex: unit.chapterIndex,
          chapterFraction: _currentChapterFraction(),
          sentenceId: unit.segmentId,
          wordOffset: offset,
          textAnchor:
              unit.text.length > 120 ? unit.text.substring(0, 120) : unit.text,
          pdfPage: unit.pageNumber,
          epubCfi: unit.epubAnchor,
          audioTimestampMs: payload['audioTimestampMs'] as int,
          ttsSegmentId:
              state.mode == NarrationMode.standardTts ? unit.segmentId : null,
          multivoiceSegmentId:
              state.mode == NarrationMode.aiMultiVoice ? unit.segmentId : null,
          overallPercentage: state.progressPercentage,
          alignmentConfidence: 0.0,
          compatibilityStatus: 'UNALIGNED',
          lastActiveMode: state.mode == NarrationMode.aiMultiVoice
              ? SyncReadingMode.aiMultiVoice
              : SyncReadingMode.tts,
        ),
        immediateCloudSync: immediateCloudSync,
        intentionalBackward: intentionalBackward,
      );
    } catch (_) {}
    try {
      final repo = _ref.read(ttsRepositoryProvider);
      await repo.savePosition(
        bookId: scope.bookId,
        fileId: scope.fileId,
        position: TtsPosition(
          chapterIndex: unit.chapterIndex + 1,
          pageNumber: unit.pageNumber,
          chunkIndex: 0,
          characterOffset: offset,
          progressPercentage: state.progressPercentage,
          updatedAt: now,
        ),
      );
    } catch (_) {}
  }

  void _trackActivityStart() {
    try {
      final unit = state.currentUnit;
      _ref.read(activityTrackingServiceProvider).startSession(
            activityType: ActivityType.TTS,
            bookId: scope.bookId,
            bookFileId: scope.fileId,
            startingLocation: unit == null
                ? null
                : 'chapter=${unit.chapterIndex},segment=${unit.segmentId}',
            startingPage: unit?.pageNumber,
            playbackSpeed: state.prefs.speed,
          );
    } catch (_) {}
  }

  Future<void> _publishMedia({required bool playing}) async {
    final now = DateTime.now();
    if (playing &&
        _lastMediaPublish != null &&
        now.difference(_lastMediaPublish!) < const Duration(seconds: 2)) {
      return;
    }
    _lastMediaPublish = now;
    final mediaRevision = ++_mediaPublishRevision;
    
    final chapterLabel = state.currentChapterLabel;
    final speaker = state.highlight?.speakerName;
    final subtitle = [
      if (chapterLabel.isNotEmpty) chapterLabel,
      if (state.mode == NarrationMode.aiMultiVoice && speaker != null) speaker,
    ].join(' · ');
    final estDurationMs = state.units.isEmpty
        ? 0
        : (state.units.fold<int>(0, (sum, u) => sum + u.speechText.length) *
                65 /
                state.prefs.speed.clamp(0.5, 2.0))
            .round();
    final positionMs = (state.progressPercentage / 100 * estDurationMs).round();
    try {
      Uri? artwork;
      try {
        final cover = _ref.read(booksProvider).valueOrNull
            ?.where((book) => book.id == scope.bookId)
            .firstOrNull?.effectiveCoverUrl;
        if (cover != _mediaArtworkSource || _mediaArtwork == null) {
          _mediaArtworkSource = cover;
          _mediaArtwork = audiobookArtworkUri(cover);
        }
        artwork = await _mediaArtwork;
      } catch (_) {}
      if (!mounted || mediaRevision != _mediaPublishRevision ||
          state.playing != playing) return;
      await _tts.updateMedia(
        state.title.isEmpty ? 'Booklynn narration' : state.title,
        playing: playing,
        artwork: artwork?.toString() ?? _artwork,
        position: positionMs,
        duration: estDurationMs,
        positionMs: positionMs,
        speed: state.prefs.speed,
        sourceLabel: state.sourceLabel,
        subtitle: subtitle.isEmpty ? null : subtitle,
      );
    } catch (_) {}
  }

  Future<void> _playStateFromCache(ExtractedNarrationDocument doc) async {
    _extractedChaptersCache = doc.chapters;
  }

  // Exposed for the sheet UI.
  Future<void> ensureExtractedChapters() async {
    if (state.chapters.isNotEmpty) return;
    try {
      final doc = await _ensureExtraction();
      if (!mounted) return;
      final chapters = _chaptersFromExtracted(doc);
      state = state.copyWith(
        documentId: doc.documentId,
        chapters: chapters,
        notice: doc.warning,
      );
      await _playStateFromCache(doc);
    } on NarrationExtractionException catch (error) {
      if (mounted) {
        state = state.copyWith(
          stage: NarrationStage.error,
          errorMessage: error.message,
        );
      }
    }
  }

  Future<void> refreshOfflineStatus() => _updateOfflineStatus();

  void dismissNotice() {
    if (!mounted) return;
    state = state.copyWith(clearNotice: true);
  }

  void dismissError() {
    if (!mounted) return;
    state = state.copyWith(clearError: true);
  }

  /// Voices the user can assign to a cast member for the selected synthesis
  /// mode (device voices or configured cloud voices).
  Future<List<Map<String, String>>> castVoiceOptions() async {
    final expressive =
        state.prefs.synthChoice == NarrationSynthChoice.expressiveElevenLabs &&
            _expressiveApproved;
    if (expressive) {
      if (_elevenLabsVoices.isEmpty) {
        _elevenLabsVoices = await _remote.fetchElevenLabsVoices();
      }
      return _elevenLabsVoices
          .map((v) => {
                'id': v['voiceId']?.toString() ?? '',
                'name': (v['name'] ?? v['voiceId'] ?? '').toString(),
                'provider': 'ELEVENLABS',
                'gender': (v['gender'] ?? '').toString(),
                'locale': (v['accent'] ?? '').toString(),
              })
          .where((m) => (m['id'] ?? '').isNotEmpty)
          .toList();
    }
    if (_deviceVoices.isEmpty) {
      try {
        _deviceVoices = await _tts
            .getVoices()
            .timeout(const Duration(seconds: 3), onTimeout: () => []);
        if (mounted) state = state.copyWith(availableVoices: _deviceVoices);
      } catch (_) {}
    }
    return _deviceVoices
        .map((v) => {
              'id': 'device:${v['name']}|${v['locale']}',
              'name': v['name'] ?? '',
              'provider': 'DEVICE',
              'gender': '',
              'locale': v['locale'] ?? '',
            })
        .where((m) => (m['name'] ?? '').isNotEmpty)
        .toList();
  }

  static String _fnv1a(String value) {
    // FNV-1a 64 using two 32-bit limbs; safe for dart2js and native Dart.
    // 64-bit literals cannot compile to JavaScript numbers exactly.
    var hi = 0xcbf29ce4;
    var lo = 0x84222325;
    for (final unit in utf8.encode(value)) {
      lo ^= unit;
      // Prime 0x00000100000001b3 = (256 << 32) + 435.
      final lowProduct = lo * 435;
      final carry = lowProduct ~/ 0x100000000;
      hi = (hi * 435 + carry + lo * 256) & 0xffffffff;
      lo = lowProduct & 0xffffffff;
    }
    return hi.toRadixString(16).padLeft(8, '0') +
        lo.toRadixString(16).padLeft(8, '0');
  }
}

class _ChunkPlan {
  final ExtractedNarrationChapter chapter;
  final int chunkIndex;
  final TextChunk chunk;
  const _ChunkPlan(this.chapter, this.chunkIndex, this.chunk);
}

/// Helper used by the standard unit splitter.
int testExtractedLength(String source, String remaining) {
  final index = source.indexOf(remaining);
  return index < 0 ? 0 : index;
}

final narrationRemoteServiceProvider = Provider<NarrationRemoteService>((ref) {
  return NarrationRemoteService(client: ref.watch(apiClientProvider));
});

final narrationAudioStoreProvider = Provider<NarrationAudioStore>((ref) {
  final accountId =
      ref.watch(authNotifierProvider.select((state) => state.user?.id));
  return NarrationAudioStore(accountId: accountId ?? 'signed-out');
});

final activeNarrationScopeProvider =
    StateProvider<NarrationScope?>((ref) => null);

final narrationControllerProvider = StateNotifierProvider.family<
    NarrationController, NarrationState, NarrationScope>((ref, scope) {
  // Account switching disposes the session and prevents cross-account leaks.
  ref.watch(authNotifierProvider.select((state) => state.user?.id));
  final controller = NarrationController(ref: ref, scope: scope);
  ref.onDispose(() {
    try {
      if (ref.read(activeNarrationScopeProvider) == scope) {
        ref.read(activeNarrationScopeProvider.notifier).state = null;
      }
    } catch (_) {
      // The container can already be disposing here; skip the best-effort
      // scope reset instead of throwing out of the dispose callback.
    }
  });
  return controller;
});
