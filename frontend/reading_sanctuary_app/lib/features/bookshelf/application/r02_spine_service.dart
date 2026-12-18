import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';

import '../../../../core/network/api_client.dart';
import '../../../../shared/models/book.dart';

class R02SpineDiscoveryCandidate {
  final String sourceLabel;
  final String imageUrl;
  final double confidence;
  final bool editionVerified;
  final bool isCoverOnlyReference;
  final String? matchedIsbn;

  const R02SpineDiscoveryCandidate({
    required this.sourceLabel,
    required this.imageUrl,
    required this.confidence,
    required this.editionVerified,
    this.isCoverOnlyReference = false,
    this.matchedIsbn,
  });
}

class R02SpineResult {
  final String stage; // STAGE_A_AUTO, STAGE_B_PHOTO, STAGE_C_IMAGE, STAGE_D_DESIGNED
  final Uint8List? spineBytes;
  final bool isDesignedFallback;
  final String sourceLabel;

  const R02SpineResult({
    required this.stage,
    this.spineBytes,
    required this.isDesignedFallback,
    required this.sourceLabel,
  });
}

/// R02 Edition-specific Spine Acquisition Pipeline (Stages A–D):
/// - Stage A: Automatic verified edition/spine discovery
/// - Stage B: Physical book photograph crop & normalization
/// - Stage C: Internet screenshot / image crop & normalization
/// - Stage D: High-quality designed fallback matching Booklynn typography
class R02SpineService {
  final ApiClient? apiClient;
  final http.Client _http;

  R02SpineService({this.apiClient, http.Client? httpClient})
      : _http = httpClient ?? http.Client();

