import 'package:flutter/material.dart';
import 'package:vector_math/vector_math_64.dart';

import 'asset_registry.dart';

class SanctuaryLightingPreset {
  final Color backdropColor;
  final Color fillSkyColor;
  final double fillSkyIntensity;
  final Color keySunColor;
  final double keySunIntensity;
  final Vector3 keySunDirection;
  final Color accentPointColor;
  final double accentPointIntensity;
  final Vector3 accentPointPosition;
  final double accentPointFalloff;

  const SanctuaryLightingPreset({
    required this.backdropColor,
    required this.fillSkyColor,
    required this.fillSkyIntensity,
    required this.keySunColor,
    required this.keySunIntensity,
    required this.keySunDirection,
    required this.accentPointColor,
    required this.accentPointIntensity,
    required this.accentPointPosition,
    this.accentPointFalloff = 6.5,
  });

  factory SanctuaryLightingPreset.sanctuary({required bool isDark}) {
    if (isDark) {
      return SanctuaryLightingPreset(
        backdropColor: const Color(0xFF181328),
        fillSkyColor: const Color(0xFF8A7AD9),
        fillSkyIntensity: 0.72,
        keySunColor: const Color(0xFFD6CCFF),
        keySunIntensity: 1.55,
        keySunDirection: Vector3(-0.55, -0.82, -0.45),
        accentPointColor: const Color(0xFFFFC773),
        accentPointIntensity: 2.6,
        accentPointPosition: Vector3(1.15, 1.15, 0.85),
        accentPointFalloff: 6.8,
      );
    }
    return SanctuaryLightingPreset(
      backdropColor: const Color(0xFFF3ECFB),
      fillSkyColor: const Color(0xFFD9CFFA),
      fillSkyIntensity: 0.92,
      keySunColor: const Color(0xFFFFF5E3),
      keySunIntensity: 1.85,
      keySunDirection: Vector3(-0.52, -0.85, -0.48),
      accentPointColor: const Color(0xFFFFD18A),
      accentPointIntensity: 1.8,
      accentPointPosition: Vector3(1.15, 1.15, 0.85),
      accentPointFalloff: 6.5,
    );
  }
}

/// Manages sky fill, shadow-casting directional sun, and warm accent point
/// light presets shared across Booklynn's Three.js scenes.
class SanctuaryLightingRig {
  SanctuaryLightingRig(this._registry);

  final SanctuaryAssetRegistry _registry;
  SanctuaryLightingPreset? _currentPreset;
  bool _shadowsEnabled = true;
  Vector3? _pointLightOverride;

  SanctuaryLightingPreset? get currentPreset => _currentPreset;
  bool get shadowsEnabled => _shadowsEnabled;
  Vector3? get pointLightPosition =>
      _pointLightOverride ?? _currentPreset?.accentPointPosition;

  void applyPreset(
    SanctuaryLightingPreset preset, {
    required bool shadowsEnabled,
  }) {
    _currentPreset = preset;
    _shadowsEnabled = shadowsEnabled;
    _pointLightOverride = preset.accentPointPosition.clone();
    _registry.trackLight('hemi_fill');
    _registry.trackLight('key_sun');
    _registry.trackLight('accent_point');
  }

  void updatePointLightPosition(Vector3 position) {
    _pointLightOverride = position.clone();
  }
}
