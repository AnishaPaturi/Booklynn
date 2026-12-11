import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';
import '../../../../core/bookshelf3d/virtual_book_spec.dart';
import '../../../../core/reading3d/reading3d.dart';
import '../../../../core/rendering3d/rendering3d.dart';
import '../../../../shared/models/book.dart';
import '../../../../shared/services/providers.dart' show booksProvider;
import '../../domain/services/narration_skip.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:reading_sanctuary_app/core/account_preferences.dart';
import '../../../../core/widgets/clay_components.dart';
import '../providers/tts_provider.dart';
import 'reading_assistant_screen.dart';
import '../widgets/tts_controls.dart';
import '../widgets/tts_settings_panel.dart';
import '../widgets/tts_text_display.dart';

class TtsScreen extends ConsumerStatefulWidget {
  final String bookId;
  final String fileId;
  final String? bookTitle;
  final int? initialChapter;
  final int? initialPage;
  final String? fileFormat;
  final String? sourceId;

  const TtsScreen({
    super.key,
    required this.bookId,
    required this.fileId,
    this.bookTitle,
    this.initialChapter,
    this.initialPage,
    this.fileFormat,
    this.sourceId,
  });

  @override
  ConsumerState<TtsScreen> createState() => _TtsScreenState();
}

class _TtsScreenState extends ConsumerState<TtsScreen> {
  ReadAloudSceneController? _sceneController;
  SanctuaryRenderStatus _sceneStatus = SanctuaryRenderStatus.initializing;

  VirtualBookSpec _resolveBookSpec(List<Book> books, TtsState ttsState) {
    final match = books.where((b) => b.id == widget.bookId).firstOrNull;
    if (match != null) {
      return VirtualBookSpec.fromBook(match);
    }
    final fallbackBook = Book(
      id: widget.bookId.isNotEmpty
          ? widget.bookId
          : (widget.sourceId ?? 'read-aloud'),
      title: ttsState.bookTitle ?? widget.bookTitle ?? 'Read Aloud',
      author: 'Personal Library',
      genre: 'Narration',
      description: '',
      status: ReadingStatus.currentlyReading,
      progress: (ttsState.progressPercentage / 100.0).clamp(0.0, 1.0),
      pages: 240,
      formats: const [BookFormat.ebook],
      addedAt: DateTime.now(),
      coverColors: const [Color(0xFF5D48AC), Color(0xFF2B234A)],
    );
    return VirtualBookSpec.fromBook(fallbackBook);
  }

