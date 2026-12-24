import 'package:flutter/foundation.dart' show compute;
import '../../features/library/data/services/local_book_import_service.dart';
import '../../features/audiobook/presentation/providers/audiobook_library_provider.dart';
import '../../features/audiobook/presentation/widgets/audiobook_cover.dart';
import '../../features/audiobook/services/audiobook_metadata_service.dart';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../features/authentication/presentation/providers/auth_provider.dart';
import '../../features/reader/presentation/providers/reader_provider.dart';
import '../network/api_config.dart';
import '../../shared/models/book.dart';
import 'clay_components.dart';

/// LRU in-memory cache for loaded cover image bytes to prevent re-fetching.
class CoverImageCache {
  static final Map<String, Uint8List> _cache = {};
  static final List<String> _order = [];
  static const int _maxSize = 120;

  static Uint8List? get(String url) {
    final bytes = _cache[url];
    if (bytes != null) {
      _order.remove(url);
      _order.add(url);
    }
    return bytes;
  }

  static void set(String url, Uint8List bytes) {
    if (_cache.containsKey(url)) {
      _order.remove(url);
      _order.add(url);
      _cache[url] = bytes;
      return;
    }
    if (_order.length >= _maxSize) {
      final oldest = _order.removeAt(0);
      _cache.remove(oldest);
    }
    _order.add(url);
    _cache[url] = bytes;
  }

  static void evict(String urlPrefix) {
    _cache.removeWhere((key, _) => key.contains(urlPrefix));
    _order.removeWhere((key) => key.contains(urlPrefix));
  }

  static void clear() {
    _cache.clear();
    _order.clear();
  }
}

/// Small persistent cache for explicitly public, non-expiring image URLs.
class PublicCoverDiskCache {
  static const _prefix = 'public_cover_v1_';
  static const _maxEntries = 40;
  static const _maxBytes = 128 * 1024;
  static String _key(String url) => '$_prefix${sha256.convert(utf8.encode(url))}';

  static Future<Uint8List?> read(String url) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key(url));
      if (raw == null) return null;
      final separator = raw.indexOf(':');
      if (separator < 0) return null;
      final saved = int.tryParse(raw.substring(0, separator));
      if (saved == null || DateTime.now().millisecondsSinceEpoch - saved >
          const Duration(days: 1).inMilliseconds) return null;
      return base64Decode(raw.substring(separator + 1));
    } catch (_) {
      return null;
    }
  }

  static Future<void> write(String url, Uint8List bytes) async {
    if (bytes.length > _maxBytes) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = _key(url);
      final keys = prefs.getKeys().where((k) => k.startsWith(_prefix) && k != key).toList();
      keys.sort((a, b) => (prefs.getString(a) ?? '').compareTo(prefs.getString(b) ?? ''));
      while (keys.length >= _maxEntries) {
        await prefs.remove(keys.removeAt(0));
      }
      await prefs.setString(key, '${DateTime.now().millisecondsSinceEpoch}:${base64Encode(bytes)}');
    } catch (_) {
      // Storage quota or platform errors must not prevent cover rendering.
    }
  }
}

/// Tactile, upright 3D book cover supporting authenticated network/backend images,
/// base64 data, and graceful fallbacks to procedural pastel clay artwork.
final deviceCoverProvider =
    FutureProvider.family<Uint8List?, BookFile>((ref, file) async {
  if (file.format.isAudio) {
    return (await AudiobookMetadataService().readMetadata(file.id))
        .pictureBytes;
  }
  if (file.format == BookFileFormat.pdf) return renderLocalPdfCover(file.id);
  final cover = (await compute(readLocalEpubMetadata, file.id))?.coverBase64;
  return cover == null ? null : base64Decode(cover);
});

class BookCover extends StatelessWidget {
  const BookCover({
    super.key,
    required this.book,
    this.borderRadius = 10,
    this.fit = BoxFit.cover,
    this.elevation = 6,
    this.aspectRatio = 2 / 3,
  });

  final Book book;
  final double borderRadius;
  final BoxFit fit;
  final double elevation;
  final double? aspectRatio;

