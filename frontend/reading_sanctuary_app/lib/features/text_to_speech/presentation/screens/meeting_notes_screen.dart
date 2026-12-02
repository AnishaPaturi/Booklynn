import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:reading_sanctuary_app/core/account_preferences.dart';

import '../../data/services/reading_assistant_client.dart';
import '../providers/tts_provider.dart';

class MeetingNotesScreen extends ConsumerStatefulWidget {
  const MeetingNotesScreen({super.key});

  @override
  ConsumerState<MeetingNotesScreen> createState() => _MeetingNotesScreenState();
}

class _MeetingNotesScreenState extends ConsumerState<MeetingNotesScreen> {
  static const _key = 'reading_sanctuary_meetings';
  static const _aiInputLimit = ReadingAssistantClient.summaryCharacterLimit;
  final _title = TextEditingController();
  final _transcript = TextEditingController();
  final _question = TextEditingController();
  final _ai = ReadingAssistantClient();
  Map<String, dynamic> _notes = {};
  String? _id;
  String? _recap;
  String? _evidence;
  String? _answer;
  bool _busy = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final prefs = await AccountPreferences.getInstance();
      final raw = prefs.getString(_key);
      if (mounted && raw != null) {
        _notes = Map<String, dynamic>.from(jsonDecode(raw) as Map);
      }
    } catch (_) {
      if (mounted) _notify('Saved meeting notes could not be opened.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _notify(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _run(Future<void> Function() action, String failure) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } catch (_) {
      if (mounted) _notify(failure);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _setTranscript(String text) {
    _transcript.text = text;
    _invalidateAnalysis();
  }

  void _invalidateAnalysis() {
    _recap = null;
    _evidence = null;
    _answer = null;
  }

  Future<void> _capture() => _run(() async {
        final text =
            (await ref.read(ttsServiceProvider).dictateQuestion())?.trim();
        if (!mounted || text == null || text.isEmpty) return;
        final previous = _transcript.text.trimRight();
        _setTranscript(previous.isEmpty ? text : '$previous\n$text');
      }, 'Speech recognition is unavailable or could not capture this segment.');

  Future<void> _import() => _run(() async {
        final result = await FilePicker.platform.pickFiles(
          type: FileType.custom,
          allowedExtensions: ['txt'],
          withData: true,
        );
        if (!mounted || result == null) return;
        final file = result.files.single;
        final text = utf8.decode(file.bytes!).trim();
        if (text.isEmpty) {
          _notify('The transcript file is empty.');
          return;
        }
        if (_title.text.trim().isEmpty) {
          _title.text = file.name.substring(0, file.name.length - 4);
        }
        final previous = _transcript.text.trimRight();
        _setTranscript(previous.isEmpty ? text : '$previous\n$text');
      }, 'Could not open the transcript. Choose a UTF-8 text file.');

  String get _meetingTitle =>
      _title.text.trim().isEmpty ? 'Meeting notes' : _title.text.trim();

  Future<String> _meetingEvidence() async {
    final text = _transcript.text.trim();
    if (text.length <= 14000) return text;
    final segments = <String>[];
    final end = text.length.clamp(0, _aiInputLimit);
    for (var start = 0; start < end;) {
      var finish = (start + 12000).clamp(0, end);
      if (finish < end) {
        final split = text.lastIndexOf(RegExp(r'\s'), finish);
        if (split > start + 6000) finish = split;
      }
      segments.add(await _ai.answer(
        title: _meetingTitle,
        excerpt: text.substring(start, finish),
        history: const [],
        question: 'Extract discussion points, explicit decisions, and actions. '
            'Preserve names, owners and deadlines only when stated. Use concise bullets.',
      ));
      start = finish;
    }
    return segments.join('\n\n');
  }

  Future<void> _summarize() => _run(() async {
        final evidence = _evidence ??= await _meetingEvidence();
        final overview = await _ai.answer(
          title: _meetingTitle,
          excerpt: evidence,
          history: const [],
          question: 'Write a short overview and key discussion points only. '
              'Use headings Recap and Key points. Use facts from the transcript only.',
        );
        final extracted = await _ai.answer(
          title: _meetingTitle,
          excerpt: evidence,
          history: const [],
          json: true,
          question: 'Return a JSON object with decisions and actions arrays. '
              'Each item must be an exact contiguous quote from the supplied text. '
              'Include only explicit decisions and committed follow-up tasks. '
              'Use empty arrays when there is no evidence. Never paraphrase or infer tasks.',
        );
        final sections = jsonDecode(extracted);
        if (sections is! Map)
          throw const FormatException('Invalid recap data.');
        if (!mounted) return;
        final transcript = _transcript.text.replaceAll(RegExp(r'\s+'), ' ');
        String verified(String field) {
          final items = sections[field];
          if (items is! List) return 'No verified items.';
          final quotes = items
              .whereType<String>()
              .map((quote) => quote.trim().replaceAll(RegExp(r'\s+'), ' '))
              .where((quote) => quote.length >= 8 && transcript.contains(quote))
              .toSet();
          return quotes.isEmpty
              ? 'No verified items.'
              : quotes.map((quote) => '- $quote').join('\n');
        }

        final notes = '$overview\n\nDecisions\n${verified('decisions')}'
            '\n\nAction items\n${verified('actions')}';
        if (mounted) {
          final partial = _transcript.text.trim().length > _aiInputLimit;
          _recap = partial
              ? 'Partial recap of the first $_aiInputLimit characters.\n\n$notes'
              : notes;
        }
      }, 'Could not generate a recap. Check the local AI service and try again.');

  Future<void> _ask() => _run(() async {
        final text = _question.text.trim();
        if (text.isEmpty) return;
        final evidence = _evidence ??= await _meetingEvidence();
        final answer = await _ai.answer(
          title: _meetingTitle,
          excerpt: evidence,
          history: const [],
          question: text,
        );
        if (mounted) _answer = answer;
      }, 'Could not answer. Check the local AI service and try again.');

  Future<void> _save() => _run(() async {
        final id = _id ?? DateTime.now().microsecondsSinceEpoch.toString();
        final updates = {
          ..._notes,
          id: {
            'title': _meetingTitle,
            'transcript': _transcript.text,
            'recap': _recap
          },
        };
        final prefs = await AccountPreferences.getInstance();
        if (!await prefs.setString(_key, jsonEncode(updates))) {
          throw StateError('Could not save the note.');
        }
        if (mounted) {
          _id = id;
          _notes = updates;
          _notify('Meeting saved on this device.');
        }
      }, 'Could not save this meeting.');

  Future<void> _open() async {
    final selected = await showModalBottomSheet<String>(
      context: context,
      builder: (sheetContext) => ListView(children: [
        ListTile(
          leading: const Icon(Icons.add),
          title: const Text('New meeting'),
          onTap: () => Navigator.of(sheetContext).pop('new'),
        ),
        for (final entry in _notes.entries.toList().reversed)
          ListTile(
            title: Text(entry.value['title'] as String),
            onTap: () => Navigator.of(sheetContext).pop(entry.key),
          ),
      ]),
    );
    if (!mounted || selected == null) return;
    final note = _notes[selected] as Map?;
    setState(() {
      _id = note == null ? null : selected;
      _title.text = note?['title'] as String? ?? '';
      _setTranscript(note?['transcript'] as String? ?? '');
      _recap = note?['recap'] as String?;
      _question.clear();
    });
  }

  Future<void> _export(String name, String text) => _run(() async {
        final path = await FilePicker.platform.saveFile(
          dialogTitle: 'Export meeting $name',
          fileName: 'meeting-$name.txt',
          bytes: Uint8List.fromList(utf8.encode('$_meetingTitle\n\n$text')),
        );
        if (mounted && path != null) _notify('Exported meeting $name.');
      }, 'Could not export the meeting $name.');

  @override
  void dispose() {
    _title.dispose();
    _transcript.dispose();
    _question.dispose();
    _ai.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hasText = _transcript.text.trim().isNotEmpty;
    final canUse = !_busy && hasText;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Meeting notes'),
        actions: [
          IconButton(
            icon: const Icon(Icons.folder_open),
            tooltip: 'Saved meetings',
            onPressed: _busy ? null : _open,
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (_busy) const LinearProgressIndicator(),
          TextField(
              controller: _title,
              enabled: !_busy,
              decoration: const InputDecoration(labelText: 'Meeting title')),
          const SizedBox(height: 12),
          TextField(
            controller: _transcript,
            readOnly: _busy,
            minLines: 5,
            maxLines: 12,
            onChanged: (_) => setState(_invalidateAnalysis),
            decoration: const InputDecoration(
              labelText: 'Transcript',
              helperText:
                  'Capture short segments, paste, or import a text transcript.',
              helperMaxLines: 2,
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            FilledButton.icon(
              onPressed: _busy ? null : _capture,
              icon: const Icon(Icons.mic),
              label: const Text('Capture segment'),
            ),
            OutlinedButton(
                onPressed: _busy ? null : _import,
                child: const Text('Import transcript')),
            OutlinedButton(
                onPressed: canUse ? _save : null,
                child: const Text('Save meeting')),
            OutlinedButton(
                onPressed: canUse
                    ? () => _export('transcript', _transcript.text)
                    : null,
                child: const Text('Export transcript')),
            FilledButton(
                onPressed: canUse ? _summarize : null,
                child: const Text('Generate recap')),
          ]),
          if (_recap case final recap?) ...[
            const SizedBox(height: 16),
            SelectableText(recap),
            TextButton(
                onPressed: _busy ? null : () => _export('recap', recap),
                child: const Text('Export recap')),
          ],
          if (hasText) ...[
            const SizedBox(height: 16),
            TextField(
              controller: _question,
              enabled: !_busy,
              onSubmitted: (_) => _ask(),
              decoration: InputDecoration(
                labelText: 'Ask about this meeting',
                suffixIcon: IconButton(
                  onPressed: canUse ? _ask : null,
                  tooltip: 'Ask',
                  icon: const Icon(Icons.send),
                ),
              ),
            ),
            if (_answer case final answer?) SelectableText(answer),
          ],
        ],
      ),
    );
  }
}
