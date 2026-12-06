import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:markdown/markdown.dart' as md;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/services/reading_assistant_client.dart';
import '../../data/services/narration_import_service.dart';
import '../../domain/services/text_chunk_service.dart';
import '../providers/tts_provider.dart';
import 'podcast_studio_screen.dart';

class ReadingAssistantScreen extends ConsumerStatefulWidget {
  final String title;
  final String location;
  final String excerpt;
  final String? listenedExcerpt;
  final Future<({String text, bool truncated})> Function()? loadDocumentText;

  const ReadingAssistantScreen({
    super.key,
    required this.title,
    required this.location,
    required this.excerpt,
    this.listenedExcerpt,
    this.loadDocumentText,
  });

  @override
  ConsumerState<ReadingAssistantScreen> createState() =>
      _ReadingAssistantScreenState();
}

class _ReadingAssistantScreenState
    extends ConsumerState<ReadingAssistantScreen> {
  final _client = ReadingAssistantClient();
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final _history = <({bool isAnswer, String text})>[];
  bool _busy = false;
  bool _dictating = false;
  String? _error;
  ({String title, String text, String url})? _researchSource;
  bool _loadingResearch = false;

  String get _evidence {
    final research = _researchSource;
    if (research == null) return widget.excerpt;
    final excerpt = widget.excerpt.length > 8000
        ? widget.excerpt.substring(0, 8000)
        : widget.excerpt;
    final extra = research.text.length > 5000
        ? research.text.substring(0, 5000)
        : research.text;
    return '$excerpt\n\nAdditional source: ${research.title} (${research.url})\n$extra';
  }

  Future<void> _describeImage() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['jpg', 'jpeg', 'png', 'webp'],
      );
      if (!mounted || result == null) return;
      final file = result.files.single;
      if (file.size > 4 * 1024 * 1024) {
        throw StateError('Choose an image under 4 MB.');
      }
      final image = await result.xFiles.single.readAsBytes();
      final answer = await _client.answer(
        title: file.name,
        excerpt: '',
        history: const [],
        question: 'Describe this image for someone who cannot see it. '
            'Mention the main subjects, meaningful context, and visible text. '
            'Use concise plain language and identify unclear details.',
        image: image,
      );
      if (!mounted) return;
      setState(() => _history.addAll([
            (isAnswer: false, text: 'Describe ${file.name}'),
            (isAnswer: true, text: answer),
          ]));
      _scrollToLatest();
    } catch (error) {
      if (mounted)
        setState(() => _error = error is StateError
            ? error.message
            : 'Could not describe this image. Check the local vision model.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _recap() async {
    final evidence = widget.listenedExcerpt?.trim();
    if (_busy || evidence == null || evidence.isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final recap = await _client.summarize(
          title: widget.title, text: evidence, truncated: false);
      if (!mounted) return;
      setState(() => _history.addAll([
            (
              isAnswer: false,
              text: 'Recap the part already heard in this section'
            ),
            (isAnswer: true, text: recap),
          ]));
      _scrollToLatest();
    } catch (error) {
      if (mounted)
        setState(() => _error = error is StateError
            ? error.message
            : 'Could not generate a recap.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _ask(String value) async {
    final question = value.trim();
    if (question.isEmpty || _busy) return;
    final history = List.of(_history);
    setState(() {
      _busy = true;
      _error = null;
      _history.add((isAnswer: false, text: question));
      _input.clear();
    });
    _scrollToLatest();
    try {
      final answer = await _client.answer(
        title: widget.title,
        excerpt: _evidence,
        history: history,
        question: question,
      );
      if (mounted) {
        setState(() => _history.add((isAnswer: true, text: answer)));
        _scrollToLatest();
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _history.removeLast();
          _input.text = question;
          _error = error is StateError
              ? error.message
              : 'Booklynn AI could not connect. Check the AI server configuration and try again.';
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _scrollToLatest() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _scroll.hasClients) {
        _scroll.animateTo(_scroll.position.maxScrollExtent,
            duration: const Duration(milliseconds: 180), curve: Curves.easeOut);
      }
    });
  }

  Future<void> _dictate() async {
    setState(() => _dictating = true);
    try {
      final spoken = await ref.read(ttsServiceProvider).dictateQuestion();
      if (mounted && spoken != null) {
        _input.text = spoken;
      }
    } catch (_) {
      if (mounted) {
        setState(
            () => _error = 'Speech recognition is unavailable on this device.');
      }
    } finally {
      if (mounted) setState(() => _dictating = false);
    }
  }

  Future<void> _search() async {
    final text = _input.text.trim();
    final latestQuestion =
        _history.where((item) => !item.isAnswer).lastOrNull?.text;
    final query = text.isNotEmpty ? text : latestQuestion ?? widget.title;
    final uri = Uri.https('www.google.com', '/search', {'q': query});
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication) &&
        mounted) {
      setState(() => _error = 'Could not open web search.');
    }
  }

  Future<void> _addResearchSource() async {
    var input = '';
    final link = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Add research link'),
        content: TextField(
          autofocus: true,
          keyboardType: TextInputType.url,
          decoration: const InputDecoration(labelText: 'Public article URL'),
          onChanged: (value) => input = value,
          onSubmitted: (value) => Navigator.pop(dialogContext, value),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(dialogContext, input),
              child: const Text('Add')),
        ],
      ),
    );
    if (!mounted || link == null || link.trim().isEmpty) return;
    setState(() {
      _loadingResearch = true;
      _error = null;
    });
    try {
      final result = await NarrationImportService().fetchLink(link);
      if (result.text.trim().isEmpty)
        throw const FormatException('This page has no readable text.');
      if (mounted)
        setState(() => _researchSource = (
              title: result.title,
              text: result.text,
              url: result.url,
            ));
    } catch (error) {
      if (mounted)
        setState(() => _error = error is FormatException
            ? error.message
            : 'Could not load the research source.');
    } finally {
      if (mounted) setState(() => _loadingResearch = false);
    }
  }

  Future<void> _summarize({bool wholeDocument = false}) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final source = wholeDocument && widget.loadDocumentText != null
          ? await widget.loadDocumentText!()
          : (text: _evidence, truncated: false);
      if (!mounted) return;
      final summary = await _client.summarize(
        title: widget.title,
        text: source.text,
        truncated: source.truncated,
      );
      if (!mounted) return;
      setState(() {
        _history.add((
          isAnswer: false,
          text: wholeDocument ? 'Summarize PDF' : 'Summarize available reading'
        ));
        _history.add((isAnswer: true, text: summary));
      });
      _scrollToLatest();
    } catch (error) {
      if (mounted)
        setState(() => _error = error is StateError
            ? error.message
            : 'Could not generate a summary. Check the AI server configuration and try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _quiz() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final questions =
          await _client.quiz(title: widget.title, excerpt: _evidence);
      if (!mounted) return;
      await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => _StudyQuiz(questions: questions),
      ));
    } catch (error) {
      if (mounted)
        setState(() => _error = error is StateError
            ? error.message
            : 'Could not generate a quiz. Check the AI server configuration and try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  late final _speech = ref.read(ttsServiceProvider);
  int? _answerIndex;
  int _answerRevision = 0;
  int _chunk = 0;
  int _offset = 0;
  double _answerRate = 1;
  bool _answerPlaying = false;
  bool _answerPaused = false;
  bool _answerChanging = false;
  Future<void>? _answerPlayback;
  List<String> _answerChunks = [];

  String _formattedAnswer(String text) {
    final fenced = RegExp(r'^```(?:markdown|md)[ \t]*\r?\n([\s\S]*)\r?\n```$',
            caseSensitive: false)
        .firstMatch(text.trim());
    return fenced?.group(1) ?? text;
  }

  List<String> _spokenChunks(String markdown) {
    final document = md.Document(extensionSet: md.ExtensionSet.gitHubFlavored);
    String plain(md.Node node) {
      if (node is! md.Element) return node.textContent;
      if (node.tag == 'img') return node.attributes['alt'] ?? '';
      if (node.tag == 'br') return '\n';
      final children = node.children ?? const <md.Node>[];
      final separator =
          {'ul', 'ol', 'table', 'tbody', 'thead', 'tr'}.contains(node.tag)
              ? '\n'
              : '';
      return children.map(plain).join(separator);
    }

    final text =
        document.parseLines(markdown.split('\n')).map(plain).join('\n\n');
    return TextChunkService().splitText(text);
  }

  void _startAnswer() {
    final revision = ++_answerRevision;
    setState(() {
      _answerPlaying = true;
      _answerPaused = false;
    });
    _answerPlayback = _playAnswer(revision);
  }

  Future<void> _playAnswer(int revision) async {
    try {
      while (mounted &&
          revision == _answerRevision &&
          _chunk < _answerChunks.length) {
        final text = _answerChunks[_chunk];
        final start = _offset.clamp(0, text.length);
        final spoken = text.substring(start).trimLeft();
        final skipped = text.length - start - spoken.length;
        if (spoken.isNotEmpty) {
          final finished = await _speech.speakEpisodeLine(
            spoken,
            speechRate: _answerRate,
            onProgress: (progress) {
              if (revision == _answerRevision) {
                _offset = start + skipped + progress.start;
              }
            },
          );
          if (!mounted || revision != _answerRevision || !finished) return;
        }
        _chunk++;
        _offset = 0;
      }
      if (mounted && revision == _answerRevision) _chunk = 0;
    } catch (_) {
      if (mounted && revision == _answerRevision) {
        setState(() => _error = 'Could not read the answer aloud.');
      }
    } finally {
      if (mounted && revision == _answerRevision) {
        setState(() => _answerPlaying = false);
      }
    }
  }

  Future<void> _pauseAnswer() async {
    if (!_answerPlaying) return;
    _answerRevision++;
    setState(() {
      _answerPlaying = false;
      _answerPaused = true;
    });
    await _speech.stop();
    await _answerPlayback;
  }

  Future<void> _changeAnswer(Future<void> Function() action) async {
    if (_answerChanging) return;
    setState(() => _answerChanging = true);
    try {
      await action();
    } catch (_) {
      if (mounted)
        setState(() => _error = 'Could not control answer playback.');
    } finally {
      if (mounted) setState(() => _answerChanging = false);
    }
  }

  Future<void> _readAnswer(int index, String answer) => _changeAnswer(() async {
        final sameAnswer = _answerIndex == index;
        final wasPlaying = _answerPlaying;
        await _pauseAnswer();
        if (!mounted || (sameAnswer && wasPlaying)) return;
        if (!sameAnswer) {
          final chunks = _spokenChunks(_formattedAnswer(answer));
          if (chunks.isEmpty) return;
          final narration = ref.read(ttsProvider.notifier);
          if (ref.read(ttsProvider).isSpeaking) await narration.pause();
          await _speech.stop();
          if (!mounted) return;
          _answerIndex = index;
          _answerChunks = chunks;
          _chunk = 0;
          _offset = 0;
        }
        _error = null;
        _startAnswer();
      });

  Future<void> _setAnswerRate(double rate) => _changeAnswer(() async {
        if (rate == _answerRate) return;
        final resume = _answerPlaying;
        await _pauseAnswer();
        if (!mounted) return;
        _answerRate = rate;
        if (resume) _startAnswer();
      });

  Widget _answerControls(int index, String text) {
    final active = _answerIndex == index;
    final playing = active && _answerPlaying;
    final resumed = active && _answerPaused;
    final tooltip = playing
        ? 'Pause answer'
        : resumed
            ? 'Resume answer'
            : 'Read answer aloud';
    return Align(
      alignment: active ? Alignment.center : AlignmentDirectional.centerEnd,
      child: Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 14,
        runSpacing: 8,
        children: [
          if (active)
            _ClaySpeedSelector(
              selectedRate: _answerRate,
              enabled: !_answerChanging,
              onChanged: _setAnswerRate,
            ),
          Tooltip(
            message: tooltip,
            child: Opacity(
              opacity: _answerChanging ? 0.5 : 1.0,
              child: InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: _answerChanging ? null : () => _readAnswer(index, text),
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  child: Icon(
                    playing
                        ? Icons.pause_rounded
                        : active
                            ? Icons.play_arrow_rounded
                            : Icons.volume_up_outlined,
                    size: active ? 26 : 22,
                    color: _AssistantPalette.inkDark,
                    shadows: [
                      Shadow(
                        color: Colors.black.withValues(alpha: 0.16),
                        offset: const Offset(0, 2),
                        blurRadius: 4,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _answerRevision++;
    if (_answerPlaying) unawaited(_speech.stop().catchError((Object _) {}));
    _client.close();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final android = !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS);
    return Scaffold(
      backgroundColor: _AssistantPalette.bgTop,
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              _AssistantPalette.bgTop,
              _AssistantPalette.bgMid,
              _AssistantPalette.bgBottom,
            ],
          ),
        ),
        child: Stack(
          children: [
            // Decorative clay sparkles scattered in the background
            const Positioned(
              top: 122,
              right: 26,
              child: IgnorePointer(
                child: _ClaySparkle(
                  size: 20,
                  color: _AssistantPalette.sparkleCoral,
                ),
              ),
            ),
            const Positioned(
              top: 146,
              right: 16,
              child: IgnorePointer(
                child: _ClaySparkle(
                  size: 11,
                  color: _AssistantPalette.sparkleYellow,
                ),
              ),
            ),
            const Positioned(
              top: 368,
              left: 16,
              child: IgnorePointer(
                child: _ClaySparkle(
                  size: 12,
                  color: _AssistantPalette.sparkleCoral,
                ),
              ),
            ),
            const Positioned(
              bottom: 148,
              right: 46,
              child: IgnorePointer(
                child: _ClaySparkle(
                  size: 8,
                  color: _AssistantPalette.sparkleCoral,
                ),
              ),
            ),
            const Positioned(
              bottom: 144,
              right: 24,
              child: IgnorePointer(
                child: _ClaySparkle(
                  size: 18,
                  color: _AssistantPalette.sparkleCoral,
                ),
              ),
            ),
            const Positioned(
              bottom: 84,
              left: 20,
              child: IgnorePointer(
                child: _ClaySparkle(
                  size: 15,
                  color: _AssistantPalette.sparkleCoral,
                ),
              ),
            ),
            const Positioned(
              bottom: 100,
              left: 40,
              child: IgnorePointer(
                child: _ClaySparkle(
                  size: 8,
                  color: _AssistantPalette.sparkleYellow,
                ),
              ),
            ),
            const Positioned(
              bottom: 86,
              right: 76,
              child: IgnorePointer(
                child: _ClaySparkle(
                  size: 12,
                  color: _AssistantPalette.sparkleYellow,
                ),
              ),
            ),
            SafeArea(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildHeader(),
                  Expanded(
                    child: ListView(
                      controller: _scroll,
                      padding: const EdgeInsets.fromLTRB(22, 6, 22, 16),
                      children: [
                        Text(
                          widget.title,
                          style: GoogleFonts.inter(
                            fontSize: 18.5,
                            fontWeight: FontWeight.w700,
                            color: _AssistantPalette.inkDark,
                            letterSpacing: -0.3,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          'Context available: ${widget.location}',
                          style: GoogleFonts.inter(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w500,
                            color: _AssistantPalette.inkMuted,
                          ),
                        ),
                        if (_researchSource != null) ...[
                          const SizedBox(height: 10),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: _ClayResearchChip(
                              label: _researchSource!.title,
                              onDeleted: _busy
                                  ? null
                                  : () =>
                                      setState(() => _researchSource = null),
                            ),
                          ),
                        ],
                        const SizedBox(height: 16),
                        _buildPromptPills(android),
                        if (_history.isNotEmpty) const SizedBox(height: 20),
                        for (var i = 0; i < _history.length; i++) ...[
                          _ClayMessageCard(
                            isAnswer: _history[i].isAnswer,
                            text: _history[i].isAnswer
                                ? _formattedAnswer(_history[i].text)
                                : _history[i].text,
                            controls: _history[i].isAnswer
                                ? _answerControls(i, _history[i].text)
                                : null,
                          ),
                          if (i + 1 < _history.length)
                            const SizedBox(height: 14),
                        ],
                      ],
                    ),
                  ),
                  if (_busy || _loadingResearch)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: const LinearProgressIndicator(
                          minHeight: 4,
                          color: _AssistantPalette.sendMid,
                          backgroundColor: _AssistantPalette.lavenderBase,
                        ),
                      ),
                    ),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(22, 0, 22, 8),
                      child: Text(
                        _error!,
                        style: GoogleFonts.inter(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                  _buildComposer(android),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          _ClayCircleButton(
            tooltip: 'Back',
            onPressed: () => Navigator.of(context).maybePop(),
            child: const Icon(
              Icons.arrow_back_rounded,
              size: 22,
              color: _AssistantPalette.iconPurple,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                'Ask about\nthis reading...',
                style: GoogleFonts.fredoka(
                  fontSize: 27,
                  fontWeight: FontWeight.w700,
                  height: 1.05,
                  letterSpacing: -0.3,
                  color: _AssistantPalette.inkDark,
                  shadows: [
                    Shadow(
                      color: const Color(0xFF7B64A8).withValues(alpha: 0.34),
                      offset: const Offset(0, 3),
                      blurRadius: 6,
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          _ClayCircleButton(
            tooltip: 'Add research link',
            onPressed: _loadingResearch || _busy ? null : _addResearchSource,
            child: Transform.rotate(
              angle: -math.pi / 4,
              child: const Icon(
                Icons.link_rounded,
                size: 22,
                color: _AssistantPalette.iconPurple,
              ),
            ),
          ),
          const SizedBox(width: 10),
          _ClayCircleButton(
            tooltip: 'Search the web',
            onPressed: _search,
            child: const _GlobePointerIcon(
              color: _AssistantPalette.iconPurple,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPromptPills(bool android) {
    final quickPrompts = <(String label, String prompt, _PillTone tone)>[
      (
        'Rephrase',
        'Rephrase the available reading in simpler wording while preserving meaning.',
        _PillTone.cream,
      ),
      (
        'Key points',
        'List the main points in the available excerpt.',
        _PillTone.periwinkle,
      ),
      (
        'Explain',
        'Explain the difficult concepts in simple language.',
        _PillTone.coral,
      ),
      (
        'Tutor me',
        'Teach me this material and ask one practice question.',
        _PillTone.mint,
      ),
    ];

    return Wrap(
      spacing: 10,
      runSpacing: 11,
      children: [
        _ClayPromptPill(
          label: 'Summarize',
          tone: _PillTone.cream,
          onTap: _busy ? null : _summarize,
        ),
        if (widget.loadDocumentText != null)
          _ClayPromptPill(
            label: 'Summarize PDF',
            tone: _PillTone.periwinkle,
            onTap: _busy ? null : () => _summarize(wholeDocument: true),
          ),
        _ClayPromptPill(
          label: 'Generate quiz',
          tone: _PillTone.mint,
          onTap: _busy ? null : _quiz,
        ),
        if (android)
          _ClayPromptPill(
            label: 'Create podcast',
            tone: _PillTone.yellow,
            onTap: _busy
                ? null
                : () => Navigator.of(context).push<void>(
                      MaterialPageRoute(
                        builder: (_) => PodcastStudioScreen(
                          title: widget.title,
                          excerpt: _evidence,
                          loadDocument: widget.loadDocumentText,
                        ),
                      ),
                    ),
          ),
        if (widget.listenedExcerpt?.trim().isNotEmpty == true)
          _ClayPromptPill(
            label: 'Recap listened section',
            tone: _PillTone.lavender,
            onTap: _busy ? null : _recap,
          ),
        if (android)
          _ClayPromptPill(
            label: 'Describe image',
            tone: _PillTone.coral,
            onTap: _busy ? null : _describeImage,
          ),
        for (final item in quickPrompts)
          _ClayPromptPill(
            label: item.$1,
            tone: item.$3,
            onTap: _busy ? null : () => _ask(item.$2),
          ),
      ],
    );
  }

  Widget _buildComposer(bool android) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 6, 20, 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Container(
              constraints: const BoxConstraints(minHeight: 50),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0xFFECE6F7),
                    Color(0xFFF5F1FC),
                  ],
                ),
                borderRadius: BorderRadius.circular(28),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.85),
                  width: 1.2,
                ),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF9C8BC6).withValues(alpha: 0.16),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                  BoxShadow(
                    color: Colors.white.withValues(alpha: 0.9),
                    blurRadius: 4,
                    offset: const Offset(0, -1),
                  ),
                ],
              ),
              child: TextField(
                controller: _input,
                maxLines: 4,
                minLines: 1,
                maxLength: 1200,
                style: GoogleFonts.inter(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                  color: _AssistantPalette.inkDark,
                ),
                decoration: InputDecoration(
                  hintText: 'Ask a question',
                  hintStyle: GoogleFonts.inter(
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                    color: _AssistantPalette.hintLavender,
                  ),
                  counterText: '',
                  filled: false,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(vertical: 11),
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                ),
              ),
            ),
          ),
          if (android) ...[
            const SizedBox(width: 10),
            _ClayCircleButton(
              size: 50,
              tooltip: 'Dictate question',
              isHighlighted: _dictating,
              onPressed: _busy || _dictating ? null : _dictate,
              child: Icon(
                Icons.mic_rounded,
                size: 24,
                color: _dictating
                    ? const Color(0xFFD9644A)
                    : _AssistantPalette.iconPurple,
              ),
            ),
          ],
          const SizedBox(width: 10),
          _ClaySendButton(
            onPressed: _busy ? null : () => _ask(_input.text),
          ),
        ],
      ),
    );
  }
}

abstract final class _AssistantPalette {
  static const bgTop = Color(0xFFF6F2FC);
  static const bgMid = Color(0xFFF3EEFA);
  static const bgBottom = Color(0xFFEDE6F8);

  static const inkDark = Color(0xFF2D1F44);
  static const inkMuted = Color(0xFF5D4C77);
  static const iconPurple = Color(0xFF614C96);
  static const hintLavender = Color(0xFF7D7193);

  static const lavenderTop = Color(0xFFF1ECFA);
  static const lavenderBase = Color(0xFFDFD5F2);
  static const lavenderBottom = Color(0xFFCCC0E7);
  static const lavenderShadow = Color(0xFF9E8CC7);

  static const sendTop = Color(0xFF8A82F5);
  static const sendMid = Color(0xFF6A5FE2);
  static const sendBottom = Color(0xFF5247C9);

  static const sparkleCoral = Color(0xFFF49D7B);
  static const sparkleYellow = Color(0xFFFAD060);
}

enum _PillTone { cream, periwinkle, mint, yellow, coral, lavender }

extension on _PillTone {
  List<Color> get gradient => switch (this) {
        _PillTone.cream => const [
            Color(0xFFFFFFFF),
            Color(0xFFFFF9E4),
            Color(0xFFF1E6C5),
          ],
        _PillTone.periwinkle => const [
            Color(0xFFE3E6FF),
            Color(0xFFC7CCFF),
            Color(0xFFAAB0F2),
          ],
        _PillTone.mint => const [
            Color(0xFFC8F3E6),
            Color(0xFF9BE0CC),
            Color(0xFF7AC4AE),
          ],
        _PillTone.yellow => const [
            Color(0xFFFFEB9F),
            Color(0xFFFFD863),
            Color(0xFFEDBC3C),
          ],
        _PillTone.coral => const [
            Color(0xFFFFC7AC),
            Color(0xFFFFA67A),
            Color(0xFFEF8859),
          ],
        _PillTone.lavender => const [
            Color(0xFFF1ECFA),
            Color(0xFFDFD5F2),
            Color(0xFFCBBEE7),
          ],
      };

  Color get shadow => switch (this) {
        _PillTone.cream => const Color(0xFFCFC3A3),
        _PillTone.periwinkle => const Color(0xFF9096D8),
        _PillTone.mint => const Color(0xFF6DB59F),
        _PillTone.yellow => const Color(0xFFD6A836),
        _PillTone.coral => const Color(0xFFD97D57),
        _PillTone.lavender => const Color(0xFF9E8CC7),
      };
}

class _ClayCircleButton extends StatelessWidget {
  final Widget child;
  final VoidCallback? onPressed;
  final String tooltip;
  final double size;
  final bool isHighlighted;

  const _ClayCircleButton({
    required this.child,
    required this.onPressed,
    required this.tooltip,
    this.size = 44,
    this.isHighlighted = false,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final colors = isHighlighted
        ? const [
            Color(0xFFFFD8C8),
            Color(0xFFFFB296),
            Color(0xFFF39370),
          ]
        : const [
            _AssistantPalette.lavenderTop,
            _AssistantPalette.lavenderBase,
            _AssistantPalette.lavenderBottom,
          ];

    return Tooltip(
      message: tooltip,
      child: Opacity(
        opacity: enabled ? 1.0 : 0.55,
        child: GestureDetector(
          onTap: onPressed,
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: colors,
              ),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.72),
                width: 1.1,
              ),
              boxShadow: [
                BoxShadow(
                  color:
                      _AssistantPalette.lavenderShadow.withValues(alpha: 0.36),
                  blurRadius: 10,
                  offset: const Offset(0, 5),
                ),
                BoxShadow(
                  color: Colors.white.withValues(alpha: 0.9),
                  blurRadius: 4,
                  offset: const Offset(-2, -2),
                ),
              ],
            ),
            child: Center(child: child),
          ),
        ),
      ),
    );
  }
}

