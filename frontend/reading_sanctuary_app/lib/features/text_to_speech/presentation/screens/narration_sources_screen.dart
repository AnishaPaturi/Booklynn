import 'document_workspace_screen.dart';
import 'voiceover_studio_screen.dart';
import 'meeting_notes_screen.dart';
import 'package:flutter/foundation.dart';
import 'voice_writing_screen.dart';
import 'podcast_studio_screen.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/services/narration_import_service.dart';

class NarrationSourcesScreen extends StatefulWidget {
  const NarrationSourcesScreen({super.key});

  @override
  State<NarrationSourcesScreen> createState() => _NarrationSourcesScreenState();
}

class _NarrationSourcesScreenState extends State<NarrationSourcesScreen> {
  final _service = NarrationImportService();
  late Future<List<SavedNarrationSource>> _sources = _service.list();
  bool _busy = false;

  Future<void> _import(Future<SavedNarrationSource?> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final source = await action();
      if (!mounted || source == null) return;
      setState(() => _sources = _service.list());
      context.push('/audiobooks/read-aloud/${source.id}');
    } catch (error) {
      if (mounted) {
        final message = error is FormatException
            ? error.message
            : 'Could not import this source. Check the file or link and try again.';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(message)),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<SavedNarrationSource?> _pickFile() async {
    final selection = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['txt', 'xlsx'],
      withData: true,
    );
    if (selection == null) return null;
    final file = selection.files.single;
    final bytes = file.bytes;
    if (bytes == null) throw const FormatException('Could not read the file.');
    return _service.importFile(file.name, bytes);
  }

  Future<void> _showInput({required bool link}) async {
    var title = '';
    var content = '';
    final input = await showDialog<(String, String)>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(link ? 'Import a webpage' : 'Paste notes or email'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!link)
                TextField(
                    onChanged: (value) => title = value,
                    decoration: const InputDecoration(labelText: 'Title')),
              TextField(
                onChanged: (value) => content = value,
                autofocus: true,
                keyboardType:
                    link ? TextInputType.url : TextInputType.multiline,
                minLines: link ? 1 : 4,
                maxLines: link ? 1 : 8,
                decoration: InputDecoration(
                    labelText:
                        link ? 'HTTP or HTTPS link' : 'Text to read aloud'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, (title, content)),
            child: const Text('Import'),
          ),
        ],
      ),
    );
    if (!mounted || input == null) return;
    await _import(() => link
        ? _service.importLink(input.$2)
        : _service.add(title: input.$1, text: input.$2, type: 'Pasted text'));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Text('Read-aloud sources'),
          actions: [
            if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android)
              IconButton(
                tooltip: 'Podcast studio',
                icon: const Icon(Icons.podcasts),
                onPressed: () => Navigator.of(context).push<void>(
                  MaterialPageRoute(
                      builder: (_) => const PodcastStudioScreen()),
                ),
              ),
            if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android)
              IconButton(
                tooltip: 'Voice writing',
                icon: const Icon(Icons.mic),
                onPressed: () async {
                  await Navigator.of(context).push<void>(MaterialPageRoute(
                    builder: (_) => const VoiceWritingScreen(),
                  ));
                  if (mounted) setState(() => _sources = _service.list());
                },
              ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (_busy) const LinearProgressIndicator(),
            if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android)
              ListTile(
                leading: const Icon(Icons.description_outlined),
                title: const Text('Document workspace'),
                subtitle: const Text(
                    'Dictate, search documents, and generate drafts'),
                onTap: _busy
                    ? null
                    : () async {
                        await Navigator.of(context).push<void>(
                          MaterialPageRoute(
                              builder: (_) => const DocumentWorkspaceScreen()),
                        );
                        if (mounted) setState(() => _sources = _service.list());
                      },
              ),
            if (kIsWeb)
              ListTile(
                leading: const Icon(Icons.movie_creation_outlined),
                title: const Text('Video Studio'),
                subtitle:
                    const Text('Edit a video timeline and export a video'),
                onTap: () => launchUrl(
                  Uri.base.resolve('video_studio.html'),
                  webOnlyWindowName: '_self',
                ),
              ),
            if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android)
              ListTile(
                leading: const Icon(Icons.graphic_eq),
                title: const Text('Voiceover studio'),
                subtitle:
                    const Text('Edit narration blocks and export a WAV file'),
                onTap: _busy
                    ? null
                    : () => Navigator.of(context).push<void>(
                          MaterialPageRoute(
                              builder: (_) => const VoiceoverStudioScreen()),
                        ),
              ),
            if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android)
              ListTile(
                leading: const Icon(Icons.groups_outlined),
                title: const Text('Meeting notes'),
                subtitle: const Text(
                    'Capture a transcript, generate a recap, and ask questions'),
                onTap: _busy
                    ? null
                    : () => Navigator.of(context).push<void>(
                          MaterialPageRoute(
                              builder: (_) => const MeetingNotesScreen()),
                        ),
              ),
            ListTile(
              leading: const Icon(Icons.upload_file_outlined),
              title: const Text('Import TXT or XLSX'),
              subtitle: const Text('Plain text and Excel workbooks'),
              onTap: _busy ? null : () => _import(_pickFile),
            ),
            ListTile(
              leading: const Icon(Icons.link),
              title: const Text('Import webpage or article'),
              onTap: _busy ? null : () => _showInput(link: true),
            ),
            ListTile(
              leading: const Icon(Icons.content_paste),
              title: const Text('Paste notes or email'),
              onTap: _busy ? null : () => _showInput(link: false),
            ),
            const Divider(),
            Text('Saved sources',
                style: Theme.of(context).textTheme.titleMedium),
            FutureBuilder<List<SavedNarrationSource>>(
              future: _sources,
              builder: (context, snapshot) {
                if (!snapshot.hasData) {
                  return snapshot.hasError
                      ? const Padding(
                          padding: EdgeInsets.all(16),
                          child: Text('Could not load saved sources.'))
                      : const Center(child: CircularProgressIndicator());
                }
                final sources = snapshot.requireData;
                if (sources.isEmpty) {
                  return const Padding(
                      padding: EdgeInsets.all(16),
                      child: Text('No sources imported yet.'));
                }
                return Column(
                  children: [
                    for (final source in sources)
                      ListTile(
                        leading: const Icon(Icons.description_outlined),
                        title: Text(source.title),
                        subtitle: Text(source.type),
                        onTap: () =>
                            context.push('/audiobooks/read-aloud/${source.id}'),
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      );
}
