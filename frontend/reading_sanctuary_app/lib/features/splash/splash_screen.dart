import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/design/booklynn_tokens.dart';
import '../authentication/presentation/providers/auth_provider.dart';
import '../onboarding/onboarding_preferences.dart';

class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({
    super.key,
    this.redirectTo,
  });

  final String? redirectTo;

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen> {
  Timer? _slowTimer;
  Timer? _timeoutTimer;
  bool _slowLoad = false;
  bool _restoreFailed = false;
  bool _navigated = false;

  @override
  void initState() {
    super.initState();
    _startMonitoringSession();
  }

  @override
  void dispose() {
    _slowTimer?.cancel();
    _timeoutTimer?.cancel();
    super.dispose();
  }

  void _startMonitoringSession() {
    _slowTimer?.cancel();
    _timeoutTimer?.cancel();
    setState(() {
      _slowLoad = false;
      _restoreFailed = false;
    });

    _slowTimer = Timer(const Duration(milliseconds: 1400), () {
      if (mounted && !_navigated && !ref.read(authSessionRestoredProvider)) {
        setState(() => _slowLoad = true);
      }
    });

    _timeoutTimer = Timer(const Duration(seconds: 12), () {
      if (mounted && !_navigated && !ref.read(authSessionRestoredProvider)) {
        setState(() {
          _slowLoad = false;
          _restoreFailed = true;
        });
      }
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _kickoffRestoreAndEvaluate();
    });
  }

  Future<void> _kickoffRestoreAndEvaluate() async {
    try {
      await ref.read(authNotifierProvider.notifier).restoreSession();
      if (!mounted || _navigated) return;
      await _navigateFromRestoredState();
    } catch (_) {
      if (!mounted || _navigated) return;
      setState(() {
        _slowLoad = false;
        _restoreFailed = true;
      });
    }
  }

  Future<void> _navigateFromRestoredState() async {
    if (_navigated || !mounted) return;
    final activePath = GoRouter.maybeOf(context)
        ?.routerDelegate
        .currentConfiguration
        .uri
        .path;
    if (activePath != null && activePath != '/') return;

    final isRestored = ref.read(authSessionRestoredProvider);
    if (!isRestored) return;

    final isAuthenticated = ref.read(authNotifierProvider).isAuthenticated;
    final isExpired = ref.read(authSessionExpiredProvider);
    final redirect = widget.redirectTo;

    if (isAuthenticated) {
      _navigated = true;
      context.go(_safeDestination(redirect) ?? '/home');
      return;
    }

    if (isExpired) {
      _navigated = true;
      context.go(
        Uri(
          path: '/login',
          queryParameters: {
            'expired': '1',
            if (redirect != null && redirect.isNotEmpty) 'redirect': redirect,
          },
        ).toString(),
      );
      return;
    }

    final completedOnboarding =
        await OnboardingPreferences.hasCompletedOnboarding();
    final draft = await OnboardingPreferences.loadDraft();
    if (!mounted || _navigated) return;
    _navigated = true;
    if (!completedOnboarding && draft != null && draft.stepIndex > 0) {
      context.go(
        Uri(
          path: '/onboarding',
          queryParameters: {
            if (redirect != null && redirect.isNotEmpty) 'redirect': redirect,
          },
        ).toString(),
      );
      return;
    }
    context.go(
      Uri(
        path: '/landing',
        queryParameters: {
          if (redirect != null && redirect.isNotEmpty) 'redirect': redirect,
          if (completedOnboarding) 'returning': '1',
        },
      ).toString(),
    );
  }

  String? _safeDestination(String? raw) {
    if (raw == null || raw.isEmpty || !raw.startsWith('/')) return null;
    if (raw == '/' ||
        raw.startsWith('/login') ||
        raw.startsWith('/signup') ||
        raw.startsWith('/landing')) {
      return null;
    }
    return raw;
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<bool>(authSessionRestoredProvider, (_, restored) {
      if (restored && !_navigated) {
        unawaited(_navigateFromRestoredState());
      }
    });

    final palette = BooklynnPalette.of(context);

    final dark = Theme.of(context).brightness == Brightness.dark;
    final ink = dark ? const Color(0xFFF1E8FF) : const Color(0xFF49336F);
    return Scaffold(
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: BoxDecoration(gradient: palette.backgroundGradient),
        child: SafeArea(
          child: LayoutBuilder(builder: (context, constraints) {
            return SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minWidth: constraints.maxWidth,
                  minHeight: constraints.maxHeight,
                ),
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      SizedBox(height: constraints.maxHeight * .14),
                      _AnimatedOpenBook(color: palette.warmGold),
                      const SizedBox(height: 20),
                      Text('BOOKLYNN', textAlign: TextAlign.center,
                        style: BooklynnTypography.display(context, size: 30)
                            .copyWith(letterSpacing: 5, color: ink)),
                      const SizedBox(height: 10),
                      Text('Your world, between the pages.',
                        textAlign: TextAlign.center,
                        style: BooklynnTypography.body(context, size: 14)
                            .copyWith(fontStyle: FontStyle.italic, color: ink)),
                      SizedBox(height: constraints.maxHeight * .16),
                      if (_restoreFailed) ...[
                        const Text('We could not verify your session automatically.',
                          textAlign: TextAlign.center),
                        const SizedBox(height: 12),
                        Wrap(spacing: 10, alignment: WrapAlignment.center, children: [
                          FilledButton(onPressed: _startMonitoringSession,
                            child: const Text('Retry Session')),
                          OutlinedButton(onPressed: () {
                            _navigated = true;
                            context.go('/login');
                          }, child: const Text('Log In')),
                        ]),
                      ] else ...[
                        SizedBox(width: 80, child: LinearProgressIndicator(
                          minHeight: 3, borderRadius: BorderRadius.circular(8),
                          backgroundColor: palette.accentSoft, color: palette.accent)),
                        const SizedBox(height: 14),
                        Text(_slowLoad ? 'Opening your reading sanctuary…' : 'Every story, one home.',
                          textAlign: TextAlign.center,
                          style: BooklynnTypography.body(context, size: 12)),
                      ],
                    ],
                  ),
                ),
              ),
            );
          }),
        ),
      ),
    );
  }
}

