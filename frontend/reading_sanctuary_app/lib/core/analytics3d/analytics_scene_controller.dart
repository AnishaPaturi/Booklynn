import 'dart:async';

import '../bookshelf3d/virtual_book_spec.dart';
import '../rendering3d/sanctuary_backend.dart';
import '../rendering3d/sanctuary_viewport.dart';

/// Callback fired when the user raycast-picks a 3D analytics element
/// (`analyticsBar`, `calendarDay`, `goal`, `clockHour`, `weekTower`,
/// `heatmapCell`, `book`).
typedef Analytics3DPickCallback = void Function(Map<String, dynamic> payload);

/// Reusable Three.js scene controller for all eight Phase F 3D analytics
/// screens (`40..47`), supporting zero-baseline quantitative inspection, live
/// payload updates (`setSceneData`), camera reset, and object raycast picking.
class Analytics3DSceneController extends SanctuarySceneController {
  Analytics3DSceneController({
    required SanctuarySceneId sceneId,
    Map<String, dynamic>? initialPayload,
    this.onPick,
  })  : _sceneId = sceneId,
        _payload = initialPayload ?? const <String, dynamic>{};

  final SanctuarySceneId _sceneId;
  Map<String, dynamic> _payload;
  final Analytics3DPickCallback? onPick;

  SanctuarySceneContext? _context;
  bool _orthoInspect = false;

  bool get orthoInspect => _orthoInspect;

  @override
  SanctuarySceneId get sceneId => _sceneId;

  @override
  Map<String, dynamic>? buildScenePayload(SanctuarySceneContext context) {
    return <String, dynamic>{
      ..._payload,
      'isDark': context.isDark,
      'orthoInspect': _orthoInspect,
    };
  }

  @override
  Future<void> onBuildScene(SanctuarySceneContext context) async {
    _context = context;
  }

  Future<void> updateSceneData(Map<String, dynamic> payload) async {
    _payload = payload;
    final ctx = _context;
    if (ctx == null) return;
    await ctx.engine.sendCommand('setSceneData', {
      ...payload,
      'isDark': ctx.isDark,
      'orthoInspect': _orthoInspect,
    });
  }

  Future<void> setOrthoInspection(bool enabled) async {
    _orthoInspect = enabled;
    final ctx = _context;
    if (ctx == null) return;
    await ctx.engine.sendCommand('setOrthoInspection', {'enabled': enabled});
  }

  Future<void> setWrapUpStage(int stage) async {
    final ctx = _context;
    if (ctx == null) return;
    await ctx.engine.sendCommand('setStage', {'stage': stage});
  }

  Future<void> resetCamera() async {
    _orthoInspect = false;
    final ctx = _context;
    if (ctx == null) return;
    await ctx.engine.sendCommand('resetCamera');
  }

  @override
  void onPickEvent(
    SanctuarySceneContext context,
    Map<String, dynamic> payload,
  ) {
    onPick?.call(payload);
  }

  @override
  void onDispose() {
    _context = null;
  }

  /// Projects [VirtualBookSpec] items cleanly into compact JSON maps accepted by
  /// `analytics_scenes.js`.
  static List<Map<String, dynamic>> serializeBookSpecs(
    List<VirtualBookSpec> specs, {
    int limit = 12,
  }) {
    return specs
        .take(limit)
        .map(
          (s) => <String, dynamic>{
            'bookId': s.bookId,
            'title': s.title,
            'author': s.author,
            'widthM': s.widthM,
            'heightM': s.heightM,
            'thicknessM': s.thicknessM,
            'frontColorHex': s.frontColorHex,
            'spineColorHex': s.spineColorHex,
            'backColorHex': s.backColorHex,
            'foilColorHex': s.foilColorHex,
          },
        )
        .toList();
  }
}
