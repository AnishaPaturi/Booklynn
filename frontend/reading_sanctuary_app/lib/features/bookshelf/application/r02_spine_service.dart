import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';

import '../../../../core/network/api_client.dart';
import '../../../../shared/models/book.dart';
import 'cover_palette_service.dart';

class R02SpineDiscoveryCandidate {
  final String sourceLabel;
  final String imageUrl;
  final double confidence;
  final bool editionVerified;
  final bool isCoverOnlyReference;
  final bool isSharedCatalogue;
  final String? matchedIsbn;

  const R02SpineDiscoveryCandidate({
    required this.sourceLabel,
    required this.imageUrl,
    required this.confidence,
    required this.editionVerified,
    this.isCoverOnlyReference = false,
    this.isSharedCatalogue = false,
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

/// R02 Edition-specific Spine Acquisition Pipeline:
/// - Stage A: Shared ISBN catalogue + clean verified Wikimedia spine discovery
/// - Stage B/C: Physical book photo or screenshot with 4-corner perspective warp (`user_upload`)
/// - Stage D: Designed spine fallback using cached cover palette (`designed_fallback`)
class R02SpineService {
  final ApiClient? apiClient;
  final http.Client _http;

  static final Map<String, DateTime> _negativeDiscoveryCache = {};
  static const Duration _negativeTtl = Duration(minutes: 5);

  R02SpineService({this.apiClient, http.Client? httpClient})
      : _http = httpClient ?? http.Client();

  static final RegExp _uuidPattern = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  );

  static bool isSyncableBookId(String id) => _uuidPattern.hasMatch(id.trim());

  /// Normalizes and validates an ISBN-10 or ISBN-13 checksum.
  static String? normalizeValidIsbn(String? raw) {
    if (raw == null) return null;
    final clean = raw.replaceAll(RegExp(r'[^0-9Xx]'), '').toUpperCase();
    if (_isValidIsbn10(clean) || _isValidIsbn13(clean)) {
      return clean;
    }
    return null;
  }

  static bool _isValidIsbn10(String s) {
    if (s.length != 10) return false;
    var sum = 0;
    for (var i = 0; i < 9; i++) {
      final code = s.codeUnitAt(i);
      if (code < 48 || code > 57) return false;
      sum += (10 - i) * (code - 48);
    }
    final last = s[9];
    final check = last == 'X'
        ? 10
        : (last.codeUnitAt(0) >= 48 && last.codeUnitAt(0) <= 57
            ? last.codeUnitAt(0) - 48
            : -1);
    if (check < 0) return false;
    return (sum + check) % 11 == 0;
  }

  static bool _isValidIsbn13(String s) {
    if (s.length != 13) return false;
    if (!s.startsWith('978') && !s.startsWith('979')) return false;
    var sum = 0;
    for (var i = 0; i < 13; i++) {
      final code = s.codeUnitAt(i);
      if (code < 48 || code > 57) return false;
      final d = code - 48;
      sum += i.isEven ? d : d * 3;
    }
    return sum % 10 == 0;
  }

  /// Equivalent identifiers for the same edition. 979 ISBNs have no ISBN-10.
  static Set<String> equivalentIsbns(String? raw) {
    final isbn = normalizeValidIsbn(raw);
    if (isbn == null) return {};
    final result = <String>{isbn};
    if (isbn.length == 10) {
      final prefix = '978${isbn.substring(0, 9)}';
      var sum = 0;
      for (var i = 0; i < prefix.length; i++) {
        sum += int.parse(prefix[i]) * (i.isEven ? 1 : 3);
      }
      result.add('$prefix${(10 - sum % 10) % 10}');
    } else if (isbn.startsWith('978')) {
      final body = isbn.substring(3, 12);
      var sum = 0;
      for (var i = 0; i < body.length; i++) {
        sum += int.parse(body[i]) * (10 - i);
      }
      final check = (11 - sum % 11) % 11;
      result.add('$body${check == 10 ? 'X' : check.toString()}');
    }
    return result;
  }

  /// Filters out digitized page scans, PDF/DJVU archives, and frontispiece scans
  /// that appear in Wikimedia Commons file search results.
  static bool isDocumentScan({
    required String titleOrUrl,
    String? mimeType,
    String? description,
  }) {
    final mime = (mimeType ?? '').toLowerCase();
    if (mime == 'application/pdf' ||
        mime == 'image/vnd.djvu' ||
        mime == 'image/x.djvu' ||
        mime == 'image/tiff') {
      return true;
    }
    final text = '$titleOrUrl ${description ?? ''}'.toLowerCase();
    const scanMarkers = [
      '.pdf',
      '.djvu',
      '.tif',
      '.tiff',
      'title page',
      'frontispiece',
      'table of contents',
      'archive.org',
      'ia_',
      'bhl_',
      'scan of',
      'page_',
      'fol._',
      'p._',
    ];
    return scanMarkers.any(text.contains);
  }

  static bool _isStrictSpineMatch({
    required String candidateText,
    required String title,
    required String author,
  }) {
    final lower = candidateText.toLowerCase();
    final hasSpineWord =
        RegExp(r'\b(spine|spines|backstrip)\b').hasMatch(lower);
    final coverOnly = RegExp(
      r'\b(front[ _-]cover|cover[ _-]only)\b',
    ).hasMatch(lower) &&
        !RegExp(r'\b(full[ _-]jacket|wraparound|back[ _-]cover)\b')
            .hasMatch(lower);
    if (coverOnly) return false;
    if (!hasSpineWord) return false;

    final words = lower.split(RegExp(r'[^a-z0-9]+')).toSet();
    final titleTokens = title
        .toLowerCase()
        .split(RegExp(r'[^a-z0-9]+'))
        .where((t) => t.isNotEmpty)
        .toSet();
    if (titleTokens.isEmpty) return false;
    final titleOk = titleTokens.every(words.contains);

    final authorTokens = author
        .toLowerCase()
        .split(RegExp(r'[^a-z0-9]+'))
        .where((t) => t.length >= 3)
        .toSet();
    final authorOk =
        authorTokens.isNotEmpty && authorTokens.every(words.contains);

    return titleOk && authorOk;
  }

  /// Queries the opt-in shared ISBN spine catalogue first (no authentication needed
  /// for public catalogue reads, passes bearer header if available).
  Future<List<R02SpineDiscoveryCandidate>> fetchSharedSpinesByIsbn(
      String? isbn) async {
    final normalized = normalizeValidIsbn(isbn);
    final client = apiClient;
    if (normalized == null || client == null) return const [];
    try {
      final res = await client.get('/spines/shared?isbn=$normalized');
      if (res is! List) return const [];
      final out = <R02SpineDiscoveryCandidate>[];
      for (final raw in res) {
        if (raw is! Map) continue;
        final id = raw['id']?.toString();
        if (id == null || id.isEmpty) continue;
        final verifiedCount = (raw['verified_count'] as num?)?.toInt() ?? 1;
        out.add(R02SpineDiscoveryCandidate(
          sourceLabel: 'Community ISBN Catalogue',
          imageUrl: '${client.baseUrl}/spines/shared/$id/image',
          confidence: (0.85 + math.min(0.12, verifiedCount * 0.02)).clamp(0.0, 0.99),
          editionVerified: false,
          isSharedCatalogue: true,
          matchedIsbn: normalized,
        ));
      }
      return out;
    } catch (_) {
      return const [];
    }
  }

  /// Stage A: Searches shared ISBN catalogue first, then verified Wikimedia Commons
  /// spine sources by Title + Author + ISBN (filtering out document scans and caching
  /// empty searches briefly to prevent repeated fruitless polls).
  Future<List<R02SpineDiscoveryCandidate>> discoverVerifiedSpines(
      Book book) async {
    final out = <R02SpineDiscoveryCandidate>[];
    final seenUrls = <String>{};
    final cleanTitle = book.title.trim();
    final cleanAuthor = book.author.trim();
    final validIsbn = normalizeValidIsbn(book.isbn);
    final cleanIsbn = validIsbn ?? (book.isbn ?? '').replaceAll(RegExp(r'[^0-9Xx]'), '');

    if (validIsbn != null) {
      final shared = await fetchSharedSpinesByIsbn(validIsbn);
      for (final c in shared) {
        if (seenUrls.add(c.imageUrl)) out.add(c);
      }
    }

    final cacheKey = '${cleanTitle.toLowerCase()}|${cleanAuthor.toLowerCase()}|$cleanIsbn';
    final cachedEmptyAt = _negativeDiscoveryCache[cacheKey];
    if (cachedEmptyAt != null &&
        DateTime.now().difference(cachedEmptyAt) < _negativeTtl) {
      return out;
    }

    final queries = <String>[
      '$cleanTitle $cleanAuthor book spine'.trim(),
      for (final isbn in equivalentIsbns(validIsbn)) '$isbn book spine',
    ];

    var anySucceeded = false;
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
          'iiprop': 'url|extmetadata|mime',
          'iiurlwidth': '600',
          'origin': '*',
        });
        final resp = await _http.get(uri, headers: {
          'Api-User-Agent': 'Booklynn/1.0 (R02 Edition Spine Discovery)',
        }).timeout(const Duration(seconds: 10));

        if (resp.statusCode == 200) {
          anySucceeded = true;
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
            final mime = info?['mime']?.toString();
            if (isDocumentScan(
              titleOrUrl: '$pageTitle $url',
              mimeType: mime,
              description: desc,
            )) {
              continue;
            }
            final strictSpine = _isStrictSpineMatch(
              candidateText: '$pageTitle $desc',
              title: cleanTitle,
              author: cleanAuthor,
            );
            // Keep only candidates with explicit spine and book identity evidence.
            // Cover-only references and unrelated search hits are not spine assets.
            if (!strictSpine) continue;
            if (mime != null &&
                !const {'image/jpeg', 'image/png', 'image/webp'}.contains(mime.toLowerCase())) {
              continue;
            }
            // A search term is not evidence about the returned edition.
            final matchesEdition = equivalentIsbns(validIsbn).any(
              (isbn) => RegExp(
                r'(?<![0-9Xx])' + isbn.split('').join(r'[ -]?') + r'(?![0-9Xx])',
                caseSensitive: false,
              ).hasMatch('$pageTitle $desc'),
            );
            out.add(R02SpineDiscoveryCandidate(
              sourceLabel: 'Wikimedia Commons',
              imageUrl: url,
              confidence: strictSpine ? 0.88 : 0.45,
              editionVerified: strictSpine && matchesEdition,
              matchedIsbn: matchesEdition ? validIsbn : null,
            ));
          }
        }
      } catch (_) {}
    }

    if (out.isEmpty && anySucceeded) {
      _negativeDiscoveryCache[cacheKey] = DateTime.now();
    }

    out.sort((a, b) {
      if (a.isSharedCatalogue != b.isSharedCatalogue) {
        return a.isSharedCatalogue ? -1 : 1;
      }
      if (a.editionVerified != b.editionVerified) {
        return a.editionVerified ? -1 : 1;
      }
      return b.confidence.compareTo(a.confidence);
    });
    return out;
  }

  /// Downloads a candidate image, attaching bearer auth if hitting our backend
  /// shared ISBN catalogue endpoint.
  Future<Uint8List> downloadCandidateBytes(String imageUrl) async {
    final headers = <String, String>{};
    final token = apiClient?.tokenProvider();
    final baseUrl = apiClient?.baseUrl;
    final uri = Uri.parse(imageUrl);
    final base = baseUrl == null ? null : Uri.tryParse(baseUrl);
    if (uri.scheme != 'https' && uri.scheme != 'http') {
      throw StateError('Unsupported image URL');
    }
    if (token != null &&
        token.isNotEmpty &&
        base != null &&
        uri.origin == base.origin &&
        uri.path.startsWith('${base.path.replaceFirst(RegExp(r'/
  }

  /// Stage D: Renders a crisp designed fallback spine (`designed_fallback`)
  /// using cached cover palette + Booklynn vertical typography & gold bands.
  Future<Uint8List> generateDesignedSpine(Book book) async {
    const width = 120.0;
    const height = 720.0;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);

    final palette = await CoverPaletteService.getOrExtractPalette(book);
    final c1 = palette[0];
    final c2 = palette.length > 2 ? palette[2] : const Color(0xFF281B45);

    final bgPaint = Paint()
      ..shader = ui.Gradient.linear(
        const Offset(0, 0),
        const Offset(width, 0),
        [c2, c1, c2],
        [0.0, 0.5, 1.0],
      );
    canvas.drawRect(const Rect.fromLTWH(0, 0, width, height), bgPaint);

    final goldPaint = Paint()..color = const Color(0xFFE7C26B);
    canvas.drawRect(const Rect.fromLTWH(10, 34, width - 20, 4), goldPaint);
    canvas.drawRect(
        const Rect.fromLTWH(10, height - 44, width - 20, 4), goldPaint);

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

  /// Persists a private user spine/back crop to the user's own jacket store.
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

  /// Opt-in community spine sharing keyed by validated ISBN.
  /// Never uploads unless `optInConfirmed == true` and ISBN validates cleanly.
  Future<bool> shareSpineToCatalogue({
    required Book book,
    required Uint8List imageBytes,
    required bool optInConfirmed,
  }) async {
    if (!optInConfirmed) return false;
    final normalizedIsbn = normalizeValidIsbn(book.isbn);
    final client = apiClient;
    if (normalizedIsbn == null || client == null) return false;
    final token = client.tokenProvider();
    if (token == null || token.isEmpty) return false;

    try {
      final uri = Uri.parse('${client.baseUrl}/spines/shared').replace(
        queryParameters: {
          'isbn': normalizedIsbn,
          'optInConfirmed': 'true',
          if (book.title.trim().isNotEmpty) 'title': book.title.trim(),
          if (book.author.trim().isNotEmpty) 'author': book.author.trim(),
        },
      );
      final req = http.MultipartRequest('POST', uri)
        ..headers['Authorization'] = 'Bearer $token'
        ..headers['Accept'] = 'application/json'
        ..files.add(http.MultipartFile.fromBytes(
          'file',
          imageBytes,
          filename: '${normalizedIsbn}_spine.png',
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
), '')}/spines/shared/')) {
      headers['Authorization'] = 'Bearer $token';
    }
    const maxBytes = 6 * 1024 * 1024;
    final request = http.Request('GET', uri)
      ..headers.addAll(headers)
      ..followRedirects = false;
    final response = await _http.send(request)
        .timeout(const Duration(seconds: 12));
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in response.stream.timeout(const Duration(seconds: 12))) {
      if (response.statusCode != 200 ||
          (response.contentLength ?? 0) > maxBytes ||
          bytes.length + chunk.length > maxBytes) {
        throw StateError('Image unavailable or too large');
      }
      bytes.add(chunk);
    }
    if (response.statusCode != 200 || bytes.length == 0) {
      throw StateError('Image unavailable');
    }
    return bytes.takeBytes();
  }

  /// Stage D: Renders a crisp designed fallback spine (`designed_fallback`)
  /// using cached cover palette + Booklynn vertical typography & gold bands.
  Future<Uint8List> generateDesignedSpine(Book book) async {
    const width = 120.0;
    const height = 720.0;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);

    final palette = await CoverPaletteService.getOrExtractPalette(book);
    final c1 = palette[0];
    final c2 = palette.length > 2 ? palette[2] : const Color(0xFF281B45);

    final bgPaint = Paint()
      ..shader = ui.Gradient.linear(
        const Offset(0, 0),
        const Offset(width, 0),
        [c2, c1, c2],
        [0.0, 0.5, 1.0],
      );
    canvas.drawRect(const Rect.fromLTWH(0, 0, width, height), bgPaint);

    final goldPaint = Paint()..color = const Color(0xFFE7C26B);
    canvas.drawRect(const Rect.fromLTWH(10, 34, width - 20, 4), goldPaint);
    canvas.drawRect(
        const Rect.fromLTWH(10, height - 44, width - 20, 4), goldPaint);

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

  /// Persists a private user spine/back crop to the user's own jacket store.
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

  /// Opt-in community spine sharing keyed by validated ISBN.
  /// Never uploads unless `optInConfirmed == true` and ISBN validates cleanly.
  Future<bool> shareSpineToCatalogue({
    required Book book,
    required Uint8List imageBytes,
    required bool optInConfirmed,
  }) async {
    if (!optInConfirmed) return false;
    final normalizedIsbn = normalizeValidIsbn(book.isbn);
    final client = apiClient;
    if (normalizedIsbn == null || client == null) return false;
    final token = client.tokenProvider();
    if (token == null || token.isEmpty) return false;

    try {
      final uri = Uri.parse('${client.baseUrl}/spines/shared').replace(
        queryParameters: {
          'isbn': normalizedIsbn,
          'optInConfirmed': 'true',
          if (book.title.trim().isNotEmpty) 'title': book.title.trim(),
          if (book.author.trim().isNotEmpty) 'author': book.author.trim(),
        },
      );
      final req = http.MultipartRequest('POST', uri)
        ..headers['Authorization'] = 'Bearer $token'
        ..headers['Accept'] = 'application/json'
        ..files.add(http.MultipartFile.fromBytes(
          'file',
          imageBytes,
          filename: '${normalizedIsbn}_spine.png',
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
