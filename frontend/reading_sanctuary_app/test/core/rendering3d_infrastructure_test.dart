import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reading_sanctuary_app/core/design/booklynn_tokens.dart';
import 'package:reading_sanctuary_app/core/rendering3d/rendering3d.dart';
import 'package:vector_math/vector_math_64.dart';

class _ThrowingBackend implements Sanctuary3DBackend {
  @override
  Future<SanctuaryEngineHandle?> createHandle() =>
      Future<SanctuaryEngineHandle?>.error(StateError('Simulated GPU init error'));

  @override
  Widget buildEngineWidget(
    SanctuaryEngineHandle handle, {
    required SanctuaryEngineEventCallback onEvent,
    required ValueChanged<Object> onError,
  }) =>
      const SizedBox.shrink();
}

class _FakeEngineHandle implements SanctuaryEngineHandle {
  final List<String> calls = [];
  SanctuaryEngineEventCallback? _onEvent;

  void bindEventSink(SanctuaryEngineEventCallback sink) {
    _onEvent = sink;
  }

  @override
  Future<void> loadScene(
    SanctuarySceneId scene, {
    required bool isDark,
    required RenderQualityConfig quality,
    int initialStep = 0,
    Map<String, dynamic>? sceneData,
  }) async {
    calls.add('loadScene:${scene.name}:dark=$isDark:step=$initialStep');
    _onEvent?.call('ready', {'scene': scene.name});
  }

  @override
  Future<void> sendCommand(
    String method, [
    Map<String, dynamic>? payload,
  ]) async {
    calls.add('command:$method');
  }

  @override
  Future<void> setStep(int step) async {
    calls.add('setStep:$step');
  }

  @override
  Future<void> sendDrag(double dx, double dy) async {
    calls.add('drag:${dx.round()},${dy.round()}');
  }

  @override
  Future<void> pickNormalized(double normX, double normY) async {
    calls.add('pick');
    _onEvent?.call('pick', {'type': 'book', 'title': 'The Midnight Study'});
  }

  @override
  Future<void> pause() async {
    calls.add('pause');
  }

  @override
  Future<void> resume() async {
    calls.add('resume');
  }

  @override
  Future<void> dispose() async {
    calls.add('dispose');
  }
}

class _FakeBackend implements Sanctuary3DBackend {
  _FakeBackend(this.handle);

  final _FakeEngineHandle handle;

  @override
  Future<SanctuaryEngineHandle?> createHandle() async => handle;

  @override
  Widget buildEngineWidget(
    SanctuaryEngineHandle handle, {
    required SanctuaryEngineEventCallback onEvent,
    required ValueChanged<Object> onError,
  }) {
    if (handle is _FakeEngineHandle) {
      handle.bindEventSink(onEvent);
    }
    return const SizedBox.expand(key: ValueKey('fake-3d-canvas'));
  }
}

class _CountingSceneController extends SanctuarySceneController {
  int disposeCalls = 0;
  Map<String, dynamic>? lastPick;

  @override
  SanctuarySceneId get sceneId => SanctuarySceneId.landing;

  @override
  Future<void> onBuildScene(SanctuarySceneContext context) async {
    context.registry.trackGeometry('test_box');
  }

  @override
  void onPickEvent(
    SanctuarySceneContext context,
    Map<String, dynamic> payload,
  ) {
    lastPick = payload;
  }

  @override
  void onDispose() {
    disposeCalls++;
  }
}

