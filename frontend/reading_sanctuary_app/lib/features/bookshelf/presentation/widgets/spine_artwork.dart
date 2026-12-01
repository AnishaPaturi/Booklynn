import 'dart:ui' as ui;
import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../shared/models/book.dart';

String _key(String id) => 'booklynn_spine_artwork:$id';

final spineArtworkProvider =
    FutureProvider.autoDispose.family<Uint8List?, String>((ref, id) async {
  final value = (await SharedPreferences.getInstance()).getString(_key(id));
  return value == null ? null : base64Decode(value);
});

Future<void> showSpineArtworkDialog(
    BuildContext context, WidgetRef ref, Book book) async {
  final art = await showDialog<Uint8List>(
    context: context,
    builder: (_) => _SpineDialog(book: book),
  );
  if (art == null || !context.mounted) return;
  await (await SharedPreferences.getInstance())
      .setString(_key(book.id), base64Encode(art));
  if (context.mounted) ref.invalidate(spineArtworkProvider(book.id));
}

class _SpineDialog extends StatefulWidget {
  const _SpineDialog({required this.book});
  final Book book;

  @override
  State<_SpineDialog> createState() => _SpineDialogState();
}

class _SpineDialogState extends State<_SpineDialog> {
  List<Uri> _results = [];
  Uint8List? _art;
  bool _busy = false;
  String? _notice;

  Future<void> _run(Future<void> Function() operation) async {
    setState(() {
      _busy = true;
      _notice = null;
    });
    try {
      await operation();
    } catch (_) {
      if (mounted)
        _notice = 'Could not load an image. Try a photo from your device.';
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _search() => _run(() async {
        final uri = Uri.https('commons.wikimedia.org', '/w/api.php', {
          'action': 'query',
          'format': 'json',
          'generator': 'search',
          'gsrsearch': '${widget.book.title} ${widget.book.author} book spine',
          'gsrnamespace': '6',
          'gsrlimit': '6',
          'prop': 'imageinfo',
          'iiprop': 'url',
          'iiurlwidth': '450',
          'origin': '*',
        });
        final response = await http.get(uri, headers: {
          'Api-User-Agent': 'Booklynn/1.0 (book spine search)'
        }).timeout(const Duration(seconds: 10));
        if (response.statusCode != 200) throw StateError('Search failed');
        final json = jsonDecode(response.body) as Map;
        final pages = ((json['query'] as Map?)?['pages'] as Map?)?.values ?? [];
        _results = [
          for (final page in pages.whereType<Map>())
            if ((page['imageinfo'] as List?)?.firstOrNull case final Map info)
              if (Uri.tryParse(info['thumburl']?.toString() ?? '')
                  case final Uri image
                  when image.scheme == 'https' &&
                      image.host == 'upload.wikimedia.org')
                image,
        ];
        if (_results.isEmpty)
          _notice =
              'No images found for this edition. You can select your own spine photo.';
      });

  Future<void> _download(Uri uri) => _run(() async {
        final response =
            await http.get(uri).timeout(const Duration(seconds: 10));
        if (response.statusCode != 200 ||
            response.bodyBytes.length > 4 * 1024 * 1024) {
          throw StateError('Image unavailable');
        }
        await _acceptImage(response.bodyBytes);
      });

  Future<void> _pick() => _run(() async {
        final result = await FilePicker.platform
            .pickFiles(type: FileType.image, withData: true);
        final bytes = result?.files.single.bytes;
        if (bytes == null) return;
        if (bytes.length > 4 * 1024 * 1024) throw StateError('Image too large');
        await _acceptImage(bytes);
      });

  Future<void> _acceptImage(Uint8List bytes) async {
    final codec = await ui.instantiateImageCodec(bytes,
        targetHeight: 700, allowUpscaling: false);
    try {
      final frame = await codec.getNextFrame();
      try {
        final data =
            await frame.image.toByteData(format: ui.ImageByteFormat.png);
        if (data == null) throw StateError('Invalid image');
        if (mounted)
          _art =
              data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
      } finally {
        frame.image.dispose();
      }
    } finally {
      codec.dispose();
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Choose a spine image'),
        content: SizedBox(
          width: 400,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(widget.book.title),
                const Text(
                    'Check that the image shows the spine of your edition.'),
                Wrap(spacing: 8, children: [
                  OutlinedButton(
                      onPressed: _busy ? null : _search,
                      child: const Text('Find online')),
                  OutlinedButton(
                      onPressed: _busy ? null : _pick,
                      child: const Text('Choose photo')),
                ]),
                if (_busy) const LinearProgressIndicator(),
                if (_notice != null) Text(_notice!),
                if (_art case final bytes?)
                  Image.memory(bytes,
                      height: 180,
                      fit: BoxFit.contain,
                      errorBuilder: (_, __, ___) =>
                          const Text('Image format could not be displayed.')),
                if (_results.isNotEmpty)
                  Wrap(spacing: 6, runSpacing: 6, children: [
                    for (final uri in _results)
                      InkWell(
                        onTap: _busy ? null : () => _download(uri),
                        child: Image.network(uri.toString(),
                            width: 72,
                            height: 86,
                            fit: BoxFit.contain,
                            errorBuilder: (_, __, ___) =>
                                const SizedBox.shrink()),
                      ),
                  ]),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Skip')),
          FilledButton(
            onPressed: _busy || _art == null
                ? null
                : () => Navigator.pop(context, _art),
            child: const Text('Use this spine'),
          ),
        ],
      );
}