  @override
  Widget build(BuildContext context) {
    if (book.id.startsWith('local-audio:')) {
      return Consumer(builder: (context, ref, _) {
        final audio = ref.watch(standaloneLibraryAudiobooksProvider)[book.id];
        final cover = AudiobookCover(
          coverPath: audio?.coverPath,
          title: book.title,
          author: book.author,
          width: double.infinity,
          height: double.infinity,
          borderRadius: borderRadius,
          fit: fit,
        );
        return aspectRatio == null
            ? cover
            : AspectRatio(aspectRatio: aspectRatio!, child: cover);
      });
    }
    final container = Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(borderRadius),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF6C5791).withValues(alpha: 0.18),
            blurRadius: elevation * 1.3,
            offset: Offset(0, elevation * 0.6),
          ),
          BoxShadow(
            color: Colors.white.withValues(alpha: 0.25),
            blurRadius: 2,
            offset: const Offset(0, -1),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius),
        child: Stack(
          fit: StackFit.expand,
          children: [
            _buildCoverContent(context),

            // Tactile left spine crease overlay for realistic 3D upright appearance
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              width: 5,
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    colors: [
                      Colors.black.withValues(alpha: 0.25),
                      Colors.white.withValues(alpha: 0.08),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),

            // Subtle inner border for clay depth
            Positioned.fill(
              child: IgnorePointer(
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(borderRadius),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.2),
                      width: 1.0,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );

    return Semantics(
      label: 'Cover of ${book.title} by ${book.author}',
      child: aspectRatio != null
          ? AspectRatio(
              aspectRatio: aspectRatio!,
              child: container,
            )
          : container,
    );
  }

  Widget _buildCoverContent(BuildContext context) {
    final rawUrl = book.effectiveCoverUrl;

    if (rawUrl == null || rawUrl.isEmpty) {
      if (usesMobileLocalLibrary && book.id.startsWith('local_')) {
        final file = book.files
            .where((file) =>
                file.id.startsWith('/') &&
                (file.format == BookFileFormat.pdf ||
                    file.format == BookFileFormat.epub ||
                    file.format.isAudio))
            .firstOrNull;
        if (file != null) {
          return Consumer(builder: (context, ref, _) {
            final art = ref.watch(deviceCoverProvider(file)).valueOrNull;
            return art == null
                ? _buildAudiobookFallback()
                : Image.memory(
                    art,
                    fit: fit,
                    errorBuilder: (_, __, ___) => _buildStyledFallback(),
                  );
          });
        }
      }
      return _buildAudiobookFallback();
    }

    // 1. Base64 / Data URI cover
    if (rawUrl.startsWith('data:image/') || rawUrl.contains(';base64,')) {
      try {
        final commaIdx = rawUrl.indexOf(',');
        final base64Str =
            commaIdx != -1 ? rawUrl.substring(commaIdx + 1) : rawUrl;
        final Uint8List bytes =
            base64Decode(base64Str.replaceAll(RegExp(r'\s+'), ''));
        return Image.memory(
          bytes,
          fit: fit,
          errorBuilder: (_, __, ___) => _buildStyledFallback(),
          frameBuilder: (_, child, frame, wasSyncLoaded) {
            if (wasSyncLoaded || frame != null) return child;
            return _buildThemedLoadingPlaceholder();
          },
        );
      } catch (_) {
        return _buildStyledFallback();
      }
    }

    // 2. HTTP / HTTPS or relative URL (authenticated retrieval)
    return AuthenticatedCoverImage(
      url: resolveCoverUrl(rawUrl),
      fit: fit,
      fallbackBuilder: (_) => _buildAudiobookFallback(),
      loadingBuilder: (_) => _buildThemedLoadingPlaceholder(),
    );
  }

  Widget _buildAudiobookFallback() {
    if (!book.formats.contains(BookFormat.audiobook) &&
        !book.files.any((file) => file.format.isAudio)) {
      return _buildStyledFallback();
    }
    return Consumer(builder: (context, ref, _) {
      final matches = ref
          .watch(visibleLocalAudiobooksProvider)
          .where((audio) => matchesAudiobookEdition(book, audio))
          .take(2)
          .toList();
      final art = matches.length == 1 ? matches.single.coverPath : null;
      if (art == null || art.isEmpty || art == book.effectiveCoverUrl) {
        return _buildStyledFallback();
      }
      return AudiobookCover(
        coverPath: art,
        title: book.title,
        author: book.author,
        fit: fit,
        width: double.infinity,
        height: double.infinity,
        borderRadius: borderRadius,
      );
    });
  }

  Widget _buildThemedLoadingPlaceholder() {
    return Container(
      color: ClayColors.background,
      child: Center(
        child: SizedBox(
          width: 20,
          height: 20,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            valueColor: AlwaysStoppedAnimation<Color>(
              ClayColors.primaryPurple.withValues(alpha: 0.6),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStyledFallback() {
    return LayoutBuilder(
      builder: (context, box) {
        final w = box.maxWidth;
        return Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: book.coverColors.length >= 2
                  ? book.coverColors
                  : book.coverColors.length == 1
                      ? [book.coverColors.first, book.coverColors.first]
                      : const [Color(0xFF8873DA), Color(0xFF6550C7)],
            ),
          ),
          child: Stack(
            children: [
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                width: w * 0.08,
                child: ColoredBox(color: Colors.black.withValues(alpha: 0.2)),
              ),
              Padding(
                padding:
                    EdgeInsets.fromLTRB(w * 0.14, w * 0.1, w * 0.08, w * 0.1),
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: SizedBox(
                      width: (w * 0.78).clamp(24.0, 220.0),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            book.title,
                            textAlign: TextAlign.center,
                            maxLines: 4,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.inter(
                              fontSize: (w * 0.11).clamp(9.0, 15.0),
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                              height: 1.15,
                            ),
                          ),
                          SizedBox(height: w * 0.05),
                          Container(
                            height: 1.5,
                            width: w * 0.35,
                            color: Colors.white.withValues(alpha: 0.4),
                          ),
                          SizedBox(height: w * 0.05),
                          Text(
                            book.author.toUpperCase(),
                            textAlign: TextAlign.center,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.inter(
                              fontSize: (w * 0.065).clamp(7.5, 11.0),
                              fontWeight: FontWeight.w600,
                              letterSpacing: 0.8,
                              color: Colors.white.withValues(alpha: 0.85),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

String resolveCoverUrl(String path) {
  if (!path.startsWith('/')) return path;
  final base = ApiConfig.baseUrl;
  return path.startsWith('/api/v1/')
      ? '${Uri.parse(base).origin}$path'
      : '$base$path';
}

bool isBooklynnCover(String url) {
  final uri = Uri.tryParse(url);
  return uri != null && (uri.scheme == 'https' || uri.scheme == 'http') &&
      uri.hasAuthority && uri.origin == Uri.parse(ApiConfig.baseUrl).origin;
}

class AuthenticatedCoverImage extends ConsumerStatefulWidget {
  final String url;
  final BoxFit fit;
  final WidgetBuilder fallbackBuilder;
  final WidgetBuilder loadingBuilder;

  const AuthenticatedCoverImage({
    super.key,
    required this.url,
    required this.fit,
    required this.fallbackBuilder,
    required this.loadingBuilder,
  });

  @override
  ConsumerState<AuthenticatedCoverImage> createState() =>
      AuthenticatedCoverImageState();
}

class AuthenticatedCoverImageState
    extends ConsumerState<AuthenticatedCoverImage> {
  static final _protectedCache = <String, Uint8List>{};
  static String? _cacheSession;
  static const _protectedByteLimit = 16 * 1024 * 1024;
  static int _protectedBytes = 0;

  static void _selectCacheSession(String? token) {
    if (_cacheSession == token) return;
    _protectedCache.clear();
    _protectedBytes = 0;
    _cacheSession = token;
  }

  static void _cacheProtected(String url, Uint8List bytes) {
    if (bytes.length > _protectedByteLimit) return;
    _protectedBytes -= _protectedCache.remove(url)?.length ?? 0;
    while (_protectedCache.isNotEmpty &&
        (_protectedBytes + bytes.length > _protectedByteLimit ||
            _protectedCache.length >= 120)) {
      _protectedBytes -= _protectedCache.remove(_protectedCache.keys.first)!.length;
    }
    _protectedCache[url] = bytes;
    _protectedBytes += bytes.length;
  }

  static final _pending = <(String, String?), Future<http.Response>>{};
  int _requestGeneration = 0;
  Uint8List? _bytes;
  bool _isLoading = false;
  bool _hasError = false;

  @override
  void initState() {
    super.initState();
    _loadImage();
  }

  @override
  void didUpdateWidget(covariant AuthenticatedCoverImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      _loadImage();
    }
  }

  Future<void> _loadImage() async {
    final targetUrl = widget.url;
    final generation = ++_requestGeneration;
    final token = ref.read(authTokenProvider);
    final protected = isBooklynnCover(targetUrl);
    final key = (targetUrl, protected ? token : null);
    _selectCacheSession(token);
    final cached = protected
        ? (token == null || token.isEmpty ? null : _protectedCache[targetUrl])
        : CoverImageCache.get(targetUrl);
    if (cached != null) {
      if (mounted) {
        setState(() {
          _bytes = cached;
          _isLoading = false;
          _hasError = false;
        });
      }
      return;
    }

    if (mounted) {
      setState(() {
        _isLoading = true;
        _hasError = false;
        _bytes = null;
      });
    }

    try {
      final uri = Uri.parse(targetUrl);
      final diskEligible = !protected && uri.scheme == 'https' &&
          !uri.hasQuery && uri.userInfo.isEmpty;
      if (diskEligible) {
        final disk = await PublicCoverDiskCache.read(targetUrl);
        if (!mounted || generation != _requestGeneration) return;
        if (disk != null) {
          CoverImageCache.set(targetUrl, disk);
          setState(() { _bytes = disk; _isLoading = false; _hasError = false; });
          return;
        }
      }
      final headers = <String, String>{
        'Accept': 'image/*',
        if (isBooklynnCover(targetUrl) && token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
      };

      final request = _pending.putIfAbsent(key, () async {
        try {
          return await http.get(Uri.parse(targetUrl), headers: headers)
              .timeout(const Duration(seconds: 15));
        } finally {
          _pending.remove(key);
        }
      });
      final response = await request;
      if (!mounted || generation != _requestGeneration ||
          (protected && ref.read(authTokenProvider) != token)) return;

      if (response.statusCode >= 200 &&
          response.statusCode < 300 &&
          response.bodyBytes.isNotEmpty) {
        if (!protected) {
          CoverImageCache.set(targetUrl, response.bodyBytes);
          final policy = (response.headers['cache-control'] ?? '').toLowerCase();
          if (diskEligible && policy.split(',').any((p) => p.trim() == 'public') &&
              !policy.contains('no-store') && !policy.contains('no-cache') &&
              !policy.contains('private') && !policy.contains('max-age') &&
              !policy.contains('must-revalidate')) {
            await PublicCoverDiskCache.write(targetUrl, response.bodyBytes);
            if (!mounted || generation != _requestGeneration) return;
          }
        } else if (token != null && token.isNotEmpty && _cacheSession == token) {
          _cacheProtected(targetUrl, response.bodyBytes);
        }
        setState(() {
          _bytes = response.bodyBytes;
          _isLoading = false;
          _hasError = false;
        });
      } else {
        setState(() {
          _isLoading = false;
          _hasError = true;
        });
      }
    } catch (_) {
      if (mounted && generation == _requestGeneration) {
        setState(() {
          _isLoading = false;
          _hasError = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<String?>(authTokenProvider, (previous, next) {
      if (previous != next) _selectCacheSession(next);
      if (previous != next && isBooklynnCover(widget.url)) {
        _loadImage();
      }
    });

    if (_bytes != null) {
      return LayoutBuilder(builder: (context, constraints) {
        final width = constraints.maxWidth;
        final pixelRatio = MediaQuery.devicePixelRatioOf(context);
        return Image.memory(
          _bytes!,
          cacheWidth: width.isFinite && width > 0
              ? (width * pixelRatio).ceil().clamp(1, 4096).toInt()
              : null,
          fit: widget.fit,
          errorBuilder: (_, __, ___) => widget.fallbackBuilder(context),
        );
      });
    }
    if (_hasError) {
      return widget.fallbackBuilder(context);
    }
    if (_isLoading) {
      return widget.loadingBuilder(context);
    }
    return widget.loadingBuilder(context);
  }
}
