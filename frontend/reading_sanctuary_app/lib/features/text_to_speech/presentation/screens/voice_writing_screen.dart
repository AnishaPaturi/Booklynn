import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/services/narration_import_service.dart';
import '../../data/services/reading_assistant_client.dart';
import '../providers/tts_provider.dart';

class VoiceWritingScreen extends ConsumerStatefulWidget {
  const VoiceWritingScreen({super.key});

  @override
  ConsumerState<VoiceWritingScreen> createState() => _VoiceWritingScreenState();
}

class _VoiceWritingScreenState extends ConsumerState<VoiceWritingScreen> {
  final _draft = TextEditingController();
  final _title = TextEditingController();
  final _client = ReadingAssistantClient();
  final _sources = NarrationImportService();
  var _format = 'Note';
  var _busy = false;
  String? _previous;

  Future<void> _run(Future<void> Function() operation) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await operation();
    } catch (error) {
      if (mounted)
        _notify(error is PlatformException
            ? error.message ?? 'Speech recognition is unavailable.'
            : 'Could not complete the action. Check the local AI service if editing and try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _notify(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  void _replace(String value) {
    _previous = _draft.text;
    _draft.value = TextEditingValue(
      text: value,
      selection: TextSelection.collapsed(offset: value.length),
    );
  }

  Future<String?> _recognize() =>
      ref.read(ttsServiceProvider).dictateQuestion();

  Future<void> _dictate() => _run(() async {
        final spoken = (await _recognize())?.trim();
        if (!mounted || spoken == null || spoken.isEmpty) return;
        final draft = _draft.text.trimRight();
        _replace(draft.isEmpty ? spoken : '$draft\n$spoken');
      });

  Future<void> _edit({bool spoken = false}) => _run(() async {
        final draft = _draft.text.trim();
        final instruction = spoken
            ? (await _recognize())?.trim()
            : 'Correct punctuation, spelling and grammar, remove filler words, and format as a $_format. Preserve meaning and facts.';
        if (!mounted || instruction == null || instruction.isEmpty) return;
        // Edit one selection at a time so the model can return the entire revision.
        final selection = _draft.selection;
        final hasSelection = selection.isValid && !selection.isCollapsed;
        final original = _draft.text;
        final selected = hasSelection ? selection.textInside(original) : draft;
        if (selected.length > 1000) {
          _notify('Select up to 1,000 characters to edit at a time.');
          return;
        }
        final result = await _client.answer(
          title: 'Dictation draft',
          excerpt: selected,
          history: const [],
          question:
              'You are editing the quoted draft. Follow this editing request: '
              '$instruction Return only the revised text, without commentary or quotation marks.',
        );
        if (!mounted) return;
        _replace(hasSelection
            ? original.replaceRange(selection.start, selection.end, result)
            : result);
      });

  Future<void> _save() => _run(() async {
        await _sources.add(
            title: _title.text, text: _draft.text, type: 'Voice note');
        if (mounted) _notify('Saved to Read-aloud sources.');
      });

  @override
  void dispose() {
    _client.close();
    _draft.dispose();
    _title.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Voice writing')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          DropdownButtonFormField<String>(
            initialValue: _format,
            decoration: const InputDecoration(labelText: 'Draft format'),
            items: [
              for (final format in [
                'Note',
                'Structured notes',
                'Email',
                'Document',
                'Message'
              ])
                DropdownMenuItem(value: format, child: Text(format)),
            ],
            onChanged:
                _busy ? null : (value) => setState(() => _format = value!),
          ),
          TextField(
            controller: _title,
            enabled: !_busy,
            decoration: const InputDecoration(labelText: 'Title'),
          ),
          TextField(
            controller: _draft,
            readOnly: _busy,
            minLines: 6,
            maxLines: 16,
            decoration: const InputDecoration(labelText: 'Draft'),
            onChanged: (_) => setState(() => _previous = null),
          ),
          const SizedBox(height: 16),
          if (_busy) const LinearProgressIndicator(),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                  onPressed: _busy ? null : _dictate,
                  icon: const Icon(Icons.mic),
                  label: const Text('Dictate')),
              OutlinedButton(
                  onPressed: _busy || _draft.text.trim().isEmpty ? null : _edit,
                  child: const Text('Clean up and format')),
              OutlinedButton(
                  onPressed: _busy || _draft.text.trim().isEmpty
                      ? null
                      : () => _edit(spoken: true),
                  child: const Text('Speak to edit')),
              TextButton(
                  onPressed: _busy || _previous == null
                      ? null
                      : () => setState(() {
                            _draft.text = _previous!;
                            _previous = null;
                          }),
                  child: const Text('Undo')),
              TextButton(
                  onPressed: _busy || _draft.text.trim().isEmpty
                      ? null
                      : () => _run(() async {
                            await Clipboard.setData(
                                ClipboardData(text: _draft.text));
                            if (mounted) _notify('Copied draft.');
                          }),
                  child: const Text('Copy')),
              TextButton(
                  onPressed: _busy || _draft.text.trim().isEmpty ? null : _save,
                  child: const Text('Save as note')),
            ],
          ),
        ],
      ),
    );
  }
}
