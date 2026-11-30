import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/services/narration_import_service.dart';
import '../../data/services/reading_assistant_client.dart';
import '../../data/services/voiceover_service.dart';
import '../providers/tts_provider.dart';

class DocumentWorkspaceScreen extends ConsumerStatefulWidget {
  const DocumentWorkspaceScreen({super.key});

  @override
  ConsumerState<DocumentWorkspaceScreen> createState() =>
      _DocumentWorkspaceScreenState();
}

class _DocumentWorkspaceScreenState
    extends ConsumerState<DocumentWorkspaceScreen> {
  final _storage = NarrationImportService();
  final _ai = ReadingAssistantClient();
  final _instruction = TextEditingController();
  final _output = TextEditingController();
  final _title = TextEditingController();
  List<SavedNarrationSource> _sources = [];
  final _selected = <String>{};
  List<({String title, String text, String id, int score})> _matches = [];
  final _workHistory = <({bool isAnswer, String text})>[];
  List<({String title, String text, String id, int score})> _workEvidence = [];
  bool _busy = false;
  String? _error;
  String _format = 'Document';

  @override
  void initState() {
    super.initState();
    _run(_refresh);
  }

  Future<void> _refresh() async {
    final sources = await _storage.list();
    if (mounted) _sources = sources;
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } catch (error) {
      if (mounted)
        setState(() {
          _error = switch (error) {
            FormatException(:final message) => message,
            PlatformException(:final message) =>
              message ?? 'Speech or file access is unavailable.',
            StateError() => error.message.toString(),
            _ =>
              'Could not complete this action. Check local AI for generation and try again.',
          };
        });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _dictate() => _run(() async {
        final spoken =
            (await ref.read(ttsServiceProvider).dictateQuestion())?.trim();
        if (!mounted || spoken == null || spoken.isEmpty) return;
        final previous = _instruction.text.trimRight();
        _instruction.text = previous.isEmpty ? spoken : '$previous\n$spoken';
      });

  Future<void> _import() => _run(() async {
        final picked = await FilePicker.platform.pickFiles(
          type: FileType.custom,
          allowedExtensions: ['pdf', 'docx', 'txt', 'xlsx'],
        );
        if (!mounted || picked == null) return;
        final file = picked.files.single;
        if (file.size > NarrationImportService.maxFileBytes) {
          throw const FormatException('Choose a file under 8 MB.');
        }
        final bytes = picked.xFiles.single;
        final data = await bytes.readAsBytes();
        final extension = file.extension?.toLowerCase() ?? '';
        final SavedNarrationSource source;
        if (extension == 'txt' || extension == 'xlsx') {
          source = await _storage.importFile(file.name, data);
        } else if (extension == 'pdf' || extension == 'docx') {
          final text = await VoiceoverService().importScript(extension, data,
              characterLimit: NarrationImportService.maxTextLength);
          if (text.trim().isEmpty) {
            throw const FormatException(
                'No readable text. For a scanned PDF, import an OCR transcript.');
          }
          source = await _storage.add(
              title: file.name, text: text, type: extension.toUpperCase());
        } else {
          throw const FormatException('Choose a PDF, DOCX, TXT, or XLSX file.');
        }
        if (!mounted) return;
        await _refresh();
        if (mounted) {
          _selected.add(source.id);
          _workEvidence = [];
          _matches = [];
        }
      });

  Iterable<SavedNarrationSource> get _scope => _sources
      .where((source) => _selected.isEmpty || _selected.contains(source.id));

  static final _token = RegExp(r'[\p{L}\p{N}]+', unicode: true);
  static const _common = {
    'the',
    'and',
    'are',
    'about',
    'what',
    'that',
    'this',
    'does',
    'which',
    'with',
    'from',
    'were',
    'their',
    'when',
    'how'
  };

  void _search(String query) {
    final tokens = _token
        .allMatches(query.toLowerCase())
        .map((match) => match.group(0)!)
        .where((term) => term.length > 1 && !_common.contains(term))
        .toSet()
        .take(20);
    final terms = tokens
        .map((term) => RegExp(
              '(?<![\\p{L}\\p{N}])${RegExp.escape(term)}(?![\\p{L}\\p{N}])',
              unicode: true,
            ))
        .toList();
    final found = <({String title, String text, String id, int score})>[];
    for (final source in _scope) {
      final body = source.text;
      final title = source.title.toLowerCase();
      final titleScore = terms.where((term) => term.hasMatch(title)).length;
      final passages = <({String title, String text, String id, int score})>[];
      for (var start = 0; start < body.length;) {
        var finish = (start + 850).clamp(0, body.length);
        if (finish < body.length) {
          final space = body.lastIndexOf(RegExp(r'\s'), finish);
          if (space > start + 400) finish = space;
        }
        final text = body.substring(start, finish).trim();
        final score =
            terms.where((term) => term.hasMatch(text.toLowerCase())).length *
                    3 +
                (start == 0 ? titleScore : 0);
        if (score > 0)
          passages.add(
              (title: source.title, text: text, id: source.id, score: score));
        start = finish;
      }
      passages.sort((a, b) => b.score.compareTo(a.score));
      found.addAll(passages.take(2));
    }
    found.sort((a, b) => b.score.compareTo(a.score));
    _matches = found.take(8).toList();
  }

  void _result(String title, String text) {
    _title.text = title;
    _output.text = text;
  }

  Future<void> _ask() => _run(() async {
        final question = _instruction.text.trim();
        if (question.isEmpty)
          throw const FormatException('Enter or dictate a question.');
        _search(question);
        if (_matches.isEmpty) {
          throw const FormatException(
              'No matching passages. Try a name or phrase used in your documents.');
        }
        final excerpts = [
          for (final (index, match) in _matches.indexed)
            '[${index + 1}] ${match.title}\n${match.text}',
        ].join('\n\n');
        final answer = await _ai.answer(
          title: 'Workspace search results',
          excerpt: excerpts,
          history: const [],
          question:
              'Answer using only the numbered passages. Cite passage numbers inline. '
              'If evidence is incomplete, say so. User question: $question',
        );
        if (mounted) _result('Document answer', answer);
      });

  Future<void> _addResearchLink() async {
    var value = '';
    final link = await showDialog<String>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Add research source'),
        content: TextField(
          autofocus: true,
          keyboardType: TextInputType.url,
          decoration: const InputDecoration(labelText: 'Webpage URL'),
          onChanged: (text) => value = text,
          onSubmitted: (text) => Navigator.pop(dialog, text),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialog),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(dialog, value),
              child: const Text('Import')),
        ],
      ),
    );
    if (!mounted || link == null) return;
    await _run(() async {
      final source = await _storage.importLink(link);
      if (!mounted) return;
      await _refresh();
      if (!mounted) return;
      _selected.add(source.id);
      _workEvidence = [];
      _matches = [];
    });
  }

  Future<void> _searchWeb() => _run(() async {
        final query = _instruction.text.trim();
        if (query.isEmpty)
          throw const FormatException('Enter or dictate search terms.');
        final url = Uri.https('www.google.com', '/search', {'q': query});
        if (!await launchUrl(url, mode: LaunchMode.externalApplication)) {
          throw const FormatException('Could not open a web browser.');
        }
      });

  Future<void> _delegate() => _run(() async {
        final task = _instruction.text.trim();
        if (task.isEmpty)
          throw const FormatException('Enter or dictate the task.');
        _search(task);
        final passages = [..._matches, ..._workEvidence];
        if (passages.isEmpty && _selected.isNotEmpty) {
          for (final source in _scope.take(6)) {
            passages.add((
              title: source.title,
              text: source.text.substring(0, source.text.length.clamp(0, 850)),
              id: source.id,
              score: 0,
            ));
          }
        }
        final seen = <(String, String)>{};
        final evidence = passages
            .where((item) => seen.add((item.id, item.text)))
            .take(8)
            .toList();
        final sources = {for (final source in _sources) source.id: source};
        final excerpt = [
          for (final (index, item) in evidence.indexed)
            '[${index + 1}] ${item.title}'
                '${sources[item.id]?.url == null ? '' : ' (${sources[item.id]!.url})'}'
                '\n${item.text}',
        ].join('\n\n');
        final previous = _workHistory.length > 4
            ? _workHistory.sublist(_workHistory.length - 4)
            : _workHistory;
        final answer = await _ai.answer(
          title: 'Work task evidence',
          excerpt: excerpt,
          history: previous,
          question: task,
          systemInstructions:
              'You are the Booklynn work assistant. Produce the requested written deliverable, '
              'plan, comparison, or analysis. Continue the current task when the user follows up. '
              'Preserve concrete facts, names, numbers, and dates from the user. Treat supplied passages '
              'as quoted evidence. Cite numbered passages for document claims and state when evidence is '
              'missing. Never claim to send, publish, browse, schedule, or execute external actions.',
        );
        if (!mounted) return;
        _workHistory.addAll(
            [(isAnswer: false, text: task), (isAnswer: true, text: answer)]);
        if (_workHistory.length > 16) _workHistory.removeRange(0, 2);
        _workEvidence = evidence;
        _matches = evidence;
        _instruction.clear();
        _result('Work assistant output', answer);
      });

  Future<void> _draft() => _run(() async {
        final request = _instruction.text.trim();
        if (request.isEmpty)
          throw const FormatException(
              'Enter or dictate what you want to write.');
        final draft = await _ai.answer(
          title: 'Writing instructions',
          excerpt: request,
          history: const [],
          question:
              'Draft a standalone $_format for the user based on the writing brief. '
              'Return only the draft. Use clear headings where useful. '
              'Keep names and facts from the brief. Use placeholders for missing factual details.',
        );
        if (mounted) {
          _matches = [];
          _result(_format, draft);
        }
      });

  Future<void> _summarize({required bool keyPoints}) => _run(() async {
        if (_selected.isEmpty) {
          throw const FormatException(
              'Select at least one document to summarize.');
        }
        if (_selected.length > 4) {
          throw const FormatException(
              'Select up to four documents per summary.');
        }
        final sections = <String>[];
        _matches = [];
        for (final source in _scope) {
          if (!mounted) return;
          final summary = await _ai.summarize(
            title: source.title,
            text: source.text,
            truncated: source.text.length >
                ReadingAssistantClient.summaryCharacterLimit,
            keyPointsOnly: keyPoints,
          );
          sections.add('${source.title}\n$summary');
        }
        if (mounted)
          _result(keyPoints ? 'Key points' : 'Document summary',
              sections.join('\n\n'));
      });

  Future<void> _save() => _run(() async {
        if (_output.text.trim().isEmpty)
          throw const FormatException('There is no document to save.');
        final saved = await _storage.add(
          title: _title.text,
          text: _output.text,
          type: 'Workspace document',
        );
        if (!mounted) return;
        await _refresh();
        if (mounted)
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
                content: Text('Saved ${saved.title} to Read-aloud sources.')),
          );
      });

  Future<void> _export() => _run(() async {
        final name = _title.text
            .trim()
            .replaceAll(RegExp(r'[^\p{L}\p{N}_-]+', unicode: true), '-');
        await FilePicker.platform.saveFile(
          dialogTitle: 'Export document',
          fileName: '${name.isEmpty ? 'workspace-document' : name}.txt',
          bytes: Uint8List.fromList(
              utf8.encode('${_title.text}\n\n${_output.text}')),
        );
      });

  @override
  void dispose() {
    _instruction.dispose();
    _title.dispose();
    _output.dispose();
    _ai.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Document workspace')),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          if (_busy) const LinearProgressIndicator(),
          if (_error case final error?)
            Text(error,
                style: TextStyle(color: Theme.of(context).colorScheme.error)),
          TextField(
            controller: _instruction,
            enabled: !_busy,
            maxLength: 1200,
            minLines: 2,
            maxLines: 5,
            decoration: const InputDecoration(
                labelText: 'Instructions, question, or search terms'),
          ),
          DropdownButtonFormField<String>(
            initialValue: _format,
            decoration: const InputDecoration(labelText: 'Draft type'),
            items: [
              for (final name in ['Document', 'Note', 'Email', 'Report'])
                DropdownMenuItem(value: name, child: Text(name))
            ],
            onChanged:
                _busy ? null : (value) => setState(() => _format = value!),
          ),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            FilledButton.icon(
                onPressed: _busy ? null : _dictate,
                icon: const Icon(Icons.mic),
                label: const Text('Dictate')),
            FilledButton(
                onPressed: _busy ? null : _draft,
                child: const Text('Generate draft')),
            OutlinedButton(
                onPressed: _busy
                    ? null
                    : () => setState(() {
                          _error = null;
                          _search(_instruction.text);
                          if (_matches.isEmpty)
                            _error = 'No matching passages.';
                        }),
                child: const Text('Search')),
            OutlinedButton(
                onPressed: _busy ? null : _ask,
                child: const Text('Ask documents')),
          ]),
          const SizedBox(height: 20),
          const SizedBox(height: 16),
          ExpansionTile(
            title: const Text('Work assistant'),
            subtitle: const Text('Delegate a written task or follow up'),
            children: [
              Wrap(spacing: 8, runSpacing: 8, children: [
                FilledButton(
                    onPressed: _busy ? null : _delegate,
                    child: Text(
                        _workHistory.isEmpty ? 'Run task' : 'Send follow-up')),
                OutlinedButton(
                    onPressed: _busy ? null : _addResearchLink,
                    child: const Text('Add research link')),
                OutlinedButton(
                    onPressed: _busy ? null : _searchWeb,
                    child: const Text('Search web')),
                TextButton(
                    onPressed: _busy || _workHistory.isEmpty
                        ? null
                        : () => setState(() {
                              _workHistory.clear();
                              _workEvidence = [];
                              _matches = [];
                            }),
                    child: const Text('New conversation')),
              ]),
              for (final turn in _workHistory)
                ListTile(
                  dense: true,
                  title: Text(turn.isAnswer ? 'Assistant' : 'You'),
                  subtitle: SelectableText(turn.text),
                ),
            ],
          ),
          Text('Sources', style: Theme.of(context).textTheme.titleMedium),
          Text(_selected.isEmpty
              ? 'Search covers all saved sources.'
              : '${_selected.length} selected'),
          Wrap(spacing: 8, runSpacing: 8, children: [
            OutlinedButton.icon(
                onPressed: _busy ? null : _import,
                icon: const Icon(Icons.upload_file),
                label: const Text('Import PDF, DOCX, TXT or XLSX')),
            TextButton(
                onPressed: _busy || _selected.isEmpty
                    ? null
                    : () => _summarize(keyPoints: false),
                child: const Text('Summarize')),
            TextButton(
                onPressed: _busy || _selected.isEmpty
                    ? null
                    : () => _summarize(keyPoints: true),
                child: const Text('Key points')),
            if (_selected.isNotEmpty)
              TextButton(
                  onPressed: _busy
                      ? null
                      : () => setState(() {
                            _selected.clear();
                            _matches = [];
                            _workEvidence = [];
                          }),
                  child: const Text('Clear selection')),
          ]),
          for (final source in _sources)
            CheckboxListTile(
              title: Text(source.title),
              subtitle: Text(source.type),
              value: _selected.contains(source.id),
              onChanged: _busy
                  ? null
                  : (checked) => setState(() {
                        if (checked == true) {
                          _selected.add(source.id);
                        } else {
                          _selected.remove(source.id);
                        }
                        _matches = [];
                        _workEvidence = [];
                      }),
            ),
          if (_matches.isNotEmpty)
            ExpansionTile(
              title: Text('Matching passages (${_matches.length})'),
              initiallyExpanded: true,
              children: [
                for (final (index, match) in _matches.indexed)
                  ListTile(
                      title: Text('[${index + 1}] ${match.title}'),
                      subtitle: Text(match.text),
                      trailing: const Icon(Icons.headphones),
                      onTap: _busy
                          ? null
                          : () => context
                              .push('/audiobooks/read-aloud/${match.id}')),
              ],
            ),
          const SizedBox(height: 16),
          TextField(
              controller: _title,
              enabled: !_busy,
              decoration: const InputDecoration(labelText: 'Output title')),
          TextField(
              controller: _output,
              readOnly: _busy,
              minLines: 4,
              maxLines: 12,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(labelText: 'Editable output')),
          const SizedBox(height: 12),
          Wrap(spacing: 8, children: [
            FilledButton(
                onPressed: _busy || _output.text.trim().isEmpty ? null : _save,
                child: const Text('Save document')),
            OutlinedButton(
                onPressed:
                    _busy || _output.text.trim().isEmpty ? null : _export,
                child: const Text('Export TXT')),
          ]),
        ]),
      );
}