class _AnimatedOpenBook extends StatefulWidget {
  const _AnimatedOpenBook({required this.color});
  final Color color;
  @override
  State<_AnimatedOpenBook> createState() => _AnimatedOpenBookState();
}

class _AnimatedOpenBookState extends State<_AnimatedOpenBook>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animation = AnimationController(
    vsync: this, duration: const Duration(milliseconds: 2600));
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.of(context).disableAnimations) {
      _animation.stop();
      _animation.value = 0;
    } else if (!_animation.isAnimating) {
      _animation.repeat();
    }
  }
  @override
  void dispose() {
    _animation.dispose();
    super.dispose();
  }
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _animation,
    builder: (_, __) => CustomPaint(
      size: const Size(180, 150),
      painter: _OpenBookPainter(_animation.value, widget.color),
    ),
  );
}

class _OpenBookPainter extends CustomPainter {
  const _OpenBookPainter(this.phase, this.gold);
  final double phase;
  final Color gold;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 180, size.height / 150);
    final paint = Paint()..color = const Color(0x22705A99);
    canvas.drawOval(const Rect.fromLTWH(25, 128, 130, 12), paint);
    Path page(bool right, double edge) => Path()
      ..moveTo(90, 48)
      ..quadraticBezierTo((90 + edge) / 2, 22, edge, 34)
      ..lineTo(edge, 105)
      ..quadraticBezierTo((90 + edge) / 2, 94, 90, 120)
      ..close();
    for (final right in [false, true]) {
      final edge = right ? 166.0 : 14.0;
      final p = page(right, edge);
      canvas.drawPath(p, paint..color = const Color(0xFFB6A3DC));
      canvas.save();
      canvas.translate(0, -6);
      canvas.drawPath(p, paint..color = const Color(0xFFFFF5DD));
      canvas.drawPath(p, paint..color = const Color(0xFFC5AC83)
        ..style = PaintingStyle.stroke..strokeWidth = 1);
      paint.style = PaintingStyle.fill;
      for (var i = 0; i < 4; i++) {
        final y = 48.0 + i * 12;
        final line = Path()..moveTo(right ? 102 : 26, y + (right ? 7 : 0))
          ..quadraticBezierTo(right ? 132 : 52, y - 5, right ? 154 : 78, y + (right ? 0 : 7));
        canvas.drawPath(line, paint..color = const Color(0xFFBBA98E)
          ..style = PaintingStyle.stroke..strokeWidth = 1.2);
        paint.style = PaintingStyle.fill;
      }
      canvas.restore();
    }
    if (phase > .08 && phase < .92) {
      final edge = 166 - 152 * phase;
      canvas.drawPath(page(edge > 90, edge), paint..color = const Color(0xFFFFFAEB));
    }
    for (final point in [const Offset(90, 12), const Offset(24, 12), const Offset(157, 19)]) {
      final r = point.dx == 90 ? 7.0 : 4.0;
      final star = Path()..moveTo(point.dx, point.dy-r)
        ..lineTo(point.dx+2, point.dy-2)..lineTo(point.dx+r, point.dy)
        ..lineTo(point.dx+2, point.dy+2)..lineTo(point.dx, point.dy+r)
        ..lineTo(point.dx-2, point.dy+2)..lineTo(point.dx-r, point.dy)
        ..lineTo(point.dx-2, point.dy-2)..close();
      canvas.drawPath(star, paint..color = gold);
    }
    canvas.restore();
  }
  @override
  bool shouldRepaint(covariant _OpenBookPainter oldDelegate) =>
      oldDelegate.phase != phase || oldDelegate.gold != gold;
}
