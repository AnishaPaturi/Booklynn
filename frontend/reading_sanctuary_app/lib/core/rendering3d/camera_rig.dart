import 'dart:math' as math;

import 'package:vector_math/vector_math_64.dart';

class CameraKeyframe {
  final Vector3 position;
  final Vector3 target;
  final double focalLengthMm;

  const CameraKeyframe({
    required this.position,
    required this.target,
    this.focalLengthMm = 32.0,
  });

  CameraKeyframe lerpTo(CameraKeyframe other, double t) {
    final clamped = t.clamp(0.0, 1.0);
    return CameraKeyframe(
      position: position + (other.position - position) * clamped,
      target: target + (other.target - target) * clamped,
      focalLengthMm:
          focalLengthMm + (other.focalLengthMm - focalLengthMm) * clamped,
    );
  }
}

/// Manages perspective camera framing, smooth spring-damped transitions, and
/// clamped gesture parallax/orbit offsets across Booklynn's 3D scenes.
class SanctuaryCameraRig {
  SanctuaryCameraRig({CameraKeyframe? initial})
      : _currentPosition =
            (initial?.position ?? Vector3(0, 0.4, 3.8)).clone(),
        _targetPosition =
            (initial?.position ?? Vector3(0, 0.4, 3.8)).clone(),
        _currentLookAt = (initial?.target ?? Vector3.zero()).clone(),
        _targetLookAt = (initial?.target ?? Vector3.zero()).clone(),
        _currentFocal = initial?.focalLengthMm ?? 32.0,
        _targetFocal = initial?.focalLengthMm ?? 32.0;

  Vector3 _currentPosition;
  Vector3 _targetPosition;
  Vector3 _currentLookAt;
  Vector3 _targetLookAt;
  double _currentFocal;
  double _targetFocal;

  double _yawOffset = 0.0;
  double _pitchOffset = 0.0;
  double _targetYawOffset = 0.0;
  double _targetPitchOffset = 0.0;
  double _aspect = 1.0;

  double get yawOffset => _yawOffset;
  double get pitchOffset => _pitchOffset;
  double get aspect => _aspect;
  double get focalLengthMm => _currentFocal;
  Vector3 get currentPosition => _currentPosition.clone();
  Vector3 get currentLookAt => _currentLookAt.clone();

  /// Computes equivalent vertical FOV in degrees for a 35mm sensor (24mm height).
  double get verticalFovDegrees {
    final fovRad = 2.0 * math.atan(24.0 / (2.0 * _currentFocal.clamp(16.0, 75.0)));
    return (fovRad * 180.0 / math.pi).clamp(24.0, 65.0);
  }

  void setAspect(double aspect) {
    if (aspect.isFinite && aspect > 0.05) {
      _aspect = aspect;
    }
  }

  void snapTo(CameraKeyframe frame) {
    _currentPosition = frame.position.clone();
    _targetPosition = frame.position.clone();
    _currentLookAt = frame.target.clone();
    _targetLookAt = frame.target.clone();
    _currentFocal = frame.focalLengthMm;
    _targetFocal = frame.focalLengthMm;
  }

  void transitionTo(CameraKeyframe frame) {
    _targetPosition = frame.position.clone();
    _targetLookAt = frame.target.clone();
    _targetFocal = frame.focalLengthMm;
  }

  void addGestureDelta(
    double dx,
    double dy, {
    double maxYaw = 0.28,
    double maxPitch = 0.16,
    double sensitivity = 0.0042,
  }) {
    _targetYawOffset =
        (_targetYawOffset - dx * sensitivity).clamp(-maxYaw, maxYaw);
    _targetPitchOffset =
        (_targetPitchOffset - dy * sensitivity).clamp(-maxPitch, maxPitch);
  }

  void resetGestureOffset() {
    _targetYawOffset = 0.0;
    _targetPitchOffset = 0.0;
  }

  void update(double dt, {bool reducedMotion = false, double damping = 5.5}) {
    if (reducedMotion) {
      _currentPosition.setFrom(_targetPosition);
      _currentLookAt.setFrom(_targetLookAt);
      _currentFocal = _targetFocal;
      _yawOffset = _targetYawOffset;
      _pitchOffset = _targetPitchOffset;
      return;
    }

    final factor = 1.0 - math.exp(-damping * dt.clamp(0.0, 0.08));
    _currentPosition.add((_targetPosition - _currentPosition) * factor);
    _currentLookAt.add((_targetLookAt - _currentLookAt) * factor);
    _currentFocal += (_targetFocal - _currentFocal) * factor;
    _yawOffset += (_targetYawOffset - _yawOffset) * factor;
    _pitchOffset += (_targetPitchOffset - _pitchOffset) * factor;
  }
}
