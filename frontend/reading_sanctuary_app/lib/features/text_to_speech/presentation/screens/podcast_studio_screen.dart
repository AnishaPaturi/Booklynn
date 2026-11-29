import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/services/reading_assistant_client.dart';
import '../providers/tts_provider.dart';

class PodcastStudioScreen extends ConsumerStatefulWidget {
  const PodcastStudioScreen(
      {super.key, this.title, this.excerpt, this.loadDocument});

  final String? title;
  final String? excerpt;
  final Future<({String text, bool truncated})> Function()? loadDocument;

  @override
  ConsumerState<PodcastStudioScreen> createState() =>
      _PodcastStudioScreenState();
}

class _PodcastStudioScreenState extends ConsumerState<PodcastStudioScreen> {
  final _client = ReadingAssistantClient();
  final _topic = TextEditingController();
  final _question = TextEditingController();
  late final _speech = ref.read(ttsServiceProvider);
  String _format = 'Conversation';
  String _depth = 'Overview';
  String? _episode;
  String? _answer;
  String? _error;
  bool _busy = false;
  bool _playing = false;
  bool _stopping = false;
  int _playback = 0;
  int _position = 0;
  bool _partial = false;

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } catch (_) {
      if (mounted)
        setState(() => _error =
            'Could not complete the podcast request. Check the local AI service or device voice and try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _generate() => _run(() async {
        final topic = _topic.text.trim();
        if (widget.title == null && topic.isEmpty) {
          setState(() => _error = 'Enter a topic to generate an episode.');
          return;
        }
        final document = await widget.loadDocument?.call();
        final title = widget.title ?? topic;
        final source =
            document?.text ?? widget.excerpt ?? 'Topic prompt: $topic';
        if (!mounted) return;
        if (source.trim().isEmpty) {
          setState(() => _error = 'No readable text is available.');
          return;
        }
        final evidence = source.length > 14000
            ? await _client.summarize(
                title: title,
                text: source,
                truncated: document?.truncated ?? false)
            : source;
        final script = await _client.answer(
          title: title,
          excerpt: evidence,
          history: const [],
          question: 'Write only a spoken podcast script in $_format format. '
              '${_depth == 'Overview' ? 'Use about 150 words and explain the essentials.' : 'Use about 280 words and explain mechanisms, examples and caveats.'} '
              'For conversation or debate use two named speakers on alternating lines. '
              'For lecture use one narrator. '
              '${widget.title == null ? 'Use general knowledge to develop the supplied topic without inventing citations.' : 'Ground the discussion in the supplied reading.'}',
        );
        if (mounted)
          setState(() {
            _episode = script;
            _answer = null;
            _position = 0;
            _partial = document?.truncated ?? false;
          });
      });

  Future<void> _listen() async {
    final episode = _episode;
    if (episode == null || _playing) return;
    final sections = episode
        .split(RegExp(r'\n+'))
        .where((line) => line.trim().isNotEmpty)
        .toList();
    final playback = ++_playback;
    setState(() => _playing = true);
    try {
      final narration = ref.read(ttsProvider.notifier);
      await narration.pause();
      while (mounted && playback == _playback && _position < sections.length) {
        final finished = await _speech.speakEpisodeLine(sections[_position]);
        if (!mounted || playback != _playback || !finished) return;
        setState(() => _position++);
      }
      if (mounted && playback == _playback) setState(() => _position = 0);
    } catch (_) {
      if (mounted && playback == _playback) {
        await _speech.stop();
        if (mounted)
          setState(() => _error = 'The device could not speak this episode.');
      }
    } finally {
      if (mounted && playback == _playback) setState(() => _playing = false);
    }
  }

  Future<void> _pause() async {
    if (!_playing) return;
    _playback++;
    setState(() => _stopping = true);
    try {
      await _speech.stop();
    } finally {
      if (mounted)
        setState(() {
          _playing = false;
          _stopping = false;
        });
    }
  }

  Future<void> _ask() => _run(() async {
        final question = _question.text.trim();
        if (question.isEmpty) return;
        await _pause();
        final result = await _client.answer(
          title: widget.title ?? _topic.text,
          excerpt: _episode!,
          history: const [],
          question: question,
        );
        if (mounted) setState(() => _answer = result);
      });

  @override
  void dispose() {
    if (_playing) {
      _playing = false;
      _speech.stop();
    }
    _client.close();
    _topic.dispose();
    _question.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Podcast studio')),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          if (widget.title case final title?)
            Text(title)
          else
            TextField(
                controller: _topic,
                enabled: !_busy && !_playing,
                decoration: const InputDecoration(labelText: 'Episode topic')),
          DropdownButtonFormField<String>(
            initialValue: _format,
            decoration: const InputDecoration(labelText: 'Format'),
            items: [
              for (final name in ['Conversation', 'Debate', 'Lecture'])
                DropdownMenuItem(value: name, child: Text(name))
            ],
            onChanged: _busy || _playing
                ? null
                : (value) => setState(() => _format = value!),
          ),
          DropdownButtonFormField<String>(
            initialValue: _depth,
            decoration: const InputDecoration(labelText: 'Depth'),
            items: [
              for (final name in ['Overview', 'Deeper discussion'])
                DropdownMenuItem(value: name, child: Text(name))
            ],
            onChanged: _busy || _playing
                ? null
                : (value) => setState(() => _depth = value!),
          ),
          FilledButton(
              onPressed: _busy || _playing ? null : _generate,
              child: const Text('Generate episode')),
          if (_busy) const LinearProgressIndicator(),
          if (_error case final error?) Text(error),
          if (_episode case final episode?) ...[
            if (_partial)
              const Text(
                  'Based on the readable portion available for this document.'),
            OutlinedButton.icon(
              onPressed:
                  _busy || _stopping ? null : (_playing ? _pause : _listen),
              icon: Icon(_playing ? Icons.pause : Icons.play_arrow),
              label: Text(
                  _playing ? 'Pause' : (_position == 0 ? 'Listen' : 'Resume')),
            ),
            SelectableText(episode),
            TextField(
                controller: _question,
                enabled: !_busy,
                decoration: const InputDecoration(
                    labelText: 'Question about this episode')),
            FilledButton(
                onPressed: _busy || _stopping ? null : _ask,
                child: const Text('Pause and ask')),
            if (_answer case final answer?) SelectableText(answer),
          ],
        ]),
      );
}
