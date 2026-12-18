import 'dart:convert';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:reading_sanctuary_app/core/account_preferences.dart';
import 'package:reading_sanctuary_app/core/network/network_providers.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../shared/models/book.dart';
import '../../application/r02_spine_service.dart';
import '../widgets/spine_crop_dialog.dart';

String _key(String id) => 'booklynn_spine_artwork:$id';
String _backKey(String id) => 'booklynn_back_artwork:$id';

final spineArtworkProvider =
    FutureProvider.autoDispose.family<Uint8List?, String>((ref, id) async {
  final prefs = await AccountPreferences.getInstance();
  final value = prefs.getString(_key(id));
  if (value != null && value.isNotEmpty) {
    return base64Decode(value);
  }
  if (R02SpineService.isSyncableBookId(id)) {
    final service = R02SpineService(apiClient: ref.read(apiClientProvider));
    final remote = await service.fetchRemoteJacketSide(bookId: id, side: 'spine');
    if (remote != null && remote.isNotEmpty) {
      await prefs.setString(_key(id), base64Encode(remote));
      return remote;
    }
  }
  return null;
});

final backCoverArtworkProvider =
    FutureProvider.autoDispose.family<Uint8List?, String>((ref, id) async {
  final prefs = await AccountPreferences.getInstance();
  final value = prefs.getString(_backKey(id));
  if (value != null && value.isNotEmpty) {
    return base64Decode(value);
  }
  if (R02SpineService.isSyncableBookId(id)) {
    final service = R02SpineService(apiClient: ref.read(apiClientProvider));
    final remote = await service.fetchRemoteJacketSide(bookId: id, side: 'back');
    if (remote != null && remote.isNotEmpty) {
      await prefs.setString(_backKey(id), base64Encode(remote));
      return remote;
    }
  }
  return null;
});

Future<bool> showSpineArtworkDialog(
    BuildContext context, WidgetRef ref, Book book) async {
  final result = await showDialog<_SpineSelectionResult>(
    context: context,
    builder: (_) => _SpineDialog(
      book: book,
      service: R02SpineService(apiClient: ref.read(apiClientProvider)),
    ),
  );
  if (result == null || !context.mounted) return false;
  await (await AccountPreferences.getInstance())
      .setString(_key(book.id), base64Encode(result.bytes));
  if (context.mounted) ref.invalidate(spineArtworkProvider(book.id));

  final service = R02SpineService(apiClient: ref.read(apiClientProvider));
  await service.uploadJacketSide(
    book: book,
    imageBytes: result.bytes,
    side: 'spine',
  );
  await service.recordStageProvenance(
    book: book,
    stage: result.stage,
    editionVerified: result.editionVerified,
    isDesignedFallback: result.isDesignedFallback,
    sourceLabel: result.sourceLabel,
  );
  return true;
}

class _SpineSelectionResult {
  final Uint8List bytes;
  final String stage;
  final bool editionVerified;
  final bool isDesignedFallback;
  final String sourceLabel;

  const _SpineSelectionResult({
    required this.bytes,
    required this.stage,
    required this.editionVerified,
    required this.isDesignedFallback,
    required this.sourceLabel,
  });
}

class _SpineDialog extends StatefulWidget {
  const _SpineDialog({required this.book, required this.service});
  final Book book;
  final R02SpineService service;

  @override
  State<_SpineDialog> createState() => _SpineDialogState();
}

class _SpineDialogState extends State<_SpineDialog> {
  List<R02SpineDiscoveryCandidate> _results = [];
  Uint8List? _art;
  String _stage = 'STAGE_C_IMAGE';
  bool _editionVerified = false;
  bool _isDesignedFallback = false;
  String _sourceLabel = 'User image';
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
      if (mounted) {
        setState(() {
          _notice =
              'Could not complete this action. Check your connection or try another image.';
        });
      }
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
        final bytes = await widget.service.generateDesignedSpine(widget.book);
        if (!mounted) return;
        setState(() {
          _art = bytes;
          _stage = 'STAGE_D_DESIGNED';
          _editionVerified = false;
          _isDesignedFallback = true;
          _sourceLabel = 'Booklynn Designed Spine';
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
        _notice = 'Searching R02 Stage A verified spine sources…';
        final found = await widget.service.discoverVerifiedSpines(widget.book);
        if (!mounted) return;
        setState(() {
          _results = found;
          final verifiedCount = found.where((c) => c.editionVerified).length;
          _notice = found.isEmpty
              ? 'No online spine matches found. Use "Choose photo", "Take photo", or "Designed spine".'
              : verifiedCount > 0
                  ? 'Found $verifiedCount verified spine match(es) and ${found.length - verifiedCount} unverified candidate(s). Tap one to crop.'
                  : 'Found ${found.length} unverified image(s) (front cover/ISBN alone is not marked verified). Tap to crop the spine.';
        });
      });

