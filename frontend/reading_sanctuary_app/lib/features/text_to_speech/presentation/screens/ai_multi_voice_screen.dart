import 'dart:convert';
import 'package:crypto/crypto.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:just_audio/just_audio.dart';
import '../../../../core/account_preferences.dart';
import '../../../narration/data/narration_audio_store.dart';

import '../../../../core/network/network_providers.dart';
import '../../../../core/widgets/clay_components.dart';
import '../../../../shared/models/book.dart';
import '../../../../shared/services/providers.dart';
import '../../../reader/application/canonical_sync_service.dart';
import '../providers/tts_provider.dart';

class MultiVoiceSegment {
  final int index;
  final String speaker;
  final bool isDialogue;
  final bool isInternalMonologue;
  final String emotion;
  final String text;
  String voiceId;
  List<Map<String, dynamic>> wordTimings;
  String? localAudioPath;

  MultiVoiceSegment({
    required this.index,
    required this.speaker,
    required this.isDialogue,
    required this.isInternalMonologue,
    required this.emotion,
    required this.text,
    this.voiceId = '21m00Tcm4TlvDq8ikWAM',
    this.wordTimings = const [],
    this.localAudioPath,
  });
}

class AiMultiVoiceScreen extends ConsumerStatefulWidget {
  final String bookId;
  final String bookTitle;
  final String author;

  const AiMultiVoiceScreen({
    super.key,
    required this.bookId,
    required this.bookTitle,
    required this.author,
  });

  @override
  ConsumerState<AiMultiVoiceScreen> createState() => _AiMultiVoiceScreenState();
}

class _AiMultiVoiceScreenState extends ConsumerState<AiMultiVoiceScreen> {
  final AudioPlayer _player = AudioPlayer();
  bool _loading = false;
  bool _analyzing = false;
  bool _synthesizing = false;
  bool _consentGranted = false;
  String _narrationStyle = 'Expressive';
  double _speed = 1.0;
  int _chapterIndex = 1;
  String _chapterText = '';
  List<Map<String, dynamic>> _voices = const [];
  final Map<String, String> _castVoices = {'Narrator': '21m00Tcm4TlvDq8ikWAM'};
  List<MultiVoiceSegment> _segments = [];
  int _activeSegmentIdx = 0;
  int _activeWordIdx = -1;
  bool _followAudio = true;

  @override
  void initState() {
    super.initState();
    _initStudio();
    _player.positionStream.listen(_onAudioPosition);
  }

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  void _onAudioPosition(Duration pos) {
    if (!mounted || _segments.isEmpty) return;
    final seg = _segments[_activeSegmentIdx];
    final ms = pos.inMilliseconds;
    var found = -1;
    for (var i = 0; i < seg.wordTimings.length; i++) {
      final st = (seg.wordTimings[i]['startMs'] as num?)?.toInt() ?? 0;
      final en = (seg.wordTimings[i]['endMs'] as num?)?.toInt() ?? st + 200;
      if (ms >= st && ms <= en) {
        found = i;
        break;
      }
    }
    if (found != _activeWordIdx) {
      setState(() => _activeWordIdx = found);
    }
  }

