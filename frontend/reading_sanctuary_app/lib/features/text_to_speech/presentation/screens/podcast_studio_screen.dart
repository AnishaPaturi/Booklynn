import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../data/services/reading_assistant_client.dart';
import '../providers/tts_provider.dart';
import '../widgets/tts_clay_widgets.dart';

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
      if (mounted) {
        setState(() => _error =
            'Could not complete the podcast request. Check the local AI service or device voice and try again.');
      }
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
        if (mounted) {
          setState(() {
            _episode = script;
            _answer = null;
            _position = 0;
            _partial = document?.truncated ?? false;
          });
        }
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
        if (mounted) {
          setState(() => _error = 'The device could not speak this episode.');
        }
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
      if (mounted) {
        setState(() {
          _playing = false;
          _stopping = false;
        });
      }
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
  Widget build(BuildContext context) {
    final locked = _busy || _playing;
    return TtsClayScaffold(
      title: 'Podcast studio',
      onBack: () => Navigator.maybePop(context),
      busy: _busy,
      body: ListView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(18, 6, 18, 28),
        children: [
          if (widget.title case final title?)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              decoration: clayPorcelainDecoration(borderRadius: 18),
              child: Text(
                title,
                style: GoogleFonts.inter(
                  fontSize: 16.5,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF241B3B),
                ),
              ),
            )
          else
            _ClayTextFieldCard(
              controller: _topic,
              enabled: !locked,
              hintText: 'Episode topic',
            ),
          const SizedBox(height: 12),
          _ClayDropdownFieldCard(
            label: 'Format',
            value: _format,
            items: const ['Conversation', 'Debate', 'Lecture'],
            warmTint: true,
            onChanged: locked
                ? null
                : (value) {
                    if (value != null) setState(() => _format = value);
                  },
          ),
          const SizedBox(height: 12),
          _ClayDropdownFieldCard(
            label: 'Depth',
            value: _depth,
            items: const ['Overview', 'Deeper discussion'],
            onChanged: locked
                ? null
                : (value) {
                    if (value != null) setState(() => _depth = value);
                  },
          ),
          const SizedBox(height: 22),
          _ClayWidePrimaryButton(
            label: 'Generate episode',
            onPressed: locked ? null : _generate,
          ),
          if (_error case final error?) ...[
            const SizedBox(height: 16),
            ClayTintedPill(text: error),
          ],
          if (_episode case final episode?) ...[
            const SizedBox(height: 20),
            if (_partial) ...[
              const ClayTintedPill(
                text:
                    'Based on the readable portion available for this document.',
              ),
              const SizedBox(height: 12),
            ],
            Align(
              alignment: Alignment.centerLeft,
              child: _ClayListenButton(
                playing: _playing,
                hasProgress: _position > 0,
                onPressed:
                    _busy || _stopping ? null : (_playing ? _pause : _listen),
              ),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(18),
              decoration: clayPorcelainDecoration(borderRadius: 20),
              child: SelectableText(
                episode,
                style: GoogleFonts.inter(
                  fontSize: 15,
                  color: const Color(0xFF241B3B),
                  height: 1.45,
                ),
              ),
            ),
            const SizedBox(height: 16),
            _ClayTextFieldCard(
              controller: _question,
              enabled: !_busy,
              hintText: 'Question about this episode',
            ),
            const SizedBox(height: 12),
            _ClayWidePrimaryButton(
              label: 'Pause and ask',
              onPressed: _busy || _stopping ? null : _ask,
            ),
            if (_answer case final answer?) ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(18),
                decoration: clayPorcelainDecoration(borderRadius: 20),
                child: SelectableText(
                  answer,
                  style: GoogleFonts.inter(
                    fontSize: 15,
                    color: const Color(0xFF241B3B),
                    height: 1.45,
                  ),
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _ClayTextFieldCard extends StatelessWidget {
  const _ClayTextFieldCard({
    required this.controller,
    required this.enabled,
    required this.hintText,
  });

  final TextEditingController controller;
  final bool enabled;
  final String hintText;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: clayPorcelainDecoration(borderRadius: 18),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
      child: TextField(
        controller: controller,
        enabled: enabled,
        style: GoogleFonts.inter(
          fontSize: 17.5,
          fontWeight: FontWeight.w500,
          color: const Color(0xFF241B3B),
        ),
        decoration: InputDecoration(
          hintText: hintText,
          hintStyle: GoogleFonts.inter(
            fontSize: 17.5,
            fontWeight: FontWeight.w400,
            color: const Color(0xFF362D50),
          ),
          filled: false,
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          disabledBorder: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(vertical: 12),
        ),
      ),
    );
  }
}

class _ClayDropdownFieldCard extends StatelessWidget {
  const _ClayDropdownFieldCard({
    required this.label,
    required this.value,
    required this.items,
    required this.onChanged,
    this.warmTint = false,
  });

  final String label;
  final String value;
  final List<String> items;
  final ValueChanged<String?>? onChanged;
  final bool warmTint;

  @override
  Widget build(BuildContext context) {
    final gradientColors = warmTint
        ? const [Color(0xFFFFFCFA), Color(0xFFFDF3EE), Color(0xFFF5E3DB)]
        : const [Color(0xFFFFFFFF), Color(0xFFFAF6FC), Color(0xFFF1E9F7)];

    return Container(
      decoration: clayPorcelainDecoration(
        borderRadius: 18,
        gradientColors: gradientColors,
      ),
      padding: const EdgeInsets.fromLTRB(20, 10, 16, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: GoogleFonts.inter(
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
              color: const Color(0xFF6B637E),
            ),
          ),
          const SizedBox(height: 2),
          DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: value,
              isExpanded: true,
              isDense: true,
              dropdownColor: const Color(0xFFFAF8FF),
              borderRadius: BorderRadius.circular(18),
              icon: const Icon(
                Icons.keyboard_arrow_down_rounded,
                size: 26,
                color: Color(0xFF6D637E),
              ),
              style: GoogleFonts.inter(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: const Color(0xFF4F4668),
              ),
              items: [
                for (final name in items)
                  DropdownMenuItem(value: name, child: Text(name)),
              ],
              onChanged: onChanged,
            ),
          ),
        ],
      ),
    );
  }
}

