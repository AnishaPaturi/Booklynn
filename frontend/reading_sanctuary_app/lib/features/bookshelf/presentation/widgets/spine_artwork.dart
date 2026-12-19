import 'dart:convert';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:reading_sanctuary_app/core/account_preferences.dart';
import 'package:reading_sanctuary_app/core/network/network_providers.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../shared/models/book.dart';
import '../../application/r02_spine_service.dart';
import '../widgets/spine_crop_dialog.dart';

String _key(String id) => 'booklynn_spine_artwork:$id';
String _backKey(String id) => 'booklynn_back_artwork:$id';
String _sourceKey(String id) => 'booklynn_spine_source_v1:$id';

/// Tracks provenance (`user_upload`, `shared_catalogue`, `auto_discovered`, `designed_fallback`).
final spineSourceProvider =
    FutureProvider.autoDispose.family<String, String>((ref, id) async {
  final prefs = await AccountPreferences.getInstance();
  final savedSource = prefs.getString(_sourceKey(id));
  if (savedSource != null && savedSource.isNotEmpty) return savedSource;
  final hasArtwork = prefs.getString(_key(id))?.isNotEmpty == true;
  return hasArtwork ? 'user_upload' : 'designed_fallback';
});

final spineArtworkProvider =
    FutureProvider.autoDispose.family<Uint8List?, String>((ref, id) async {
  final prefs = await AccountPreferences.getInstance();
  final value = prefs.getString(_key(id));
  if (value != null && value.isNotEmpty) {
    return base64Decode(value);
  }
  if (R02SpineService.isSyncableBookId(id)) {
    final service = R02SpineService(apiClient: ref.read(apiClientProvider));
    final remote =
        await service.fetchRemoteJacketSide(bookId: id, side: 'spine');
    if (remote != null && remote.isNotEmpty) {
      await prefs.setString(_key(id), base64Encode(remote));
      await prefs.setString(_sourceKey(id), 'user_upload');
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
    final remote =
        await service.fetchRemoteJacketSide(bookId: id, side: 'back');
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
  final prefs = await AccountPreferences.getInstance();
  await prefs.setString(_key(book.id), base64Encode(result.bytes));
  await prefs.setString(_sourceKey(book.id), result.sourceKind);
  if (context.mounted) {
    ref.invalidate(spineArtworkProvider(book.id));
    ref.invalidate(spineSourceProvider(book.id));
  }

  final service = R02SpineService(apiClient: ref.read(apiClientProvider));
  await service.uploadJacketSide(
    book: book,
    imageBytes: result.bytes,
    side: 'spine',
  );
  if (result.shareWithCommunity && !result.isDesignedFallback) {
    await service.shareSpineToCatalogue(
      book: book,
      imageBytes: result.bytes,
      optInConfirmed: true,
    );
  }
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
  final String sourceKind;
  final bool editionVerified;
  final bool isDesignedFallback;
  final String sourceLabel;
  final bool shareWithCommunity;

  const _SpineSelectionResult({
    required this.bytes,
    required this.stage,
    required this.sourceKind,
    required this.editionVerified,
    required this.isDesignedFallback,
    required this.sourceLabel,
    this.shareWithCommunity = false,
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
  String _sourceKind = 'user_upload';
  bool _confirmedArtwork = false;
  bool _editionVerified = false;
  bool _isDesignedFallback = false;
  String _sourceLabel = 'User image';
  bool _shareWithCommunity = false;
  bool _busy = false;
  String? _notice;

  String? get _validIsbn =>
      R02SpineService.normalizeValidIsbn(widget.book.isbn);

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
          _confirmedArtwork = false;
          _art = bytes;
          _stage = 'STAGE_D_DESIGNED';
          _sourceKind = 'designed_fallback';
          _editionVerified = false;
          _isDesignedFallback = true;
          _shareWithCommunity = false;
          _sourceLabel = 'Booklynn Designed Spine';
          _notice =
              'Designed fallback spine ready (generated from your book cover palette & title; replace with a real photo anytime).';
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
        _notice = 'Searching shared ISBN catalogue & clean Commons sourcesâ€¦';
        final found = await widget.service.discoverVerifiedSpines(widget.book);
        if (!mounted) return;
        setState(() {
          _results = found;
          final verifiedCount = found.where((c) => c.editionVerified).length;
          _notice = found.isEmpty
              ? 'No spine candidates found (document scans excluded). Crop your own photo with 4 corners or use Designed fallback.'
              : verifiedCount > 0
                  ? 'Found $verifiedCount spine and ISBN metadata match(es) and ${found.length - verifiedCount} candidate(s).'
                  : 'Found ${found.length} unverified image(s) (front cover/ISBN alone is not marked verified). Tap to crop.';
        });
      });

  Future<void> _download(R02SpineDiscoveryCandidate candidate) =>
      _run(() async {
        final bytes =
            await widget.service.downloadCandidateBytes(candidate.imageUrl);
        if (candidate.isSharedCatalogue) {
          if (!mounted) return;
          setState(() {
            _confirmedArtwork = false;
            _art = bytes;
            _stage = 'STAGE_A_AUTO';
            _sourceKind = 'shared_catalogue';
            _editionVerified = candidate.editionVerified;
            _isDesignedFallback = false;
            _shareWithCommunity = false;
            _sourceLabel = candidate.sourceLabel;
            _notice =
                'Community ISBN match. Check the artwork before applying.';
          });
          return;
        }
        await _acceptImage(
          bytes,
          stage: candidate.editionVerified ? 'STAGE_A_AUTO' : 'STAGE_C_IMAGE',
          sourceKind:
              candidate.editionVerified ? 'auto_discovered' : 'user_upload',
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
          sourceKind: 'user_upload',
          editionVerified: false,
          sourceLabel: 'User upload (perspective crop)',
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
            sourceKind: 'user_upload',
            editionVerified: false,
            sourceLabel: 'Camera photo (perspective crop)',
          );
        }
      });

  Future<void> _acceptImage(
    Uint8List bytes, {
    required String stage,
    required String sourceKind,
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
                _confirmedArtwork = false;
                _art = crop;
                _stage = stage;
                _sourceKind = sourceKind;
                _editionVerified = editionVerified;
                _isDesignedFallback = false;
                _sourceLabel = sourceLabel;
                _notice = editionVerified
                    ? 'ISBN metadata matches. Check the crop before applying.'
                    : 'Private spine crop ready to apply ($sourceLabel).';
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
  Widget build(BuildContext context) {
    final validIsbn = _validIsbn;
    final canShareOptIn = _art != null &&
        !_isDesignedFallback &&
        _sourceKind == 'user_upload' &&
        validIsbn != null;

    return AlertDialog(
      title: const Text('Spine Extraction & Artwork'),
      content: SizedBox(
        width: 440,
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
                'Use 4-corner perspective warp on a spine photo, check the shared ISBN catalogue, or generate a designed fallback.',
                style: TextStyle(fontSize: 12.5),
              ),
              const SizedBox(height: 10),
              Wrap(spacing: 8, runSpacing: 6, children: [
                OutlinedButton(
                    onPressed: _busy ? null : _pick,
                    child: const Text('Upload & 4-Corner Crop')),
                if (!kIsWeb &&
                    (defaultTargetPlatform == TargetPlatform.android ||
                        defaultTargetPlatform == TargetPlatform.iOS))
                  OutlinedButton(
                      onPressed: _busy ? null : _takePhoto,
                      child: const Text('Take photo (Stage B)')),
                OutlinedButton(
                    onPressed: _busy ? null : _search,
                    child: const Text('Find online (Stage A)')),
                OutlinedButton(
                    onPressed: _busy ? null : _searchWeb,
                    child: const Text('Google Images')),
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
                        '$_stage Â· $_sourceKind Â· ${_editionVerified ? "ISBN metadata match" : _isDesignedFallback ? "Designed Fallback" : _sourceKind == 'shared_catalogue' ? "Community upload" : "Private Crop"}',
                        style: const TextStyle(
                            fontSize: 11, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
                if (!_isDesignedFallback)
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: _confirmedArtwork,
                    title: Text(validIsbn == null
                        ? 'I checked the full spine and edition manually. This book has no valid ISBN.'
                        : 'I checked that the complete spine matches my edition (ISBN $validIsbn).'),
                    onChanged: _busy
                        ? null
                        : (v) => setState(() => _confirmedArtwork = v ?? false),
                  ),
                if (!_isDesignedFallback && _sourceKind == 'user_upload')
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    value: canShareOptIn && _shareWithCommunity,
                    onChanged: canShareOptIn
                        ? (v) =>
                            setState(() => _shareWithCommunity = v ?? false)
                        : null,
                    title: Text(
                      validIsbn != null
                          ? 'Share spine with community by ISBN ($validIsbn)'
                          : 'Share publicly by ISBN (valid ISBN required)',
                      style: const TextStyle(fontSize: 12.5),
                    ),
                    subtitle: Text(
                      validIsbn != null
                          ? 'Private by default. Only shared if you opt in.'
                          : 'Add a valid ISBN-10 or ISBN-13 on this book to opt in; this crop stays private.',
                      style: const TextStyle(fontSize: 11),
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
                            c.isSharedCatalogue
                                ? 'ISBN Match'
                                : (c.editionVerified
                                    ? 'ISBN match'
                                    : 'Candidate'),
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
            onPressed: () => Navigator.pop(context), child: const Text('Skip')),
        FilledButton(
          onPressed: _busy ||
                  _art == null ||
                  (!_isDesignedFallback && !_confirmedArtwork)
              ? null
              : () => Navigator.pop(
                    context,
                    _SpineSelectionResult(
                      bytes: _art!,
                      stage: _stage,
                      sourceKind: _sourceKind,
                      editionVerified: _editionVerified,
                      isDesignedFallback: _isDesignedFallback,
                      sourceLabel: _sourceLabel,
                      shareWithCommunity: canShareOptIn && _shareWithCommunity,
                    ),
                  ),
          child: const Text('Use this spine'),
        ),
      ],
    );
  }
}
