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
  static final Set<String> _inFlight = {};

  static List<Color> syncPaletteFor(Book book) {
    final mem = _memoryCache[book.id];
    if (mem != null && mem.isNotEmpty) return mem;
    if (book.coverColors.isNotEmpty) {
      final base = book.coverColors.first;
      final secondary =
          book.coverColors.length > 1 ? book.coverColors[1] : darken(base, .18);
      final out = [base, lighten(base, .16), secondary];
      _memoryCache[book.id] = out;
      return out;
    }
    final fallback = BookshelfTheme.paletteForId(book.id);
    return [fallback.base, fallback.highlight, fallback.shadow];
  }

  static Future<List<Color>> getOrExtractPalette(Book book) async {
    final mem = _memoryCache[book.id];
    if (mem != null && mem.isNotEmpty) return mem;

    if (book.coverColors.isNotEmpty) {
      return syncPaletteFor(book);
    }

    try {
      final prefs = await AccountPreferences.getInstance();
      final raw = prefs.getString('$_prefsPrefix${book.id}');
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is List && decoded.length >= 3) {
          final loaded = decoded
              .map((v) => Color((v as num).toInt()))
              .toList(growable: false);
          _memoryCache[book.id] = loaded;
          return loaded;
        }
      }
    } catch (_) {}

    if (!_inFlight.add(book.id)) {
      return syncPaletteFor(book);
    }
    try {
      final provider = _imageProviderFor(book);
      if (provider != null) {
        final generated = await PaletteGenerator.fromImageProvider(
          provider,
          size: const Size(64, 96),
          maximumColorCount: 8,
        ).timeout(const Duration(seconds: 4));

        final dominant = generated.dominantColor?.color ??
            generated.vibrantColor?.color ??
            generated.mutedColor?.color;
        if (dominant != null) {
          final highlight = generated.lightVibrantColor?.color ??
              lighten(dominant, 0.18);
          final shadow = generated.darkVibrantColor?.color ??
              generated.darkMutedColor?.color ??
              darken(dominant, 0.22);
          final palette = [dominant, highlight, shadow];
          _memoryCache[book.id] = palette;
          await _persist(book.id, palette);
          return palette;
        }
      }
    } catch (_) {
      // Fall back deterministically when offline or running headless tests.
    } finally {
      _inFlight.remove(book.id);
    }

    final fallback = BookshelfTheme.paletteForId(book.id);
    final result = [fallback.base, fallback.highlight, fallback.shadow];
    _memoryCache[book.id] = result;
    return result;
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
  return CoverPaletteService.getOrExtractPalette(book);
});