class _ClaySendButton extends StatelessWidget {
  final VoidCallback? onPressed;

  const _ClaySendButton({required this.onPressed});

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    return Tooltip(
      message: 'Send question',
      child: Opacity(
        opacity: enabled ? 1.0 : 0.6,
        child: GestureDetector(
          onTap: onPressed,
          child: Container(
            width: 50,
            height: 50,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  _AssistantPalette.sendTop,
                  _AssistantPalette.sendMid,
                  _AssistantPalette.sendBottom,
                ],
              ),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.38),
                width: 1.1,
              ),
              boxShadow: [
                BoxShadow(
                  color: _AssistantPalette.sendMid.withValues(alpha: 0.42),
                  blurRadius: 12,
                  offset: const Offset(0, 6),
                ),
                BoxShadow(
                  color: Colors.white.withValues(alpha: 0.45),
                  blurRadius: 4,
                  offset: const Offset(-1, -1),
                ),
              ],
            ),
            child: Center(
              child: Transform.rotate(
                angle: -0.35,
                child: const Icon(
                  Icons.send_rounded,
                  size: 22,
                  color: Color(0xFFF6F4FF),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ClayPromptPill extends StatelessWidget {
  final String label;
  final _PillTone tone;
  final VoidCallback? onTap;

  const _ClayPromptPill({
    required this.label,
    required this.tone,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return Opacity(
      opacity: enabled ? 1.0 : 0.6,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: tone.gradient,
            ),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.65),
              width: 1.0,
            ),
            boxShadow: [
              BoxShadow(
                color: tone.shadow.withValues(alpha: 0.45),
                blurRadius: 9,
                offset: const Offset(0, 5),
              ),
              BoxShadow(
                color: Colors.white.withValues(alpha: 0.85),
                blurRadius: 3,
                offset: const Offset(0, -1),
              ),
            ],
          ),
          child: Text(
            label,
            style: GoogleFonts.inter(
              fontSize: 14.5,
              fontWeight: FontWeight.w500,
              color: _AssistantPalette.inkDark,
              height: 1.15,
            ),
          ),
        ),
      ),
    );
  }
}