  static final RegExp _uuidPattern = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  );

  static bool isSyncableBookId(String id) => _uuidPattern.hasMatch(id.trim());

  static bool _isStrictSpineMatch({
    required String candidateText,
    required String title,
    required String author,
  }) {
    final lower = candidateText.toLowerCase();
    final hasSpineWord =
        lower.contains('spine') || lower.contains('backstrip');
    if (!hasSpineWord) return false;

    final titleTokens = title
        .toLowerCase()
        .split(RegExp(r'[^a-z0-9]+'))
        .where((t) => t.length >= 3)
        .toList();
    if (titleTokens.isEmpty) return false;
    final matchedTitleTokens =
        titleTokens.where((t) => lower.contains(t)).length;
    final titleOk = matchedTitleTokens >= (titleTokens.length > 1 ? 2 : 1);

    final authorTokens = author
        .toLowerCase()
        .split(RegExp(r'[^a-z0-9]+'))
        .where((t) => t.length >= 3)
        .toList();
    final authorOk =
        authorTokens.isEmpty || authorTokens.any((t) => lower.contains(t));

    return titleOk && authorOk;
  }

  /// Stage A: Searches verified edition spine sources by Title + Author + ISBN.
  /// Never marks an ISBN or front cover alone as a verified spine.
  Future<List<R02SpineDiscoveryCandidate>> discoverVerifiedSpines(
      Book book) async {
    final out = <R02SpineDiscoveryCandidate>[];
    final seenUrls = <String>{};
    final cleanTitle = book.title.trim();
    final cleanAuthor = book.author.trim();
    final cleanIsbn = (book.isbn ?? '').replaceAll(RegExp(r'[^0-9Xx]'), '');
    final queries = <String>[
      '$cleanTitle $cleanAuthor book spine'.trim(),
      if (cleanIsbn.isNotEmpty) '$cleanIsbn book spine',
    ];

    for (final q in queries) {
      if (q.isEmpty) continue;
      try {
        final uri = Uri.https('commons.wikimedia.org', '/w/api.php', {
          'action': 'query',
          'format': 'json',
          'generator': 'search',
          'gsrsearch': q,
          'gsrnamespace': '6',
          'gsrlimit': '8',
          'prop': 'imageinfo',
          'iiprop': 'url|extmetadata',
          'iiurlwidth': '600',
          'origin': '*',
        });
        final resp = await _http.get(uri, headers: {
          'Api-User-Agent': 'Booklynn/1.0 (R02 Edition Spine Discovery)',
        }).timeout(const Duration(seconds: 10));

        if (resp.statusCode == 200) {
          final data = jsonDecode(resp.body) as Map<String, dynamic>;
          final pages = (data['query']?['pages'] as Map?)?.values ?? const [];
          for (final raw in pages) {
            if (raw is! Map) continue;
            final pageTitle = raw['title']?.toString() ?? '';
            final info = (raw['imageinfo'] as List?)?.firstOrNull as Map?;
            final url = (info?['thumburl'] ?? info?['url'])?.toString();
            if (url == null || url.isEmpty || !seenUrls.add(url)) continue;
            final parsedUri = Uri.tryParse(url);
            if (parsedUri == null ||
                parsedUri.scheme != 'https' ||
                parsedUri.host != 'upload.wikimedia.org') {
              continue;
            }
            final extMeta = info?['extmetadata'] as Map?;
            final desc = extMeta?['ImageDescription']?['value']?.toString() ?? '';
            final strictSpine = _isStrictSpineMatch(
              candidateText: '$pageTitle $desc',
              title: cleanTitle,
              author: cleanAuthor,
            );
            out.add(R02SpineDiscoveryCandidate(
              sourceLabel: 'Wikimedia Commons',
              imageUrl: url,
              confidence: strictSpine ? 0.88 : 0.45,
              editionVerified: strictSpine,
              matchedIsbn: cleanIsbn.isNotEmpty ? cleanIsbn : null,
            ));
          }
        }
      } catch (_) {}
    }

    // Sort verified spine candidates first
    out.sort((a, b) {
      if (a.editionVerified != b.editionVerified) {
        return a.editionVerified ? -1 : 1;
      }
      return b.confidence.compareTo(a.confidence);
    });
    return out;
  }

  /// Stage D: Renders a clean, crisp designed spine texture matching the book's
  /// title, author, series, and palette so every book looks sharp on wooden shelves
  /// and can always be replaced with genuine Stage A–C artwork later.
  Future<Uint8List> generateDesignedSpine(Book book) async {
    const width = 120.0;
    const height = 720.0;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);

    final c1 = book.coverColors.isNotEmpty
        ? book.coverColors.first
        : const Color(0xFF472C9E);
    final c2 = book.coverColors.length > 1
        ? book.coverColors[1]
        : const Color(0xFF281B45);

    final bgPaint = Paint()
      ..shader = ui.Gradient.linear(
        const Offset(0, 0),
        const Offset(width, 0),
        [c2, c1, c2],
        [0.0, 0.5, 1.0],
      );
    canvas.drawRect(const Rect.fromLTWH(0, 0, width, height), bgPaint);

    // Subtle cloth foil accent bands at top and bottom
    final goldPaint = Paint()..color = const Color(0xFFE7C26B);
    canvas.drawRect(const Rect.fromLTWH(10, 34, width - 20, 4), goldPaint);
    canvas.drawRect(
        const Rect.fromLTWH(10, height - 44, width - 20, 4), goldPaint);

    // Vertical spine title + author typography
    canvas.save();
    canvas.translate(width / 2, height / 2);
    canvas.rotate(math.pi / 2);

    final titlePainter = TextPainter(
      text: TextSpan(
        text: book.title.toUpperCase(),
        style: const TextStyle(
          color: Colors.white,
          fontSize: 22,
          fontWeight: FontWeight.w800,
          letterSpacing: 1.4,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: height * 0.62);
    titlePainter.paint(
      canvas,
      Offset(-height * 0.36, -titlePainter.height / 2),
    );

    final authorPainter = TextPainter(
      text: TextSpan(
        text: book.author.trim().isEmpty
            ? ''
            : book.author.trim().split(RegExp(r'\s+')).last.toUpperCase(),
        style: const TextStyle(
          color: Color(0xFFFFE4A8),
          fontSize: 16,
          fontWeight: FontWeight.w700,
          letterSpacing: 1.1,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout(maxWidth: height * 0.22);
    authorPainter.paint(
      canvas,
      Offset(height * 0.20, -authorPainter.height / 2),
    );

    canvas.restore();

    final pic = recorder.endRecording();
    final img = await pic.toImage(width.toInt(), height.toInt());
    try {
      final png = await img.toByteData(format: ui.ImageByteFormat.png);
      return png!.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes);
    } finally {
      img.dispose();
      pic.dispose();
    }
  }

  /// Persists a cropped spine (or back cover) image to the backend jacket endpoint
  /// when the user is signed in and the book has a valid backend UUID.
  Future<bool> uploadJacketSide({
    required Book book,
    required Uint8List imageBytes,
    String side = 'spine',
  }) async {
    final client = apiClient;
    if (client == null || !isSyncableBookId(book.id)) return false;
    final token = client.tokenProvider();
    if (token == null || token.isEmpty) return false;

    try {
      final uri = Uri.parse('${client.baseUrl}/library/${book.id}/jacket/$side');
      final req = http.MultipartRequest('POST', uri)
        ..headers['Authorization'] = 'Bearer $token'
        ..headers['Accept'] = 'application/json'
        ..files.add(http.MultipartFile.fromBytes(
          'file',
          imageBytes,
          filename: '${book.id}_$side.png',
          contentType: MediaType('image', 'png'),
        ));
      final streamed = await _http.send(req).timeout(const Duration(seconds: 20));
      return streamed.statusCode >= 200 && streamed.statusCode < 300;
    } catch (_) {
      return false;
    }
  }

  Future<Uint8List?> fetchRemoteJacketSide({
    required String bookId,
    String side = 'spine',
  }) async {
    final client = apiClient;
    if (client == null || !isSyncableBookId(bookId)) return null;
    final token = client.tokenProvider();
    if (token == null || token.isEmpty) return null;
    try {
      final uri = Uri.parse('${client.baseUrl}/library/$bookId/jacket/$side');
      final res = await _http.get(uri, headers: {
        'Authorization': 'Bearer $token',
      }).timeout(const Duration(seconds: 10));
      if (res.statusCode == 200 && res.bodyBytes.isNotEmpty) {
        return res.bodyBytes;
      }
    } catch (_) {}
    return null;
  }

  Future<void> recordStageProvenance({
    required Book book,
    required String stage,
    required bool editionVerified,
    required bool isDesignedFallback,
    required String sourceLabel,
  }) async {
    final client = apiClient;
    if (client == null || !isSyncableBookId(book.id)) return;
    try {
      await client.post('/shelves-studio/books/${book.id}/spine-job', body: {
        'stage': stage,
        'status': 'COMPLETED',
        'editionVerified': editionVerified,
        'sourceLabel': sourceLabel,
        'confidence': isDesignedFallback ? 0.65 : (editionVerified ? 0.95 : 0.72),
        'isDesignedFallback': isDesignedFallback,
        'diagnosticsJson': jsonEncode({
          'title': book.title,
          'author': book.author,
          'isbn': book.isbn,
        }),
      });
    } catch (_) {}
  }
}
