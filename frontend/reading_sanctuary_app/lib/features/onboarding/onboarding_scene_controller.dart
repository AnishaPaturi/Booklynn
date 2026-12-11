import 'dart:async';

import 'package:flutter/material.dart';
import 'package:vector_math/vector_math_64.dart';

import '../../core/design/booklynn_tokens.dart';
import '../../core/rendering3d/rendering3d.dart';

/// Single-engine 3D controller hosting all 5 progressive Booklynn onboarding
/// scenes along the sanctuary camera track (`step 0..4`).
class OnboardingSceneController extends SanctuarySceneController {
  OnboardingSceneController({int initialStep = 0})
      : _activeStep = initialStep.clamp(0, _keyframes.length - 1);

  static const double _zoneSpacing = 4.6;

  int _activeStep;

  @override
  SanctuarySceneId get sceneId => SanctuarySceneId.onboarding;

  @override
  int get initialStep => _activeStep;

  int get activeStep => _activeStep;

  static final List<CameraKeyframe> _keyframes = [
    CameraKeyframe(
      position: Vector3(0 * _zoneSpacing + 0.15, 0.72, 2.95),
      target: Vector3(0 * _zoneSpacing, 0.25, 0.0),
      focalLengthMm: 32.0,
    ),
    CameraKeyframe(
      position: Vector3(1 * _zoneSpacing + 0.18, 0.65, 2.45),
      target: Vector3(1 * _zoneSpacing - 0.10, 0.10, 0.0),
      focalLengthMm: 35.0,
    ),
    CameraKeyframe(
      position: Vector3(2 * _zoneSpacing + 0.10, 0.78, 2.75),
      target: Vector3(2 * _zoneSpacing, 0.18, 0.0),
      focalLengthMm: 33.0,
    ),
    CameraKeyframe(
      position: Vector3(3 * _zoneSpacing + 0.25, 0.92, 2.95),
      target: Vector3(3 * _zoneSpacing, 0.26, 0.0),
      focalLengthMm: 32.0,
    ),
    CameraKeyframe(
      position: Vector3(4 * _zoneSpacing + 0.18, 0.85, 3.10),
      target: Vector3(4 * _zoneSpacing, 0.20, 0.0),
      focalLengthMm: 30.0,
    ),
  ];

  void setStep(int step, {SanctuarySceneContext? context}) {
    final clamped = step.clamp(0, _keyframes.length - 1);
    _activeStep = clamped;
    if (context != null) {
      context.cameraRig.resetGestureOffset();
      context.cameraRig.transitionTo(_keyframes[clamped]);
      context.lightingRig.updatePointLightPosition(
        Vector3(clamped * _zoneSpacing + 0.9, 1.35, 1.0),
      );
      unawaited(context.engine.setStep(clamped));
    }
  }

  @override
  Future<void> onBuildScene(SanctuarySceneContext context) async {
    final palette =
        context.isDark ? BooklynnDarkPalette.instance : BooklynnLightPalette.instance;

    context.cameraRig.snapTo(_keyframes[_activeStep]);

    final oakTex = context.textures.getWoodGrainTexture(
      woodColor: palette.woodOak,
    );
    final linenTex = context.textures.getLinenCoverTexture(
      baseColor: palette.leatherPlum,
      foilColor: palette.warmGold,
      key: 'onboarding_hero',
    );
    final printedTex = context.textures.getPrintedPageTexture(
      paperColor: palette.paperCream,
      inkColor: const Color(0xFF3E355C),
    );

    context.materials.fromSpec(
      'onboarding_oak',
      Booklynn3DMaterials.oakWood,
      baseColorTexture: oakTex,
    );
    context.materials.fromSpec(
      'onboarding_cover',
      Booklynn3DMaterials.royalBookCloth,
      baseColorTexture: linenTex,
    );
    context.materials.fromSpec(
      'onboarding_pages',
      Booklynn3DMaterials.creamPaper,
      baseColorTexture: printedTex,
    );
    context.registry
      ..trackGeometry('onboarding_scene1_bookshelf')
      ..trackGeometry('onboarding_scene2_open_book')
      ..trackGeometry('onboarding_scene3_audio_studio')
      ..trackGeometry('onboarding_scene4_streak_chart')
      ..trackGeometry('onboarding_scene5_sanctuary');
  }
}
