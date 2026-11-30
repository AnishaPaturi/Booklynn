import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';

import '../../data/services/voiceover_service.dart';

class _Block {
  _Block(this.text);
  String text;
  String? voice;
  String pronunciation = '';
  double speed = 1;
  double pitch = 1;
  double volume = 1;
  double pause = 0.3;
  String delivery = 'Neutral';

  (double, double) get deliveryAdjustments => switch (delivery) {
        'Warm' => (0.95, 1.08),
        'Upbeat' => (1.15, 1.13),
        'Calm' => (0.85, 0.93),
        'Formal' => (0.94, 0.98),
        _ => (1, 1),
      };

  String get spokenText {
    var spoken = text;
    for (final line in pronunciation.split('\n')) {
      final equals = line.indexOf('=');
      if (equals <= 0 || equals == line.length - 1) continue;
      final word = line.substring(0, equals).trim();
      final sound = line.substring(equals + 1).trim();
      if (word.isEmpty || sound.isEmpty) continue;
      final pattern = RegExp(
        '(?<![\\p{L}\\p{N}_])${RegExp.escape(word)}(?![\\p{L}\\p{N}_])',
        caseSensitive: false,
        unicode: true,
      );
      spoken = spoken.replaceAllMapped(pattern, (_) => sound);
    }
    return spoken;
  }
}

class VoiceoverStudioScreen extends StatefulWidget {
  const VoiceoverStudioScreen({super.key});

  @override
  State<VoiceoverStudioScreen> createState() => _VoiceoverStudioScreenState();
}

