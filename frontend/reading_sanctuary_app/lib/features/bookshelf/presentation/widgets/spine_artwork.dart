import 'dart:ui' as ui;
import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb;
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../widgets/spine_crop_dialog.dart';
import '../../application/r02_spine_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:reading_sanctuary_app/core/account_preferences.dart';

import '../../../../shared/models/book.dart';

String _key(String id) => 'booklynn_spine_artwork:$id';

final spineArtworkProvider =
    FutureProvider.autoDispose.family<Uint8List?, String>((ref, id) async {
  final value = (await AccountPreferences.getInstance()).getString(_key(id));
  return value == null ? null : base64Decode(value);
});

Future<void> showSpineArtworkDialog(
    BuildContext context, WidgetRef ref, Book book) async {
  final art = await showDialog<Uint8List>(
    context: context,
    builder: (_) => _SpineDialog(book: book),
  );
  if (art == null || !context.mounted) return;
  await (await AccountPreferences.getInstance())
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
        _notice =
            'Could not complete this action. Check your connection or try another image.';
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String get _query => [
        widget.book.title,
        widget.book.author,
        if (widget.book.isbn?.isNotEmpty == true) widget.book.isbn!,
        'book spine',
      ].join(' ');

  Future<void> _generateDesignedFallback() => _run(() async {
        final service = R02SpineService();
        final bytes = await service.generateDesignedSpine(widget.book);
        if (!mounted) return;
        setState(() {
          _art = bytes;
          _notice =
              'Stage D Designed Spine ready (clearly labeled as designed artwork; replace with genuine edition photo anytime).';
        });
      });

  Future<void> _searchWeb() => _run(() async {
        final launched = await launchUrl(
            Uri.https('www.google.com', '/search', {
              'q': _query,
              'tbm': 'isch',
            }),
            mode: LaunchMode.externalApplication);
        if (!launched) throw StateError('Image search could not be opened');
      });

  Future<void> _search() => _run(() async {
        _results = [];
        _notice = 'Looking for spine images on Wikimedia Commons…';
        final uri = Uri.https('commons.wikimedia.org', '/w/api.php', {
          'action': 'query',
          'format': 'json',
          'generator': 'search',
          'gsrsearch': '${widget.book.title} ${widget.book.author} spine',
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
        _notice = _results.isEmpty
            ? 'Wikimedia Commons returned no matches. Try Google Images to broaden the search.'
            : 'Select an image to crop it.';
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
        await _acceptImage(bytes);
      });

  Future<void> _takePhoto() => _run(() async {
        final bytes =
            await const MethodChannel('reading_sanctuary/reader_speech')
                .invokeMethod<Uint8List>('takeSpinePhoto');
        if (bytes != null) await _acceptImage(bytes);
      });

  Future<void> _acceptImage(Uint8List bytes) async {
    if (!mounted) return;
    if (bytes.length > 32 * 1024 * 1024) throw StateError('Image too large');
    final descriptorBuffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    try {
      final descriptor = await ui.ImageDescriptor.encoded(descriptorBuffer);
      try {
        final codec = await descriptor.instantiateCodec(
          targetWidth:
              descriptor.width >= descriptor.height && descriptor.width > 2600
                  ? 2600
                  : null,
          targetHeight:
              descriptor.height > descriptor.width && descriptor.height > 2600
                  ? 2600
                  : null,
        );
        try {
          final frame = await codec.getNextFrame();
          try {
            if (!mounted) return;
            final crop = await showDialog<Uint8List>(
              context: context,
              builder: (_) => SpineCropDialog(image: frame.image),
            );
            if (mounted && crop != null) _art = crop;
          } finally {
            frame.image.dispose();
          }
        } finally {
          codec.dispose();
        }
      } finally {
        descriptor.dispose();
      }
    } finally {
      descriptorBuffer.dispose();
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
                      onPressed: _busy ? null : _searchWeb,
                      child: const Text('Google Images')),
                  if (!kIsWeb &&
                      (defaultTargetPlatform == TargetPlatform.android ||
                          defaultTargetPlatform == TargetPlatform.iOS))
                    OutlinedButton(
                        onPressed: _busy ? null : _takePhoto,
                        child: const Text('Take photo')),
                  OutlinedButton(
                      onPressed: _busy ? null : _pick,
                      child: const Text('Choose photo')),
                  OutlinedButton(
                      onPressed: _busy ? null : _generateDesignedFallback,
                      child: const Text('Designed spine')),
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