class _ClayWidePrimaryButton extends StatelessWidget {
  const _ClayWidePrimaryButton({
    required this.label,
    required this.onPressed,
  });

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final gradientColors = enabled
        ? const [Color(0xFF8C7EF0), Color(0xFF6C59DF), Color(0xFF5442C6)]
        : const [Color(0xFFD6CFF0), Color(0xFFC5BCE5), Color(0xFFB5ABD8)];

    return Container(
      height: 54,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: gradientColors,
        ),
        border: Border.all(
          color: Colors.white.withValues(alpha: enabled ? 0.35 : 0.55),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF5E4BCE)
                .withValues(alpha: enabled ? 0.38 : 0.2),
            blurRadius: 16,
            offset: const Offset(0, 7),
          ),
          BoxShadow(
            color: Colors.white.withValues(alpha: 0.45),
            blurRadius: 3,
            offset: const Offset(0, -1),
          ),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: onPressed,
          child: Center(
            child: Text(
              label,
              style: GoogleFonts.inter(
                fontSize: 17,
                fontWeight: FontWeight.w600,
                color: enabled ? Colors.white : const Color(0xFF6D6585),
                letterSpacing: -0.15,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ClayListenButton extends StatelessWidget {
  const _ClayListenButton({
    required this.playing,
    required this.hasProgress,
    required this.onPressed,
  });

  final bool playing;
  final bool hasProgress;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final label = playing ? 'Pause' : (hasProgress ? 'Resume' : 'Listen');
    return DecoratedBox(
      decoration: clayPorcelainDecoration(borderRadius: 20),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onPressed,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                  size: 20,
                  color: const Color(0xFF241B3B),
                ),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: GoogleFonts.inter(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF241B3B),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
