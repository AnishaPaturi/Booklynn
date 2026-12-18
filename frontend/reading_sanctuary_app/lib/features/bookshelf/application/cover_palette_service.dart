import '../../reader/presentation/providers/reader_provider.dart'
    show authTokenProvider;
import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:crypto/crypto.dart';
import '../../../core/widgets/book_cover.dart';
import '../../authentication/presentation/providers/auth_provider.dart';
import '../../audiobook/presentation/providers/audiobook_library_provider.dart';
import '../../audiobook/services/browser_audiobook_files.dart';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:palette_generator/palette_generator.dart';
import 'package:reading_sanctuary_app/core/account_preferences.dart';

import '../../library/theme/bookshelf_theme.dart';
import '../../../../shared/models/book.dart';

/// Cached per-book cover color extraction and HSL rainbow sorting helpers.
class CoverPaletteService {
  CoverPaletteService._();

  static const _prefsPrefix = 'booklynn_cover_palette_v1:';
  static final Map<String, List<Color>> _memoryCache = {};
  static final _inFlight = <String, Future<List<Color>>>{};
  static String _key(Book book) =>
      '${book.id}:${sha256.convert(utf8.encode(book.effectiveCoverUrl ?? book.files.firstOrNull?.id ?? ""))}';

  static List<Color> syncPaletteFor(Book book) {
    final mem = _memoryCache[_key(book)] ?? _memoryCache[book.id];
    if (mem != null && mem.isNotEmpty) return mem;
    if (book.coverColors.isNotEmpty) {
      final base = book.coverColors.first;
      final secondary =
          book.coverColors.length > 1 ? book.coverColors[1] : darken(base, .18);
      final out = [base, lighten(base, .16), secondary];

      return out;
    }
    final fallback = BookshelfTheme.paletteForId(book.id);
    return [fallback.base, fallback.highlight, fallback.shadow];
  }

  static Future<List<Color>> getOrExtractPalette(Book book,
      {Future<ImageProvider?> Function()? image, String? revision}) {
    if (image == null && (book.effectiveCoverUrl ?? '').isEmpty) {
      return Future.value(syncPaletteFor(book));
    }
    final key = _key(book) + (revision ?? '');
    return _inFlight.putIfAbsent(
        key,
        () => _sample(book, key, image).whenComplete(() {
              _inFlight.remove(key);
            }));
  }

  static Future<List<Color>> _sample(
      Book book, String key, Future<ImageProvider?> Function()? image) async {
    final mem = _memoryCache[key];
    if (mem != null) return mem;
    try {
      final prefs = await AccountPreferences.getInstance();
      final raw = prefs.getString('$_prefsPrefix$key');
      if (raw != null) {
        final colors =
            (jsonDecode(raw) as List).map((n) => Color(n as int)).toList();
        if (colors.length == 3)
          return _memoryCache[_key(book)] = _memoryCache[key] = colors;
      }
      final provider = image != null ? await image() : _imageProviderFor(book);
      if (provider == null) return syncPaletteFor(book);
      final palette = await PaletteGenerator.fromImageProvider(provider,
              size: const Size(64, 96), maximumColorCount: 8)
          .timeout(const Duration(seconds: 6));
      final dominant =
          palette.dominantColor?.color ?? palette.vibrantColor?.color;
      if (dominant != null) {
        final hsl = HSLColor.fromColor(dominant);
        final base = hsl
            .withLightness(
                hsl.lightness.clamp(.14, hsl.saturation < .15 ? .92 : .82))
            .toColor();
        final colors = [base, lighten(base, .13), darken(base, .16)];
        _memoryCache[_key(book)] = _memoryCache[key] = colors;
        await prefs.setString('$_prefsPrefix$key',
            jsonEncode(colors.map((c) => c.toARGB32()).toList()));
        return colors;
      }
    } catch (_) {
      // Offline failures must not permanently cache an ID-based fallback.
    }
    return syncPaletteFor(book);
  }

  static Future<void> savePalette(String bookId, List<Color> colors) async {
    if (colors.isEmpty) return;
    final normalized = [
      colors.first,
      colors.length > 1 ? colors[1] : lighten(colors.first, 0.16),
      colors.length > 2 ? colors[2] : darken(colors.first, 0.2),
    ];
    _memoryCache[bookId] = normalized;
    await _persist(bookId, normalized);
  }

