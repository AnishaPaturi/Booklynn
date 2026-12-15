import 'package:flutter/widgets.dart';

/// User-facing 3D rendering quality preset stored per device.
enum RenderQualityMode {
  automatic,
  low,
  medium,
  high;

  String get label => switch (this) {
        RenderQualityMode.automatic => 'Automatic',
        RenderQualityMode.low => 'Low (Power Saver)',
        RenderQualityMode.medium => 'Medium (Balanced)',
        RenderQualityMode.high => 'High (Maximum Detail)',
      };
}

/// Adaptive quality presets for Booklynn's shared 3D renderer.
enum RenderQualityTier {
  high,
  balanced,
  powerSaver,
}

/// Device-scoped 3D rendering & motion configuration controlled via Settings
/// and propagated live to all mounted [SanctuaryViewport] instances.
@immutable
class DeviceRenderPreferences {
  const DeviceRenderPreferences({
    this.qualityMode = RenderQualityMode.automatic,
    this.maxFps = 60,
    this.shadowsEnabled = true,
    this.antialiasEnabled = true,
    this.batterySaver3D = false,
    this.reducedMotionOverride,
    this.highContrast = false,
    this.screenReaderSummaries = true,
    this.cacheLimitMb = 256,
  });

  final RenderQualityMode qualityMode;
  final int maxFps;
  final bool shadowsEnabled;
  final bool antialiasEnabled;
  final bool batterySaver3D;
  final bool? reducedMotionOverride;
  final bool highContrast;
  final bool screenReaderSummaries;
  final int cacheLimitMb;