class _ClayResearchChip extends StatelessWidget {
  final String label;
  final VoidCallback? onDeleted;

  const _ClayResearchChip({
    required this.label,
    required this.onDeleted,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 7, 8, 7),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            _AssistantPalette.lavenderTop,
            _AssistantPalette.lavenderBase,
          ],
        ),
        border: Border.all(color: Colors.white.withValues(alpha: 0.7)),
        boxShadow: [
          BoxShadow(
            color: _AssistantPalette.lavenderShadow.withValues(alpha: 0.28),
            blurRadius: 6,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.link_rounded,
            size: 16,
            color: _AssistantPalette.iconPurple,
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.inter(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: _AssistantPalette.inkDark,
              ),
            ),
          ),
          const SizedBox(width: 4),
          GestureDetector(
            onTap: onDeleted,
            child: const Padding(
              padding: EdgeInsets.all(2),
              child: Icon(
                Icons.close_rounded,
                size: 16,
                color: _AssistantPalette.inkMuted,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ClayMessageCard extends StatelessWidget {
  final bool isAnswer;
  final String text;
  final Widget? controls;

  const _ClayMessageCard({
    required this.isAnswer,
    required this.text,
    this.controls,
  });

  @override
  Widget build(BuildContext context) {
    final gradient = isAnswer
        ? const [
            Color(0xFFFFFFFF),
            Color(0xFFFFF9E6),
            Color(0xFFF6EDD0),
          ]
        : const [
            Color(0xFFEFEAF9),
            Color(0xFFDFD5F2),
            Color(0xFFD2C5EB),
          ];

    final shadowColor = isAnswer
        ? const Color(0xFFCBBFA0).withValues(alpha: 0.34)
        : _AssistantPalette.lavenderShadow.withValues(alpha: 0.32);

    final bodyStyle = GoogleFonts.inter(
      fontSize: 14.5,
      fontWeight: FontWeight.w500,
      color: _AssistantPalette.inkDark,
      height: 1.42,
    );

    return Container(
      padding: EdgeInsets.fromLTRB(18, isAnswer ? 14 : 13, 18, 15),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: gradient,
        ),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.78),
          width: 1.1,
        ),
        boxShadow: [
          BoxShadow(
            color: shadowColor,
            blurRadius: 12,
            offset: const Offset(0, 6),
          ),
          BoxShadow(
            color: Colors.white.withValues(alpha: 0.85),
            blurRadius: 3,
            offset: const Offset(0, -1),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            isAnswer ? 'Assistant' : 'You',
            style: GoogleFonts.inter(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: _AssistantPalette.inkDark,
            ),
          ),
          const SizedBox(height: 6),
          if (isAnswer)
            MarkdownBody(
              data: text,
              selectable: true,
              styleSheet:
                  MarkdownStyleSheet.fromTheme(Theme.of(context)).copyWith(
                p: bodyStyle,
                strong: bodyStyle.copyWith(fontWeight: FontWeight.w700),
                listBullet: bodyStyle,
                h1: bodyStyle.copyWith(
                    fontSize: 17, fontWeight: FontWeight.w800),
                h2: bodyStyle.copyWith(
                    fontSize: 16, fontWeight: FontWeight.w700),
                h3: bodyStyle.copyWith(
                    fontSize: 15, fontWeight: FontWeight.w700),
              ),
              imageBuilder: (_, __, alt) => Text(alt ?? ''),
            )
          else
            SelectableText(text, style: bodyStyle),
          if (controls != null) ...[
            const SizedBox(height: 10),
            controls!,
          ],
        ],
      ),
    );
  }
}

