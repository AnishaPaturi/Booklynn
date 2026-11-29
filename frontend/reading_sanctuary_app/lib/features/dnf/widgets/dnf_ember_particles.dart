import 'dart:math' as math;
import 'package:flutter/material.dart';

class DnfEmberParticles extends StatefulWidget {
  final double intensity; // 0.0 (calm ambient embers) to 1.0 (roaring disintegration)
  final bool spawnFromCenter;
  final double bokehMix; // 0.0 (fiery rising embers) to 1.0 (dreamy golden bokeh orbs)

  const DnfEmberParticles({
    super.key,
    this.intensity = 0.5,
    this.spawnFromCenter = false,
    this.bokehMix = 0.0,
  });

  @override
  State<DnfEmberParticles> createState() => _DnfEmberParticlesState();
}

class _DnfEmberParticlesState extends State<DnfEmberParticles> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  final List<_Ember> _embers = [];
  final math.Random _random = math.Random();
  bool _seededBokeh = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 10),
    )..addListener(_tick);

    _controller.repeat();
  }

  void _tick() {
    if (!mounted) return;
    final isBokeh = widget.bokehMix > 0.5;
    if (isBokeh && !_seededBokeh) {
      _seededBokeh = true;
      _embers.clear();
      for (int i = 0; i < 36; i++) {
        _embers.add(_Ember.spawnBokeh(_random, initialScatter: true));
      }
    } else if (!isBokeh) {
      _seededBokeh = false;
    }

    final targetCount = isBokeh ? 36 : (widget.intensity * 45).round() + 15;
    while (_embers.length < targetCount) {
      _embers.add(
        isBokeh
            ? _Ember.spawnBokeh(_random, initialScatter: false)
            : _Ember.spawn(
                _random,
                fromCenter: widget.spawnFromCenter,
                highEnergy: widget.intensity > 0.5,
              ),
      );
    }

    for (int i = _embers.length - 1; i >= 0; i--) {
      final ember = _embers[i];
      ember.update(widget.intensity, isBokeh: isBokeh);
      if (ember.isDead) {
        _embers.removeAt(i);
      }
    }
    setState(() {});
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: CustomPaint(
        painter: _EmberPainter(embers: _embers, bokehMix: widget.bokehMix),
        size: Size.infinite,
      ),
    );
  }
}

class _Ember {
  double x; // 0..1 normalized
  double y;
  double vx;
  double vy;
  double radius;
  double alpha;
  double baseAlpha;
  double maxLife;
  double age;
  Color color;
  double wobbleSpeed;
  double wobbleOffset;
  bool isSoftBokeh;

  _Ember({
    required this.x,
    required this.y,
    required this.vx,
    required this.vy,
    required this.radius,
    required this.alpha,
    required this.baseAlpha,
    required this.maxLife,
    required this.age,
    required this.color,
    required this.wobbleSpeed,
    required this.wobbleOffset,
    this.isSoftBokeh = false,
  });

  bool get isDead => age >= maxLife;

  factory _Ember.spawn(math.Random random, {bool fromCenter = false, bool highEnergy = false}) {
    final colors = [
      const Color(0xFFFFE082), // pale gold
      const Color(0xFFFFB300), // warm amber
      const Color(0xFFFF6F00), // deep orange
      const Color(0xFFFF3D00), // hot fire red
      const Color(0xFFFFF9C4), // sparkling white-gold
    ];

    double spawnX;
    double spawnY;

    if (fromCenter) {
      spawnX = 0.5 + (random.nextDouble() - 0.5) * 0.45;
      spawnY = 0.5 + (random.nextDouble() - 0.5) * 0.45;
    } else {
      spawnX = random.nextDouble();
      spawnY = 0.85 + random.nextDouble() * 0.2;
    }

    final speedMultiplier = highEnergy ? 1.5 : 1.0;
    final initialAlpha = 0.6 + random.nextDouble() * 0.4;

    return _Ember(
      x: spawnX,
      y: spawnY,
      vx: (random.nextDouble() - 0.5) * 0.003 * speedMultiplier,
      vy: -(0.003 + random.nextDouble() * 0.008) * speedMultiplier,
      radius: 1.2 + random.nextDouble() * (highEnergy ? 3.5 : 2.0),
      alpha: initialAlpha,
      baseAlpha: initialAlpha,
      maxLife: 40 + random.nextDouble() * 80,
      age: 0,
      color: colors[random.nextInt(colors.length)],
      wobbleSpeed: 0.05 + random.nextDouble() * 0.1,
      wobbleOffset: random.nextDouble() * math.pi * 2,
    );
  }