  DeviceRenderPreferences copyWith({
    RenderQualityMode? qualityMode,
    int? maxFps,
    bool? shadowsEnabled,
    bool? antialiasEnabled,
    bool? batterySaver3D,
    bool? Function()? reducedMotionOverride,
    bool? highContrast,
    bool? screenReaderSummaries,
    int? cacheLimitMb,
  }) {
    return DeviceRenderPreferences(
      qualityMode: qualityMode ?? this.qualityMode,
      maxFps: (maxFps ?? this.maxFps).clamp(24, 60),
      shadowsEnabled: shadowsEnabled ?? this.shadowsEnabled,
      antialiasEnabled: antialiasEnabled ?? this.antialiasEnabled,
      batterySaver3D: batterySaver3D ?? this.batterySaver3D,
      reducedMotionOverride: reducedMotionOverride != null
          ? reducedMotionOverride()
          : this.reducedMotionOverride,
      highContrast: highContrast ?? this.highContrast,
      screenReaderSummaries:
          screenReaderSummaries ?? this.screenReaderSummaries,
      cacheLimitMb: (cacheLimitMb ?? this.cacheLimitMb).clamp(64, 2048),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'version': 1,
        'qualityMode': qualityMode.name,
        'maxFps': maxFps,
        'shadowsEnabled': shadowsEnabled,
        'antialiasEnabled': antialiasEnabled,
        'batterySaver3D': batterySaver3D,
        'reducedMotionOverride': reducedMotionOverride,
        'highContrast': highContrast,
        'screenReaderSummaries': screenReaderSummaries,
        'cacheLimitMb': cacheLimitMb,
      };

  static DeviceRenderPreferences fromJson(Map<String, dynamic>? raw) {
    if (raw == null) return const DeviceRenderPreferences();
    final modeName = raw['qualityMode']?.toString();
    final mode = RenderQualityMode.values.firstWhere(
      (m) => m.name == modeName,
      orElse: () => RenderQualityMode.automatic,
    );
    final rawFps = (raw['maxFps'] as num?)?.toInt() ?? 60;
    final fps = rawFps <= 30 ? 30 : 60;
    final rawCache = (raw['cacheLimitMb'] as num?)?.toInt() ?? 256;
    return DeviceRenderPreferences(
      qualityMode: mode,
      maxFps: fps,
      shadowsEnabled: raw['shadowsEnabled'] as bool? ?? true,
      antialiasEnabled: raw['antialiasEnabled'] as bool? ?? true,
      batterySaver3D: raw['batterySaver3D'] as bool? ?? false,
      reducedMotionOverride: raw['reducedMotionOverride'] is bool
          ? raw['reducedMotionOverride'] as bool
          : null,
      highContrast: raw['highContrast'] as bool? ?? false,
      screenReaderSummaries: raw['screenReaderSummaries'] as bool? ?? true,
      cacheLimitMb: rawCache.clamp(64, 2048),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DeviceRenderPreferences &&
          runtimeType == other.runtimeType &&
          qualityMode == other.qualityMode &&
          maxFps == other.maxFps &&
          shadowsEnabled == other.shadowsEnabled &&
          antialiasEnabled == other.antialiasEnabled &&
          batterySaver3D == other.batterySaver3D &&
          reducedMotionOverride == other.reducedMotionOverride &&
          highContrast == other.highContrast &&
          screenReaderSummaries == other.screenReaderSummaries &&
          cacheLimitMb == other.cacheLimitMb;

  @override
  int get hashCode => Object.hash(
        qualityMode,
        maxFps,
        shadowsEnabled,
        antialiasEnabled,
        batterySaver3D,
        reducedMotionOverride,
        highContrast,
        screenReaderSummaries,
        cacheLimitMb,
      );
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

  static RenderQualityConfig fromPreferences(
    DeviceRenderPreferences prefs, {
    RenderQualityTier fallbackTier = RenderQualityTier.balanced,
    bool osReducedMotion = false,
  }) {
    final reducedMotion = prefs.reducedMotionOverride ?? osReducedMotion;
    final effectiveTier = prefs.batterySaver3D
        ? RenderQualityTier.powerSaver
        : switch (prefs.qualityMode) {
            RenderQualityMode.low => RenderQualityTier.powerSaver,
            RenderQualityMode.medium => RenderQualityTier.balanced,
            RenderQualityMode.high => RenderQualityTier.high,
            RenderQualityMode.automatic =>
              reducedMotion ? RenderQualityTier.powerSaver : fallbackTier,
          };

    final base = RenderQualityConfig.forTier(
      effectiveTier,
      reducedMotion: reducedMotion,
    );
    final cappedFps =
        prefs.batterySaver3D ? 30 : prefs.maxFps.clamp(24, base.targetFps);
    final shadows = !prefs.batterySaver3D &&
        effectiveTier != RenderQualityTier.powerSaver &&
        prefs.shadowsEnabled;
    final antialias = !prefs.batterySaver3D &&
        effectiveTier != RenderQualityTier.powerSaver &&
        prefs.antialiasEnabled;

    return RenderQualityConfig(
      tier: effectiveTier,
      targetFps: cappedFps,
      shadowsEnabled: shadows,
      msaaEnabled: antialias && effectiveTier == RenderQualityTier.high,
      fxaaEnabled: antialias,
      pixelRatioCap: prefs.batterySaver3D ? 1.0 : base.pixelRatioCap,
      reducedMotion: reducedMotion,
    );
  }

  static RenderQualityConfig fromContext(
    BuildContext context, {
    RenderQualityTier preferredTier = RenderQualityTier.balanced,
    DeviceRenderPreferences? overrides,
  }) {
    final media = MediaQuery.maybeOf(context);
    final osReducedMotion = (media?.disableAnimations ?? false) ||
        (media?.accessibleNavigation ?? false);
    if (overrides != null) {
      return RenderQualityConfig.fromPreferences(
        overrides,
        fallbackTier: preferredTier,
        osReducedMotion: osReducedMotion,
      );
    }
    return RenderQualityConfig.forTier(
      preferredTier,
      reducedMotion: osReducedMotion,
    );
  }

  Map<String, dynamic> toJsOptions() => <String, dynamic>{
        'tier': tier.name,
        'targetFps': targetFps,
        'antialias': msaaEnabled || fxaaEnabled,
        'shadows': shadowsEnabled,
        'pixelRatioCap': pixelRatioCap,
        'reducedMotion': reducedMotion,
      };
}
