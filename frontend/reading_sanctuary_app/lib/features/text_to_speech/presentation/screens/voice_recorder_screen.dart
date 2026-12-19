import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';
import '../../../annotations/data/local_voice_note_api.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/network/network_providers.dart';
import 'package:just_audio/just_audio.dart';
import 'package:go_router/go_router.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:reading_sanctuary_app/core/account_preferences.dart';
import 'package:reading_sanctuary_app/core/widgets/clay_components.dart';
import '../../../audiobook/utils/audiobook_duration_utils.dart';
import '../../../../core/services/widget_data_builders.dart';
import '../../../../core/services/widget_snapshot_service.dart';

class VoiceRecorderScreen extends StatefulWidget {
  const VoiceRecorderScreen({
    super.key,
    this.autoStartDictation = false,
    this.dictateKey,
    this.bookId,
  });

  final bool autoStartDictation;
  final String? dictateKey;
  final String? bookId;

  @override
  State<VoiceRecorderScreen> createState() => _VoiceRecorderScreenState();
}

class _VoiceRecorderScreenState extends State<VoiceRecorderScreen> {
  static const _channel = MethodChannel('booklynn/voice_recorder');
  static const _launcherWidgets = MethodChannel('booklynn/launcher_widgets');
  static const _key = 'booklynn_voice_recordings_v1';
  final _player = AudioPlayer();
  final _elapsed = Stopwatch();
  Timer? _clock;
  final _recordings = <Map<String, String>>[];
  String _transcript = '';
  String? _notice;
  String? _playing;
  String? _loadedRecording;
  int _playRevision = 0;
  bool _active = false;
  bool _paused = false;
  bool _busy = false;
  bool _hidePreviews = false;
  String? _handledDictateKey;

