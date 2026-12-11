import 'package:flutter/widgets.dart';

/// Adaptive quality presets for Booklynn's shared 3D renderer.
enum RenderQualityTier {
  high,
  balanced,
  powerSaver,
}

class RenderQualityConfig {
  final RenderQualityTier tier;
  final int targetFps;
  final bool shadowsEnabled;
  final bool msaaEnabled;
  final bool fxaaEnabled;
  final double pixelRatioCap;
  final bool reducedMotion;

  const RenderQualityConfig({
    required this.tier,
    required this.targetFps,
    required this.shadowsEnabled,
    required this.msaaEnabled,
    required this.fxaaEnabled,
    required this.pixelRatioCap,
    this.reducedMotion = false,
  });

  factory RenderQualityConfig.forTier(
    RenderQualityTier tier, {
    bool reducedMotion = false,
  }) {
    switch (tier) {
      case RenderQualityTier.high:
        return RenderQualityConfig(
          tier: tier,
          targetFps: reducedMotion ? 30 : 60,
          shadowsEnabled: true,
          msaaEnabled: true,
          fxaaEnabled: true,
          pixelRatioCap: 2.0,
          reducedMotion: reducedMotion,
        );
      case RenderQualityTier.balanced:
        return RenderQualityConfig(
          tier: tier,
          targetFps: reducedMotion ? 30 : 60,
          shadowsEnabled: true,
          msaaEnabled: false,
          fxaaEnabled: true,
          pixelRatioCap: 1.5,
          reducedMotion: reducedMotion,
        );
      case RenderQualityTier.powerSaver:
        return RenderQualityConfig(
          tier: tier,
          targetFps: 30,
          shadowsEnabled: false,
          msaaEnabled: false,
          fxaaEnabled: false,
          pixelRatioCap: 1.0,
          reducedMotion: reducedMotion,
        );
    }
  }

  static RenderQualityConfig fromContext(
    BuildContext context, {
    RenderQualityTier preferredTier = RenderQualityTier.balanced,
  }) {
    final media = MediaQuery.maybeOf(context);
    final reducedMotion =
        (media?.disableAnimations ?? false) || (media?.accessibleNavigation ?? false);
    return RenderQualityConfig.forTier(
      preferredTier,
      reducedMotion: reducedMotion,
    );
  }
}
