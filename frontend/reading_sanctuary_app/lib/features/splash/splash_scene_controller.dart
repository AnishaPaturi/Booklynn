import 'package:flutter/material.dart';
import 'package:vector_math/vector_math_64.dart';

import '../../core/design/booklynn_tokens.dart';
import '../../core/rendering3d/rendering3d.dart';

/// Shared Three.js scene controller for Booklynn's Splash / Session Loading
/// screen (`/`), registering its book, foil, paper, and camera keyframes via
/// the common [SanctuarySceneController] pipeline.
class SplashSceneController extends SanctuarySceneController {
  @override
  SanctuarySceneId get sceneId => SanctuarySceneId.splash;

  @override
  Future<void> onBuildScene(SanctuarySceneContext context) async {
    final palette =
        context.isDark ? BooklynnDarkPalette.instance : BooklynnLightPalette.instance;

    context.cameraRig.snapTo(
      CameraKeyframe(
        position: Vector3(0.0, 0.55, 2.75),
        target: Vector3(0.0, 0.02, 0.0),
        focalLengthMm: 36.0,
      ),
    );
    context.cameraRig.transitionTo(
      CameraKeyframe(
        position: Vector3(0.14, 0.42, 2.25),
        target: Vector3(0.0, 0.02, 0.0),
        focalLengthMm: 38.0,
      ),
    );

    final linenTex = context.textures.getLinenCoverTexture(
      baseColor: palette.leatherPlum,
      foilColor: palette.warmGold,
      key: 'splash_cover',
    );
    final pageBlockTex = context.textures.getPageBlockTexture(
      paperColor: palette.paperCream,
    );
    final printedPageTex = context.textures.getPrintedPageTexture(
      paperColor: palette.paperCream,
      inkColor: const Color(0xFF3E355C),
    );

    context.materials.fromSpec(
      'splash_cover',
      Booklynn3DMaterials.royalBookCloth,
      baseColorTexture: linenTex,
    );
    context.materials.fromSpec('splash_foil', Booklynn3DMaterials.goldFoil);
    context.materials.fromSpec(
      'splash_page_block',
      Booklynn3DMaterials.pageEdge,
      baseColorTexture: pageBlockTex,
    );
    context.materials.fromSpec(
      'splash_printed_page',
      Booklynn3DMaterials.creamPaper,
      baseColorTexture: printedPageTex,
    );
    context.registry
      ..trackGeometry('splash_book_back')
      ..trackGeometry('splash_book_front')
      ..trackGeometry('splash_book_spine')
      ..trackGeometry('splash_page_block')
      ..trackGeometry('splash_turning_page')
      ..trackGeometry('splash_pedestal');
  }
}
