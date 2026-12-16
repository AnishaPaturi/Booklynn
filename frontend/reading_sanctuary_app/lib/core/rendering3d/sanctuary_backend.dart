import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import 'quality_config.dart';

enum SanctuarySceneId {
  splash,
  landing,
  onboarding,
  collection,
  bookshelfGallery,
  bookshelfDetail,
  readingDesk,
  dnfCinematic,
  hybridReader,
  readAloud,
  journalDesk,
  analyticsMuseum,
  goalsGallery,
  yearlyWrapUp,
  calendarSculpture,
  activityObservatory,
  dailyClock,
  weeklyTowers,
  annualHeatmap,
  profileSanctuary,
  correspondenceDesk,
}

typedef SanctuaryEngineEventCallback = void Function(
  String event,
  Map<String, dynamic> payload,
);

/// Active handle to a live 3D rendering engine session (`Booklynn3D` on Three.js
/// WebGL2 or a test mock).
abstract class SanctuaryEngineHandle {
  Future<void> loadScene(
    SanctuarySceneId scene, {
    required bool isDark,
    required RenderQualityConfig quality,
    int initialStep = 0,
    Map<String, dynamic>? sceneData,
  });

  Future<void> setStep(int step);

  Future<void> sendDrag(double dx, double dy);

  Future<void> pickNormalized(double normX, double normY);

  Future<void> sendCommand(
    String method, [
    Map<String, dynamic>? payload,
  ]);

  Future<void> pause();

  Future<void> resume();

  Future<void> dispose();
}

/// Optional data bridge for library scenes. Entry scene handles need no changes.
abstract interface class SanctuaryCollectionHandle {
  void configureCollection(Map<String, dynamic> data);
  Future<void> setCollectionPlaying(bool playing);
  Future<void> configureInspection(String action);
  Future<void> scaleInspection(double factor);
  Future<void> setBookFrontTexture(String bookId, String pngDataUrl);
}

/// Abstracts the 3D engine lifecycle so mobile/web builds render real-time
/// Three.js WebGL2 PBR scenes while headless VM tests fall back gracefully.
abstract class Sanctuary3DBackend {
  Future<SanctuaryEngineHandle?> createHandle();

  Widget buildEngineWidget(
    SanctuaryEngineHandle handle, {
    required SanctuaryEngineEventCallback onEvent,
    required ValueChanged<Object> onError,
  });
}

class ThreeJsWebViewBackend implements Sanctuary3DBackend {
  const ThreeJsWebViewBackend();

  @override
  Future<SanctuaryEngineHandle?> createHandle() async {
    if (InAppWebViewPlatform.instance == null) {
      return null;
    }
    return _ThreeJsWebViewHandle();
  }

  @override
  Widget buildEngineWidget(
    SanctuaryEngineHandle handle, {
    required SanctuaryEngineEventCallback onEvent,
    required ValueChanged<Object> onError,
  }) {
    if (handle is! _ThreeJsWebViewHandle) {
      return const SizedBox.shrink();
    }
    return _ThreeJsWebViewSurface(
      handle: handle,
      onEvent: onEvent,
      onError: onError,
    );
  }
}