  Future<void> _download(R02SpineDiscoveryCandidate candidate) =>
      _run(() async {
        final uri = Uri.parse(candidate.imageUrl);
        final response =
            await http.get(uri).timeout(const Duration(seconds: 12));
        if (response.statusCode != 200 ||
            response.bodyBytes.length > 6 * 1024 * 1024) {
          throw StateError('Image unavailable');
        }
        await _acceptImage(
          response.bodyBytes,
          stage: candidate.editionVerified ? 'STAGE_A_AUTO' : 'STAGE_C_IMAGE',
          editionVerified: candidate.editionVerified,
          sourceLabel: candidate.sourceLabel,
        );
      });

  Future<void> _pick() => _run(() async {
        final result = await FilePicker.platform
            .pickFiles(type: FileType.image, withData: true);
        final bytes = result?.files.single.bytes;
        if (bytes == null) return;
        await _acceptImage(
          bytes,
          stage: 'STAGE_C_IMAGE',
          editionVerified: false,
          sourceLabel: 'Uploaded image crop',
        );
      });

  Future<void> _takePhoto() => _run(() async {
        final bytes =
            await const MethodChannel('reading_sanctuary/reader_speech')
                .invokeMethod<Uint8List>('takeSpinePhoto');
        if (bytes != null) {
          await _acceptImage(
            bytes,
            stage: 'STAGE_B_PHOTO',
            editionVerified: false,
            sourceLabel: 'Physical book camera photo',
          );
        }
      });

  Future<void> _acceptImage(
    Uint8List bytes, {
    required String stage,
    required bool editionVerified,
    required String sourceLabel,
  }) async {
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
            if (mounted && crop != null) {
              setState(() {
                _art = crop;
                _stage = stage;
                _editionVerified = editionVerified;
                _isDesignedFallback = false;
                _sourceLabel = sourceLabel;
                _notice = editionVerified
                    ? 'R02 Verified Spine ready to apply.'
                    : 'Spine cropped and ready to apply ($sourceLabel).';
              });
            }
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
        title: const Text('R02 Spine Extraction & Artwork'),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  widget.book.title,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Extract a genuine spine from Stage A online search, Stage B/C photo crop, or Stage D designed spine.',
                  style: TextStyle(fontSize: 12.5),
                ),
                const SizedBox(height: 10),
                Wrap(spacing: 8, runSpacing: 6, children: [
                  OutlinedButton(
                      onPressed: _busy ? null : _search,
                      child: const Text('Find online (Stage A)')),
                  OutlinedButton(
                      onPressed: _busy ? null : _searchWeb,
                      child: const Text('Google Images')),
                  if (!kIsWeb &&
                      (defaultTargetPlatform == TargetPlatform.android ||
                          defaultTargetPlatform == TargetPlatform.iOS))
                    OutlinedButton(
                        onPressed: _busy ? null : _takePhoto,
                        child: const Text('Take photo (Stage B)')),
                  OutlinedButton(
                      onPressed: _busy ? null : _pick,
                      child: const Text('Choose photo (Stage C)')),
                  OutlinedButton(
                      onPressed: _busy ? null : _generateDesignedFallback,
                      child: const Text('Designed spine (Stage D)')),
                ]),
                if (_busy) ...[
                  const SizedBox(height: 10),
                  const LinearProgressIndicator(),
                ],
                if (_notice != null) ...[
                  const SizedBox(height: 8),
                  Text(_notice!, style: const TextStyle(fontSize: 12)),
                ],
                if (_art case final bytes?) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF3EEFC),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      children: [
                        Image.memory(
                          bytes,
                          height: 180,
                          fit: BoxFit.contain,
                          errorBuilder: (_, __, ___) =>
                              const Text('Image format could not be displayed.'),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '$_stage · ${_editionVerified ? "Verified Edition Spine" : _isDesignedFallback ? "Designed Fallback" : "Cropped Spine"}',
                          style: const TextStyle(
                              fontSize: 11, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
                ],
                if (_results.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final c in _results)
                      InkWell(
                        onTap: _busy ? null : () => _download(c),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              decoration: BoxDecoration(
                                border: Border.all(
                                  color: c.editionVerified
                                      ? Colors.green
                                      : Colors.grey.shade300,
                                  width: c.editionVerified ? 2 : 1,
                                ),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Image.network(
                                c.imageUrl,
                                width: 72,
                                height: 86,
                                fit: BoxFit.contain,
                                errorBuilder: (_, __, ___) =>
                                    const SizedBox.shrink(),
                              ),
                            ),
                            Text(
                              c.editionVerified ? 'Verified' : 'Candidate',
                              style: TextStyle(
                                fontSize: 10,
                                color: c.editionVerified
                                    ? Colors.green.shade700
                                    : Colors.black54,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ]),
                ],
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
                : () => Navigator.pop(
                      context,
                      _SpineSelectionResult(
                        bytes: _art!,
                        stage: _stage,
                        editionVerified: _editionVerified,
                        isDesignedFallback: _isDesignedFallback,
                        sourceLabel: _sourceLabel,
                      ),
                    ),
            child: const Text('Use this spine'),
          ),
        ],
      );
}