class _ClaySpeedSelector extends StatelessWidget {
  final double selectedRate;
  final bool enabled;
  final ValueChanged<double> onChanged;

  const _ClaySpeedSelector({
    required this.selectedRate,
    required this.enabled,
    required this.onChanged,
  });

  static const _options = <(double rate, String label)>[
    (1.0, '1x'),
    (1.5, '1.5x'),
    (2.0, '2x'),
  ];

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: enabled ? 1.0 : 0.6,
      child: Container(
        height: 38,
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color(0xFFFFFFFF),
              Color(0xFFFAF3DE),
              Color(0xFFEEE2C1),
            ],
          ),
          border: Border.all(
            color: const Color(0xFFD0C3A3).withValues(alpha: 0.75),
            width: 1.0,
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFFCBBFA0).withValues(alpha: 0.42),
              blurRadius: 8,
              offset: const Offset(0, 4),
            ),
            BoxShadow(
              color: Colors.white.withValues(alpha: 0.85),
              blurRadius: 2,
              offset: const Offset(0, -1),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < _options.length; i++) ...[
              if (i > 0 &&
                  selectedRate != _options[i - 1].$1 &&
                  selectedRate != _options[i].$1)
                Container(
                  width: 1,
                  height: 18,
                  color: const Color(0xFFD6C9AA),
                ),
              _buildSegment(_options[i].$1, _options[i].$2),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildSegment(double rate, String label) {
    final selected = selectedRate == rate;
    return GestureDetector(
      onTap: enabled ? () => onChanged(rate) : null,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        constraints: const BoxConstraints(minWidth: 52),
        height: 32,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: selected
            ? BoxDecoration(
                borderRadius: BorderRadius.circular(999),
                gradient: const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    _AssistantPalette.sendTop,
                    _AssistantPalette.sendMid,
                    _AssistantPalette.sendBottom,
                  ],
                ),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.35),
                  width: 0.8,
                ),
                boxShadow: [
                  BoxShadow(
                    color: _AssistantPalette.sendMid.withValues(alpha: 0.35),
                    blurRadius: 6,
                    offset: const Offset(0, 3),
                  ),
                ],
              )
            : null,
        child: Center(
          child: Text(
            label,
            style: GoogleFonts.inter(
              fontSize: 13.5,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              color: selected ? Colors.white : _AssistantPalette.inkDark,
            ),
          ),
        ),
      ),
    );
  }
}

