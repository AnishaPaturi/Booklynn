import 'package:flutter/foundation.dart';

/// Tracks reusable 3D scene resources (geometries, materials, textures, and
/// lights) allocated for a Booklynn 3D viewport so every asset is accounted for
/// and released cleanly on teardown.
class SanctuaryAssetRegistry {
  final Set<String> _geometries = <String>{};
  final Set<String> _materials = <String>{};
  final Set<String> _textures = <String>{};
  final Set<String> _lights = <String>{};
  String? _activeScene;
  bool _disposed = false;

  bool get isDisposed => _disposed;
  String? get activeScene => _activeScene;
  int get trackedGeometryCount => _geometries.length;
  int get trackedAssetCount => _geometries.length;
  int get trackedMaterialCount => _materials.length;
  int get trackedTextureCount => _textures.length;
  int get trackedLightCount => _lights.length;

  void setActiveScene(String? sceneId) {
    if (_disposed) return;
    _activeScene = sceneId;
  }

  String trackGeometry(String id) {
    if (!_disposed) {
      _geometries.add(id);
    }
    return id;
  }

  String trackMaterial(String id) {
    if (!_disposed) {
      _materials.add(id);
    }
    return id;
  }

  String trackTexture(String id) {
    if (!_disposed) {
      _textures.add(id);
    }
    return id;
  }

  String trackLight(String id) {
    if (!_disposed) {
      _lights.add(id);
    }
    return id;
  }

  Future<void> disposeAll([Future<void> Function()? releaseEngine]) async {
    if (_disposed) return;
    _disposed = true;
    try {
      if (releaseEngine != null) {
        await releaseEngine();
      }
    } catch (error) {
      debugPrint('SanctuaryAssetRegistry: cleanup skipped ($error)');
    } finally {
      _lights.clear();
      _geometries.clear();
      _materials.clear();
      _textures.clear();
      _activeScene = null;
    }
  }
}