class _VoiceoverStudioScreenState extends State<VoiceoverStudioScreen> {
  final _speech = VoiceoverService();
  final _player = AudioPlayer();
  final _blocks = <_Block>[];
  List<Map<String, dynamic>> _voices = [];
  bool _busy = false;
  bool _showStop = false;
  Directory? _previewDir;
  String? _status;

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _status = null;
    });
    try {
      await action();
    } on PlatformException catch (error) {
      if (mounted)
        setState(
            () => _status = error.message ?? 'Voiceover audio is unavailable.');
    } on FormatException catch (error) {
      if (mounted) setState(() => _status = error.message);
    } catch (_) {
      if (mounted)
        setState(() => _status = 'Could not complete this step. Try again.');
    } finally {
      if (mounted)
        setState(() {
          _busy = false;
          _showStop = false;
        });
    }
  }

  void _append(String value) {
    final text = value.trim();
    if (text.isEmpty)
      throw const FormatException('No readable script text was found.');
    final currentLength =
        _blocks.fold(0, (length, block) => length + block.text.length);
    if (text.length + currentLength > VoiceoverService.maxScriptLength) {
      throw const FormatException('Use a script of up to 24,000 characters.');
    }
    final added = text
        .split(RegExp(r'\r?\n\s*\r?\n'))
        .map((line) => line.replaceAll(RegExp(r'\s+'), ' ').trim())
        .where((line) => line.isNotEmpty)
        .map(_Block.new)
        .toList();
    setState(() => _blocks.addAll(added));
  }

  Future<void> _paste() async {
    var text = '';
    final value = await showDialog<String>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Add script'),
        content: TextField(
          autofocus: true,
          minLines: 4,
          maxLines: 10,
          maxLength: VoiceoverService.maxScriptLength,
          decoration: const InputDecoration(
              hintText: 'Separate paragraphs with a blank line.'),
          onChanged: (value) => text = value,
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialog),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(dialog, text),
              child: const Text('Add')),
        ],
      ),
    );
    if (mounted && value != null) await _run(() async => _append(value));
  }

  Future<void> _import() => _run(() async {
        final selection = await FilePicker.platform.pickFiles(
          type: FileType.custom,
          allowedExtensions: ['txt', 'pdf', 'docx'],
        );
        if (!mounted || selection == null) return;
        final file = selection.files.single;
        if (file.size > 25 * 1024 * 1024 || file.path == null) {
          throw const FormatException(
              'Choose a readable script file under 25 MB.');
        }
        final bytes = await File(file.path!).readAsBytes();
        final text =
            await _speech.importScript(file.extension!.toLowerCase(), bytes);
        if (mounted) _append(text);
      });

  String _voiceLabel(Map<String, dynamic> voice) {
    final language = voice['language'];
    final accent = voice['accent'] as String;
    return '$language${accent.isEmpty ? '' : ' · $accent'}';
  }

  Future<void> _chooseVoice(_Block block) async {
    if (_voices.isEmpty)
      await _run(() async => _voices = await _speech.voices());
    if (!mounted || _voices.isEmpty) return;
    var query = '';
    final value = await showDialog<String>(
      context: context,
      builder: (dialog) => StatefulBuilder(builder: (_, refresh) {
        final matches = _voices
            .where((voice) =>
                '${_voiceLabel(voice)} ${voice['locale']} ${voice['id']}'
                    .toLowerCase()
                    .contains(query.toLowerCase().trim()))
            .toList();
        return AlertDialog(
          title: Text('Android voices (${_voices.length})'),
          content: SizedBox(
              width: 420,
              height: 380,
              child: Column(children: [
                TextField(
                  decoration: const InputDecoration(
                      labelText: 'Search language, accent or voice'),
                  onChanged: (value) => refresh(() => query = value),
                ),
                Expanded(
                    child: ListView.builder(
                  itemCount: matches.length + 1,
                  itemBuilder: (_, index) {
                    if (index == 0)
                      return ListTile(
                        title: const Text('Device default'),
                        onTap: () => Navigator.pop(dialog, ''),
                      );
                    final voice = matches[index - 1];
                    return ListTile(
                      title: Text(_voiceLabel(voice)),
                      subtitle: Text(
                          '${voice['id']}${voice['network'] == true ? ' · Network voice' : ''}'),
                      onTap: () => Navigator.pop(dialog, voice['id'] as String),
                    );
                  },
                )),
              ])),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(dialog),
                child: const Text('Cancel'))
          ],
        );
      }),
    );
    if (mounted && value != null)
      setState(() => block.voice = value.isEmpty ? null : value);
  }

  Future<void> _edit(_Block block) async {
    var text = block.text;
    var pronunciation = block.pronunciation;
    var pitch = block.pitch;
    var speed = block.speed;
    var volume = block.volume;
    var pause = block.pause;
    var delivery = block.delivery;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialog) => StatefulBuilder(builder: (_, refresh) {
        Widget slider(String label, double value, double min, double max,
                ValueChanged<double> change,
                {String unit = ''}) =>
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('$label: ${value.toStringAsFixed(2)}$unit'),
                Slider(
                    value: value,
                    min: min,
                    max: max,
                    onChanged: (value) => refresh(() => change(value))),
              ],
            );
        return AlertDialog(
          title: const Text('Edit narration block'),
          content: SizedBox(
              width: 440,
              child: SingleChildScrollView(
                  child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    initialValue: text,
                    minLines: 3,
                    maxLines: 7,
                    decoration: const InputDecoration(labelText: 'Block text'),
                    onChanged: (value) => text = value,
                  ),
                  TextFormField(
                    initialValue: pronunciation,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Pronunciation replacements',
                      helperText: 'One per line, for example GIF=jiff',
                    ),
                    onChanged: (value) => pronunciation = value,
                  ),
                  DropdownButtonFormField<String>(
                    initialValue: delivery,
                    decoration:
                        const InputDecoration(labelText: 'Delivery preset'),
                    items: [
                      for (final name in [
                        'Neutral',
                        'Warm',
                        'Upbeat',
                        'Calm',
                        'Formal'
                      ])
                        DropdownMenuItem(value: name, child: Text(name))
                    ],
                    onChanged: (value) => refresh(() => delivery = value!),
                  ),
                  slider('Pitch', pitch, 0.6, 1.5, (value) => pitch = value),
                  slider('Speed', speed, 0.55, 1.8, (value) => speed = value,
                      unit: '×'),
                  slider('Volume', volume, 0, 1, (value) => volume = value),
                  slider('Pause after block', pause, 0, 5,
                      (value) => pause = value,
                      unit: 's'),
                ],
              ))),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(dialog),
                child: const Text('Cancel')),
            FilledButton(
                onPressed: () => Navigator.pop(dialog, true),
                child: const Text('Apply')),
          ],
        );
      }),
    );
    if (!mounted || accepted != true) return;
    final otherLength = _blocks
        .where((item) => item != block)
        .fold(0, (sum, item) => sum + item.text.length);
    if (text.trim().isEmpty ||
        text.length + otherLength > VoiceoverService.maxScriptLength) {
      setState(() => _status =
          'Keep the block nonempty and the script under 24,000 characters.');
      return;
    }
    setState(() {
      block.text = text.trim();
      block.pronunciation = pronunciation;
      block.pitch = pitch;
      block.speed = speed;
      block.volume = volume;
      block.pause = pause;
      block.delivery = delivery;
    });
  }

  Future<Uint8List> _render(List<_Block> blocks, {bool preview = false}) async {
    final wave = VoiceoverWave();
    for (final block in blocks) {
      final (rate, pitch) = block.deliveryAdjustments;
      final normalized = block.spokenText.trim();
      if (normalized.isEmpty ||
          normalized.length > VoiceoverService.maxScriptLength) {
        throw const FormatException('Shorten the pronunciation replacements.');
      }
      final limit =
          preview ? normalized.length.clamp(0, 300) : normalized.length;
      for (var start = 0; start < limit;) {
        if (!mounted) throw StateError('Studio closed.');
        var finish = (start + 2900).clamp(0, limit);
        if (finish < limit) {
          final split = normalized.lastIndexOf(RegExp(r'\s'), finish);
          if (split > start + 1400) finish = split;
        }
        if (finish < normalized.length &&
            normalized.codeUnitAt(finish) >= 0xDC00 &&
            normalized.codeUnitAt(finish) <= 0xDFFF) {
          finish--;
        }
        final audio = await _speech.render(
            normalized.substring(start, finish).trim(),
            voice: block.voice,
            pitch: block.pitch * pitch,
            speed: block.speed * rate);
        wave.add(audio,
            gain: block.volume,
            pause: finish >= limit - 1 && !preview ? block.pause : 0);
        start = finish;
        if (preview) break;
      }
    }
    return wave.build();
  }

  Future<void> _preview(_Block block) => _run(() async {
        final bytes = await _render([block], preview: true);
        if (!mounted) return;
        final cache = await getTemporaryDirectory();
        if (!mounted) return;
        final directory = _previewDir ??= await cache.createTemp('voiceover-');
        try {
          if (!mounted) return;
          final file =
              await File('${directory.path}/preview.wav').writeAsBytes(bytes);
          if (!mounted) return;
          await _player.setFilePath(file.path);
          if (!mounted) return;
          setState(() => _showStop = true);
          await _player.play();
        } finally {
          if (!mounted && await directory.exists())
            await directory.delete(recursive: true);
        }
      });

  Future<void> _export() => _run(() async {
        setState(() => _status = 'Rendering voiceover…');
        final bytes = await _render(_blocks);
        if (!mounted) return;
        final path = await FilePicker.platform.saveFile(
          dialogTitle: 'Export voiceover',
          fileName: 'voiceover.wav',
          bytes: bytes,
        );
        if (mounted)
          setState(() =>
              _status = path == null ? null : 'Voiceover exported as WAV.');
      });

  @override
  void dispose() {
    unawaited(_speech.cancel().catchError((Object _) {}));
    unawaited(_cleanPreview());
    super.dispose();
  }

  Future<void> _cleanPreview() async {
    await _player.dispose();
    final directory = _previewDir;
    if (directory != null && await directory.exists()) {
      await directory.delete(recursive: true);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Voiceover studio')),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: Wrap(spacing: 8, runSpacing: 8, children: [
                OutlinedButton(
                    onPressed: _busy ? null : _paste,
                    child: const Text('Add script')),
                OutlinedButton(
                    onPressed: _busy ? null : _import,
                    child: const Text('Import PDF, DOCX or TXT')),
                FilledButton(
                    onPressed: _busy || _blocks.isEmpty ? null : _export,
                    child: const Text('Export WAV')),
                if (_showStop)
                  TextButton(
                      onPressed: _player.stop,
                      child: const Text('Stop preview')),
              ]),
            ),
            if (_busy) const LinearProgressIndicator(),
            if (_status case final message?)
              Padding(
                padding: const EdgeInsets.all(12),
                child: Text(message, textAlign: TextAlign.center),
              ),
            if (_blocks.isEmpty)
              const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('Add a script to build your narration timeline.'))
            else
              Expanded(
                  child: ReorderableListView.builder(
                padding: const EdgeInsets.all(12),
                buildDefaultDragHandles: false,
                itemCount: _blocks.length,
                onReorder: (oldIndex, newIndex) {
                  if (_busy) return;
                  setState(() {
                    if (newIndex > oldIndex) newIndex--;
                    _blocks.insert(newIndex, _blocks.removeAt(oldIndex));
                  });
                },
                itemBuilder: (context, index) {
                  final block = _blocks[index];
                  final selected = _voices
                      .where((voice) => voice['id'] == block.voice)
                      .firstOrNull;
                  return Card(
                    key: ObjectKey(block),
                    child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(children: [
                              if (!_busy)
                                ReorderableDragStartListener(
                                    index: index,
                                    child: const Tooltip(
                                        message: 'Drag to reorder',
                                        child: Padding(
                                            padding: EdgeInsets.only(right: 8),
                                            child: Icon(Icons.drag_handle)))),
                              Text('Block ${index + 1}',
                                  style:
                                      Theme.of(context).textTheme.titleMedium),
                              const Spacer(),
                              IconButton(
                                tooltip: 'Remove block',
                                icon: const Icon(Icons.close),
                                onPressed: _busy
                                    ? null
                                    : () =>
                                        setState(() => _blocks.remove(block)),
                              ),
                            ]),
                            Text(block.text,
                                maxLines: 3, overflow: TextOverflow.ellipsis),
                            Wrap(spacing: 8, children: [
                              TextButton(
                                  onPressed:
                                      _busy ? null : () => _chooseVoice(block),
                                  child: Text(selected == null
                                      ? 'Device default'
                                      : _voiceLabel(selected))),
                              TextButton(
                                  onPressed: _busy ? null : () => _edit(block),
                                  child: const Text('Edit')),
                              TextButton.icon(
                                  onPressed:
                                      _busy ? null : () => _preview(block),
                                  icon: const Icon(Icons.play_arrow),
                                  label: const Text('Preview')),
                            ]),
                          ],
                        )),
                  );
                },
              )),
          ],
        ),
      );
}
