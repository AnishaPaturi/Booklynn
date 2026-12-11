import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/services.dart' show Color;

import 'asset_registry.dart';

class SanctuaryTextureDescriptor {
  const SanctuaryTextureDescriptor({
    required this.key,
    required this.width,
    required this.height,
    required this.rgbaBytes,
  });

  final String key;
  final int width;
  final int height;
  final Uint8List rgbaBytes;
}

/// Generates and caches deterministic procedural surface textures shared
/// across Booklynn's book covers, page blocks, printed sheets, and woodwork.
class SanctuaryTextureFactory {
  SanctuaryTextureFactory(this._registry);

  final SanctuaryAssetRegistry _registry;
  final Map<String, SanctuaryTextureDescriptor> _cache = {};

  int get cachedCount => _cache.length;

  SanctuaryTextureDescriptor getLinenCoverTexture({
    required Color baseColor,
    required Color foilColor,
    String key = 'linen_default',
  }) {
    final cacheKey = 'linen:$key:${baseColor.toARGB32()}:${foilColor.toARGB32()}';
    final existing = _cache[cacheKey];
    if (existing != null) return existing;

    const size = 64;
    final bytes = Uint8List(size * size * 4);
    final br = (baseColor.r * 255).round();
    final bg = (baseColor.g * 255).round();
    final bb = (baseColor.b * 255).round();
    final fr = (foilColor.r * 255).round();
    final fg = (foilColor.g * 255).round();
    final fb = (foilColor.b * 255).round();

    for (var y = 0; y < size; y++) {
      for (var x = 0; x < size; x++) {
        final idx = (y * size + x) * 4;
        final weave = ((x % 4 < 2) ^ (y % 4 < 2)) ? 7 : -7;
        final grain = (((x * 37 + y * 17) % 13) - 6);
        final border = (x == 6 || x == size - 7 || y == 6 || y == size - 7) &&
            x >= 6 &&
            x <= size - 7 &&
            y >= 6 &&
            y <= size - 7;
        final dx = (x - size * 0.5).abs();
        final dy = (y - size * 0.45).abs();
        final diamond = (dx + dy - 10).abs() <= 1.5;

        if (border || diamond) {
          bytes[idx] = fr;
          bytes[idx + 1] = fg;
          bytes[idx + 2] = fb;
        } else {
          bytes[idx] = (br + weave + grain).clamp(0, 255);
          bytes[idx + 1] = (bg + weave + grain).clamp(0, 255);
          bytes[idx + 2] = (bb + weave + grain).clamp(0, 255);
        }
        bytes[idx + 3] = 255;
      }
    }

    return _register(cacheKey, bytes, size, size);
  }

  SanctuaryTextureDescriptor getPageBlockTexture({
    Color paperColor = const Color(0xFFF3EBD9),
  }) {
    final cacheKey = 'page_block:${paperColor.toARGB32()}';
    final existing = _cache[cacheKey];
    if (existing != null) return existing;

    const width = 32;
    const height = 64;
    final bytes = Uint8List(width * height * 4);
    final pr = (paperColor.r * 255).round();
    final pg = (paperColor.g * 255).round();
    final pb = (paperColor.b * 255).round();

    for (var y = 0; y < height; y++) {
      final lineShade = (y % 4 == 0) ? -18 : (y % 2 == 0 ? -6 : 4);
      for (var x = 0; x < width; x++) {
        final idx = (y * width + x) * 4;
        final micro = ((x * 13 + y * 29) % 7) - 3;
        bytes[idx] = (pr + lineShade + micro).clamp(0, 255);
        bytes[idx + 1] = (pg + lineShade + micro).clamp(0, 255);
        bytes[idx + 2] = (pb + lineShade + micro - 3).clamp(0, 255);
        bytes[idx + 3] = 255;
      }
    }

    return _register(cacheKey, bytes, width, height);
  }

  SanctuaryTextureDescriptor getPrintedPageTexture({
    Color paperColor = const Color(0xFFF8F2E4),
    Color inkColor = const Color(0xFF3E355C),
  }) {
    final cacheKey =
        'printed_page:${paperColor.toARGB32()}:${inkColor.toARGB32()}';
    final existing = _cache[cacheKey];
    if (existing != null) return existing;

    const size = 64;
    final bytes = Uint8List(size * size * 4);
    final pr = (paperColor.r * 255).round();
    final pg = (paperColor.g * 255).round();
    final pb = (paperColor.b * 255).round();
    final ir = (inkColor.r * 255).round();
    final ig = (inkColor.g * 255).round();
    final ib = (inkColor.b * 255).round();

    for (var y = 0; y < size; y++) {
      for (var x = 0; x < size; x++) {
        final idx = (y * size + x) * 4;
        final isHeaderLine = y >= 9 && y <= 10 && x >= 16 && x <= 48;
        final row = y - 16;
        final isBodyRow = row >= 0 && row % 5 == 0 && y < 56;
        final lineLength = 46 + ((y * 19) % 10);
        final isWordGap = (x * 7 + y * 13) % 11 < 2;
        final isBodyInk =
            isBodyRow && x >= 10 && x <= lineLength && !isWordGap;

        if (isHeaderLine || isBodyInk) {
          bytes[idx] = ir;
          bytes[idx + 1] = ig;
          bytes[idx + 2] = ib;
        } else {
          final fiber = ((x * 23 + y * 31) % 7) - 3;
          bytes[idx] = (pr + fiber).clamp(0, 255);
          bytes[idx + 1] = (pg + fiber).clamp(0, 255);
          bytes[idx + 2] = (pb + fiber).clamp(0, 255);
        }
        bytes[idx + 3] = 255;
      }
    }

    return _register(cacheKey, bytes, size, size);
  }

  SanctuaryTextureDescriptor getWoodGrainTexture({
    Color woodColor = const Color(0xFF7D543D),
  }) {
    final cacheKey = 'wood:${woodColor.toARGB32()}';
    final existing = _cache[cacheKey];
    if (existing != null) return existing;

    const size = 64;
    final bytes = Uint8List(size * size * 4);
    final wr = (woodColor.r * 255).round();
    final wg = (woodColor.g * 255).round();
    final wb = (woodColor.b * 255).round();

    for (var y = 0; y < size; y++) {
      for (var x = 0; x < size; x++) {
        final idx = (y * size + x) * 4;
        final wave = math.sin(y * 0.35 + math.sin(x * 0.14) * 1.4);
        final delta = (wave * 13).round();
        bytes[idx] = (wr + delta).clamp(0, 255);
        bytes[idx + 1] = (wg + (delta * 0.85).round()).clamp(0, 255);
        bytes[idx + 2] = (wb + (delta * 0.7).round()).clamp(0, 255);
        bytes[idx + 3] = 255;
      }
    }

    return _register(cacheKey, bytes, size, size);
  }

  SanctuaryTextureDescriptor _register(
    String cacheKey,
    Uint8List bytes,
    int width,
    int height,
  ) {
    final descriptor = SanctuaryTextureDescriptor(
      key: cacheKey,
      width: width,
      height: height,
      rgbaBytes: bytes,
    );
    _registry.trackTexture(cacheKey);
    _cache[cacheKey] = descriptor;
    return descriptor;
  }

  void dispose() {
    _cache.clear();
  }
}