  @override
  void initState() {
    super.initState();
    final books = ref.read(booksProvider).valueOrNull ?? const <Book>[];
    final ttsInitial = ref.read(ttsProvider);
    _sceneController = ReadAloudSceneController(
      bookSpec: _resolveBookSpec(books, ttsInitial),
      environment: ref.read(readingEnvironmentProvider),
    );
    _loadDisplay();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final sourceId = widget.sourceId;
      if (sourceId != null) {
        ref.read(ttsProvider.notifier).openSavedSource(sourceId);
        return;
      }
      ref.read(ttsProvider.notifier).loadDocument(
            bookId: widget.bookId,
            fileId: widget.fileId,
            bookTitle: widget.bookTitle,
            fileFormat: widget.fileFormat,
            initialChapter: widget.initialChapter,
            initialPage: widget.initialPage,
            autoPlay:
                widget.initialPage != null || widget.initialChapter != null,
          );
    });
  }

  static const _displayKey = 'read_aloud_display_preset';
  static const _followKey = 'read_aloud_follow_speech';
  ReadAlongPreset _display = ReadAlongPreset.standard;
  bool _followSpeech = true;

  Future<void> _loadDisplay() async {
    final prefs = await AccountPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _display = ReadAlongPreset.values.firstWhere(
        (preset) => preset.name == prefs.getString(_displayKey),
        orElse: () => ReadAlongPreset.standard,
      );
      _followSpeech = prefs.getBool(_followKey) ?? true;
    });
  }

  Future<void> _showDisplaySettings() async {
    var preset = _display;
    var follow = _followSpeech;
    final result = await showModalBottomSheet<(ReadAlongPreset, bool)>(
      context: context,
      isScrollControlled: true,
      builder: (dialog) => SafeArea(
        child: StatefulBuilder(
          builder: (_, update) => SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Read-along display',
                    style: Theme.of(dialog).textTheme.titleLarge),
                const SizedBox(height: 12),
                DropdownButtonFormField<ReadAlongPreset>(
                  initialValue: preset,
                  decoration: const InputDecoration(labelText: 'Text preset'),
                  isExpanded: true,
                  items: [
                    for (final item in ReadAlongPreset.values)
                      DropdownMenuItem(value: item, child: Text(item.label)),
                  ],
                  onChanged: (value) {
                    if (value != null) update(() => preset = value);
                  },
                ),
                SwitchListTile(
                  title: const Text('Follow spoken text'),
                  subtitle:
                      const Text('Scroll to keep the current word in view'),
                  contentPadding: EdgeInsets.zero,
                  value: follow,
                  onChanged: (value) => update(() => follow = value),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(dialog, (preset, follow)),
                  child: const Text('Apply'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (!mounted || result == null) return;
    setState(() {
      _display = result.$1;
      _followSpeech = result.$2;
    });
    final prefs = await AccountPreferences.getInstance();
    await prefs.setString(_displayKey, result.$1.name);
    await prefs.setBool(_followKey, result.$2);
  }

  bool _recognizing = false;

  Future<void> _scanImage(bool camera) async {
    if (_recognizing) return;
    setState(() => _recognizing = true);
    try {
      await ref.read(ttsProvider.notifier).readImage(camera: camera);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text(error is StateError
                  ? error.message
                  : 'Could not read the image. Try a clear photo or screenshot.')),
        );
      }
    } finally {
      if (mounted) setState(() => _recognizing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ttsState = ref.watch(ttsProvider);
    final books = ref.watch(booksProvider).valueOrNull ?? const <Book>[];
    final env = ref.watch(readingEnvironmentProvider);
    final spec = _resolveBookSpec(books, ttsState);
    _sceneController?.environment = env;
    _sceneController?.syncPlayback(
      speaking: ttsState.isSpeaking,
      progressPct: ttsState.progressPercentage,
      currentChapter: ttsState.currentChapter,
      nextBookSpec: spec,
    );

    final player = ref.read(ttsProvider.notifier);
    final android = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
    final mobile = !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS);
    return CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.space,
              control: true, shift: true): () {
            if (ttsState.isSpeaking) {
              player.pause();
            } else {
              player.play();
            }
          },
          const SingleActivator(LogicalKeyboardKey.keyS, alt: true):
              player.stop,
          const SingleActivator(LogicalKeyboardKey.keyJ, alt: true):
              player.previousChunk,
          const SingleActivator(LogicalKeyboardKey.keyL, alt: true):
              player.nextChunk,
          if (mobile)
            const SingleActivator(LogicalKeyboardKey.keyI, alt: true): () =>
                _scanImage(false),
        },
        child: Focus(
            autofocus: true,
            child: Scaffold(
              backgroundColor: ClayColors.background,
              appBar: AppBar(
                backgroundColor: Colors.transparent,
                elevation: 0,
                leading: IconButton(
                  icon: const Icon(Icons.arrow_back_rounded,
                      color: ClayColors.deepPurple),
                  tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                  onPressed: () => Navigator.of(context).maybePop(),
                ),
                title: Text(
                  ttsState.bookTitle ?? widget.bookTitle ?? 'Text-to-Speech',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(
                    fontWeight: FontWeight.w800,
                    fontSize: 18,
                    color: ClayColors.textDark,
                  ),
                ),
                actions: [
                  if (widget.bookId.isNotEmpty && widget.fileId.isNotEmpty)
                    IconButton(
                      tooltip: 'Open in Hybrid Reader',
                      icon: const Icon(Icons.auto_stories_rounded,
                          color: ClayColors.deepPurple),
                      onPressed: () {
                        context.push(
                          '/reader/${Uri.encodeComponent(widget.bookId)}/${Uri.encodeComponent(widget.fileId)}?title=${Uri.encodeComponent(ttsState.bookTitle ?? widget.bookTitle ?? 'Reader')}&format=${Uri.encodeComponent(widget.fileFormat ?? 'EPUB')}',
                        );
                      },
                    ),
                  IconButton(
                    tooltip: 'Reading Environment',
                    icon: const Icon(Icons.landscape_outlined,
                        color: ClayColors.deepPurple),
                    onPressed: () => ReadingEnvironmentSheet.show(context),
                  ),
                  if (mobile)
                    PopupMenuButton<String>(
                      enabled: !_recognizing,
                      icon: const Icon(Icons.document_scanner_outlined),
                      tooltip: 'Scan and listen',
                      onSelected: (action) {
                        if (action == 'book') {
                          ref.read(ttsProvider.notifier).loadDocument(
                                bookId: widget.bookId,
                                fileId: widget.fileId,
                                bookTitle: widget.bookTitle,
                                fileFormat: widget.fileFormat,
                              );
                        } else {
                          _scanImage(action == 'camera');
                        }
                      },
                      itemBuilder: (context) => [
                        const PopupMenuItem(
                            value: 'camera', child: Text('Photograph a page')),
                        const PopupMenuItem(
                            value: 'image',
                            child: Text('Open photo or screenshot')),
                        if (widget.sourceId == null &&
                            ttsState.document?.format == 'image')
                          const PopupMenuItem(
                              value: 'book', child: Text('Return to book')),
                      ],
                    ),
                  PopupMenuButton<String>(
                    tooltip: 'Reading controls',
                    onSelected: (value) {
                      if (value == 'assistant') {
                        final current = ttsState.document!;
                        final excerpt = current.chunks
                            .map((chunk) => chunk.text)
                            .join('\n\n');
                        final listened = [
                          for (final chunk
                              in current.chunks.take(ttsState.currentChunk))
                            chunk.text,
                          ttsState.currentChunkText.substring(
                              0,
                              ttsState.characterOffset
                                  .clamp(0, ttsState.currentChunkText.length)),
                        ].join('\n\n');
                        Navigator.of(context).push(MaterialPageRoute<void>(
                          builder: (_) => ReadingAssistantScreen(
                            title: ttsState.bookTitle ?? current.title,
                            location: player.pdfPageCount != null
                                ? 'PDF page ${ttsState.currentChapter}'
                                : current.format == 'source' ||
                                        current.format == 'image'
                                    ? 'Imported text (up to 14,000 characters)'
                                    : 'Narration section ${ttsState.currentChapter}',
                            excerpt: excerpt,
                            listenedExcerpt: listened,
                          ),
                        ));
                      } else if (value == 'goTo') {
                        _showPagePicker(player, ttsState.currentChapter);
                      } else if (value == 'chapters') {
                        _showPdfChapters(player);
                      } else if (value == 'resetAudio') {
                        player.resetNarrationAudio();
                      } else if (value == 'engine') {
                        player.openSpeechSettings();
                      } else if (value == 'voiceCommand') {
                        _voiceCommand(player);
                      } else if (value == 'display') {
                        _showDisplaySettings();
                      } else if (value == 'skip') {
                        _showSkipSettings(ttsState.skipOptions, player);
                      } else {
                        showDialog<void>(
                            context: context,
                            builder: (context) => AlertDialog(
                                  title: const Text('Read-aloud shortcuts'),
                                  content: Text(
                                      'Ctrl + Shift + Space   Play or pause\nAlt + S   Stop\nAlt + J   Previous section\nAlt + L   Next section'
                                      '${mobile ? '\nAlt + I   Open screenshot' : ''}'),
                                ));
                      }
                    },
                    itemBuilder: (context) => [
                      if (mobile &&
                          !ttsState.isLoading &&
                          ttsState.document?.hasReadableText == true)
                        const PopupMenuItem(
                          value: 'assistant',
                          child: Text('Ask about this reading'),
                        ),
                      if (mobile &&
                          ttsState.document != null &&
                          !{'image', 'source'}
                              .contains(ttsState.document!.format) &&
                          !ttsState.isLoading)
                        PopupMenuItem(
                          value: 'goTo',
                          child: Text(player.pdfPageCount == null
                              ? 'Go to section'
                              : 'Go to page'),
                        ),
                      if (mobile &&
                          player.pdfPageCount != null &&
                          !ttsState.isLoading)
                        const PopupMenuItem(
                            value: 'chapters', child: Text('Choose chapter')),
                      const PopupMenuItem(
                          value: 'display', child: Text('Read-along display')),
                      if (mobile && ttsState.document?.hasReadableText == true)
                        PopupMenuItem(
                          enabled: !_recognizing,
                          value: 'voiceCommand',
                          child: const Text('Voice command'),
                        ),
                      const PopupMenuItem(
                          value: 'skip', child: Text('Smart Skip settings')),
                      const PopupMenuItem(
                          value: 'keys', child: Text('Keyboard shortcuts')),
                      const PopupMenuItem(
                        value: 'resetAudio',
                        child: Text('Reset speed and pitch'),
                      ),
                      if (android)
                        const PopupMenuItem(
                          value: 'engine',
                          child: Text('Android voice engine'),
                        ),
                    ],
                  ),
                  IconButton(
                    icon: const Icon(Icons.tune_rounded,
                        color: ClayColors.deepPurple),
                    tooltip: 'TTS Settings',
                    onPressed: () {
                      final service = ref.read(ttsServiceProvider);
                      TtsSettingsPanel.show(
                        context,
                        preferPiper: service.preferPiper,
                        onPreferPiper: service.supportsPiper
                            ? player.setPreferPiper
                            : null,
                        narrationEngine: service.narrationEngine,
                        speechRate: ttsState.speechRate,
                        pitch: ttsState.pitch,
                        selectedVoice: ttsState.selectedVoice,
                        availableVoices: ttsState.availableVoices,
                        onSpeechRateChanged: (rate) {
                          ref.read(ttsProvider.notifier).setSpeechRate(rate);
                        },
                        onPitchChanged: (pitch) {
                          ref.read(ttsProvider.notifier).setPitch(pitch);
                        },
                        onVoiceChanged: player.setVoice,
                        onClearVoice: player.clearVoice,
                        onResetAudio: player.resetNarrationAudio,
                      );
                    },
                  ),
                ],
              ),
              body: Stack(
                fit: StackFit.expand,
                children: [
                  if (_sceneController != null && env.shouldRender3DScene)
                    Positioned.fill(
                      child: SanctuaryViewport(
                        controller: _sceneController!,
                        preferredQuality: RenderQualityTier.balanced,
                        onStatusChanged: (status) {
                          if (mounted) setState(() => _sceneStatus = status);
                        },
                        fallbackBuilder: (_, __) => const SizedBox.shrink(),
                      ),
                    ),
                  PointerInterceptor(
                    intercepting: _sceneStatus == SanctuaryRenderStatus.ready,
                    child: ttsState.isLoading || _recognizing
                  ? const Center(
                      child: CircularProgressIndicator(
                          color: ClayColors.deepPurple),
                    )
                  : ttsState.errorMessage != null
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.error_outline_rounded,
                                    size: 48, color: ClayColors.coral),
                                const SizedBox(height: 16),
                                Text(
                                  ttsState.errorMessage!,
                                  textAlign: TextAlign.center,
                                  style: GoogleFonts.inter(
                                    color: ClayColors.textDark,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 16),
                                ElevatedButton(
                                  onPressed: () {
                                    final player =
                                        ref.read(ttsProvider.notifier);
                                    if (ttsState.isPaused &&
                                        ttsState.currentChunkText.isNotEmpty) {
                                      player.play();
                                    } else if (widget.sourceId != null) {
                                      player.openSavedSource(widget.sourceId!);
                                    } else {
                                      player.loadDocument(
                                        bookId: widget.bookId,
                                        fileId: widget.fileId,
                                        bookTitle: widget.bookTitle,
                                        fileFormat: widget.fileFormat,
                                        initialChapter: widget.initialChapter,
                                        initialPage: widget.initialPage,
                                      );
                                    }
                                  },
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: ClayColors.deepPurple,
                                    foregroundColor: Colors.white,
                                    shape: RoundedRectangleBorder(
                                        borderRadius:
                                            BorderRadius.circular(16)),
                                  ),
                                  child: const Text('Retry'),
                                ),
                                if (mobile &&
                                    ttsState.document?.hasReadableText == false)
                                  TextButton(
                                    onPressed: () => _scanImage(false),
                                    child:
                                        const Text('Open scanned page image'),
                                  ),
                                if (!kIsWeb &&
                                    defaultTargetPlatform ==
                                        TargetPlatform.android &&
                                    ttsState.isPaused)
                                  TextButton(
                                    onPressed: () async {
                                      final opened = await ref
                                          .read(ttsProvider.notifier)
                                          .openSpeechSettings();
                                      if (!opened && context.mounted) {
                                        ScaffoldMessenger.of(context)
                                            .showSnackBar(
                                          const SnackBar(
                                            content: Text(
                                                'Open Android Settings and search for Text-to-speech output.'),
                                          ),
                                        );
                                      }
                                    },
                                    child:
                                        const Text('Android speech settings'),
                                  ),
                                if (android && ttsState.isPaused)
                                  TextButton(
                                    onPressed: () async {
                                      final opened =
                                          await player.installVoiceData();
                                      if (!opened && context.mounted) {
                                        ScaffoldMessenger.of(context)
                                            .showSnackBar(
                                          const SnackBar(
                                              content: Text(
                                            'Install a voice from Android speech settings.',
                                          )),
                                        );
                                      }
                                    },
                                    child: const Text('Install voice data'),
                                  ),
                              ],
                            ),
                          ),
                        )
                      : SafeArea(
                          child: Column(
                            children: [
                              if (_sceneStatus == SanctuaryRenderStatus.ready &&
                                  env.shouldRender3DScene)
                                const SizedBox(height: 150),
                              // Linear progress across document
                              LinearProgressIndicator(
                                semanticsLabel: 'Reading progress',
                                value: (ttsState.progressPercentage / 100.0)
                                    .clamp(0.0, 1.0),
                                backgroundColor: const Color(0xFFDDD2F5),
                                valueColor: const AlwaysStoppedAnimation<Color>(
                                    ClayColors.deepPurple),
                              ),
                              const SizedBox(height: 16),

                              // Text Display
                              Expanded(
                                child: Container(
                                  margin: const EdgeInsets.symmetric(
                                      horizontal: 14),
                                  decoration: BoxDecoration(
                                    color: _sceneStatus ==
                                                SanctuaryRenderStatus.ready
                                        ? Colors.white.withValues(alpha: 0.90)
                                        : Colors.transparent,
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: SingleChildScrollView(
                                    physics:
                                        const AlwaysScrollableScrollPhysics(
                                      parent: BouncingScrollPhysics(),
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 16, vertical: 10),
                                    child: TtsTextDisplay(
                                      text: ttsState.currentChunkText,
                                      preset: _display,
                                      followSpeech: _followSpeech,
                                      spokenStart: ttsState.characterOffset,
                                      spokenEnd: ttsState.spokenEnd,
                                      currentChunk: ttsState.currentChunk,
                                      totalChunks: ttsState.totalChunks,
                                      currentChapter: ttsState.currentChapter,
                                      showPageNumber:
                                          player.pdfPageCount != null,
                                    ),
                                  ),
                                ),
                              ),

                              // Controls
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    vertical: 24, horizontal: 16),
                                decoration: const BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.vertical(
                                      top: Radius.circular(24)),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Color(0x286B599C),
                                      blurRadius: 16,
                                      offset: Offset(0, -4),
                                    ),
                                  ],
                                ),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    TtsControls(
                                      isSpeaking: ttsState.isSpeaking,
                                      isPaused: ttsState.isPaused,
                                      isLoading: ttsState.isLoading,
                                      onPlayPause: () {
                                        if (ttsState.isSpeaking) {
                                          ref
                                              .read(ttsProvider.notifier)
                                              .pause();
                                        } else {
                                          ref.read(ttsProvider.notifier).play();
                                        }
                                      },
                                      onStop: () {
                                        ref.read(ttsProvider.notifier).stop();
                                      },
                                      onPreviousChunk: () {
                                        ref
                                            .read(ttsProvider.notifier)
                                            .previousChunk();
                                      },
                                      onNextChunk: () {
                                        ref
                                            .read(ttsProvider.notifier)
                                            .nextChunk();
                                      },
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                  ),
                ],
              ),
            )));
  }

  Future<void> _voiceCommand(TtsNotifier player) async {
    if (_recognizing) return;
    setState(() => _recognizing = true);
    final wasSpeaking = ref.read(ttsProvider).isSpeaking;
    try {
      if (wasSpeaking) await player.pause();
      if (!mounted) return;
      final speech = await ref.read(ttsServiceProvider).dictateQuestion();
      if (!mounted) return;
      final command =
          speech?.toLowerCase().replaceAll(RegExp(r'[^a-z ]'), '').trim();
      switch (command) {
        case 'play':
        case 'resume':
        case 'continue':
          await player.play();
        case 'pause':
          break;
        case 'stop':
          await player.stop();
        case 'next':
        case 'next paragraph':
          await player.nextChunk();
          if (mounted &&
              wasSpeaking &&
              ref.read(ttsProvider).progressPercentage < 100) {
            await player.play();
          }
        case 'back':
        case 'previous':
        case 'previous paragraph':
          await player.previousChunk();
          if (mounted && wasSpeaking) await player.play();
        default:
          if (wasSpeaking) await player.play();
          if (mounted && command != null) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                  content: Text('Say play, pause, stop, next, or previous.')),
            );
          }
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Voice commands are unavailable on this device.')),
      );
    } finally {
      if (mounted) setState(() => _recognizing = false);
    }
  }

  Future<void> _showPagePicker(TtsNotifier player, int currentPosition) async {
    final limit = player.pdfPageCount;
    final label = limit == null ? 'Section' : 'Page';
    final formKey = GlobalKey<FormState>();
    var input = currentPosition.toString();
    final position = await showDialog<int>(
      context: context,
      builder: (dialogContext) {
        void submit() {
          if (formKey.currentState?.validate() == true) {
            Navigator.pop(dialogContext, int.parse(input.trim()));
          }
        }

        return AlertDialog(
          title: Text('Go to ${label.toLowerCase()}'),
          content: Form(
            key: formKey,
            child: TextFormField(
              initialValue: input,
              autofocus: true,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                  labelText: label,
                  helperText: limit == null ? null : '1 to $limit'),
              onChanged: (value) => input = value,
              onFieldSubmitted: (_) => submit(),
              validator: (value) {
                final number = int.tryParse(value?.trim() ?? '');
                if (number == null ||
                    number < 1 ||
                    (limit != null && number > limit)) {
                  return limit == null
                      ? 'Enter a positive section number.'
                      : 'Enter a page from 1 to $limit.';
                }
                return null;
              },
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Cancel')),
            FilledButton(
                onPressed: submit, child: const Text('Start listening')),
          ],
        );
      },
    );
    if (mounted && position != null)
      await player.goToNarrationPosition(position);
  }

  Future<void> _showPdfChapters(TtsNotifier player) async {
    final chapters = player.pdfChapters();
    final page = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) => FractionallySizedBox(
        heightFactor: .65,
        child: FutureBuilder(
          future: chapters,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            final items = snapshot.data ?? [];
            if (items.isEmpty) {
              return const Center(
                  child: Padding(
                padding: EdgeInsets.all(20),
                child: Text(
                    'No chapter markers were found. Use Go to page to choose where to listen.',
                    textAlign: TextAlign.center),
              ));
            }
            return ListView.builder(
              itemCount: items.length,
              itemBuilder: (context, index) {
                final chapter = items[index];
                return ListTile(
                  title: Text(chapter.title),
                  subtitle: Text('Page ${chapter.pageNumber}'),
                  onTap: () => Navigator.pop(sheetContext, chapter.pageNumber),
                );
              },
            );
          },
        ),
      ),
    );
    if (mounted && page != null) await player.goToNarrationPosition(page);
  }

  void _showSkipSettings(Set<NarrationSkip> current, TtsNotifier player) {
    final selected = {...current};
    showModalBottomSheet<void>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setSheetState) => SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              const ListTile(
                title: Text('Smart Skip'),
                subtitle: Text(
                    'Changes apply the next time narration starts a section.'),
              ),
              SwitchListTile(
                title: const Text('Skip all detected content types'),
                value: selected.length == NarrationSkip.values.length,
                onChanged: (enabled) {
                  setSheetState(() {
                    selected.clear();
                    if (enabled) selected.addAll(NarrationSkip.values);
                  });
                  player.setSkipOptions(selected.toSet());
                },
              ),
              for (final option in NarrationSkip.values)
                SwitchListTile(
                  title: Text(option.label),
                  value: selected.contains(option),
                  onChanged: (enabled) {
                    setSheetState(() {
                      if (enabled) {
                        selected.add(option);
                      } else {
                        selected.remove(option);
                      }
                    });
                    player.setSkipOptions(selected.toSet());
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }
}