  bool get _supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  @override
  void initState() {
    super.initState();
    _load();
    if (_supported && widget.autoStartDictation) {
      _handledDictateKey = widget.dictateKey ?? '__initial__';
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_active && !_busy) {
          unawaited(_start());
        }
      });
    }
    if (!_supported) return;
    _channel.setMethodCallHandler((call) async {
      if (!mounted) return;
      if (call.method == 'transcript') {
        final data = call.arguments as Map;
        setState(() {
          _transcript = data['text'] as String? ?? '';
          _notice = data['notice'] as String?;
        });
      } else if (call.method == 'recordingInterrupted') {
        await _stop();
      }
    });
  }

  @override
  void didUpdateWidget(covariant VoiceRecorderScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    final incomingKey = widget.dictateKey;
    if (_supported &&
        widget.autoStartDictation &&
        incomingKey != null &&
        incomingKey != _handledDictateKey) {
      _handledDictateKey = incomingKey;
      if (!_active && !_busy) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && !_active && !_busy) {
            unawaited(_start());
          }
        });
      }
    }
  }

  Future<void> _load() async {
    final prefs = await AccountPreferences.getInstance();
    final rows = [...?prefs.getStringList(_key)];
    _hidePreviews = prefs.getBool('widget_hide_transcript_previews') ?? false;
    if (_supported) {
      try {
        final entries =
            await _launcherWidgets.invokeMethod<String>('widgetRecordings') ??
                '[]';
        final existingPaths =
            rows.map((entry) => (jsonDecode(entry) as Map)['path']).toSet();
        for (final entry in (jsonDecode(entries) as List).whereType<Map>()) {
          if (existingPaths.add(entry['path'])) {
            rows.insert(
                0,
                jsonEncode({
                  ...entry,
                  'text': _cleanTranscript(entry['text'] as String? ?? '')
                }));
          }
        }
        await prefs.setStringList(_key, rows);
      } on PlatformException catch (_) {
        // The recorder can still show recordings saved from inside the app.
      } on MissingPluginException catch (_) {
        // Launcher widgets are unavailable on this platform.
      }
    }
    if (!mounted) return;
    String? docs;
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
      try {
        docs = (await getApplicationDocumentsDirectory()).path;
      } catch (_) {
        // Retain the saved path if the documents directory isn't available.
      }
    }
    if (!mounted) return;
    final loaded = <Map<String, String>>[];
    final seenPaths = <String?>{};
    for (final item in _recordings) {
      if (seenPaths.add(item['path'])) {
        loaded.add(item);
      }
    }
    for (final row in rows) {
      try {
        final decoded = Map<String, String>.from(jsonDecode(row) as Map);
        final match =
            RegExp(r'/Documents/voice-recordings/([a-fA-F0-9-]+\.wav)$')
                .firstMatch(decoded['path'] ?? '');
        if (docs != null && match != null) {
          decoded['path'] = '$docs/voice-recordings/${match[1]}';
        }
        if (seenPaths.add(decoded['path'])) {
          loaded.add(decoded);
        }
      } on FormatException {
        continue;
      }
    }
    setState(() {
      _recordings
        ..clear()
        ..addAll(loaded);
    });
    final latest = _recordings
        .map((r) => (r['text'] ?? '').trim())
        .firstWhere((t) => t.isNotEmpty, orElse: () => '');
    if (latest.isNotEmpty && !_hidePreviews) {
      unawaited(_syncTranscriptWidget(latest));
    }
    unawaited(_publishVoiceWidget());
  }

  Future<void> _syncTranscriptWidget(String text) async {
    if (!_supported) return;
    try {
      await _launcherWidgets.invokeMethod<void>('latestTranscript', {
        'text': _hidePreviews ? '' : text,
      });
    } on PlatformException {
      // Ignore widget sync failures in non-native environments.
    } on MissingPluginException {
      // Ignore in widget tests without native bridge.
    }
  }

  Future<void> _publishVoiceWidget() async {
    if (!_supported) return;
    final prefs = await AccountPreferences.getInstance();
    await WidgetSnapshotService.publish(
      kind: WidgetKinds.voice,
      accountId: prefs.accountId,
      data: buildVoiceNotesData(
        recordings: _recordings,
        hidePreviews: _hidePreviews,
        latestTranscript: _hidePreviews ? '' : _transcript,
      ),
    );
  }

  Future<void> _toggleHidePreviews() async {
    setState(() => _hidePreviews = !_hidePreviews);
    final prefs = await AccountPreferences.getInstance();
    await prefs.setBool('widget_hide_transcript_previews', _hidePreviews);
    if (_hidePreviews) {
      await _syncTranscriptWidget('');
    }
    await _publishVoiceWidget();
  }

  Future<void> _renameRecording(Map<String, String> recording) async {
    final controller =
        TextEditingController(text: recording['title'] ?? 'Voice note');
    final title = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Rename recording'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 80,
          decoration: const InputDecoration(hintText: 'Recording title'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel')),
          FilledButton(
            onPressed: () =>
                Navigator.pop(dialogContext, controller.text.trim()),
            child: const Text('Save name'),
          ),
        ],
      ),
    );
    Future<void>.delayed(const Duration(milliseconds: 350), controller.dispose);
    if (title == null || title.isEmpty || !mounted) return;
    final prefs = await AccountPreferences.getInstance();
    recording['title'] = title;
    await prefs.setStringList(
        _key, [for (final item in _recordings) jsonEncode(item)]);
    if (!mounted) return;
    setState(() {});
    await _publishVoiceWidget();
  }

  Future<void> _deleteRecording(Map<String, String> recording) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete recording?'),
        content: const Text('This removes the recording and its transcript.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final path = recording['path'];
    if (path != null && path.isNotEmpty) {
      try {
        final file = File(path);
        if (await file.exists()) await file.delete();
      } catch (_) {}
    }
    _recordings.remove(recording);
    final prefs = await AccountPreferences.getInstance();
    await prefs.setStringList(
        _key, [for (final item in _recordings) jsonEncode(item)]);
    if (!mounted) return;
    setState(() {});
    final latest = _recordings
        .map((r) => (r['text'] ?? '').trim())
        .firstWhere((t) => t.isNotEmpty, orElse: () => '');
    if (!_hidePreviews) unawaited(_syncTranscriptWidget(latest));
    await _publishVoiceWidget();
  }

  Future<void> _start() async {
    setState(() {
      _busy = true;
      _notice = null;
      _transcript = '';
    });
    try {
      if (defaultTargetPlatform != TargetPlatform.iOS &&
          !await Permission.microphone.request().isGranted) {
        throw PlatformException(
            code: 'MIC_PERMISSION',
            message: 'Allow microphone access in device settings to record.');
      }
      if (!mounted) return;
      _playRevision++;
      _loadedRecording = null;
      await _player.stop();
      await _channel.invokeMethod<void>('start');
      if (mounted) {
        setState(() {
          _playing = null;
          _active = true;
          _elapsed
            ..reset()
            ..start();
        });
        _clock?.cancel();
        _clock = Timer.periodic(const Duration(seconds: 1), (_) {
          if (mounted && _active && !_paused) setState(() {});
        });
      } else {
        await _channel.invokeMethod<void>('discard');
      }
    } on PlatformException catch (error) {
      if (mounted) {
        setState(() => _notice = error.message ?? 'Could not start recording.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _stop() async {
    if (!_active || _busy) return;
    setState(() => _busy = true);
    try {
      final result = await _channel.invokeMapMethod<String, String?>('stop');
      if (!mounted || result == null || result['path'] == null) return;
      final recording = {
        if (widget.bookId != null) 'bookId': widget.bookId!,
        'clientId': const Uuid().v4(),
        'path': result['path']!,
        'text': _cleanTranscript(result['text'] ?? ''),
        'date': DateTime.now().toUtc().toIso8601String(),
        'durationMs': _elapsed.elapsedMilliseconds.toString(),
      };
      final prefs = await AccountPreferences.getInstance();
      final saved = await prefs.setStringList(
        _key,
        [recording, ..._recordings].map(jsonEncode).toList(),
      );
      if (!saved) throw StateError('The recording list could not be saved.');
      if (!mounted) return;
      setState(() {
        _transcript = recording['text']!;
        _notice = result['notice'];
        _recordings.insert(0, recording);
      });
      if (recording['text']!.trim().isNotEmpty && !_hidePreviews) {
        unawaited(_syncTranscriptWidget(recording['text']!));
      }
      unawaited(_publishVoiceWidget());
      await _registerBookNote(recording, prefs);
    } catch (error) {
      if (mounted) {
        setState(() => _notice = error is PlatformException
            ? error.message ?? 'Could not save the recording.'
            : 'Could not save the recording list.');
      }
    } finally {
      _elapsed.stop();
      _clock?.cancel();
      if (mounted) {
        setState(() {
          _active = false;
          _paused = false;
          _busy = false;
        });
      }
    }
  }

  Future<void> _registerBookNote(
      Map<String, String> recording, AccountPreferences prefs) async {
    final bookId = recording['bookId'];
    final clientId = recording['clientId'];
    if (!mounted || bookId == null || clientId == null ||
        prefs.accountId == null || recording['remoteId'] != null) return;
    // Only canonical server book IDs can be registered.
    if (!RegExp(r'^[0-9a-fA-F-]{36}
    setState(() => _busy = true);
    try {
      await _channel.invokeMethod<void>(_paused ? 'resume' : 'pause');
      if (mounted) {
        setState(() {
          _paused = !_paused;
          if (_paused) {
            _elapsed.stop();
          } else {
            _elapsed.start();
          }
        });
      }
    } on PlatformException catch (error) {
      if (mounted) setState(() => _notice = error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _cleanTranscript(String value) {
    const corrections = {
      'teh': 'the',
      'adn': 'and',
      'recieve': 'receive',
      'seperate': 'separate',
      'definately': 'definitely',
      'dont': "don't",
      'doesnt': "doesn't",
      'cant': "can't",
      'im': "I'm",
      'i': 'I',
    };
    return value.trim().split('\n').map((line) {
      final words = line
          .trim()
          .replaceAll(RegExp(r'[ \t]+'), ' ')
          .replaceAllMapped(RegExp(r"\b[A-Za-z]+(?:'[A-Za-z]+)?\b"),
              (match) => corrections[match[0]] ?? match[0]!);
      if (words.isEmpty) return words;
      final sentence = words[0].toUpperCase() + words.substring(1);
      return RegExp(r'[.!?…]$').hasMatch(sentence) ? sentence : '$sentence.';
    }).join('\n');
  }

  Future<void> _editTranscript(Map<String, String> recording) async {
    final controller = TextEditingController(text: recording['text']);
    final previous = recording['text'] ?? '';
    final text = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Edit transcript'),
        content: SizedBox(
          width: 480,
          child: TextField(
            controller: controller,
            autofocus: true,
            autocorrect: true,
            enableSuggestions: true,
            spellCheckConfiguration: WidgetsBinding
                    .instance.platformDispatcher.nativeSpellCheckServiceDefined
                ? const SpellCheckConfiguration(
                    misspelledTextStyle: TextStyle(
                      decoration: TextDecoration.underline,
                      decorationStyle: TextDecorationStyle.wavy,
                      decorationColor: Colors.red,
                    ),
                  )
                : const SpellCheckConfiguration.disabled(),
            textCapitalization: TextCapitalization.sentences,
            minLines: 4,
            maxLines: 10,
            decoration: const InputDecoration(hintText: 'Transcript'),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel')),
          FilledButton(
            onPressed: () =>
                Navigator.pop(dialogContext, controller.text.trim()),
            child: const Text('Save edits'),
          ),
        ],
      ),
    );
    // The dialog's exit animation can still access the controller.
    Future<void>.delayed(const Duration(milliseconds: 350), controller.dispose);
    if (text == null || !mounted) return;
    final prefs = await AccountPreferences.getInstance();
    final updated = {...recording, 'text': text};
    final saved = await prefs.setStringList(_key, [
      for (final item in _recordings)
        jsonEncode(identical(item, recording) ? updated : item),
    ]);
    if (!mounted) return;
    if (!saved) {
      setState(() => _notice = 'Could not save transcript edits.');
      return;
    }
    setState(() {
      recording['text'] = text;
      if (identical(_recordings.firstOrNull, recording) &&
          _transcript == previous) {
        _transcript = text;
      }
      unawaited(_publishVoiceWidget());
    });
    if (identical(_recordings.firstOrNull, recording) &&
        text.trim().isNotEmpty) {
      unawaited(_syncTranscriptWidget(text));
    }
  }

  Future<void> _shareTranscript(String text) async {
    try {
      await _channel.invokeMethod<void>('shareTranscript', {'text': text});
    } on PlatformException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text(error.message ?? 'Could not share the transcript.')),
      );
    }
  }

  Future<void> _copyTranscript(String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Transcript copied.')),
    );
  }

  Future<void> _runAiTool(Map<String, String> recording, String action) async {
    final original = recording['rawText'] ?? recording['text'] ?? '';
    if (original.trim().isEmpty) return;

    final allowed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('AI ${action[0]}${action.substring(1).toLowerCase()}'),
        content: const Text(
          'Allow Booklynn to process this transcript with backend Gemini AI? Your original audio and raw transcript are preserved safely.',
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Allow')),
        ],
      ),
    );
    if (allowed != true || !mounted) return;

    setState(() => _busy = true);
    try {
      final client = ProviderScope.containerOf(context).read(apiClientProvider);
      final res =
          await client.post('/ai-gateway/voice/grammar-organize', body: {
        'action': action,
        'transcript': recording['text'] ?? original,
        'bookTitle': recording['bookTitle'] ?? '',
        'consentGranted': true,
      });
      final proposed = (res is Map<String, dynamic>
              ? (res['processedText'] ?? res['summary'])?.toString()
              : null) ??
          '';
      if (!mounted || proposed.isEmpty) return;

      final accept = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('Proposed ${action.toLowerCase()} update'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(proposed, style: const TextStyle(fontSize: 14)),
                const SizedBox(height: 10),
                const Text(
                  'Your original audio & raw transcript remain preserved.',
                  style: TextStyle(fontSize: 11, color: Colors.black54),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('Keep Current')),
            FilledButton(
                onPressed: () => Navigator.of(ctx).pop(true),
                child: const Text('Accept')),
          ],
        ),
      );
      if (accept == true && mounted) {
        final prefs = await AccountPreferences.getInstance();
        recording['rawText'] ??= original;
        recording['text'] = proposed;
        await prefs.setStringList(
          _key,
          [for (final item in _recordings) jsonEncode(item)],
        );
        if (mounted) {
          setState(() {
            if (identical(_recordings.firstOrNull, recording)) {
              _transcript = proposed;
            }
          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _notice = 'AI processing unavailable: $e');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
      unawaited(_publishVoiceWidget());
    }
  }

  Future<void> _play(String path) async {
    if (_active || _busy) return;
    final revision = ++_playRevision;
    try {
      if (_playing == path) {
        await _player.pause();
        if (mounted) setState(() => _playing = null);
        return;
      }
      if (_loadedRecording != path) {
        await _player.setFilePath(path);
        if (!mounted || revision != _playRevision) return;
        _loadedRecording = path;
      } else if (_player.processingState == ProcessingState.completed) {
        await _player.seek(Duration.zero);
      }
      if (!mounted || revision != _playRevision) return;
      setState(() => _playing = path);
      await _player.play();
      if (mounted && revision == _playRevision && _playing == path)
        setState(() => _playing = null);
    } catch (_) {
      if (mounted && revision == _playRevision)
        setState(() {
          _playing = null;
          _loadedRecording = null;
          _notice = 'Could not play this recording.';
        });
    }
  }

  @override
  void dispose() {
    _clock?.cancel();
    _elapsed.stop();
    if (_supported) {
      _channel.setMethodCallHandler(null);
      if (_active) unawaited(_channel.invokeMethod<void>('discard'));
    }
    unawaited(_player.dispose());
    super.dispose();
  }

  static const _canvas = Color(0xFFF4F0FA);
  static const _ink = Color(0xFF2B234A);
  static const _lilac = Color(0xFF6C5CE7);

  @override
  Widget build(BuildContext context) {
    final router = GoRouter.maybeOf(context);
    final heading = Theme.of(context).textTheme.headlineSmall?.copyWith(
          color: _ink,
          fontWeight: FontWeight.w800,
        );
    return PopScope(
      canPop: router == null && !_active && !_busy,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop || _busy) return;
        if (_active) {
          final save = await showDialog<bool>(
            context: context,
            builder: (dialogContext) => AlertDialog(
              title: const Text('Save this recording?'),
              content: const Text('Finish and save to leave the recorder.'),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext, false),
                  child: const Text('Keep recording'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(dialogContext, true),
                  child: const Text('Save and exit'),
                ),
              ],
            ),
          );
          if (!mounted || save != true) return;
          final priorCount = _recordings.length;
          await _stop();
          if (!mounted || _recordings.length <= priorCount) return;
        }
        if (router != null) {
          router.go('/home');
        } else if (mounted) {
          Navigator.of(context).pop();
        }
      },
      child: Scaffold(
        backgroundColor: _canvas,
        bottomNavigationBar: MediaQuery.sizeOf(context).width >= 850
            ? null
            : const SafeArea(
                top: false,
                child: ClayBottomNav(activeRoute: '/voice-recorder'),
              ),
        body: SafeArea(
          bottom: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
                    child: Row(
                      children: [
                        _clayIcon(
                          'Open menu',
                          Icons.menu_rounded,
                          () => Scaffold.maybeOf(context)?.openDrawer(),
                          raised: true,
                        ),
                        const SizedBox(width: 12),
                        Expanded(child: Text('Voice Recorder', style: heading)),
                        const SizedBox(width: 8),
                        if (_supported && !_active)
                          DecoratedBox(
                            decoration: _surface(primary: true, radius: 20),
                            child: TextButton.icon(
                              onPressed: _busy ? null : _start,
                              style: TextButton.styleFrom(
                                foregroundColor: const Color(0xFFFAF8FF),
                                disabledForegroundColor:
                                    const Color(0xFFDDD6FE),
                                minimumSize: const Size(48, 48),
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 13),
                              ),
                              icon: const Icon(Icons.mic_rounded, size: 21),
                              label: const Text('Record'),
                            ),
                          )
                        else if (_supported) ...[
                          _clayIcon(
                            _paused ? 'Resume recording' : 'Pause recording',
                            _paused
                                ? Icons.play_arrow_rounded
                                : Icons.pause_rounded,
                            _busy ? null : _togglePause,
                            raised: true,
                          ),
                          _clayIcon('Stop and save', Icons.stop_rounded,
                              _busy ? null : _stop),
                        ],
                      ],
                    ),
                  ),
                  if (_busy) const LinearProgressIndicator(color: _lilac),
                  Expanded(
                    child: ListView.builder(
                      padding: const EdgeInsets.fromLTRB(20, 10, 20, 22),
                      itemCount: _supported ? _recordings.length + 1 : 1,
                      itemBuilder: (context, index) {
                        if (index != 0) {
                          return _recordingCard(
                              context, _recordings[index - 1]);
                        }
                        if (!_supported) {
                          return const Text(
                            'Voice Recorder is available in the Booklynn mobile app.',
                          );
                        }
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (_notice case final message?)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 14),
                                child: Text(message,
                                    style: TextStyle(
                                      color:
                                          Theme.of(context).colorScheme.error,
                                    )),
                              ),
                            if (_active)
                              Container(
                                margin: const EdgeInsets.only(bottom: 20),
                                padding: const EdgeInsets.all(16),
                                decoration: _surface(),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                        _paused
                                            ? 'Recording paused'
                                            : 'Live transcript',
                                        style: heading?.copyWith(fontSize: 18)),
                                    const SizedBox(height: 8),
                                    Text(
                                      AudiobookDurationUtils.formatDuration(
                                          _elapsed.elapsed),
                                      semanticsLabel: 'Recording duration',
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium,
                                    ),
                                    const SizedBox(height: 8),
                                    _transcriptText(_transcript.isEmpty
                                        ? (_paused ? 'Paused' : 'Listening…')
                                        : _transcript),
                                  ],
                                ),
                              ),
                            Padding(
                              padding: const EdgeInsets.only(bottom: 14),
                              child: Row(
                                children: [
                                  Expanded(
                                      child: Text('Saved recordings',
                                          style: heading)),
                                  _clayIcon(
                                      _hidePreviews
                                          ? 'Show transcript previews on Home Screen'
                                          : 'Hide transcript previews on Home Screen',
                                      _hidePreviews
                                          ? Icons.visibility_off_rounded
                                          : Icons.visibility_rounded,
                                      _toggleHidePreviews),
                                  const ExcludeSemantics(
                                    child: Row(
                                      children: [
                                        Icon(Icons.auto_awesome_rounded,
                                            color: Color(0xFFFF9E7D), size: 19),
                                        SizedBox(width: 6),
                                        Icon(Icons.star_rounded,
                                            color: Color(0xFF8BD3C7), size: 17),
                                        SizedBox(width: 4),
                                        Icon(Icons.star_rounded,
                                            color: Color(0xFFFFD166), size: 12),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (_recordings.isEmpty && !_active)
                              Container(
                                padding: const EdgeInsets.all(16),
                                decoration: _surface(),
                                child: _transcriptText(
                                    'Tap Record to save your first voice note.'),
                              ),
                          ],
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _recordingCard(BuildContext context, Map<String, String> recording) {
    final text = recording['text'] ?? '';
    final path = recording['path'];
    final duration = int.tryParse(recording['durationMs'] ?? '');
    final playing = _playing == path && path != null;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 17),
      decoration: _surface(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _clayIcon(
                  playing ? 'Pause' : 'Play recording',
                  playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                  _active || _busy || path == null ? null : () => _play(path)),
              Expanded(
                child: Text(
                  [
                    _date(context, recording['date']),
                    if (duration != null)
                      AudiobookDurationUtils.formatDuration(
                          Duration(milliseconds: duration)),
                  ].join(' · '),
                  style:
                      const TextStyle(color: _ink, fontWeight: FontWeight.w600),
                ),
              ),
              _clayIcon('Rename recording', Icons.drive_file_rename_outline_rounded,
                  _busy ? null : () => _renameRecording(recording)),
              _clayIcon('Delete recording', Icons.delete_outline_rounded,
                  _busy ? null : () => _deleteRecording(recording)),
              _clayIcon('Edit transcript', Icons.edit_rounded,
                  _active || _busy ? null : () => _editTranscript(recording)),
              if (text.trim().isNotEmpty) ...[
                _clayIcon('Copy transcript', Icons.copy_rounded,
                    () => _copyTranscript(text)),
                _clayIcon('Share transcript', Icons.share_rounded,
                    () => _shareTranscript(text)),
                _clayIcon('AI Grammar', Icons.spellcheck_rounded,
                    _busy ? null : () => _runAiTool(recording, 'GRAMMAR')),
                _clayIcon('AI Organize', Icons.auto_awesome_rounded,
                    _busy ? null : () => _runAiTool(recording, 'ORGANIZE')),
                _clayIcon('AI Summarize', Icons.summarize_rounded,
                    _busy ? null : () => _runAiTool(recording, 'SUMMARIZE')),
              ],
            ],
          ),
          const SizedBox(height: 4),
          _transcriptText(text.isEmpty ? 'No transcript available.' : text),
        ],
      ),
    );
  }

  Widget _transcriptText(String text) => SelectableText(
        text,
        style: const TextStyle(color: _ink, fontSize: 16, height: 1.4),
      );

  Widget _clayIcon(String label, IconData icon, VoidCallback? onPressed,
      {bool raised = false}) {
    return DecoratedBox(
      decoration:
          raised ? _surface(radius: 24, tinted: true) : const BoxDecoration(),
      child: IconButton(
        tooltip: label,
        onPressed: onPressed,
        color: const Color(0xFF6455AE),
        constraints: const BoxConstraints.tightFor(width: 44, height: 48),
        icon: Icon(icon, shadows: const [
          Shadow(color: Color(0x50574B98), offset: Offset(0, 2), blurRadius: 3),
        ]),
      ),
    );
  }

  BoxDecoration _surface({
    bool primary = false,
    bool tinted = false,
    double radius = 24,
  }) {
    final colors = primary
        ? const [Color(0xFF8477EE), _lilac, Color(0xFF5748C6)]
        : tinted
            ? const [Color(0xFFF4F0FA), Color(0xFFDDD6FE), Color(0xFFCBC0F3)]
            : const [Color(0xFFFFFDFF), Color(0xFFFAF8FF), Color(0xFFEAE4F7)];
    return BoxDecoration(
      borderRadius: BorderRadius.circular(radius),
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: colors,
      ),
      boxShadow: [
        BoxShadow(
          color: primary ? const Color(0x666052B1) : const Color(0x385D507E),
          blurRadius: 11,
          offset: const Offset(2, 5),
        ),
        const BoxShadow(
          color: Color(0xBBFFFFFF),
          blurRadius: 5,
          offset: Offset(-2, -2),
        ),
      ],
    );
  }

  String _date(BuildContext context, String? value) {
    final date = DateTime.tryParse(value ?? '')?.toLocal();
    if (date == null) return 'Recording';
    final localizations = MaterialLocalizations.of(context);
    return '${localizations.formatMediumDate(date)} · ${localizations.formatTimeOfDay(TimeOfDay.fromDateTime(date), alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context))}';
  }
}
).hasMatch(bookId)) return;
    try {
      final client = ProviderScope.containerOf(context).read(apiClientProvider);
      final token = client.tokenProvider();
      final current = await AccountPreferences.getInstance();
      if (current.accountId != prefs.accountId ||
          token == null || client.tokenProvider() != token) return;
      final result = await LocalVoiceNoteApi(client).register(
        bookId: bookId,
        clientId: clientId,
        durationMs: int.tryParse(recording['durationMs'] ?? '') ?? 0,
        title: recording['title'],
        transcript: recording['text'],
      );
      if (!mounted || client.tokenProvider() != token) return;
      recording['remoteId'] = result['id'].toString();
      await prefs.setStringList(
          _key, [for (final item in _recordings) jsonEncode(item)]);
    } catch (_) {
      if (mounted) {
        setState(() => _notice = 'Recording saved locally. Metadata sync pending.');
      }
    }
  }

  Future<void> _togglePause() async {
    setState(() => _busy = true);
    try {
      await _channel.invokeMethod<void>(_paused ? 'resume' : 'pause');
      if (mounted) {
        setState(() {
          _paused = !_paused;
          if (_paused) {
            _elapsed.stop();
          } else {
            _elapsed.start();
          }
        });
      }
    } on PlatformException catch (error) {
      if (mounted) setState(() => _notice = error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _cleanTranscript(String value) {
    const corrections = {
      'teh': 'the',
      'adn': 'and',
      'recieve': 'receive',
      'seperate': 'separate',
      'definately': 'definitely',
      'dont': "don't",
      'doesnt': "doesn't",
      'cant': "can't",
      'im': "I'm",
      'i': 'I',
    };
    return value.trim().split('\n').map((line) {
      final words = line
          .trim()
          .replaceAll(RegExp(r'[ \t]+'), ' ')
          .replaceAllMapped(RegExp(r"\b[A-Za-z]+(?:'[A-Za-z]+)?\b"),
              (match) => corrections[match[0]] ?? match[0]!);
      if (words.isEmpty) return words;
      final sentence = words[0].toUpperCase() + words.substring(1);
      return RegExp(r'[.!?…]$').hasMatch(sentence) ? sentence : '$sentence.';
    }).join('\n');
  }

  Future<void> _editTranscript(Map<String, String> recording) async {
    final controller = TextEditingController(text: recording['text']);
    final previous = recording['text'] ?? '';
    final text = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Edit transcript'),
        content: SizedBox(
          width: 480,
          child: TextField(
            controller: controller,
            autofocus: true,
            autocorrect: true,
            enableSuggestions: true,
            spellCheckConfiguration: WidgetsBinding
                    .instance.platformDispatcher.nativeSpellCheckServiceDefined
                ? const SpellCheckConfiguration(
                    misspelledTextStyle: TextStyle(
                      decoration: TextDecoration.underline,
                      decorationStyle: TextDecorationStyle.wavy,
                      decorationColor: Colors.red,
                    ),
                  )
                : const SpellCheckConfiguration.disabled(),
            textCapitalization: TextCapitalization.sentences,
            minLines: 4,
            maxLines: 10,
            decoration: const InputDecoration(hintText: 'Transcript'),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel')),
          FilledButton(
            onPressed: () =>
                Navigator.pop(dialogContext, controller.text.trim()),
            child: const Text('Save edits'),
          ),
        ],
      ),
    );
    // The dialog's exit animation can still access the controller.
    Future<void>.delayed(const Duration(milliseconds: 350), controller.dispose);
    if (text == null || !mounted) return;
    final prefs = await AccountPreferences.getInstance();
    final updated = {...recording, 'text': text};
    final saved = await prefs.setStringList(_key, [
      for (final item in _recordings)
        jsonEncode(identical(item, recording) ? updated : item),
    ]);
    if (!mounted) return;
    if (!saved) {
      setState(() => _notice = 'Could not save transcript edits.');
      return;
    }
    setState(() {
      recording['text'] = text;
      if (identical(_recordings.firstOrNull, recording) &&
          _transcript == previous) {
        _transcript = text;
      }
      unawaited(_publishVoiceWidget());
    });
    if (identical(_recordings.firstOrNull, recording) &&
        text.trim().isNotEmpty) {
      unawaited(_syncTranscriptWidget(text));
    }
  }

  Future<void> _shareTranscript(String text) async {
    try {
      await _channel.invokeMethod<void>('shareTranscript', {'text': text});
    } on PlatformException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text(error.message ?? 'Could not share the transcript.')),
      );
    }
  }

  Future<void> _copyTranscript(String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Transcript copied.')),
    );
  }

  Future<void> _runAiTool(Map<String, String> recording, String action) async {
    final original = recording['rawText'] ?? recording['text'] ?? '';
    if (original.trim().isEmpty) return;

    final allowed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('AI ${action[0]}${action.substring(1).toLowerCase()}'),
        content: const Text(
          'Allow Booklynn to process this transcript with backend Gemini AI? Your original audio and raw transcript are preserved safely.',
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Allow')),
        ],
      ),
    );
    if (allowed != true || !mounted) return;

    setState(() => _busy = true);
    try {
      final client = ProviderScope.containerOf(context).read(apiClientProvider);
      final res =
          await client.post('/ai-gateway/voice/grammar-organize', body: {
        'action': action,
        'transcript': recording['text'] ?? original,
        'bookTitle': recording['bookTitle'] ?? '',
        'consentGranted': true,
      });
      final proposed = (res is Map<String, dynamic>
              ? (res['processedText'] ?? res['summary'])?.toString()
              : null) ??
          '';
      if (!mounted || proposed.isEmpty) return;

      final accept = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('Proposed ${action.toLowerCase()} update'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(proposed, style: const TextStyle(fontSize: 14)),
                const SizedBox(height: 10),
                const Text(
                  'Your original audio & raw transcript remain preserved.',
                  style: TextStyle(fontSize: 11, color: Colors.black54),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('Keep Current')),
            FilledButton(
                onPressed: () => Navigator.of(ctx).pop(true),
                child: const Text('Accept')),
          ],
        ),
      );
      if (accept == true && mounted) {
        final prefs = await AccountPreferences.getInstance();
        recording['rawText'] ??= original;
        recording['text'] = proposed;
        await prefs.setStringList(
          _key,
          [for (final item in _recordings) jsonEncode(item)],
        );
        if (mounted) {
          setState(() {
            if (identical(_recordings.firstOrNull, recording)) {
              _transcript = proposed;
            }
          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _notice = 'AI processing unavailable: $e');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
      unawaited(_publishVoiceWidget());
    }
  }

  Future<void> _play(String path) async {
    if (_active || _busy) return;
    final revision = ++_playRevision;
    try {
      if (_playing == path) {
        await _player.pause();
        if (mounted) setState(() => _playing = null);
        return;
      }
      if (_loadedRecording != path) {
        await _player.setFilePath(path);
        if (!mounted || revision != _playRevision) return;
        _loadedRecording = path;
      } else if (_player.processingState == ProcessingState.completed) {
        await _player.seek(Duration.zero);
      }
      if (!mounted || revision != _playRevision) return;
      setState(() => _playing = path);
      await _player.play();
      if (mounted && revision == _playRevision && _playing == path)
        setState(() => _playing = null);
    } catch (_) {
      if (mounted && revision == _playRevision)
        setState(() {
          _playing = null;
          _loadedRecording = null;
          _notice = 'Could not play this recording.';
        });
    }
  }

  @override
  void dispose() {
    _clock?.cancel();
    _elapsed.stop();
    if (_supported) {
      _channel.setMethodCallHandler(null);
      if (_active) unawaited(_channel.invokeMethod<void>('discard'));
    }
    unawaited(_player.dispose());
    super.dispose();
  }

  static const _canvas = Color(0xFFF4F0FA);
  static const _ink = Color(0xFF2B234A);
  static const _lilac = Color(0xFF6C5CE7);

  @override
  Widget build(BuildContext context) {
    final router = GoRouter.maybeOf(context);
    final heading = Theme.of(context).textTheme.headlineSmall?.copyWith(
          color: _ink,
          fontWeight: FontWeight.w800,
        );
    return PopScope(
      canPop: router == null && !_active && !_busy,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop || _busy) return;
        if (_active) {
          final save = await showDialog<bool>(
            context: context,
            builder: (dialogContext) => AlertDialog(
              title: const Text('Save this recording?'),
              content: const Text('Finish and save to leave the recorder.'),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext, false),
                  child: const Text('Keep recording'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(dialogContext, true),
                  child: const Text('Save and exit'),
                ),
              ],
            ),
          );
          if (!mounted || save != true) return;
          final priorCount = _recordings.length;
          await _stop();
          if (!mounted || _recordings.length <= priorCount) return;
        }
        if (router != null) {
          router.go('/home');
        } else if (mounted) {
          Navigator.of(context).pop();
        }
      },
      child: Scaffold(
        backgroundColor: _canvas,
        bottomNavigationBar: MediaQuery.sizeOf(context).width >= 850
            ? null
            : const SafeArea(
                top: false,
                child: ClayBottomNav(activeRoute: '/voice-recorder'),
              ),
        body: SafeArea(
          bottom: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
                    child: Row(
                      children: [
                        _clayIcon(
                          'Open menu',
                          Icons.menu_rounded,
                          () => Scaffold.maybeOf(context)?.openDrawer(),
                          raised: true,
                        ),
                        const SizedBox(width: 12),
                        Expanded(child: Text('Voice Recorder', style: heading)),
                        const SizedBox(width: 8),
                        if (_supported && !_active)
                          DecoratedBox(
                            decoration: _surface(primary: true, radius: 20),
                            child: TextButton.icon(
                              onPressed: _busy ? null : _start,
                              style: TextButton.styleFrom(
                                foregroundColor: const Color(0xFFFAF8FF),
                                disabledForegroundColor:
                                    const Color(0xFFDDD6FE),
                                minimumSize: const Size(48, 48),
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 13),
                              ),
                              icon: const Icon(Icons.mic_rounded, size: 21),
                              label: const Text('Record'),
                            ),
                          )
                        else if (_supported) ...[
                          _clayIcon(
                            _paused ? 'Resume recording' : 'Pause recording',
                            _paused
                                ? Icons.play_arrow_rounded
                                : Icons.pause_rounded,
                            _busy ? null : _togglePause,
                            raised: true,
                          ),
                          _clayIcon('Stop and save', Icons.stop_rounded,
                              _busy ? null : _stop),
                        ],
                      ],
                    ),
                  ),
                  if (_busy) const LinearProgressIndicator(color: _lilac),
                  Expanded(
                    child: ListView.builder(
                      padding: const EdgeInsets.fromLTRB(20, 10, 20, 22),
                      itemCount: _supported ? _recordings.length + 1 : 1,
                      itemBuilder: (context, index) {
                        if (index != 0) {
                          return _recordingCard(
                              context, _recordings[index - 1]);
                        }
                        if (!_supported) {
                          return const Text(
                            'Voice Recorder is available in the Booklynn mobile app.',
                          );
                        }
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (_notice case final message?)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 14),
                                child: Text(message,
                                    style: TextStyle(
                                      color:
                                          Theme.of(context).colorScheme.error,
                                    )),
                              ),
                            if (_active)
                              Container(
                                margin: const EdgeInsets.only(bottom: 20),
                                padding: const EdgeInsets.all(16),
                                decoration: _surface(),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                        _paused
                                            ? 'Recording paused'
                                            : 'Live transcript',
                                        style: heading?.copyWith(fontSize: 18)),
                                    const SizedBox(height: 8),
                                    Text(
                                      AudiobookDurationUtils.formatDuration(
                                          _elapsed.elapsed),
                                      semanticsLabel: 'Recording duration',
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium,
                                    ),
                                    const SizedBox(height: 8),
                                    _transcriptText(_transcript.isEmpty
                                        ? (_paused ? 'Paused' : 'Listening…')
                                        : _transcript),
                                  ],
                                ),
                              ),
                            Padding(
                              padding: const EdgeInsets.only(bottom: 14),
                              child: Row(
                                children: [
                                  Expanded(
                                      child: Text('Saved recordings',
                                          style: heading)),
                                  _clayIcon(
                                      _hidePreviews
                                          ? 'Show transcript previews on Home Screen'
                                          : 'Hide transcript previews on Home Screen',
                                      _hidePreviews
                                          ? Icons.visibility_off_rounded
                                          : Icons.visibility_rounded,
                                      _toggleHidePreviews),
                                  const ExcludeSemantics(
                                    child: Row(
                                      children: [
                                        Icon(Icons.auto_awesome_rounded,
                                            color: Color(0xFFFF9E7D), size: 19),
                                        SizedBox(width: 6),
                                        Icon(Icons.star_rounded,
                                            color: Color(0xFF8BD3C7), size: 17),
                                        SizedBox(width: 4),
                                        Icon(Icons.star_rounded,
                                            color: Color(0xFFFFD166), size: 12),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (_recordings.isEmpty && !_active)
                              Container(
                                padding: const EdgeInsets.all(16),
                                decoration: _surface(),
                                child: _transcriptText(
                                    'Tap Record to save your first voice note.'),
                              ),
                          ],
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _recordingCard(BuildContext context, Map<String, String> recording) {
    final text = recording['text'] ?? '';
    final path = recording['path'];
    final duration = int.tryParse(recording['durationMs'] ?? '');
    final playing = _playing == path && path != null;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 17),
      decoration: _surface(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _clayIcon(
                  playing ? 'Pause' : 'Play recording',
                  playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                  _active || _busy || path == null ? null : () => _play(path)),
              Expanded(
                child: Text(
                  [
                    _date(context, recording['date']),
                    if (duration != null)
                      AudiobookDurationUtils.formatDuration(
                          Duration(milliseconds: duration)),
                  ].join(' · '),
                  style:
                      const TextStyle(color: _ink, fontWeight: FontWeight.w600),
                ),
              ),
              _clayIcon('Rename recording', Icons.drive_file_rename_outline_rounded,
                  _busy ? null : () => _renameRecording(recording)),
              _clayIcon('Delete recording', Icons.delete_outline_rounded,
                  _busy ? null : () => _deleteRecording(recording)),
              _clayIcon('Edit transcript', Icons.edit_rounded,
                  _active || _busy ? null : () => _editTranscript(recording)),
              if (text.trim().isNotEmpty) ...[
                _clayIcon('Copy transcript', Icons.copy_rounded,
                    () => _copyTranscript(text)),
                _clayIcon('Share transcript', Icons.share_rounded,
                    () => _shareTranscript(text)),
                _clayIcon('AI Grammar', Icons.spellcheck_rounded,
                    _busy ? null : () => _runAiTool(recording, 'GRAMMAR')),
                _clayIcon('AI Organize', Icons.auto_awesome_rounded,
                    _busy ? null : () => _runAiTool(recording, 'ORGANIZE')),
                _clayIcon('AI Summarize', Icons.summarize_rounded,
                    _busy ? null : () => _runAiTool(recording, 'SUMMARIZE')),
              ],
            ],
          ),
          const SizedBox(height: 4),
          _transcriptText(text.isEmpty ? 'No transcript available.' : text),
        ],
      ),
    );
  }

  Widget _transcriptText(String text) => SelectableText(
        text,
        style: const TextStyle(color: _ink, fontSize: 16, height: 1.4),
      );

  Widget _clayIcon(String label, IconData icon, VoidCallback? onPressed,
      {bool raised = false}) {
    return DecoratedBox(
      decoration:
          raised ? _surface(radius: 24, tinted: true) : const BoxDecoration(),
      child: IconButton(
        tooltip: label,
        onPressed: onPressed,
        color: const Color(0xFF6455AE),
        constraints: const BoxConstraints.tightFor(width: 44, height: 48),
        icon: Icon(icon, shadows: const [
          Shadow(color: Color(0x50574B98), offset: Offset(0, 2), blurRadius: 3),
        ]),
      ),
    );
  }

  BoxDecoration _surface({
    bool primary = false,
    bool tinted = false,
    double radius = 24,
  }) {
    final colors = primary
        ? const [Color(0xFF8477EE), _lilac, Color(0xFF5748C6)]
        : tinted
            ? const [Color(0xFFF4F0FA), Color(0xFFDDD6FE), Color(0xFFCBC0F3)]
            : const [Color(0xFFFFFDFF), Color(0xFFFAF8FF), Color(0xFFEAE4F7)];
    return BoxDecoration(
      borderRadius: BorderRadius.circular(radius),
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: colors,
      ),
      boxShadow: [
        BoxShadow(
          color: primary ? const Color(0x666052B1) : const Color(0x385D507E),
          blurRadius: 11,
          offset: const Offset(2, 5),
        ),
        const BoxShadow(
          color: Color(0xBBFFFFFF),
          blurRadius: 5,
          offset: Offset(-2, -2),
        ),
      ],
    );
  }

  String _date(BuildContext context, String? value) {
    final date = DateTime.tryParse(value ?? '')?.toLocal();
    if (date == null) return 'Recording';
    final localizations = MaterialLocalizations.of(context);
    return '${localizations.formatMediumDate(date)} · ${localizations.formatTimeOfDay(TimeOfDay.fromDateTime(date), alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context))}';
  }
}
