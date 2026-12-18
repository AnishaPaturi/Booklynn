import '../../../audiobook/services/audiobook_artwork_uri.dart';
import '../../../book_discovery/services/local_device_books_service.dart';
import '../../../../shared/services/providers.dart' show booksProvider;
import 'package:reading_sanctuary_app/features/authentication/presentation/providers/auth_provider.dart';
import 'dart:async';
import 'dart:ui' show PlatformDispatcher;
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:reading_sanctuary_app/core/account_preferences.dart';
import '../../domain/services/narration_skip.dart';
import '../../data/models/tts_document.dart';
import '../../data/repositories/tts_repository.dart';
import '../../data/repositories/local_tts_repository.dart';
import '../../data/services/tts_service.dart';
import '../../data/services/narration_import_service.dart';
import '../../data/services/pdf_narration_source.dart';
import '../../../reader/data/models/reader_chapter.dart';
import '../../domain/services/text_chunk_service.dart';
import '../../../reader/presentation/providers/reader_provider.dart';
import '../../../analytics/application/analytics_providers.dart';
import '../../../analytics/data/models/activity_session.dart';
import '../../../analytics/data/services/activity_tracking_service.dart';

final ttsRepositoryProvider = Provider<TtsRepository>((ref) {
  final token = ref.watch(authTokenProvider);
  if (!kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS)) {
    return LocalTtsRepository(
      tokenProvider: () => token,
      files: ref.watch(readerFileServiceProvider),
    );
  }
  return HttpTtsRepository(tokenProvider: () => token);
});

final ttsServiceProvider = Provider<TtsService>((ref) {
  ref.watch(authNotifierProvider.select((state) => state.user?.id));
  final service = TtsService();
  ref.onDispose(service.dispose);
  return service;
});

class TtsState {
  final String? bookId;
  final String? fileId;
  final String? bookTitle;
  final TtsDocument? document;
  final bool isSpeaking;
  final bool isPaused;
  final bool isLoading;
  final int currentChapter;
  final int currentChunk;
  final int characterOffset;
  final int? spokenEnd;
  final int totalChunks;
  final double progressPercentage;
  final Map<String, String>? selectedVoice;
  final List<Map<String, String>> availableVoices;
  final double speechRate;
  final double pitch;
  final Set<NarrationSkip> skipOptions;
  final String? currentSpokenWord;
  final String? errorMessage;

  const TtsState({
    this.bookId,
    this.fileId,
    this.bookTitle,
    this.document,
    this.isSpeaking = false,
    this.isPaused = false,
    this.isLoading = false,
    this.currentChapter = 1,
    this.currentChunk = 0,
    this.characterOffset = 0,
    this.spokenEnd,
    this.totalChunks = 0,
    this.progressPercentage = 0.0,
    this.selectedVoice,
    this.availableVoices = const [],
    this.speechRate = 1.0,
    this.pitch = 1.0,
    this.skipOptions = const {},
    this.currentSpokenWord,
    this.errorMessage,
  });

  String get currentChunkText {
    if (document != null &&
        currentChunk >= 0 &&
        currentChunk < document!.chunks.length) {
      return document!.chunks[currentChunk].text;
    }
    return '';
  }