void main() {
  tearDown(() {
    Sanctuary3DRenderRuntime.forceFallbackInTests = false;
    Sanctuary3DRenderRuntime.backend = const ThreeJsWebViewBackend();
  });

  group('SanctuaryGeometryFactory procedural meshes', () {
    test('generates valid vertices, normals, uvs and UINT32 indices', () {
      final meshes = <ProceduralMeshData>[
        SanctuaryGeometryFactory.box(width: 0.7, height: 1.0, depth: 0.16),
        SanctuaryGeometryFactory.curvedSpine(radius: 0.08, height: 1.0),
        SanctuaryGeometryFactory.archedPageSheet(width: 0.65, height: 0.95),
        SanctuaryGeometryFactory.cylinder(radius: 0.2, length: 0.5),
        SanctuaryGeometryFactory.sphere(radius: 0.25),
        SanctuaryGeometryFactory.cone(radius: 0.2, height: 0.3),
        SanctuaryGeometryFactory.plane(width: 4.0, depth: 4.0),
      ];

      for (final geom in meshes) {
        final vertexCount = geom.vertexCount;
        expect(vertexCount, greaterThan(0));
        expect(geom.vertices.length % 3, 0);
        expect(geom.normals.length, vertexCount * 3);
        expect(geom.uvs.length, vertexCount * 2);
        expect(geom.indexType, SanctuaryIndexType.uint32);
        expect(geom.indices.length % 3, 0);
        expect(geom.indices.every((idx) => idx < vertexCount), isTrue);
      }
    });
  });

  group('SanctuaryCameraRig & Lighting & Materials', () {
    test('clamps gesture drag offsets and snaps cleanly under reduced motion',
        () {
      final rig = SanctuaryCameraRig(
        initial: CameraKeyframe(
          position: Vector3(0, 1, 3),
          target: Vector3(0, 0, 0),
          focalLengthMm: 30,
        ),
      );

      rig.addGestureDelta(5000, -5000, maxYaw: 0.25, maxPitch: 0.15);
      rig.update(0.016, reducedMotion: true);
      expect(rig.yawOffset.abs(), lessThanOrEqualTo(0.25));
      expect(rig.pitchOffset.abs(), lessThanOrEqualTo(0.15));

      final next = CameraKeyframe(
        position: Vector3(4, 2, 5),
        target: Vector3(4, 0, 0),
        focalLengthMm: 36,
      );
      rig.transitionTo(next);
      rig.update(0.016, reducedMotion: true);
      expect(rig.currentPosition.x, closeTo(4.0, 0.001));
      expect(rig.currentLookAt.x, closeTo(4.0, 0.001));
      expect(rig.verticalFovDegrees, inInclusiveRange(24.0, 65.0));
    });

    test('interpolates smoothly between keyframes over time', () {
      final rig = SanctuaryCameraRig(
        initial: CameraKeyframe(
          position: Vector3(0, 0, 4),
          target: Vector3.zero(),
        ),
      );
      rig.transitionTo(
        CameraKeyframe(
          position: Vector3(4.6, 0.8, 3.0),
          target: Vector3(4.6, 0.2, 0.0),
        ),
      );
      rig.update(0.05);
      expect(rig.currentPosition.x, greaterThan(0));
      expect(rig.currentPosition.x, lessThan(4.6));
    });

    test('builds light/dark lighting presets and caches procedural textures & materials',
        () {
      final registry = SanctuaryAssetRegistry();
      final textures = SanctuaryTextureFactory(registry);
      final materials = SanctuaryMaterialLibrary(registry, textures);
      final lighting = SanctuaryLightingRig(registry);

      lighting.applyPreset(
        SanctuaryLightingPreset.sanctuary(isDark: true),
        shadowsEnabled: true,
      );
      expect(registry.trackedLightCount, 3);
      expect(lighting.shadowsEnabled, isTrue);

      final linen = textures.getLinenCoverTexture(
        baseColor: BooklynnDarkPalette.instance.leatherPlum,
        foilColor: BooklynnDarkPalette.instance.warmGold,
      );
      final wood = textures.getWoodGrainTexture();
      final page = textures.getPrintedPageTexture();
      final block = textures.getPageBlockTexture();
      expect(linen.rgbaBytes.length, linen.width * linen.height * 4);
      expect(wood.rgbaBytes.length, wood.width * wood.height * 4);
      expect(page.rgbaBytes.length, page.width * page.height * 4);
      expect(block.rgbaBytes.length, block.width * block.height * 4);
      expect(textures.cachedCount, 4);

      final m1 = materials.fromSpec(
        'cover',
        Booklynn3DMaterials.royalBookCloth,
        baseColorTexture: linen,
      );
      final m2 = materials.fromSpec(
        'cover',
        Booklynn3DMaterials.royalBookCloth,
        baseColorTexture: linen,
      );
      expect(identical(m1, m2), isTrue);
      expect(registry.trackedMaterialCount, 1);
    });
  });

  group('RenderQualityConfig & AssetRegistry', () {
    testWidgets('detects reduced motion from MediaQuery', (tester) async {
      late RenderQualityConfig captured;
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: Builder(builder: (context) {
            captured = RenderQualityConfig.fromContext(
              context,
              preferredTier: RenderQualityTier.high,
            );
            return const SizedBox.shrink();
          }),
        ),
      );
      expect(captured.reducedMotion, isTrue);
      expect(captured.targetFps, 30);
    });

    test('SanctuaryAssetRegistry disposes safely and idempotently', () async {
      final registry = SanctuaryAssetRegistry();
      registry.trackGeometry('g1');
      registry.trackMaterial('m1');
      registry.trackTexture('t1');
      registry.trackLight('l1');
      var engineReleased = 0;

      await registry.disposeAll(() async {
        engineReleased++;
      });
      await registry.disposeAll(() async {
        engineReleased++;
      });

      expect(registry.isDisposed, isTrue);
      expect(engineReleased, 1);
      expect(registry.trackedAssetCount, 0);
      expect(registry.trackedMaterialCount, 0);
      expect(registry.trackedTextureCount, 0);
      expect(registry.trackedLightCount, 0);
    });
  });

  group('SanctuaryViewport live WebGL simulation, fallback, and lifecycle', () {
    testWidgets('mounts 3D scene, forwards drag/pick, pauses & disposes cleanly',
        (tester) async {
      final fakeHandle = _FakeEngineHandle();
      Sanctuary3DRenderRuntime.backend = _FakeBackend(fakeHandle);
      final controller = _CountingSceneController();
      SanctuaryRenderStatus? latestStatus;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SanctuaryViewport(
              controller: controller,
              enablePicking: true,
              onStatusChanged: (s) => latestStatus = s,
              fallbackBuilder: (_, status) => Text('status:${status.name}'),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();

      expect(latestStatus, SanctuaryRenderStatus.ready);
      expect(find.byKey(const ValueKey('fake-3d-canvas')), findsOneWidget);
      expect(fakeHandle.calls, contains('loadScene:landing:dark=false:step=0'));

      // Drag & tap pick forwarding
      await tester.drag(find.byType(SanctuaryViewport), const Offset(24, -12));
      await tester.tap(find.byType(SanctuaryViewport));
      await tester.pump();
      expect(fakeHandle.calls.any((c) => c.startsWith('drag:')), isTrue);
      expect(fakeHandle.calls, contains('pick'));
      expect(controller.lastPick?['title'], 'The Midnight Study');

      // Lifecycle pause -> resume
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      expect(fakeHandle.calls, contains('pause'));

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(fakeHandle.calls.last, 'resume');

      // Dispose unmounts engine & calls controller.onDispose
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      expect(fakeHandle.calls, contains('dispose'));
      expect(controller.disposeCalls, greaterThanOrEqualTo(1));
    });

    testWidgets('falls back cleanly when GPU initialization fails',
        (tester) async {
      Sanctuary3DRenderRuntime.backend = _ThrowingBackend();
      final controller = _CountingSceneController();
      SanctuaryRenderStatus? latestStatus;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SanctuaryViewport(
              controller: controller,
              onStatusChanged: (s) => latestStatus = s,
              fallbackBuilder: (_, status) => Text('status:${status.name}'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(latestStatus, SanctuaryRenderStatus.fallback);
      expect(find.text('status:fallback'), findsOneWidget);
      expect(controller.disposeCalls, greaterThanOrEqualTo(1));
    });

    testWidgets('disposes cleanly when forceFallbackInTests is active',
        (tester) async {
      Sanctuary3DRenderRuntime.forceFallbackInTests = true;
      final controller = _CountingSceneController();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SanctuaryViewport(
              controller: controller,
              fallbackBuilder: (_, status) => Text('fallback:${status.name}'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('fallback:fallback'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      expect(controller.disposeCalls, greaterThanOrEqualTo(1));
    });

    test('BooklynnPalette provides distinct light and dark token sets', () {
      expect(BooklynnLightPalette.instance.brightness, Brightness.light);
      expect(BooklynnDarkPalette.instance.brightness, Brightness.dark);
      expect(
        BooklynnLightPalette.instance.surface,
        isNot(BooklynnDarkPalette.instance.surface),
      );
    });
  });
}
