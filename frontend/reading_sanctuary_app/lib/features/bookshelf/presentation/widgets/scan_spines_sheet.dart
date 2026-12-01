import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../../../../shared/models/book.dart';
import '../../../../shared/services/providers.dart';
import '../../../audiobook/presentation/providers/audiobook_library_provider.dart';
import '../../../text_to_speech/presentation/providers/tts_provider.dart';
import 'spine_artwork.dart';

class ScanSpinesSheet extends ConsumerStatefulWidget {
  const ScanSpinesSheet({super.key});

  @override
  ConsumerState<ScanSpinesSheet> createState() => _ScanSpinesSheetState();
}

class _ScanSpinesSheetState extends ConsumerState<ScanSpinesSheet> {
  final _title = TextEditingController();
  final _author = TextEditingController();
  String? _raw;
  String? _message;
  bool _busy = true;
  List<(String, String)> _matches = [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _scan());
  }

  Future<void> _scan() async {
    if (!mounted) return;
    setState(() {
      _busy = true;
      _message = null;
      _matches = [];
    });
    try {
      final text =
          await ref.read(ttsServiceProvider).recognizeImage(camera: true);
      if (!mounted) return;
      final lines = (text ?? '')
          .split('\n')
          .map((line) => line.trim())
          .where((line) => line.isNotEmpty)
          .toList();
      _title.text = lines.firstOrNull ?? '';
      _author.text = lines
              .skip(1)
              .firstOrNull
              ?.replaceFirst(RegExp(r'^by\s+', caseSensitive: false), '') ??
          '';
      setState(() {
        _raw = text;
        if (text != null && lines.isEmpty)
          _message = 'No text found. Try a closer photo.';
      });
    } on PlatformException catch (error) {
      if (mounted)
        setState(() => _message = error.message ?? 'Could not read the photo.');
    } on MissingPluginException {
      if (mounted)
        setState(() =>
            _message = 'Camera text recognition is available on Android.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _lookup() async {
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final uri = Uri.https('openlibrary.org', '/search.json', {
        'title': _title.text.trim(),
        'limit': '5',
        'fields': 'title,author_name',
      });
      final response = await http.get(uri).timeout(const Duration(seconds: 8));
      if (response.statusCode != 200) throw StateError('Search unavailable');
      final docs = (jsonDecode(response.body) as Map)['docs'] as List;
      if (!mounted) return;
      setState(() {
        _matches = [
          for (final item in docs.whereType<Map>())
            if (item['title'] is String)
              (
                item['title'] as String,
                (item['author_name'] as List?)?.firstOrNull?.toString() ?? ''
              ),
        ];
        if (_matches.isEmpty) _message = 'No matching books found.';
      });
    } catch (_) {
      if (mounted)
        setState(() => _message =
            'Online lookup is unavailable. You can still edit and save the result.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() async {
    final title = _title.text.trim();
    final author = _author.text.trim();
    if (title.isEmpty || author.isEmpty) return;
    setState(() => _busy = true);
    try {
      final books = ref.read(catalogBooksProvider).valueOrNull ?? [];
      String key(String value) => value
          .toLowerCase()
          .replaceAll(RegExp(r'[^\p{L}\p{N}]', unicode: true), '');
      var book = books
          .where((book) =>
              key(book.title) == key(title) && key(book.author) == key(author))
          .firstOrNull;
      if (book == null) {
        book = Book(
          id: 'local_scan_${DateTime.now().microsecondsSinceEpoch}',
          title: title,
          author: author,
          genre: '',
          description: '',
          status: ReadingStatus.wantToRead,
          progress: 0,
          pages: 0,
          formats: const [],
          addedAt: DateTime.now(),
          coverColors: const [],
        );
        await ref.read(booksProvider.notifier).addBook(book);
      }
      if (!mounted) return;
      final selectedBook = book;
      await showSpineArtworkDialog(context, ref, selectedBook);
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (mounted)
        setState(() {
          _busy = false;
          _message = 'Could not save the book.';
        });
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _author.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SafeArea(
        child: Material(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
                20, 20, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Scan Spines',
                    style: Theme.of(context).textTheme.headlineSmall),
                const Text(
                    'Photograph one spine or cover. Review the detected title and author before adding it to Library.'),
                if (_busy) const LinearProgressIndicator(),
                if (_message != null) Text(_message!),
                TextField(
                    controller: _title,
                    enabled: !_busy,
                    decoration: const InputDecoration(labelText: 'Title'),
                    onChanged: (_) => setState(() {})),
                TextField(
                    controller: _author,
                    enabled: !_busy,
                    decoration: const InputDecoration(labelText: 'Author'),
                    onChanged: (_) => setState(() {})),
                if (_raw?.isNotEmpty ?? false)
                  ExpansionTile(
                      title: const Text('Detected text'),
                      children: [SelectableText(_raw!)]),
                for (final (title, author) in _matches)
                  ListTile(
                      title: Text(title),
                      subtitle: Text(author),
                      onTap: _busy
                          ? null
                          : () => setState(() {
                                _title.text = title;
                                _author.text = author;
                              })),
                Wrap(
                  spacing: 8,
                  children: [
                    OutlinedButton.icon(
                        onPressed: _busy ? null : _scan,
                        icon: const Icon(Icons.camera_alt_outlined),
                        label: const Text('Take photo')),
                    OutlinedButton(
                        onPressed: _busy || _title.text.trim().isEmpty
                            ? null
                            : _lookup,
                        child: const Text('Look up book')),
                    FilledButton(
                        onPressed: _busy ||
                                _title.text.trim().isEmpty ||
                                _author.text.trim().isEmpty
                            ? null
                            : _save,
                        child: const Text('Add to Library')),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
}
