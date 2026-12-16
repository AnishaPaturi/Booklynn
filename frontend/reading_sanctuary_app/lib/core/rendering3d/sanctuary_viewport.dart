import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'asset_registry.dart';
import 'camera_rig.dart';
import 'lighting_rig.dart';
import 'material_library.dart';
import 'quality_config.dart';
import 'render_preference.dart';
import 'sanctuary_backend.dart';
import 'texture_factory.dart';

enum SanctuaryRenderStatus {
  initializing,
  ready,
  fallback,
}

class SanctuarySceneContext {
  SanctuarySceneContext({
    required this.engine,
    required this.registry,
    required this.textures,
    required this.materials,
    required this.cameraRig,
    required this.lightingRig,
    required this.quality,
    required this.isDark,
  });

  final SanctuaryEngineHandle engine;
  final SanctuaryAssetRegistry registry;
  final SanctuaryTextureFactory textures;
  final SanctuaryMaterialLibrary materials;
  final SanctuaryCameraRig cameraRig;
  final SanctuaryLightingRig lightingRig;
  final RenderQualityConfig quality;
  final bool isDark;
}

/// Scene contract implemented by each 3D Booklynn screen (`Splash`, `Landing`,
/// `Onboarding`) so one shared WebGL2 Three.js viewport & lifecycle drives all
/// 3D screens cleanly.
abstract class SanctuarySceneController {
  SanctuarySceneId get sceneId;

  int get initialStep => 0;

  Map<String, dynamic>? buildScenePayload(SanctuarySceneContext context) =>
      null;

  Future<void> onBuildScene(SanctuarySceneContext context);

  void onUpdate(SanctuarySceneContext context, double dt) {}

  void onDrag(SanctuarySceneContext context, Offset delta) {
    context.cameraRig.addGestureDelta(delta.dx, delta.dy);
    unawaited(context.engine.sendDrag(delta.dx, delta.dy));
  }

  void onScale(SanctuarySceneContext context, double factor) {}
  void onReset(SanctuarySceneContext context) {}
  void onZoom(SanctuarySceneContext context, double scaleFactor) {
    unawaited(context.engine.sendCommand('zoom', {'scale': scaleFactor}));
  }

  void onPickEvent(
    SanctuarySceneContext context,
    Map<String, dynamic> payload,
  ) {}

  void onDispose() {}
}

/// Shared real-time 3D viewport managing Three.js initialization, lifecycle
/// pause/resume on app backgrounding or inactivity, gesture forwarding, strict
/// GPU cleanup on disposal, and automatic fallback UI when WebGL is unavailable.
class SanctuaryViewport extends StatelessWidget {
  const SanctuaryViewport({
    super.key,
    required this.controller,
    required this.fallbackBuilder,
    this.preferredQuality = RenderQualityTier.balanced,
    this.active = true,
    this.enablePicking = false,
    this.enableInspectionGestures = false,
    this.onStatusChanged,
  });

  final SanctuarySceneController controller;
  final Widget Function(BuildContext context, SanctuaryRenderStatus status)
      fallbackBuilder;
  final RenderQualityTier preferredQuality;
  final bool active;
  final bool enablePicking;
  final bool enableInspectionGestures;
  final ValueChanged<SanctuaryRenderStatus>? onStatusChanged;

  @override
  Widget build(BuildContext context) =>
      ValueListenableBuilder<RenderQualityTier?>(
        valueListenable: RenderPreference.selected,
        builder: (context, tier, _) => _ManagedSanctuaryViewport(
          key: ValueKey(tier ?? preferredQuality),
          controller: controller,
          fallbackBuilder: fallbackBuilder,
          preferredQuality: tier ?? preferredQuality,
          active: active,
          enablePicking: enablePicking,
          enableInspectionGestures: enableInspectionGestures,
          onStatusChanged: onStatusChanged,
        ),
      );
}

