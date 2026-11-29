import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/services/reading_assistant_client.dart';
import '../../data/services/narration_import_service.dart';
import '../providers/tts_provider.dart';
import 'podcast_studio_screen.dart';

class ReadingAssistantScreen extends ConsumerStatefulWidget {
  final String title;
  final String location;
  final String excerpt;
  final Future<({String text, bool truncated})> Function()? loadDocumentText;

  const ReadingAssistantScreen({
    super.key,
    required this.title,
    required this.location,
    required this.excerpt,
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
              : 'Could not connect to Ollama. Start the local model and try again.';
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
            : 'Could not generate a summary. Check the local model and try again.');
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
            : 'Could not generate a quiz. Check the local model and try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _readAnswer(String answer) async {
    try {
      await ref.read(ttsProvider.notifier).speakAssistantAnswer(answer);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not read the answer aloud.');
    }
  }

  @override
  void dispose() {
    _client.close();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final android = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Ask about this reading'),
        actions: [
          IconButton(
            tooltip: 'Add research link',
            onPressed: _loadingResearch || _busy ? null : _addResearchSource,
            icon: const Icon(Icons.add_link),
          ),
          IconButton(
              tooltip: 'Search the web',
              onPressed: _search,
              icon: const Icon(Icons.travel_explore)),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(widget.title,
                  style: Theme.of(context).textTheme.titleMedium),
              Text('Context available: ${widget.location}'),
              if (_researchSource != null)
                InputChip(
                  label: Text(_researchSource!.title,
                      overflow: TextOverflow.ellipsis),
                  onDeleted: _busy
                      ? null
                      : () => setState(() => _researchSource = null),
                ),
              Wrap(
                spacing: 8,
                children: [
                  ActionChip(
                      label: const Text('Summarize'),
                      onPressed: _busy ? null : _summarize),
                  if (widget.loadDocumentText != null)
                    ActionChip(
                        label: const Text('Summarize PDF'),
                        onPressed: _busy
                            ? null
                            : () => _summarize(wholeDocument: true)),
                  ActionChip(
                      label: const Text('Generate quiz'),
                      onPressed: _busy ? null : _quiz),
                  if (android)
                    ActionChip(
                      label: const Text('Create podcast'),
                      onPressed: _busy
                          ? null
                          : () => Navigator.of(context).push<void>(
                                MaterialPageRoute(
                                    builder: (_) => PodcastStudioScreen(
                                          title: widget.title,
                                          excerpt: _evidence,
                                          loadDocument: widget.loadDocumentText,
                                        )),
                              ),
                    ),
                  for (final prompt in const {
                    'Key points':
                        'List the main points in the available excerpt.',
                    'Explain':
                        'Explain the difficult concepts in simple language.',
                    'Tutor me':
                        'Teach me this material and ask one practice question.',
                  }.entries)
                    ActionChip(
                        label: Text(prompt.key),
                        onPressed: _busy ? null : () => _ask(prompt.value)),
                ],
              ),
              Expanded(
                child: ListView.builder(
                  controller: _scroll,
                  itemCount: _history.length,
                  itemBuilder: (context, index) {
                    final item = _history[index];
                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(item.isAnswer ? 'Assistant' : 'You',
                                style: Theme.of(context).textTheme.labelLarge),
                            const SizedBox(height: 6),
                            SelectableText(item.text),
                            if (item.isAnswer)
                              Align(
                                alignment: AlignmentDirectional.centerEnd,
                                child: IconButton(
                                  tooltip: 'Read answer aloud',
                                  onPressed: () => _readAnswer(item.text),
                                  icon: const Icon(Icons.volume_up_outlined),
                                ),
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              if (_busy || _loadingResearch) const LinearProgressIndicator(),
              if (_error != null)
                Text(_error!,
                    style:
                        TextStyle(color: Theme.of(context).colorScheme.error)),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                      child: TextField(
                    controller: _input,
                    maxLines: 4,
                    minLines: 1,
                    maxLength: 1200,
                    decoration: const InputDecoration(
                        labelText: 'Ask a question', counterText: ''),
                  )),
                  if (android)
                    IconButton(
                      tooltip: 'Dictate question',
                      icon: const Icon(Icons.mic_none),
                      onPressed: _busy || _dictating ? null : _dictate,
                    ),
                  IconButton(
                    tooltip: 'Send question',
                    icon: const Icon(Icons.send),
                    onPressed: _busy ? null : () => _ask(_input.text),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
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
        appBar: AppBar(title: const Text('Study quiz')),
        body: Center(
            child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('$_correct of $total correct',
                style: Theme.of(context).textTheme.headlineSmall),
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