class _ThreeJsWebViewHandle
    implements SanctuaryEngineHandle, SanctuaryCollectionHandle {
  InAppWebViewController? _controller;
  bool _disposed = false;
  ({
    SanctuarySceneId scene,
    bool isDark,
    RenderQualityConfig quality,
    int initialStep,
    Map<String, dynamic>? sceneData,
  })? _pendingLoad;

  Map<String, dynamic>? _collection;

  @override
  void configureCollection(Map<String, dynamic> data) => _collection = data;

  @override
  Future<void> configureInspection(String action) => _eval(
      'window.Booklynn3D && window.Booklynn3D.inspect(${jsonEncode(action)});');

  @override
  Future<void> scaleInspection(double factor) => _eval(
      'window.Booklynn3D && window.Booklynn3D.scaleBook(${factor.toStringAsFixed(4)});');

  @override
  Future<void> setBookFrontTexture(String bookId, String pngDataUrl) => _eval(
      'window.Booklynn3D && window.Booklynn3D.setBookFront(${jsonEncode(bookId)}, ${jsonEncode(pngDataUrl)});');

  @override
  Future<void> setCollectionPlaying(bool playing) => _eval(
      'window.Booklynn3D && window.Booklynn3D.setCollectionPlaying($playing);');

  void attach(InAppWebViewController controller) {
    _controller = controller;
    final pending = _pendingLoad;
    if (pending != null && !_disposed) {
      _pendingLoad = null;
      unawaited(
        loadScene(
          pending.scene,
          isDark: pending.isDark,
          quality: pending.quality,
          initialStep: pending.initialStep,
          sceneData: pending.sceneData,
        ),
      );
    }
  }

  Future<void> _eval(String script) async {
    final controller = _controller;
    if (_disposed || controller == null) return;
    try {
      await controller.evaluateJavascript(source: script);
    } catch (_) {}
  }

  @override
  Future<void> loadScene(
    SanctuarySceneId scene, {
    required bool isDark,
    required RenderQualityConfig quality,
    int initialStep = 0,
    Map<String, dynamic>? sceneData,
  }) async {
    if (_disposed) return;
    final controller = _controller;
    if (controller == null) {
      _pendingLoad = (
        scene: scene,
        isDark: isDark,
        quality: quality,
        initialStep: initialStep,
        sceneData: sceneData,
      );
      return;
    }

    final opts = jsonEncode(<String, dynamic>{
      'isDark': isDark,
      ...quality.toJsOptions(),
      'step': initialStep,
      if (scene == SanctuarySceneId.collection) 'collection': _collection,
      if (sceneData != null) 'sceneData': sceneData,
    });

    final result = await controller.evaluateJavascript(
      source:
          "window.Booklynn3D ? window.Booklynn3D.loadScene('${scene.name}', $opts) : false;",
    );
    if (result == false || result == 'false') {
      throw StateError('WebGL Three.js initialization returned false');
    }
  }

  @override
  Future<void> sendCommand(
    String method, [
    Map<String, dynamic>? payload,
  ]) {
    final encodedMethod = jsonEncode(method);
    final encodedPayload = jsonEncode(payload ?? const <String, dynamic>{});
    return _eval(
      'window.Booklynn3D && window.Booklynn3D.command($encodedMethod, $encodedPayload);',
    );
  }

  @override
  Future<void> setStep(int step) =>
      _eval('window.Booklynn3D && window.Booklynn3D.setStep($step);');

  @override
  Future<void> sendDrag(double dx, double dy) => _eval(
        'window.Booklynn3D && window.Booklynn3D.drag(${dx.toStringAsFixed(3)}, ${dy.toStringAsFixed(3)});',
      );

  @override
  Future<void> pickNormalized(double normX, double normY) => _eval(
        'window.Booklynn3D && window.Booklynn3D.pick(${normX.toStringAsFixed(4)}, ${normY.toStringAsFixed(4)});',
      );

  @override
  Future<void> pause() =>
      _eval('window.Booklynn3D && window.Booklynn3D.pause();');

  @override
  Future<void> resume() =>
      _eval('window.Booklynn3D && window.Booklynn3D.resume();');

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    final controller = _controller;
    _controller = null;
    if (controller != null) {
      try {
        await controller.evaluateJavascript(
          source: 'window.Booklynn3D && window.Booklynn3D.dispose();',
        );
      } catch (_) {}
    }
  }
}

class _ThreeJsWebViewSurface extends StatefulWidget {
  const _ThreeJsWebViewSurface({
    required this.handle,
    required this.onEvent,
    required this.onError,
  });

  final _ThreeJsWebViewHandle handle;
  final SanctuaryEngineEventCallback onEvent;
  final ValueChanged<Object> onError;

  @override
  State<_ThreeJsWebViewSurface> createState() => _ThreeJsWebViewSurfaceState();
}

class _ThreeJsWebViewSurfaceState extends State<_ThreeJsWebViewSurface> {
  bool _reportedError = false;
  bool _attached = false;

  void _emitError(Object error) {
    if (_reportedError) return;
    _reportedError = true;
    widget.onError(error);
  }

  @override
  Widget build(BuildContext context) {
    return InAppWebView(
      initialFile: kIsWeb
          ? 'assets/assets/3d/sanctuary.html'
          : 'assets/3d/sanctuary.html',
      initialSettings: InAppWebViewSettings(
        javaScriptEnabled: true,
        transparentBackground: true,
        supportZoom: false,
        verticalScrollBarEnabled: false,
        horizontalScrollBarEnabled: false,
        disableContextMenu: true,
        mediaPlaybackRequiresUserGesture: false,
      ),
      onWebViewCreated: (controller) {
        controller.addJavaScriptHandler(
          handlerName: 'booklynn3d',
          callback: (args) {
            if (args.isNotEmpty && args.first is Map) {
              final map = Map<String, dynamic>.from(args.first as Map);
              final event = map['event']?.toString() ?? '';
              final payload = map['payload'] is Map
                  ? Map<String, dynamic>.from(map['payload'] as Map)
                  : const <String, dynamic>{};
              widget.onEvent(event, payload);
            }
            return null;
          },
        );
      },
      onLoadStop: (controller, url) {
        if (_attached) return;
        _attached = true;
        try {
          widget.handle.attach(controller);
        } catch (error) {
          _emitError(error);
        }
      },
      onReceivedError: (controller, request, error) {
        if (request.isForMainFrame ?? true) {
          _emitError(StateError(error.description));
        }
      },
    );
  }
}

/// Configurable runtime hook for tests or devices where fallback is desired.
class Sanctuary3DRenderRuntime {
  static Sanctuary3DBackend backend = const ThreeJsWebViewBackend();

  /// Reactive device-level 3D rendering settings pushed by Settings / app startup
  /// so mounted 3D viewports adapt quality, shadows, FPS, and reduced motion live.
  static final ValueNotifier<DeviceRenderPreferences> renderPreferences =
      ValueNotifier<DeviceRenderPreferences>(const DeviceRenderPreferences());

  @visibleForTesting
  static bool forceFallbackInTests = false;

  static bool get shouldForceFallback => forceFallbackInTests;
}