  Future<void> _initStudio() async {
    setState(() => _loading = true);
    try {
      final client = ref.read(apiClientProvider);
      final vRes = await client.get('/ai-gateway/elevenlabs/voices');
      if (vRes is Map<String, dynamic> && vRes['voices'] is List) {
        _voices =
            (vRes['voices'] as List).whereType<Map<String, dynamic>>().toList();
      }
      final books = ref.read(booksProvider).valueOrNull ?? const [];
      final match = books.where((b) => b.id == widget.bookId).firstOrNull;
      final docFile = match?.files.where((f) => !f.format.isAudio).firstOrNull;
      if (docFile != null) {
        final doc = await ref.read(ttsRepositoryProvider).extractText(
              bookId: widget.bookId,
              fileId: docFile.id,
              chapter: _chapterIndex,
            );
        _chapterText = doc.chunks.map((c) => c.text).join('\n\n');
      }
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _analyzeDialogue() async {
    if (!_consentGranted) {
      final approved = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('AI Character & Dialogue Analysis'),
          content: const Text(
            'Allow Booklynn to send the current chapter excerpt to Gemini on the backend to detect speakers and emotions?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Allow'),
            ),
          ],
        ),
      );
      if (approved != true || !mounted) return;
      _consentGranted = true;
    }

    if (_chapterText.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No chapter text available to analyze.')),
      );
      return;
    }

    setState(() => _analyzing = true);
    try {
      final res = await ref
          .read(apiClientProvider)
          .post('/ai-gateway/multivoice/analyze-chapter', body: {
        'bookId': widget.bookId,
        'bookTitle': widget.bookTitle,
        'chapterText': _chapterText,
        'consentGranted': true,
      });
      if (res is Map<String, dynamic> && res['analysisJson'] != null) {
        final parsed =
            jsonDecode(res['analysisJson'].toString()) as Map<String, dynamic>;
        final segs = (parsed['segments'] as List?) ?? const [];
        final parsedList = <MultiVoiceSegment>[];
        for (var i = 0; i < segs.length; i++) {
          final s = segs[i];
          if (s is! Map) continue;
          final speaker = s['speaker']?.toString() ?? 'Narrator';
          if (!_castVoices.containsKey(speaker) && _voices.isNotEmpty) {
            final assigned = _voices[_castVoices.length % _voices.length]
                        ['voiceId']
                    ?.toString() ??
                '21m00Tcm4TlvDq8ikWAM';
            _castVoices[speaker] = assigned;
          }
          parsedList.add(MultiVoiceSegment(
            index: i,
            speaker: speaker,
            isDialogue: s['isDialogue'] == true,
            isInternalMonologue: s['isInternalMonologue'] == true,
            emotion: s['emotion']?.toString() ?? 'NEUTRAL',
            text: s['text']?.toString() ?? '',
            voiceId: _castVoices[speaker] ?? '21m00Tcm4TlvDq8ikWAM',
          ));
        }
        if (mounted) {
          setState(() => _segments = parsedList);
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Dialogue analysis failed: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _analyzing = false);
    }
  }

  Future<void> _synthesizeAndPlaySegment(int index) async {
    if (index < 0 || index >= _segments.length) return;
    final seg = _segments[index];

    final client = ref.read(apiClientProvider);
    final token = client.tokenProvider();
    final chapter = _chapterIndex;
    final voice = _castVoices[seg.speaker] ?? seg.voiceId;
    bool current() =>
        mounted &&
        client.tokenProvider() == token &&
        chapter == _chapterIndex &&
        index < _segments.length &&
        identical(_segments[index], seg) &&
        voice == (_castVoices[seg.speaker] ?? seg.voiceId);
    final owner = (await AccountPreferences.getInstance()).accountId;
    if (owner == null || !current()) return;
    final store = NarrationAudioStore(accountId: owner);
    final document = 'preview_${sha256.convert(utf8.encode(widget.bookId))}';
    final key = sha256
        .convert(utf8.encode(jsonEncode(
            [chapter, seg.index, seg.speaker, seg.text, seg.emotion, voice])))
        .toString();
    final cached = await store.get(document, key, voice);
    if (!mounted || !current()) return;
    if (cached != null) {
      seg.localAudioPath = cached.filePath;
      seg.wordTimings = cached.wordTimings;
      await _playSegmentAudio(index);
      return;
    }

    final charCount = seg.text.length;
    final proceed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Confirm AI Voice Generation'),
        content: Text(
          'Generate expressive audio for ${seg.speaker} ($charCount characters)? Cached results are reused automatically on future replays.',
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Generate & Play')),
        ],
      ),
    );
    if (proceed != true || !mounted || !current()) return;

    setState(() => _synthesizing = true);
    try {
      final res = await ref
          .read(apiClientProvider)
          .post('/ai-gateway/elevenlabs/synthesize', body: {
        'bookId': widget.bookId,
        'chapterIndex': _chapterIndex,
        'segmentIndex': seg.index,
        'characterName': seg.speaker,
        'emotion': seg.emotion,
        'voiceId': _castVoices[seg.speaker] ?? seg.voiceId,
        'text': seg.text,
        'approvedCost': true,
      });
      if (res is Map<String, dynamic> && res['audioBase64'] != null) {
        final bytes = base64Decode(res['audioBase64'].toString());
        if (!current() || bytes.isEmpty) return;
        final saved = await store.save(
            documentId: document,
            segmentId: key,
            voiceId: voice,
            bytes: bytes,
            durationMs: (res['durationMs'] as num?)?.toInt() ?? 0,
            wordTimings: (res['wordTimings'] as List? ?? const [])
                .whereType<Map<String, dynamic>>()
                .toList());
        if (!current()) return;
        if (saved == null)
          throw StateError('Could not save narration on this device.');
        seg.localAudioPath = saved.filePath;
        seg.wordTimings = saved.wordTimings;
        await _playSegmentAudio(index);
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content:
                  Text(res['message']?.toString() ?? 'Synthesis unavailable')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Audio generation error: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _synthesizing = false);
    }
  }

  Future<void> _playSegmentAudio(int index) async {
    final seg = _segments[index];
    if (seg.localAudioPath == null) return;
    setState(() {
      _activeSegmentIdx = index;
      _activeWordIdx = 0;
    });
    await _player.setFilePath(seg.localAudioPath!);
    await _player.setSpeed(_speed);
    await _player.play();

    // Update 5-mode canonical position sync
    await CanonicalSyncService(apiClient: ref.read(apiClientProvider))
        .updatePosition(
      CanonicalReadingPosition(
        bookId: widget.bookId,
        chapterIndex: _chapterIndex,
        multivoiceSegmentId: '${_chapterIndex}_${seg.index}',
        textAnchor: seg.text.substring(0, seg.text.length.clamp(0, 80)),
        overallPercentage:
            _segments.isEmpty ? 0 : ((index + 1) / _segments.length) * 100.0,
        lastActiveMode: SyncReadingMode.aiMultiVoice,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFEEEAFD),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: Color(0xFF281B45)),
          onPressed: () =>
              context.canPop() ? context.pop() : context.go('/library'),
        ),
        title: Text(
          'AI Multi-Voice Studio',
          style: GoogleFonts.nunito(
            fontSize: 20,
            fontWeight: FontWeight.w800,
            color: const Color(0xFF281B45),
          ),
        ),
      ),
      body: _loading
          ? const Center(
              child: CircularProgressIndicator(color: ClayColors.deepPurple),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 28),
              children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFFBF2),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(widget.bookTitle,
                          style: GoogleFonts.nunito(
                              fontSize: 17, fontWeight: FontWeight.w800)),
                      Text(
                        '${widget.author} · Chapter $_chapterIndex',
                        style: GoogleFonts.inter(
                            fontSize: 13, color: const Color(0xFF5D4E7B)),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        children: [
                          for (final style in const [
                            'Neutral',
                            'Expressive',
                            'Cinematic',
                          ])
                            ChoiceChip(
                              label: Text(style),
                              selected: _narrationStyle == style,
                              onSelected: (_) =>
                                  setState(() => _narrationStyle = style),
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      ElevatedButton.icon(
                        onPressed: _analyzing ? null : _analyzeDialogue,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: ClayColors.deepPurple,
                          foregroundColor: Colors.white,
                        ),
                        icon: const Icon(Icons.auto_awesome_rounded, size: 18),
                        label: Text(_analyzing
                            ? 'Analyzing Speakers & Dialogue...'
                            : 'Analyze Characters & Dialogue'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                if (_castVoices.isNotEmpty) ...[
                  Text('Detected Cast (${_castVoices.length})',
                      style: GoogleFonts.nunito(
                          fontSize: 16, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 8),
                  for (final speaker in _castVoices.keys)
                    Card(
                      color: Colors.white,
                      margin: const EdgeInsets.only(bottom: 8),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14)),
                      child: ListTile(
                        leading: const CircleAvatar(
                          backgroundColor: Color(0xFFE7DFFA),
                          child: Icon(Icons.person_rounded,
                              color: ClayColors.deepPurple),
                        ),
                        title: Text(speaker,
                            style:
                                GoogleFonts.inter(fontWeight: FontWeight.w700)),
                        subtitle: Text(
                          _voices
                                  .where((v) =>
                                      v['voiceId'] == _castVoices[speaker])
                                  .firstOrNull?['name']
                                  ?.toString() ??
                              _castVoices[speaker]!,
                        ),
                        trailing: _voices.isEmpty
                            ? null
                            : DropdownButton<String>(
                                value: _voices.any((v) =>
                                        v['voiceId'] == _castVoices[speaker])
                                    ? _castVoices[speaker]
                                    : null,
                                hint: const Text('Voice'),
                                items: [
                                  for (final v in _voices)
                                    DropdownMenuItem(
                                      value: v['voiceId']?.toString(),
                                      child: Text(v['name']?.toString() ?? ''),
                                    ),
                                ],
                                onChanged: (next) {
                                  if (next != null) {
                                    setState(() => _castVoices[speaker] = next);
                                  }
                                },
                              ),
                      ),
                    ),
                ],
                const SizedBox(height: 12),
                if (_segments.isNotEmpty) ...[
                  Row(
                    children: [
                      Text('Live Word-Level Read-Along',
                          style: GoogleFonts.nunito(
                              fontSize: 16, fontWeight: FontWeight.w800)),
                      const Spacer(),
                      FilterChip(
                        label: const Text('Follow Audio'),
                        selected: _followAudio,
                        onSelected: (v) => setState(() => _followAudio = v),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  for (var i = 0; i < _segments.length; i++)
                    _buildSegmentCard(i, _segments[i]),
                ],
                if (_synthesizing)
                  const Padding(
                    padding: EdgeInsets.all(16),
                    child: Center(child: CircularProgressIndicator()),
                  ),
              ],
            ),
    );
  }

  Widget _buildSegmentCard(int i, MultiVoiceSegment seg) {
    final isActive = i == _activeSegmentIdx;
    return Card(
      color: isActive ? const Color(0xFFFFF8EB) : Colors.white,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  '${seg.speaker} · ${seg.emotion}',
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: ClayColors.deepPurple,
                  ),
                ),
                const Spacer(),
                IconButton(
                  icon: Icon(
                    isActive && _player.playing
                        ? Icons.pause_circle_filled_rounded
                        : Icons.play_circle_filled_rounded,
                    color: ClayColors.deepPurple,
                  ),
                  onPressed: () {
                    if (isActive && _player.playing) {
                      _player.pause();
                    } else {
                      _synthesizeAndPlaySegment(i);
                    }
                  },
                ),
              ],
            ),
            if (isActive && seg.wordTimings.isNotEmpty)
              Wrap(
                spacing: 4,
                runSpacing: 2,
                children: [
                  for (var w = 0; w < seg.wordTimings.length; w++)
                    GestureDetector(
                      onTap: () {
                        final st =
                            (seg.wordTimings[w]['startMs'] as num?)?.toInt() ??
                                0;
                        _player.seek(Duration(milliseconds: st));
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 3, vertical: 1),
                        decoration: BoxDecoration(
                          color: w == _activeWordIdx
                              ? const Color(0xFFFFD34E)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          seg.wordTimings[w]['word']?.toString() ?? '',
                          style: GoogleFonts.inter(
                            fontSize: 14.5,
                            fontWeight: w == _activeWordIdx
                                ? FontWeight.w800
                                : FontWeight.w400,
                            color: const Color(0xFF281B45),
                          ),
                        ),
                      ),
                    ),
                ],
              )
            else
              Text(
                seg.text,
                style: GoogleFonts.inter(
                    fontSize: 14.5, color: const Color(0xFF281B45)),
              ),
          ],
        ),
      ),
    );
  }
}
