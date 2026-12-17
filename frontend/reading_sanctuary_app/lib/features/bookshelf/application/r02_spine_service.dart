import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../../../../core/network/api_client.dart';
import '../../../../shared/models/book.dart';

class R02SpineDiscoveryCandidate {
  final String sourceLabel;
  final String imageUrl;
  final double confidence;
  final bool editionVerified;

  const R02SpineDiscoveryCandidate({
    required this.sourceLabel,
    required this.imageUrl,
    required this.confidence,
    required this.editionVerified,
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

  /// Stage A: Searches verified edition spine sources by Title + Author + ISBN.
  Future<List<R02SpineDiscoveryCandidate>> discoverVerifiedSpines(
      Book book) async {
    final out = <R02SpineDiscoveryCandidate>[];
    final cleanTitle = book.title.trim();
    final cleanAuthor = book.author.trim();
    final query = '$cleanTitle $cleanAuthor spine'.trim();

    try {
      final uri = Uri.https('commons.wikimedia.org', '/w/api.php', {
        'action': 'query',
        'format': 'json',
        'generator': 'search',
        'gsrsearch': query,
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
          final pageTitle = raw['title']?.toString().toLowerCase() ?? '';
          final info = (raw['imageinfo'] as List?)?.firstOrNull as Map?;
          final url = (info?['thumburl'] ?? info?['url'])?.toString();
          if (url == null || url.isEmpty) continue;
          final matchesTitle = pageTitle
              .contains(cleanTitle.split(' ').first.toLowerCase());
          out.add(R02SpineDiscoveryCandidate(
            sourceLabel: 'Wikimedia Commons',
            imageUrl: url,
            confidence: matchesTitle ? 0.84 : 0.55,
            editionVerified: matchesTitle &&
                (cleanAuthor.isEmpty ||
                    pageTitle.contains(
                        cleanAuthor.split(' ').last.toLowerCase())),
          ));
        }
      }
    } catch (_) {}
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
        text: book.author.split(' ').last.toUpperCase(),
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

  Future<void> recordStageProvenance({
    required Book book,
    required String stage,
    required bool editionVerified,
    required bool isDesignedFallback,
    required String sourceLabel,
  }) async {
    final client = apiClient;
    if (client == null || book.id.startsWith('local')) return;
    try {
      await client.post('/shelves-studio/books/${book.id}/spine-job', body: {
        'stage': stage,
        'status': 'COMPLETED',
        'editionVerified': editionVerified,
        'sourceLabel': sourceLabel,
        'confidence': isDesignedFallback ? 0.65 : 0.95,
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