  factory _Ember.spawnBokeh(math.Random random, {required bool initialScatter}) {
    const bokehColors = [
      Color(0xFFFFF3C4), // luminous warm cream
      Color(0xFFFFDDA0), // soft butter gold
      Color(0xFFFFB870), // warm peach amber
      Color(0xFFFFE7BA), // pale champagne
    ];

    final isSoft = random.nextDouble() < 0.45;
    final radius = isSoft
        ? 3.2 + random.nextDouble() * 3.8
        : 1.2 + random.nextDouble() * 1.8;
    final baseAlpha = isSoft
        ? 0.28 + random.nextDouble() * 0.35
        : 0.55 + random.nextDouble() * 0.40;
    final maxLife = 160 + random.nextDouble() * 180;

    return _Ember(
      x: random.nextDouble(),
      y: initialScatter ? random.nextDouble() : (0.75 + random.nextDouble() * 0.3),
      vx: (random.nextDouble() - 0.5) * 0.0007,
      vy: -(0.0005 + random.nextDouble() * 0.0012),
      radius: radius,
      alpha: initialScatter ? baseAlpha : 0.0,
      baseAlpha: baseAlpha,
      maxLife: maxLife,
      age: initialScatter ? random.nextDouble() * maxLife * 0.6 : 0,
      color: bokehColors[random.nextInt(bokehColors.length)],
      wobbleSpeed: 0.025 + random.nextDouble() * 0.035,
      wobbleOffset: random.nextDouble() * math.pi * 2,
      isSoftBokeh: isSoft,
    );
  }

  void update(double intensity, {bool isBokeh = false}) {
    age += 1;
    final lifeRatio = age / maxLife;

    if (isBokeh) {
      y += vy;
      x += vx + math.sin(age * wobbleSpeed + wobbleOffset) * 0.00045;
      // Gentle fade in, twinkle, and fade out
      final twinkle = 0.78 + 0.22 * math.sin(age * 0.06 + wobbleOffset);
      if (lifeRatio < 0.18) {
        alpha = baseAlpha * (lifeRatio / 0.18) * twinkle;
      } else if (lifeRatio > 0.72) {
        alpha = baseAlpha * math.max(0.0, (1.0 - lifeRatio) / 0.28) * twinkle;
      } else {
        alpha = baseAlpha * twinkle;
      }
      return;
    }

    // Upward acceleration with gentle sinusoidal drift
    y += vy * (1.0 + intensity * 0.5);
    x += vx + math.sin(age * wobbleSpeed + wobbleOffset) * 0.0015;

    // Fade out as life ends
    if (lifeRatio > 0.6) {
      alpha = math.max(0.0, (1.0 - lifeRatio) / 0.4);
    }
  }
}

class _EmberPainter extends CustomPainter {
  final List<_Ember> embers;
  final double bokehMix;

  _EmberPainter({required this.embers, required this.bokehMix});

  @override
  void paint(Canvas canvas, Size size) {
    for (final ember in embers) {
      final cx = ember.x * size.width;
      final cy = ember.y * size.height;
      final clampedAlpha = ember.alpha.clamp(0.0, 1.0);

      if (ember.isSoftBokeh || bokehMix > 0.5) {
        final haloBlur = ember.isSoftBokeh ? ember.radius * 1.45 : ember.radius * 1.1;
        final haloPaint = Paint()
          ..color = ember.color.withValues(alpha: clampedAlpha * (ember.isSoftBokeh ? 0.65 : 0.75))
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, haloBlur);
        canvas.drawCircle(Offset(cx, cy), ember.radius * (ember.isSoftBokeh ? 1.4 : 1.1), haloPaint);

        final corePaint = Paint()
          ..color = const Color(0xFFFFFBE6).withValues(alpha: clampedAlpha * (ember.isSoftBokeh ? 0.65 : 0.9));
        canvas.drawCircle(Offset(cx, cy), ember.radius * (ember.isSoftBokeh ? 0.45 : 0.55), corePaint);
      } else {
        final paint = Paint()
          ..color = ember.color.withValues(alpha: clampedAlpha)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, ember.radius * 0.8);

        canvas.drawCircle(Offset(cx, cy), ember.radius, paint);

        // Bright incandescent core
        final corePaint = Paint()
          ..color = Colors.white.withValues(alpha: (ember.alpha * 0.8).clamp(0.0, 1.0));
        canvas.drawCircle(Offset(cx, cy), ember.radius * 0.45, corePaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _EmberPainter oldDelegate) => true;
}
