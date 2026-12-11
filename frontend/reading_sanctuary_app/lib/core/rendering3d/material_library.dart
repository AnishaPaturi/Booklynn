import 'package:flutter/material.dart';

import '../design/booklynn_tokens.dart';
import 'asset_registry.dart';
import 'texture_factory.dart';

class SanctuaryMaterialEntry {
  const SanctuaryMaterialEntry({
    required this.key,
    required this.spec,
    this.textureKey,
  });

  final String key;
  final SanctuaryMaterialSpec spec;
  final String? textureKey;
}

/// Resolves and caches PBR material definitions from [SanctuaryMaterialSpec]
/// tokens while tracking every registered material in [SanctuaryAssetRegistry].
class SanctuaryMaterialLibrary {
  SanctuaryMaterialLibrary(
    this._registry,
    this._textures,
  );

  final SanctuaryAssetRegistry _registry;
  final SanctuaryTextureFactory _textures;
  final Map<String, SanctuaryMaterialEntry> _cache = {};

  int get cachedCount => _cache.length;
  SanctuaryTextureFactory get textures => _textures;

  SanctuaryMaterialEntry fromSpec(
    String key,
    SanctuaryMaterialSpec spec, {
    SanctuaryTextureDescriptor? baseColorTexture,
  }) {
    final fullKey =
        '$key:${spec.baseColor.toARGB32()}:${baseColorTexture?.key ?? 'solid'}';
    final existing = _cache[fullKey];
    if (existing != null) return existing;

    final entry = SanctuaryMaterialEntry(
      key: fullKey,
      spec: spec,
      textureKey: baseColorTexture?.key,
    );
    _registry.trackMaterial(fullKey);
    _cache[fullKey] = entry;
    return entry;
  }

  SanctuaryMaterialEntry solidColor(
    String key,
    Color color, {
    double roughness = 0.72,
    double metallic = 0.04,
    double clearcoat = 0.0,
    double emissiveStrength = 0.0,
    bool doubleSided = false,
  }) {
    return fromSpec(
      key,
      SanctuaryMaterialSpec(
        baseColor: color,
        roughness: roughness,
        metallic: metallic,
        clearcoat: clearcoat,
        emissiveColor: emissiveStrength > 0 ? color : const Color(0xFF000000),
        emissiveStrength: emissiveStrength,
        doubleSided: doubleSided,
      ),
    );
  }

  void clearCache() => _cache.clear();
}