  static Future<void> _persist(String bookId, List<Color> colors) async {
    try {
      final prefs = await AccountPreferences.getInstance();
      await prefs.setString(
        '$_prefsPrefix$bookId',
        jsonEncode(colors.map((c) => c.toARGB32()).toList()),
      );
    } catch (_) {}
  }

  static ImageProvider? _imageProviderFor(Book book) {
    final coverUrl = book.effectiveCoverUrl;
    if (coverUrl != null && coverUrl.startsWith('data:image/')) {
      return MemoryImage(base64Decode(coverUrl.split(',').last));
    }
    if (coverUrl != null &&
        coverUrl.isNotEmpty &&
        (coverUrl.startsWith('http://') || coverUrl.startsWith('https://'))) {
      return NetworkImage(coverUrl);
    }
    return null;
  }

  static Color lighten(Color color, double amount) {
    final hsl = HSLColor.fromColor(color);
    return hsl
        .withLightness((hsl.lightness + amount).clamp(0.0, 1.0))
        .toColor();
  }

  static Color darken(Color color, double amount) {
    final hsl = HSLColor.fromColor(color);
    return hsl
        .withLightness((hsl.lightness - amount).clamp(0.0, 1.0))
        .toColor();
  }

  /// Rainbow sort key:
  /// - group 0: chromatic colors ordered smoothly by HSL hue (0..360)
  /// - group 1: near-white highlights (L > 0.88)
  /// - group 2: neutral greys (S < 0.14)
  /// - group 3: near-black spines (L < 0.14)
  static (int group, double hue, double lightness) rainbowKey(Color color) {
    final hsl = HSLColor.fromColor(color);
    if (hsl.lightness > 0.88) return (1, 0, -hsl.lightness);
    if (hsl.lightness < 0.14) return (3, 0, -hsl.lightness);
    if (hsl.saturation < 0.14) return (2, 0, -hsl.lightness);
    return (0, hsl.hue, -hsl.lightness);
  }

  static int compareForRainbow(Book a, Book b) {
    final ca = syncPaletteFor(a).first;
    final cb = syncPaletteFor(b).first;
    final ka = rainbowKey(ca);
    final kb = rainbowKey(cb);
    final groupCmp = ka.$1.compareTo(kb.$1);
    if (groupCmp != 0) return groupCmp;
    final hueCmp = ka.$2.compareTo(kb.$2);
    if (hueCmp != 0) return hueCmp;
    final lightCmp = ka.$3.compareTo(kb.$3);
    if (lightCmp != 0) return lightCmp;
    return a.title.toLowerCase().compareTo(b.title.toLowerCase());
  }
}

final coverPaletteProvider =
    FutureProvider.autoDispose.family<List<Color>, Book>((ref, book) async {
  final url = book.id.startsWith('local-audio:')
      ? ref.watch(standaloneLibraryAudiobooksProvider)[book.id]?.coverPath
      : book.effectiveCoverUrl;
  final local = book.files
      .where((f) =>
          f.id.startsWith('/') &&
          (f.format.isAudio ||
              f.format == BookFileFormat.epub ||
              f.format == BookFileFormat.pdf))
      .firstOrNull;
  final network = url != null &&
      (url.startsWith('/api/') ||
          url.startsWith('/books/') ||
          url.startsWith('https://') ||
          url.startsWith('http://'));
  final full = network ? resolveCoverUrl(url) : '';
  final token = network && isBooklynnCover(full)
      ? ref.watch(authTokenProvider) ??
          ref.watch(authNotifierProvider).user?.token
      : null;
  final device = !kIsWeb && local != null && (url == null || url.isEmpty)
      ? ref.watch(deviceCoverProvider(local)).valueOrNull
      : null;
  return CoverPaletteService.getOrExtractPalette(book,
      revision: book.id.startsWith('local-audio:') ? url : null,
      image: () async {
    if (device != null) return MemoryImage(device);
    if (url == null || url.isEmpty) return null;
    if (url.startsWith('data:image/'))
      return MemoryImage(base64Decode(url.split(',').last));
    if (url.startsWith(browserCoverPrefix)) {
      final bytes = await readBrowserCover(url);
      return bytes == null ? null : MemoryImage(bytes);
    }
    if (network) {
      final bytes = CoverImageCache.get(full);
      if (bytes != null) return MemoryImage(bytes);
      return NetworkImage(full, headers: {
        if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token'
      });
    }
    if (!kIsWeb && url.startsWith('/')) return FileImage(File(url));
    return null;
  });
});
