import 'package:flutter/material.dart';
import 'package:vector_math/vector_math_64.dart';

import '../../../../core/design/booklynn_tokens.dart';
import '../../../../core/rendering3d/rendering3d.dart';

/// Shared Three.js controller for Booklynn's independent Virtual Reading
/// Sanctuary Landing page (`/landing`).
class LandingSceneController extends SanctuarySceneController {
  LandingSceneController({this.onSelectedBookChanged});

  final ValueChanged<String?>? onSelectedBookChanged;

  @override
  SanctuarySceneId get sceneId => SanctuarySceneId.landing;

  @override
  Future<void> onBuildScene(SanctuarySceneContext context) async {
    final palette =
        context.isDark ? BooklynnDarkPalette.instance : BooklynnLightPalette.instance;

    context.cameraRig.snapTo(
      CameraKeyframe(
        position: Vector3(-0.35, 1.35, 4.45),
        target: Vector3(0.0, 0.35, -0.25),
        focalLengthMm: 28.0,
      ),
    );
    context.cameraRig.transitionTo(
      CameraKeyframe(
        position: Vector3(0.18, 1.02, 3.35),
        target: Vector3(0.0, 0.30, -0.20),
        focalLengthMm: 32.0,
      ),
    );

    final woodTex = context.textures.getWoodGrainTexture(
      woodColor: palette.woodWalnut,
    );
    final oakTex = context.textures.getWoodGrainTexture(
      woodColor: palette.woodOak,
    );
    final linenTex = context.textures.getLinenCoverTexture(
      baseColor: palette.leatherPlum,
      foilColor: palette.warmGold,
      key: 'landing_hero_book',
    );
    final printedTex = context.textures.getPrintedPageTexture(
      paperColor: palette.paperCream,
      inkColor: const Color(0xFF3A3058),
    );

    context.materials.fromSpec(
      'landing_walnut',
      Booklynn3DMaterials.walnutWood,
      baseColorTexture: woodTex,
    );
    context.materials.fromSpec(
      'landing_oak',
      Booklynn3DMaterials.oakWood,
      baseColorTexture: oakTex,
    );
    context.materials.fromSpec(
      'landing_cover',
      Booklynn3DMaterials.royalBookCloth,
      baseColorTexture: linenTex,
    );
    context.materials.fromSpec(
      'landing_pages',
      Booklynn3DMaterials.creamPaper,
      baseColorTexture: printedTex,
    );
    context.materials.fromSpec('landing_brass', Booklynn3DMaterials.brushedBrass);
    context.materials.fromSpec('landing_bulb', Booklynn3DMaterials.warmLampBulb);
    context.registry
      ..trackGeometry('landing_floor')
      ..trackGeometry('landing_bookshelf')
      ..trackGeometry('landing_reading_desk')
      ..trackGeometry('landing_brass_lamp')
      ..trackGeometry('landing_open_book')
      ..trackGeometry('landing_shelf_volumes');
  }

  @override
  void onPickEvent(
    SanctuarySceneContext context,
    Map<String, dynamic> payload,
  ) {
    final type = payload['type']?.toString();
    if (type == 'book') {
      final rawTitle = payload['title'];
      onSelectedBookChanged?.call(rawTitle?.toString());
    } else if (type == 'lamp') {
      final warm = payload['warm'] == true;
      onSelectedBookChanged?.call(
        warm ? 'Warm Study Lamp On' : 'Ambient Dusk Mode',
      );
    }
  }
}