class _ClaySparkle extends StatelessWidget {
  final double size;
  final Color color;

  const _ClaySparkle({
    required this.size,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _ClaySparklePainter(color: color),
      ),
    );
  }
}

class _ClaySparklePainter extends CustomPainter {
  final Color color;
  const _ClaySparklePainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final cx = w / 2;
    final cy = h / 2;

    final path = Path()
      ..moveTo(cx, 0)
      ..quadraticBezierTo(cx, cy, w, cy)
      ..quadraticBezierTo(cx, cy, cx, h)
      ..quadraticBezierTo(cx, cy, 0, cy)
      ..quadraticBezierTo(cx, cy, cx, 0)
      ..close();

    final shadowPaint = Paint()
      ..color = Colors.black.withValues(alpha: 0.14)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.8);
    canvas.save();
    canvas.translate(0, 1.4);
    canvas.drawPath(path, shadowPaint);
    canvas.restore();

    final fillPaint = Paint()
      ..shader = RadialGradient(
        center: const Alignment(-0.25, -0.25),
        colors: [
          Color.lerp(color, Colors.white, 0.45)!,
          color,
          Color.lerp(color, Colors.black, 0.12)!,
        ],
      ).createShader(Rect.fromLTWH(0, 0, w, h));

    canvas.drawPath(path, fillPaint);
  }

  @override
  bool shouldRepaint(covariant _ClaySparklePainter oldDelegate) =>
      oldDelegate.color != color;
}