class _ManagedSanctuaryViewport extends StatefulWidget {
  const _ManagedSanctuaryViewport({
    super.key,
    required this.controller,
    required this.fallbackBuilder,
    this.preferredQuality = RenderQualityTier.balanced,
    this.active = true,
    this.enablePicking = false,
    this.enableInspectionGestures = false,
    this.onStatusChanged,
  });

  final SanctuarySceneController controller;
  final Widget Function(BuildContext context, SanctuaryRenderStatus status)
      fallbackBuilder;
  final RenderQualityTier preferredQuality;
  final bool active;
  final bool enablePicking;
  final bool enableInspectionGestures;
  final ValueChanged<SanctuaryRenderStatus>? onStatusChanged;

  @override
  State<_ManagedSanctuaryViewport> createState() => _SanctuaryViewportState();
}

class _SanctuaryViewportState extends State<_ManagedSanctuaryViewport>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  SanctuaryEngineHandle? _engine;
  SanctuaryAssetRegistry? _registry;
  SanctuaryTextureFactory? _textures;
  SanctuaryMaterialLibrary? _materials;
  SanctuaryCameraRig? _cameraRig;
  SanctuarySceneContext? _sceneContext;
  Ticker? _ticker;
  Timer? _bootTimeout;

  SanctuaryRenderStatus _status = SanctuaryRenderStatus.initializing;
  Duration? _lastElapsed;
  bool _isDisposed = false;
  bool _appPaused = false;
  bool _engineLoadSent = false;
  double _inspectionScale = 1;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Sanctuary3DRenderRuntime.renderPreferences
        .addListener(_onRenderPreferencesChanged);
    _ticker = createTicker(_onTick);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_isDisposed) {
        unawaited(_initializeEngine());
      }
    });
  }

  void _onRenderPreferencesChanged() {
    if (_isDisposed || !mounted) return;
    final nextQuality = RenderQualityConfig.fromContext(
      context,
      preferredTier: widget.preferredQuality,
      overrides: Sanctuary3DRenderRuntime.renderPreferences.value,
    );
    final ctx = _sceneContext;
    if (ctx != null) {
      _sceneContext = SanctuarySceneContext(
        engine: ctx.engine,
        registry: ctx.registry,
        textures: ctx.textures,
        materials: ctx.materials,
        cameraRig: ctx.cameraRig,
        lightingRig: ctx.lightingRig,
        quality: nextQuality,
        isDark: ctx.isDark,
      );
      ctx.lightingRig.applyPreset(
        SanctuaryLightingPreset.sanctuary(isDark: ctx.isDark),
        shadowsEnabled: nextQuality.shadowsEnabled,
      );
      unawaited(ctx.engine.sendCommand('setQuality', nextQuality.toJsOptions()));
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final size = MediaQuery.maybeSizeOf(context);
    if (size != null && size.height > 0) {
      _cameraRig?.setAspect(size.width / size.height);
    }
  }

  @override
  void didUpdateWidget(covariant _ManagedSanctuaryViewport oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active != widget.active) {
      _syncRenderLoop();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _appPaused = state != AppLifecycleState.resumed;
    _syncRenderLoop();
  }

  void _syncRenderLoop() {
    final shouldRender = widget.active &&
        !_appPaused &&
        !_isDisposed &&
        _status == SanctuaryRenderStatus.ready &&
        _engine != null;

    if (shouldRender) {
      if (!(_ticker?.isActive ?? false)) {
        _lastElapsed = null;
        _ticker?.start();
      }
      unawaited(_engine!.resume());
    } else {
      if (_ticker?.isActive ?? false) {
        _ticker?.stop();
      }
      if (_engine != null) {
        unawaited(_engine!.pause());
      }
    }
  }

  void _setStatus(SanctuaryRenderStatus next) {
    if (!mounted || _isDisposed) return;
    if (_status == next) return;
    setState(() => _status = next);
    widget.onStatusChanged?.call(next);
  }

  Future<void> _initializeEngine() async {
    if (Sanctuary3DRenderRuntime.shouldForceFallback) {
      _setStatus(SanctuaryRenderStatus.fallback);
      return;
    }

    try {
      final quality = RenderQualityConfig.fromContext(
        context,
        preferredTier: widget.preferredQuality,
        overrides: Sanctuary3DRenderRuntime.renderPreferences.value,
      );
      final isDark = Theme.of(context).brightness == Brightness.dark;

      final engine = await Sanctuary3DRenderRuntime.backend
          .createHandle()
          .timeout(const Duration(seconds: 5));

      if (_isDisposed || !mounted || engine == null) {
        await engine?.dispose();
        if (mounted && !_isDisposed) {
          _setStatus(SanctuaryRenderStatus.fallback);
        }
        return;
      }

      _engine = engine;
      final registry = SanctuaryAssetRegistry()
        ..setActiveScene(widget.controller.sceneId.name);
      final textures = SanctuaryTextureFactory(registry);
      final materials = SanctuaryMaterialLibrary(registry, textures);
      final cameraRig = SanctuaryCameraRig();
      final lightingRig = SanctuaryLightingRig(registry);

      final size = MediaQuery.maybeSizeOf(context);
      if (size != null && size.height > 0) {
        cameraRig.setAspect(size.width / size.height);
      }

      lightingRig.applyPreset(
        SanctuaryLightingPreset.sanctuary(isDark: isDark),
        shadowsEnabled: quality.shadowsEnabled,
      );

      final ctx = SanctuarySceneContext(
        engine: engine,
        registry: registry,
        textures: textures,
        materials: materials,
        cameraRig: cameraRig,
        lightingRig: lightingRig,
        quality: quality,
        isDark: isDark,
      );

      _registry = registry;
      _textures = textures;
      _materials = materials;
      _cameraRig = cameraRig;
      _sceneContext = ctx;

      await widget.controller.onBuildScene(ctx);
      if (_isDisposed || !mounted) return;

      _bootTimeout = Timer(const Duration(seconds: 6), () {
        if (!_isDisposed && mounted && _status != SanctuaryRenderStatus.ready) {
          _switchToFallback(TimeoutException('Three.js WebGL boot timed out'));
        }
      });

      setState(() {});
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!_isDisposed && mounted) {
          unawaited(_triggerEngineLoad());
        }
      });
    } catch (error) {
      _switchToFallback(error);
    }
  }

  Future<void> _triggerEngineLoad() async {
    if (_engineLoadSent || _isDisposed) return;
    final ctx = _sceneContext;
    if (ctx == null) return;
    _engineLoadSent = true;
    try {
      await ctx.engine.loadScene(
        widget.controller.sceneId,
        isDark: ctx.isDark,
        quality: ctx.quality,
        initialStep: widget.controller.initialStep,
        sceneData: widget.controller.buildScenePayload(ctx),
      );
    } catch (error) {
      _engineLoadSent = false;
      _switchToFallback(error);
    }
  }

  void _handleEngineEvent(String event, Map<String, dynamic> payload) {
    if (_isDisposed || !mounted) return;
    if (event == 'booted') {
      _engineLoadSent = false;
      unawaited(_triggerEngineLoad());
      return;
    }
    if (event == 'ready') {
      _bootTimeout?.cancel();
      _setStatus(SanctuaryRenderStatus.ready);
      _syncRenderLoop();
      return;
    }
    if (event == 'pick') {
      final ctx = _sceneContext;
      if (ctx != null) {
        widget.controller.onPickEvent(ctx, payload);
      }
    }
  }

  void _switchToFallback(Object error) {
    debugPrint('SanctuaryViewport: falling back to native UI ($error)');
    _bootTimeout?.cancel();
    unawaited(_cleanupResources());
    _setStatus(SanctuaryRenderStatus.fallback);
  }

  void _onTick(Duration elapsed) {
    final ctx = _sceneContext;
    if (ctx == null ||
        _isDisposed ||
        !widget.active ||
        _appPaused ||
        _status != SanctuaryRenderStatus.ready) {
      return;
    }

    final prev = _lastElapsed;
    _lastElapsed = elapsed;
    final dt = prev == null
        ? 0.016
        : ((elapsed - prev).inMicroseconds / 1000000.0).clamp(0.001, 0.05);

    ctx.cameraRig.update(dt, reducedMotion: ctx.quality.reducedMotion);
    widget.controller.onUpdate(ctx, dt);
  }

  void _handleTapUp(TapUpDetails details, BoxConstraints constraints) {
    final ctx = _sceneContext;
    if (!widget.enablePicking ||
        ctx == null ||
        _status != SanctuaryRenderStatus.ready ||
        constraints.maxWidth <= 0 ||
        constraints.maxHeight <= 0) {
      return;
    }
    final normX =
        (details.localPosition.dx / constraints.maxWidth).clamp(0.0, 1.0);
    final normY =
        (details.localPosition.dy / constraints.maxHeight).clamp(0.0, 1.0);
    unawaited(ctx.engine.pickNormalized(normX, normY));
  }

  Future<void> _cleanupResources() async {
    _bootTimeout?.cancel();
    _ticker?.stop();
    final engine = _engine;
    _engine = null;
    _sceneContext = null;

    try {
      widget.controller.onDispose();
    } catch (_) {}
    try {
      _materials?.clearCache();
      _textures?.dispose();
      await _registry?.disposeAll(engine?.dispose);
    } catch (_) {
      if (engine != null) {
        try {
          await engine.dispose();
        } catch (_) {}
      }
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    Sanctuary3DRenderRuntime.renderPreferences
        .removeListener(_onRenderPreferencesChanged);
    WidgetsBinding.instance.removeObserver(this);
    _bootTimeout?.cancel();
    _ticker?.dispose();
    _ticker = null;
    unawaited(_cleanupResources());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final engine = _engine;
    if (_status == SanctuaryRenderStatus.fallback || engine == null) {
      return widget.fallbackBuilder(context, _status);
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        return GestureDetector(
          behavior: HitTestBehavior.translucent,
          onScaleStart: (_) => _inspectionScale = 1.0,
          onScaleUpdate: (details) {
            final ctx = _sceneContext;
            if (ctx == null || _status != SanctuaryRenderStatus.ready) return;
            if (details.pointerCount >= 2 &&
                (details.scale - _inspectionScale).abs() > 0.015) {
              final factor = details.scale /
                  (_inspectionScale == 0 ? 1.0 : _inspectionScale);
              _inspectionScale = details.scale;
              if (factor.isFinite && factor > 0) {
                if (widget.enableInspectionGestures) {
                  widget.controller.onScale(ctx, factor);
                } else {
                  widget.controller.onZoom(ctx, factor);
                }
              }
            } else if (details.focalPointDelta != Offset.zero) {
              widget.controller.onDrag(ctx, details.focalPointDelta);
            }
          },
          onDoubleTap: widget.enableInspectionGestures
              ? () {
                  final ctx = _sceneContext;
                  if (ctx != null && _status == SanctuaryRenderStatus.ready) {
                    widget.controller.onReset(ctx);
                  }
                }
              : null,
          onTapUp: widget.enablePicking
              ? (details) => _handleTapUp(details, constraints)
              : null,
          child: Stack(
            fit: StackFit.expand,
            children: [
              widget.fallbackBuilder(context, _status),
              Positioned.fill(
                child: IgnorePointer(
                  child: Sanctuary3DRenderRuntime.backend.buildEngineWidget(
                    engine,
                    onEvent: _handleEngineEvent,
                    onError: _switchToFallback,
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