  TtsState copyWith({
    String? bookId,
    String? fileId,
    String? bookTitle,
    TtsDocument? document,
    bool clearDocument = false,
    bool? isSpeaking,
    bool? isPaused,
    bool? isLoading,
    int? currentChapter,
    int? currentChunk,
    int? characterOffset,
    int? spokenEnd,
    int? totalChunks,
    double? progressPercentage,
    Map<String, String>? selectedVoice,
    bool clearVoice = false,
    List<Map<String, String>>? availableVoices,
    double? speechRate,
    double? pitch,
    Set<NarrationSkip>? skipOptions,
    String? currentSpokenWord,
    bool clearSpokenWord = false,
    String? errorMessage,
    bool clearError = false,
  }) {
    return TtsState(
      bookId: bookId ?? this.bookId,
      fileId: fileId ?? this.fileId,
      bookTitle: bookTitle ?? this.bookTitle,
      document: clearDocument ? null : document ?? this.document,
      isSpeaking: isSpeaking ?? this.isSpeaking,
      isPaused: isPaused ?? this.isPaused,
      isLoading: isLoading ?? this.isLoading,
      currentChapter: currentChapter ?? this.currentChapter,
      currentChunk: currentChunk ?? this.currentChunk,
      characterOffset: characterOffset ?? this.characterOffset,
      spokenEnd: clearSpokenWord ? null : spokenEnd ?? this.spokenEnd,
      totalChunks: totalChunks ?? this.totalChunks,
      progressPercentage: progressPercentage ?? this.progressPercentage,
      selectedVoice: clearVoice ? null : (selectedVoice ?? this.selectedVoice),
      availableVoices: availableVoices ?? this.availableVoices,
      speechRate: speechRate ?? this.speechRate,
      pitch: pitch ?? this.pitch,
      skipOptions: skipOptions ?? this.skipOptions,
      currentSpokenWord: clearSpokenWord
          ? null
          : (currentSpokenWord ?? this.currentSpokenWord),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class TtsNotifier extends StateNotifier<TtsState> {
  final TtsService _ttsService;
  final TtsRepository _repository;
  final Ref? _ref;
  late final ActivityTrackingService? _activityTracking;
  Timer? _debounceSaveTimer;
  late final Future<void> _ready;
  int _speechOffset = 0;
  PdfNarrationSource? _pdfSource;
  String? _savedSourceId;
  String? get savedSourceId => _savedSourceId;

  int? get pdfPageCount => _pdfSource?.pageCount;

  Future<List<ReaderChapter>> pdfChapters() async =>
      await _pdfSource?.chapters() ?? [];
  int _revision = 0;
  bool _queriedVoices = false;

  TtsNotifier({
    required TtsService ttsService,
    required TtsRepository repository,
    Ref? ref,
  })  : _ttsService = ttsService,
        _repository = repository,
        _ref = ref,
        super(const TtsState()) {
    _activityTracking = _ref?.read(activityTrackingServiceProvider);
    _ready = _initTts();
  }

  Future<void> _initTts() async {
    try {
      await _ttsService.initialize().timeout(const Duration(seconds: 10));
    } catch (error) {
      debugPrint('Could not initialize speech: $error');
    }
    if (!mounted) return;
    _ttsService.onTransport = (action) async {
      switch (action) {
        case 'play':
          if (!state.isSpeaking) await play();
        case 'pause':
          if (state.isSpeaking) await pause();
        case 'stop':
          await stop();
        case 'previous':
          await previousChunk();
        case 'next':
          await nextChunk();
      }
    };

    _ttsService.onStart = () {
      if (!mounted || !state.isSpeaking) return;
      state = state.copyWith(isPaused: false);
    };

    _ttsService.onComplete = () {
      if (mounted && state.isSpeaking) unawaited(_handleChunkComplete());
    };

    _ttsService.onProgress = (progress) {
      if (!mounted || !state.isSpeaking) return;
      final length = state.currentChunkText.length;
      if (length == 0 || state.totalChunks == 0) return;
      final start = (_speechOffset + progress.start).clamp(0, length);
      final end = (_speechOffset + progress.end).clamp(start, length);
      state = state.copyWith(
        characterOffset: start,
        spokenEnd: end,
        currentSpokenWord: progress.word,
        progressPercentage: _narrationProgress(
          (state.currentChunk + start / length) / state.totalChunks,
        ),
      );
      final now = DateTime.now();
      if (_lastMediaProgress == null ||
          now.difference(_lastMediaProgress!) >= const Duration(seconds: 2)) {
        _lastMediaProgress = now;
        unawaited(_publishMedia(true));
      }
      _scheduleSavePosition();
    };

    _ttsService.onError = (message) {
      if (!mounted || !state.isSpeaking) return;
      _activityTracking?.closeSession();
      unawaited(_ttsService.clearMedia());
      debugPrint('TTS runtime error: $message');
      state = state.copyWith(
        isSpeaking: false,
        isPaused: true,
        errorMessage:
            'The selected voice could not start. Try a different voice or speech engine, then tap Retry.',
      );
    };

    _queriedVoices = true;
    final voices = await _ttsService
        .getVoices()
        .timeout(const Duration(seconds: 2), onTimeout: () => []);
    List<String>? stored;
    Map<String, String>? selectedVoice;
    var rate = 1.0;
    var pitch = 1.0;
    try {
      final prefs = await AccountPreferences.getInstance();
      stored = prefs.getStringList('tts_narration_skips');
      final maxRate = !kIsWeb && defaultTargetPlatform == TargetPlatform.android
          ? 2.5
          : 2.0;
      final savedRate =
          (prefs.getDouble('tts_rate') ?? 1).clamp(.5, maxRate).toDouble();
      final savedPitch =
          (prefs.getDouble('tts_pitch') ?? 1).clamp(.5, 2.0).toDouble();
      final savedVoice = prefs.getStringList('tts_voice');
      if (savedVoice?.length == 2) {
        for (final voice in voices) {
          if (voice['name'] == savedVoice![0] &&
              voice['locale'] == savedVoice[1] &&
              TtsService.isVoiceInstalled(voice)) {
            await _ttsService.setVoice(voice);
            selectedVoice = voice;
            break;
          }
        }
      }
      if (savedRate != 1 || selectedVoice != null) {
        await _ttsService.setSpeechRate(savedRate);
      }
      rate = savedRate;
      if (savedPitch != 1 || selectedVoice != null) {
        await _ttsService.setPitch(savedPitch);
      }
      pitch = savedPitch;
    } catch (error) {
      debugPrint('Could not restore narration settings: $error');
    }
    if (mounted)
      state = state.copyWith(
        availableVoices: voices,
        selectedVoice: selectedVoice,
        speechRate: rate,
        pitch: pitch,
        skipOptions: NarrationSkip.values
            .where((option) => stored?.contains(option.name) ?? false)
            .toSet(),
      );
  }

  Future<void> loadDocument({
    required String bookId,
    required String fileId,
    String? bookTitle,
    int? initialChapter,
    String? fileFormat,
    int? initialPage,
    bool autoPlay = false,
  }) async {
    if (bookId.isEmpty || fileId.isEmpty) {
      state = state.copyWith(
        isLoading: false,
        clearDocument: true,
        errorMessage:
            'This book has no readable attachment. Open it from the library.',
      );
      return;
    }
    if (_savedSourceId != null) {
      await stop();
      if (!mounted) return;
      _savedSourceId = null;
    }
    if (!kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS) &&
        (fileFormat?.trim().toLowerCase() ?? narrationFileExtension(fileId)) ==
            'pdf' &&
        _ref != null) {
      await _openPdf(bookId, fileId, bookTitle, initialPage, autoPlay);
      return;
    }
    if (initialChapter == null &&
        state.bookId == bookId &&
        state.fileId == fileId &&
        state.document != null &&
        (state.isSpeaking || state.isPaused) &&
        state.errorMessage == null) return;
    if (state.isSpeaking || state.isPaused) await stop();
    if (!mounted) return;
    final revision = ++_revision;
    final source = _pdfSource;
    _pdfSource = null;
    if (source != null) unawaited(source.close());
    state = state.copyWith(
      bookId: bookId,
      fileId: fileId,
      bookTitle: bookTitle,
      clearDocument: true,
      isLoading: true,
      clearError: true,
    );

    try {
      // Restore saved position
      final savedPos = await _repository.getPosition(
        bookId: bookId,
        fileId: fileId,
      );

      final chapterToLoad =
          initialChapter ?? (savedPos != null ? savedPos.chapterIndex : 1);
      final restoreChunk =
          initialChapter == null && savedPos?.chapterIndex == chapterToLoad;
      final chunkToRestore = restoreChunk ? savedPos!.chunkIndex : 0;
      final offsetToRestore = restoreChunk ? savedPos!.characterOffset : 0;
      final progressToRestore =
          savedPos != null ? savedPos.progressPercentage : 0.0;

      final doc = await _repository.extractText(
        bookId: bookId,
        fileId: fileId,
        chapter: chapterToLoad,
      );

      if (!mounted || revision != _revision) return;
      state = state.copyWith(
        document: doc,
        isLoading: false,
        currentChapter: doc.chapter,
        currentChunk: (chunkToRestore < doc.chunks.length) ? chunkToRestore : 0,
        characterOffset: offsetToRestore,
        clearSpokenWord: true,
        totalChunks: doc.chunks.length,
        errorMessage: !doc.hasReadableText
            ? 'No readable text was detected. For a scanned page, use Scan and listen with a photo or screenshot.'
            : null,
        progressPercentage: progressToRestore,
      );

      if (autoPlay && doc.chunks.isNotEmpty) {
        await play();
      }
    } catch (e) {
      if (!mounted || revision != _revision) return;
      debugPrint('Error loading document for TTS: $e');
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'Failed to load document text: $e',
      );
    }
  }

  String _pdfPositionKey(String bookId, String fileId) =>
      'tts_pdf_page:$bookId:$fileId';

  Future<void> _openPdf(String bookId, String fileId, String? title,
      int? initialPage, bool autoPlay) async {
    if (initialPage == null &&
        _pdfSource != null &&
        state.bookId == bookId &&
        state.fileId == fileId &&
        (state.isSpeaking || state.isPaused) &&
        state.errorMessage == null) return;
    if (state.isSpeaking || state.isPaused) await stop();
    if (!mounted) return;
    final revision = ++_revision;
    final previous = _pdfSource;
    _pdfSource = null;
    if (previous != null) unawaited(previous.close());
    state = state.copyWith(
      bookId: bookId,
      fileId: fileId,
      bookTitle: title,
      clearDocument: true,
      isLoading: true,
      clearError: true,
    );
    try {
      final args = ReaderDocumentArgs(
        bookId: bookId,
        fileId: fileId,
        bookTitle: title ?? 'PDF',
        fileFormat: 'PDF',
      );
      final readerDocument = await _ref!
          .read(readerDocumentProvider(args).future)
          .timeout(const Duration(seconds: 35));
      if (!mounted || revision != _revision) return;
      final source = await PdfNarrationSource.open(readerDocument);
      if (!mounted || revision != _revision) {
        await source.close();
        return;
      }
      _pdfSource = source;
      if (source.pageCount == 0) throw StateError('This PDF has no pages.');
      final prefs = await AccountPreferences.getInstance();
      if (!mounted || revision != _revision) return;
      final saved = initialPage == null
          ? prefs.getStringList(_pdfPositionKey(bookId, fileId))
          : null;
      final remote = initialPage == null
          ? await _repository.getPosition(
              bookId: bookId, fileId: fileId, pdfPage: true)
          : null;
      if (!mounted || revision != _revision) return;
      final localTime = saved != null && saved.length >= 4
          ? DateTime.tryParse(saved[3])
          : null;
      final useRemote = remote?.pageNumber != null &&
          (localTime == null || !remote!.updatedAt.isBefore(localTime));
      final page = (initialPage ??
              (useRemote
                  ? remote!.pageNumber
                  : int.tryParse(saved?.firstOrNull ?? '')) ??
              readerDocument.initialPosition?.pageNumber ??
              1)
          .clamp(1, source.pageCount);
      await _loadPdfPage(
        page,
        autoStart: autoPlay,
        saveOnLoad: initialPage != null || (saved != null && !useRemote),
        chunk: useRemote
            ? remote!.chunkIndex
            : (saved != null && saved.length >= 3
                ? int.tryParse(saved[1]) ?? 0
                : 0),
        offset: useRemote
            ? remote!.characterOffset
            : (saved != null && saved.length >= 3
                ? int.tryParse(saved[2]) ?? 0
                : 0),
      );
    } catch (error) {
      if (!mounted || revision != _revision) return;
      state = state.copyWith(
          isLoading: false,
          isSpeaking: false,
          errorMessage: 'Could not load this PDF for read aloud: $error');
    }
  }

  Future<void> goToNarrationPosition(int position) async {
    if (position < 1 || state.isLoading || state.document == null) return;
    if (_pdfSource != null && position > _pdfSource!.pageCount) return;
    await stop();
    if (!mounted) return;
    await _loadChapter(position, autoStart: true);
  }

  Future<void> _loadPdfPage(int page,
      {required bool autoStart,
      bool saveOnLoad = true,
      int chunk = 0,
      int offset = 0}) async {
    final source = _pdfSource;
    if (source == null || page < 1 || page > source.pageCount) return;
    final revision = _revision;
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final doc = await source.readPage(page);
      if (!mounted || revision != _revision) return;
      final index =
          chunk.clamp(0, doc.chunks.isEmpty ? 0 : doc.chunks.length - 1);
      state = state.copyWith(
        document: doc,
        isLoading: false,
        currentChapter: page,
        currentChunk: index,
        totalChunks: doc.chunks.length,
        characterOffset: offset,
        progressPercentage: (page - 1) / source.pageCount * 100,
        clearSpokenWord: true,
        errorMessage: doc.hasReadableText
            ? null
            : 'Page $page has no readable text. Scan this page or pick a different page.',
      );
      if (!doc.hasReadableText) {
        state = state.copyWith(isSpeaking: false, isPaused: false);
        _activityTracking?.closeSession();
        await _ttsService.clearMedia();
      }
      if (saveOnLoad) unawaited(savePosition());
      if (mounted && revision == _revision && autoStart && doc.hasReadableText)
        await play();
    } catch (error) {
      if (!mounted || revision != _revision) return;
      state = state.copyWith(
          isLoading: false,
          isSpeaking: false,
          errorMessage: 'Could not load page $page: $error');
      await _ttsService.clearMedia();
    }
  }