class _GlobePointerIcon extends StatelessWidget {
  final Color color;
  const _GlobePointerIcon({required this.color});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 22,
      height: 22,
      child: CustomPaint(
        painter: _GlobePointerPainter(color: color),
      ),
    );
  }
}

class _GlobePointerPainter extends CustomPainter {
  final Color color;
  const _GlobePointerPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.85
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final r = size.width * 0.43;
    final center = Offset(size.width * 0.46, size.height * 0.46);

    canvas.drawArc(
      Rect.fromCircle(center: center, radius: r),
      0.55,
      math.pi * 1.78,
      false,
      stroke,
    );
    canvas.drawLine(
      Offset(center.dx - r * 0.92, center.dy - r * 0.3),
      Offset(center.dx + r * 0.92, center.dy - r * 0.3),
      stroke,
    );
    canvas.drawLine(
      Offset(center.dx - r * 0.92, center.dy + r * 0.32),
      Offset(center.dx + r * 0.18, center.dy + r * 0.32),
      stroke,
    );
    canvas.drawArc(
      Rect.fromCenter(center: center, width: r * 0.92, height: r * 2),
      0.7,
      math.pi * 1.65,
      false,
      stroke,
    );

    final arrowPath = Path()
      ..moveTo(size.width * 0.56, size.height * 0.55)
      ..lineTo(size.width * 0.95, size.height * 0.72)
      ..lineTo(size.width * 0.76, size.height * 0.78)
      ..lineTo(size.width * 0.69, size.height * 0.96)
      ..close();

