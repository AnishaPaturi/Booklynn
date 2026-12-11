import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';

import '../../core/design/booklynn_tokens.dart';
import '../../core/rendering3d/rendering3d.dart';
import '../authentication/presentation/providers/auth_provider.dart';
import '../onboarding/onboarding_preferences.dart';
import 'splash_scene_controller.dart';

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
  final SplashSceneController _sceneController = SplashSceneController();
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
    if (!mounted || _navigated) return;
    _navigated = true;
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

    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          SanctuaryViewport(
            controller: _sceneController,
            preferredQuality: RenderQualityTier.high,
            fallbackBuilder: (context, status) => _SplashBackdrop(
              palette: palette,
              showEmblemFallback: status == SanctuaryRenderStatus.fallback,
            ),
          ),
          IgnorePointer(
            ignoring: !_restoreFailed,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: BooklynnSpacing.lg,
                  vertical: BooklynnSpacing.xl,
                ),
                child: Column(
                  children: [
                    const Spacer(),
                    PointerInterceptor(
                      intercepting: _restoreFailed,
                      child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 16,
                      ),
                      decoration: BoxDecoration(
                        color: palette.surface.withValues(alpha: 0.88),
                        borderRadius:
                            BorderRadius.circular(BooklynnSpacing.radiusCard),
                        border: Border.all(color: palette.border),
                        boxShadow: [
                          BoxShadow(
                            color: palette.shadow,
                            blurRadius: 24,
                            offset: const Offset(0, 10),
                          ),
                        ],
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(12),
                                child: Image.asset(
                                  'assets/images/booklynn_logo.png',
                                  width: 38,
                                  height: 38,
                                  errorBuilder: (_, __, ___) => Icon(
                                    Icons.menu_book_rounded,
                                    color: palette.accent,
                                    size: 32,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Text(
                                'Booklynn',
                                style: BooklynnTypography.display(
                                  context,
                                  size: 30,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            _restoreFailed
                                ? 'We could not verify your session automatically.'
                                : _slowLoad
                                    ? 'Opening your personal reading sanctuary...'
                                    : 'Every story, one home.',
                            textAlign: TextAlign.center,
                            style: BooklynnTypography.body(
                              context,
                              size: 13.5,
                            ),
                          ),
                          if (_restoreFailed) ...[
                            const SizedBox(height: 14),
                            Wrap(
                              spacing: 10,
                              runSpacing: 8,
                              alignment: WrapAlignment.center,
                              children: [
                                FilledButton.icon(
                                  onPressed: _startMonitoringSession,
                                  icon: const Icon(Icons.refresh_rounded, size: 18),
                                  label: const Text('Retry Session'),
                                ),
                                OutlinedButton(
                                  onPressed: () {
                                    _navigated = true;
                                    context.go('/login');
                                  },
                                  child: const Text('Log In'),
                                ),
                              ],
                            ),
                          ] else ...[
                            const SizedBox(height: 12),
                            SizedBox(
                              width: 120,
                              child: LinearProgressIndicator(
                                minHeight: 3,
                                backgroundColor: palette.accentSoft,
                                color: palette.accent,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    ),
                    const SizedBox(height: BooklynnSpacing.md),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SplashBackdrop extends StatelessWidget {
  const _SplashBackdrop({
    required this.palette,
    required this.showEmblemFallback,
  });

  final BooklynnPalette palette;
  final bool showEmblemFallback;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(gradient: palette.backgroundGradient),
      child: showEmblemFallback
          ? Center(
              child: Container(
                width: 140,
                height: 178,
                decoration: BoxDecoration(
                  color: palette.leatherPlum,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: palette.warmGold.withValues(alpha: 0.7),
                    width: 2,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: palette.shadow,
                      blurRadius: 28,
                      offset: const Offset(0, 14),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.auto_stories_rounded,
                      size: 46,
                      color: palette.warmGold,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'BOOKLYNN',
                      style: TextStyle(
                        fontFamily: 'Nunito',
                        fontWeight: FontWeight.w800,
                        fontSize: 13,
                        letterSpacing: 1.8,
                        color: palette.warmGold,
                      ),
                    ),
                  ],
                ),
              ),
            )
          : const SizedBox.shrink(),
    );
  }
}