  Future<bool> readImage({required bool camera}) async {
    if (state.isSpeaking) await pause();
    final text = await _ttsService.recognizeImage(camera: camera);
    if (!mounted || text == null) return false;
    return _loadLocalText(
      title: camera ? 'Scanned page' : 'Image text',
      text: text,
      format: 'image',
    );
  }

  Future<void> openSavedSource(String id) async {
    if (_savedSourceId == id && state.document != null) return;
    await stop();
    if (!mounted) return;
    _savedSourceId = null;
    final revision = ++_revision;
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final source = await NarrationImportService().get(id);
      final prefs = await AccountPreferences.getInstance();
      if (!mounted || revision != _revision) return;
      if (source == null)
        throw StateError('This source is no longer available.');
      final saved = prefs.getStringList('narration_source_position:$id') ?? [];
      await _loadLocalText(
        title: source.title,
        text: source.text,
        format: 'source',
        sourceId: id,
        chunk: saved.length == 2 ? int.tryParse(saved[0]) ?? 0 : 0,
        offset: saved.length == 2 ? int.tryParse(saved[1]) ?? 0 : 0,
      );
    } catch (error) {
      if (mounted && revision == _revision) {
        state = state.copyWith(
            isLoading: false,
            errorMessage: 'Could not open this source: $error');
      }
    }
  }

  Future<bool> _loadLocalText(
      {required String title,
      required String text,
      required String format,
      String? sourceId,
      int chunk = 0,
      int offset = 0}) async {
    final parts = TextChunkService()
        .splitText(text.trim())
        .where(TtsDocument.containsReadableText)
        .toList();
    if (parts.isEmpty) throw StateError('No readable text was found.');
    if (format == 'image') await stop();
    if (!mounted) return false;
    final source = _pdfSource;
    _pdfSource = null;
    if (source != null) unawaited(source.close());
    _savedSourceId = sourceId;
    final index = chunk.clamp(0, parts.length - 1);
    state = TtsState(
      bookTitle: title,
      document: TtsDocument(
        bookId: '',
        bookFileId: '',
        format: format,
        chapter: 1,
        title: title,
        chunks: [
          for (var i = 0; i < parts.length; i++)
            TtsChunk(index: i, text: parts[i]),
        ],
        hasNextChapter: false,
      ),
      currentChunk: index,
      characterOffset: offset.clamp(0, parts[index].length - 1),
      totalChunks: parts.length,
      progressPercentage: index / parts.length * 100,
      speechRate: state.speechRate,
      pitch: state.pitch,
      skipOptions: state.skipOptions,
      availableVoices: state.availableVoices,
      selectedVoice: state.selectedVoice,
    );
    return true;
  }

  Future<void> speakAssistantAnswer(String answer) async {
    await _ready;
    if (!mounted) return;
    if (state.isSpeaking) await pause();
    final clean = answer.replaceAll(RegExp(r'[#*_`]'), '');
    await _ttsService.stop();
    await _ttsService
        .speak(clean.length > 3500 ? clean.substring(0, 3500) : clean);
  }

  Future<bool> openSpeechSettings() => _ttsService.openSpeechSettings();

  Future<bool> installVoiceData() => _ttsService.installVoiceData();

  Future<void> setSkipOptions(Set<NarrationSkip> options) async {
    await _ready;
    if (!mounted) return;
    state = state.copyWith(skipOptions: Set.unmodifiable(options));
    final preferences = await AccountPreferences.getInstance();
    await preferences.setStringList(
      'tts_narration_skips',
      options.map((option) => option.name).toList(),
    );
  }

  TtsDocument? _languageDocument;
  Future<String?>? _detectedLanguage;

  Future<String?> _documentLanguage() async {
    final document = state.document;
    if (document == null) return null;
    if (!identical(_languageDocument, document)) {
      _languageDocument = document;
      final sample =
          document.chunks.take(3).map((chunk) => chunk.text).join(' ');
      final bounded = sample.length > 3000 ? sample.substring(0, 3000) : sample;
      _detectedLanguage = _ttsService.identifySpeechLanguage(bounded).then(
            (detected) => _hasStrongEnglishEvidence(bounded) ? 'en' : detected,
          );
    }
    final language = await _detectedLanguage;
    return language == null ? null : _languageCode(language);
  }

  // PDF text extraction can make language identification inconclusive.
  // Repeated, varied English function words provide a conservative fallback.
  static bool _hasStrongEnglishEvidence(String text) {
    const signals = {
      'the',
      'and',
      'was',
      'were',
      'that',
      'they',
      'this',
      'with',
      'from',
      'have',
      'had',
      'would',
      'could',
      'should',
      'there',
      'their',
      'which',
      'she',
      'her',
      'him',
      'what',
      'when',
      'does',
      'been',
      'you',
      'your',
    };
    final words = RegExp(r"\b[a-z]+\b").allMatches(text.toLowerCase());
    var total = 0;
    var matching = 0;
    final distinct = <String>{};
    for (final match in words) {
      total++;
      final word = match.group(0)!;
      if (signals.contains(word)) {
        matching++;
        distinct.add(word);
      }
    }
    return total >= 16 && distinct.length >= 5 && matching * 5 >= total;
  }

  String _languageCode(String locale) =>
      locale.split(RegExp(r'[-_]')).first.toLowerCase();

  static int _qualityRank(String? quality) {
    switch ((quality ?? '').toLowerCase()) {
      case 'very high':
        return 5;
      case 'high':
        return 4;
      case 'normal':
        return 3;
      case 'low':
        return 1;
      case 'very low':
        return 0;
      default:
        return 2;
    }
  }

  static int _latencyRank(String? latency) {
    switch ((latency ?? '').toLowerCase()) {
      case 'very low':
        return 4;
      case 'low':
        return 3;
      case 'normal':
        return 2;
      case 'high':
        return 1;
      case 'very high':
        return 0;
      default:
        return 2;
    }
  }

  Map<String, String>? _bestMatchingVoice(
    List<Map<String, String>> voices,
    String language,
  ) {
    final languageMatches = voices
        .where(
          (voice) =>
              _languageCode(voice['locale'] ?? '') == language &&
              (voice['name'] ?? '').isNotEmpty,
        )
        .toList();
    if (languageMatches.isEmpty) return null;

    final installed =
        languageMatches.where(TtsService.isVoiceInstalled).toList();
    final pool = installed.isNotEmpty ? installed : languageMatches;
    final offline =
        pool.where((voice) => voice['network_required'] != '1').toList();
    final candidates = offline.isNotEmpty ? offline : pool;

    final platformLocale =
        PlatformDispatcher.instance.locale.toLanguageTag().toLowerCase();
    int localeRank(String locale) {
      final lower = locale.toLowerCase().replaceAll('_', '-');
      if (lower == platformLocale) return 3;
      if (lower == language) return 2;
      if (lower == '$language-us' || lower == '$language-gb') return 1;
      return 0;
    }

    candidates.sort((a, b) {
      final qualityDiff =
          _qualityRank(b['quality']).compareTo(_qualityRank(a['quality']));
      if (qualityDiff != 0) return qualityDiff;
      final localeDiff = localeRank(b['locale'] ?? '')
          .compareTo(localeRank(a['locale'] ?? ''));
      if (localeDiff != 0) return localeDiff;
      return _latencyRank(b['latency']).compareTo(_latencyRank(a['latency']));
    });
    return candidates.first;
  }

  Future<void> _matchVoiceToDocument(int revision) async {
    final language = await _documentLanguage();
    if (!mounted || revision != _revision) return;
    _ttsService.setNarrationLanguage(language);
    if (language == null) return;
    final selected = state.selectedVoice;
    if (selected != null &&
        _languageCode(selected['locale'] ?? '') == language &&
        TtsService.isVoiceInstalled(selected)) {
      return;
    }
    final defaultVoice = await _ttsService.getDefaultVoice();
    if (!mounted || revision != _revision) return;
    if (defaultVoice != null &&
        _languageCode(defaultVoice['locale'] ?? '') == language &&
        TtsService.isVoiceInstalled(defaultVoice)) {
      if (selected != null) {
        await _ttsService.clearVoice();
        if (!mounted || revision != _revision) return;
        state = state.copyWith(clearVoice: true);
      }
      return;
    }
    final voice = _bestMatchingVoice(state.availableVoices, language);
    if (voice == null) return;
    try {
      await _ttsService.setVoice(voice);
      await _ttsService.setSpeechRate(state.speechRate);
      await _ttsService.setPitch(state.pitch);
      if (mounted && revision == _revision)
        state = state.copyWith(selectedVoice: voice);
    } catch (error) {
      debugPrint('Could not activate the matching narration voice: $error');
    }
  }

  String? _mediaCoverSource;
  Future<Uri?>? _mediaCover;
  DateTime? _lastMediaProgress;

  Future<void> _publishMedia(bool playing) async {
    final revision = _revision;
    final books = _ref?.read(booksProvider).valueOrNull;
    final cover = books
        ?.where((book) => book.id == state.bookId)
        .firstOrNull
        ?.effectiveCoverUrl;
    if (cover != _mediaCoverSource) {
      _mediaCoverSource = cover;
      _mediaCover = audiobookArtworkUri(cover);
    }
    final art = await _mediaCover;
    if (!mounted || revision != _revision) return;
    final characters = state.document?.chunks
            .fold<int>(0, (total, chunk) => total + chunk.text.length) ??
        0;
    final estimatedPages = _pdfSource?.pageCount ?? 1;
    final rate = state.speechRate.clamp(0.25, 4.5);
    final duration = (characters * estimatedPages * 65 / rate).round();
    final position =
        (duration * state.progressPercentage.clamp(0, 100) / 100).round();
    await _ttsService.updateMedia(state.bookTitle,
        playing: playing,
        artwork: art?.toString(),
        position: position,
        duration: duration);
  }

  Future<void> play() async {
    await _ready;
    if (!mounted || state.isLoading) return;
    final source = state.currentChunkText;
    if (source.trim().isEmpty) return;
    final chunks = state.document!.chunks;
    final options = state.skipOptions;
    final pdf = _pdfSource;
    final startRevision = _revision;
    final adjacent = pdf != null &&
            (options.contains(NarrationSkip.headers) ||
                options.contains(NarrationSkip.footers))
        ? await pdf.nearbyPageText(state.currentChapter)
        : const <String>[];
    if (!mounted || startRevision != _revision) return;
    final text = maskNarration(
        source,
        [
          ...adjacent,
          for (var i = 0; i < chunks.length; i++)
            if (i != state.currentChunk) chunks[i].text,
        ],
        options);
    final utterance = state.document?.format.toLowerCase() == 'pdf'
        ? smoothPdfNarration(text)
        : text;
    final checkSystemEngine = !state.isSpeaking || state.errorMessage != null;
    final bookId = state.bookId;
    if (checkSystemEngine && bookId != null && bookId.startsWith('local_')) {
      unawaited(LocalDeviceBooksService().recordReadingSession(bookId));
    }
    final revision = ++_revision;
    final offset = state.characterOffset.clamp(0, utterance.length);
    final remainder = utterance.substring(offset);
    final narrated = remainder.trimLeft();
    _speechOffset = offset + remainder.length - narrated.length;
    if (narrated.isEmpty) {
      await _handleChunkComplete();
      return;
    }

    state = state.copyWith(isSpeaking: true, isPaused: false, clearError: true);
    _activityTracking?.startSession(
      activityType: ActivityType.TTS,
      bookId: state.bookId,
      bookFileId: state.fileId,
      startingLocation:
          'chapter=${state.currentChapter},chunk=${state.currentChunk}',
      playbackSpeed: state.speechRate,
    );
    try {
      if (checkSystemEngine &&
          await _ttsService.refreshSystemEngine(
            speechRate: state.speechRate,
            pitch: state.pitch,
          )) {
        final voices = await _ttsService.getVoices();
        if (!mounted || revision != _revision) return;
        state = state.copyWith(availableVoices: voices, clearVoice: true);
      } else if (!_queriedVoices && state.availableVoices.isEmpty) {
        _queriedVoices = true;
        final voices = await _ttsService.getVoices();
        if (!mounted || revision != _revision) return;
        if (voices.isNotEmpty) {
          state = state.copyWith(availableVoices: voices);
        }
      }
      if (!mounted || revision != _revision) return;
      await _matchVoiceToDocument(revision);
      if (!mounted || revision != _revision) return;
      _lastMediaProgress = DateTime.now();
      unawaited(_publishMedia(true));
      if (!mounted || revision != _revision) return;
      await _ttsService.speak(narrated);
    } catch (error) {
      if (!mounted || revision != _revision) return;
      _activityTracking?.closeSession();
      await _ttsService.clearMedia();
      if (mounted && revision == _revision) {
        state = state.copyWith(
            isSpeaking: false,
            isPaused: true,
            errorMessage: 'Could not start read aloud: $error');
      }
    }
  }

  Future<void> pause() async {
    final revision = ++_revision;
    state = state.copyWith(isSpeaking: false, isPaused: true);
    await _ttsService.stop();
    if (!mounted || revision != _revision) return;
    await _publishMedia(false);
    _ref?.read(activityTrackingServiceProvider).closeSession();
    await savePosition();
  }

  Future<void> resume() async {
    if (state.isPaused) {
      await play();
    }
  }

  Future<void> stop() async {
    final revision = ++_revision;
    state = state.copyWith(
      isSpeaking: false,
      isPaused: false,
      isLoading: false,
      clearSpokenWord: true,
    );
    await _ttsService.stop();
    if (!mounted || revision != _revision) return;
    await _ttsService.clearMedia();
    _ref?.read(activityTrackingServiceProvider).closeSession();
    await savePosition();
  }

  Future<void> nextChunk() async {
    final wasSpeaking = state.isSpeaking;
    final revision = ++_revision;
    if (wasSpeaking) state = state.copyWith(isSpeaking: false);
    await _ttsService.stop();
    if (!mounted || revision != _revision) return;
    final doc = state.document;
    if (doc == null) return;

    if (state.currentChunk + 1 < doc.chunks.length) {
      final next = state.currentChunk + 1;
      _updateChunkProgress(next, doc.chunks.length);
      state = state.copyWith(
          currentChunk: next, characterOffset: 0, clearSpokenWord: true);
      if (wasSpeaking) {
        await play();
      }
      await savePosition();
    } else if (doc.hasNextChapter) {
      // Advance to next chapter
      await _loadChapter(state.currentChapter + 1, autoStart: wasSpeaking);
    } else {
      // Finished document
      state = state.copyWith(
        isSpeaking: false,
        isPaused: false,
        progressPercentage: 100.0,
      );
      _activityTracking?.closeSession();
      await _ttsService.clearMedia();
      await savePosition();
    }
  }

  Future<void> previousChunk() async {
    final wasSpeaking = state.isSpeaking;
    final revision = ++_revision;
    if (wasSpeaking) state = state.copyWith(isSpeaking: false);
    await _ttsService.stop();
    if (!mounted || revision != _revision) return;
    if (state.currentChunk > 0) {
      final prev = state.currentChunk - 1;
      final total = state.totalChunks;
      _updateChunkProgress(prev, total);
      state = state.copyWith(
          currentChunk: prev, characterOffset: 0, clearSpokenWord: true);
      if (wasSpeaking) {
        await play();
      }
      await savePosition();
    } else if (state.currentChapter > 1) {
      // Previous chapter
      await _loadChapter(state.currentChapter - 1, autoStart: wasSpeaking);
    } else if (wasSpeaking) {
      state = state.copyWith(characterOffset: 0);
      await play();
    }
  }

  Future<void> _handleChunkComplete() async {
    final doc = state.document;
    if (doc == null) return;

    if (state.currentChunk + 1 < doc.chunks.length) {
      final next = state.currentChunk + 1;
      _updateChunkProgress(next, doc.chunks.length);
      state = state.copyWith(
          currentChunk: next, characterOffset: 0, clearSpokenWord: true);
      await play();
      _scheduleSavePosition();
    } else if (doc.hasNextChapter) {
      await _loadChapter(state.currentChapter + 1, autoStart: true);
    } else {
      state = state.copyWith(
        isSpeaking: false,
        isPaused: false,
        progressPercentage: 100.0,
      );
      _activityTracking?.closeSession();
      await _ttsService.clearMedia();
      await savePosition();
    }
  }

  Future<void> _loadChapter(int chapter, {bool autoStart = false}) async {
    if (_pdfSource != null) {
      await _loadPdfPage(chapter, autoStart: autoStart);
      return;
    }
    final bookId = state.bookId;
    final fileId = state.fileId;
    if (bookId == null || fileId == null) return;

    final revision = _revision;
    state = state.copyWith(isLoading: true);
    try {
      final doc = await _repository.extractText(
        bookId: bookId,
        fileId: fileId,
        chapter: chapter,
      );
      if (!mounted || revision != _revision) return;
      state = state.copyWith(
        document: doc,
        isLoading: false,
        currentChapter: doc.chapter,
        currentChunk: 0,
        characterOffset: 0,
        clearSpokenWord: true,
        totalChunks: doc.chunks.length,
      );
      if (doc.chunks.isEmpty) {
        state = state.copyWith(
            isSpeaking: false,
            isPaused: false,
            errorMessage: 'No readable text was found in section $chapter.');
        await _ttsService.clearMedia();
      } else if (autoStart) {
        await play();
      }
      await savePosition();
    } catch (e) {
      if (!mounted || revision != _revision) return;
      _activityTracking?.closeSession();
      await _ttsService.clearMedia();
      if (!mounted || revision != _revision) return;
      state = state.copyWith(
        isSpeaking: false,
        isLoading: false,
        errorMessage: 'Failed to load chapter: $e',
      );
    }
  }

  double _narrationProgress(double withinSection) {
    final pages = _pdfSource?.pageCount;
    return (pages == null
            ? withinSection * 100
            : (state.currentChapter - 1 + withinSection) / pages * 100)
        .clamp(0.0, 100.0);
  }

  void _updateChunkProgress(int chunkIndex, int totalChunks) {
    if (totalChunks <= 0) return;
    state = state.copyWith(
      progressPercentage: _narrationProgress(chunkIndex / totalChunks),
    );
  }

  Future<void> _pendingAudioSetting = Future.value();

  Future<void> _changeNarrationAudio(Future<void> Function() change) {
    final result = _pendingAudioSetting.then((_) async {
      await _ready;
      if (!mounted) return;
      final wasSpeaking = state.isSpeaking;
      final revision = _revision + (wasSpeaking ? 1 : 0);
      if (wasSpeaking) await pause();
      if (!mounted || revision != _revision) return;
      try {
        await change();
      } finally {
        if (mounted && wasSpeaking && revision == _revision) await play();
      }
    });
    _pendingAudioSetting =
        result.then<void>((_) {}, onError: (Object error, StackTrace stack) {
      debugPrint('Could not change narration settings: $error');
    });
    return result;
  }

  Future<void> resetNarrationAudio() => _changeNarrationAudio(() async {
        await _ttsService.clearVoice();
        if (!mounted) return;
        state = state.copyWith(clearVoice: true);
        final prefs = await AccountPreferences.getInstance();
        await prefs.remove('tts_voice');
        await _applySpeechRate(1.0);
        await _applyPitch(1.0);
      });

  Future<void> clearVoice() => _changeNarrationAudio(() async {
        await _ttsService.clearVoice();
        if (!mounted) return;
        state = state.copyWith(clearVoice: true);
        final prefs = await AccountPreferences.getInstance();
        await prefs.remove('tts_voice');
        await _ttsService.setSpeechRate(state.speechRate);
        await _ttsService.setPitch(state.pitch);
      });

  Future<void> setVoice(Map<String, String> voice) =>
      _changeNarrationAudio(() async {
        await _ttsService.setVoice(voice);
        await _ttsService.setSpeechRate(state.speechRate);
        await _ttsService.setPitch(state.pitch);
        if (!mounted) return;
        state = state.copyWith(selectedVoice: voice);
        final prefs = await AccountPreferences.getInstance();
        await prefs.setStringList(
          'tts_voice',
          [voice['name'] ?? '', voice['locale'] ?? ''],
        );
      });

  Future<void> setPreferPiper(bool value) =>
      _changeNarrationAudio(() => _ttsService.setPreferPiper(value));

  Future<void> setSpeechRate(double rate) =>
      _changeNarrationAudio(() => _applySpeechRate(rate));

  Future<void> _applySpeechRate(double rate) async {
    await _ttsService.setSpeechRate(rate);
    if (!mounted) return;
    state = state.copyWith(speechRate: rate);
    final prefs = await AccountPreferences.getInstance();
    await prefs.setDouble('tts_rate', rate);
  }

  Future<void> setPitch(double pitch) =>
      _changeNarrationAudio(() => _applyPitch(pitch));

  Future<void> _applyPitch(double pitch) async {
    await _ttsService.setPitch(pitch);
    if (!mounted) return;
    state = state.copyWith(pitch: pitch);
    final prefs = await AccountPreferences.getInstance();
    await prefs.setDouble('tts_pitch', pitch);
  }

  void _scheduleSavePosition() {
    if (_debounceSaveTimer?.isActive ?? false) return;
    _debounceSaveTimer = Timer(const Duration(seconds: 5), () async {
      await savePosition();
    });
  }

  Future<void> _positionWrites = Future.value();

  Future<void> savePosition() async {
    final localId = _savedSourceId;
    if (localId != null) {
      final position = [
        state.currentChunk.toString(),
        state.characterOffset.toString()
      ];
      final prefs = await AccountPreferences.getInstance();
      await prefs.setStringList('narration_source_position:$localId', position);
      return;
    }
    final bookId = state.bookId;
    final fileId = state.fileId;
    if (bookId == null || fileId == null) return;

    final isPdfPage = _pdfSource != null;
    final pos = TtsPosition(
      chapterIndex: state.currentChapter,
      pageNumber: isPdfPage ? state.currentChapter : null,
      chunkIndex: state.currentChunk,
      characterOffset: state.characterOffset,
      progressPercentage: state.progressPercentage,
      updatedAt: DateTime.now(),
    );

    if (isPdfPage) {
      final prefs = await AccountPreferences.getInstance();
      await prefs.setStringList(_pdfPositionKey(bookId, fileId), [
        pos.pageNumber.toString(),
        pos.chunkIndex.toString(),
        pos.characterOffset.toString(),
        pos.updatedAt.toUtc().toIso8601String(),
      ]);
    }
    final write = _positionWrites.then((_) async {
      try {
        await _repository.savePosition(
          bookId: bookId,
          fileId: fileId,
          position: pos,
        );
      } catch (error) {
        debugPrint('Error saving TTS position: $error');
      }
    });
    _positionWrites = write;
    await write;
  }

  @override
  void dispose() {
    _debounceSaveTimer?.cancel();
    final source = _pdfSource;
    if (source != null) unawaited(source.close());
    _activityTracking?.closeSession();
    super.dispose();
  }
}

final ttsProvider = StateNotifierProvider<TtsNotifier, TtsState>((ref) {
  final ttsService = ref.watch(ttsServiceProvider);
  final repo = ref.watch(ttsRepositoryProvider);
  return TtsNotifier(ttsService: ttsService, repository: repo, ref: ref);
});