    canvas.drawPath(
      arrowPath,
      Paint()
        ..color = color
        ..style = PaintingStyle.fill,
    );
  }

  @override
  bool shouldRepaint(covariant _GlobePointerPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _StudyQuiz extends StatefulWidget {
  final List<StudyQuestion> questions;
  const _StudyQuiz({required this.questions});

  @override
  State<_StudyQuiz> createState() => _StudyQuizState();
}

class _StudyQuizState extends State<_StudyQuiz> {
  int _index = 0;
  int? _selected;
  int _correct = 0;

  @override
  Widget build(BuildContext context) {
    final total = widget.questions.length;
    final finished = _index == total;
    if (finished) {
      return Scaffold(
        backgroundColor: _AssistantPalette.bgTop,
        appBar: AppBar(title: const Text('Study quiz')),
        body: Center(
            child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('$_correct of $total correct',
                style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 12),
            FilledButton(
                onPressed: () => setState(() {
                      _index = 0;
                      _correct = 0;
                      _selected = null;
                    }),
                child: const Text('Try again')),
          ],
        )),
      );
    }
    final item = widget.questions[_index];
    final selected = _selected;
    return Scaffold(
      backgroundColor: _AssistantPalette.bgTop,
      appBar: AppBar(title: Text('Question ${_index + 1} of $total')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(item.question, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          for (var i = 0; i < item.choices.length; i++)
            ListTile(
              title: Text(item.choices[i]),
              selected: selected == i,
              trailing: selected == null
                  ? null
                  : i == item.correctIndex
                      ? const Icon(Icons.check_circle_outline)
                      : selected == i
                          ? const Icon(Icons.cancel_outlined)
                          : null,
              onTap: selected != null
                  ? null
                  : () => setState(() {
                        _selected = i;
                        if (i == item.correctIndex) _correct++;
                      }),
            ),
          if (selected != null) ...[
            const Divider(),
            Text(
                selected == item.correctIndex
                    ? 'Correct'
                    : 'Correct answer: ${item.choices[item.correctIndex]}',
                style: Theme.of(context).textTheme.titleMedium),
            Text(item.explanation),
            const SizedBox(height: 12),
            FilledButton(
                onPressed: () => setState(() {
                      _index++;
                      _selected = null;
                    }),
                child: Text(
                    _index + 1 == total ? 'See results' : 'Next question')),
          ],
        ],
      ),
    );
  }
}
