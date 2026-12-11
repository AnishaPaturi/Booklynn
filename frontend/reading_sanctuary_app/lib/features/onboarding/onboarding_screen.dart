import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';

import '../../core/design/booklynn_tokens.dart';
import '../../core/rendering3d/rendering3d.dart';
import 'onboarding_preferences.dart';
import 'onboarding_scene_controller.dart';

class _OnboardingChapter {
  final String eyebrow;
  final String title;
  final String description;
  final IconData fallbackIcon;

  const _OnboardingChapter({
    required this.eyebrow,
    required this.title,
    required this.description,
    required this.fallbackIcon,
  });
}

const List<_OnboardingChapter> _chapters = [
  _OnboardingChapter(
    eyebrow: 'SCENE 1 OF 5 · PERSONAL LIBRARY',
    title: 'Your personal library',
    description:
        'Organize every PDF, EPUB, and book you own into virtual shelves and custom collections built around how you read.',
    fallbackIcon: Icons.shelves,
  ),
  _OnboardingChapter(
    eyebrow: 'SCENE 2 OF 5 · READING EXPERIENCE',
    title: 'Your reading experience',
    description:
        'Enjoy distraction-free pages with live synced progress, highlights, marginalia annotations, and effortless history.',
    fallbackIcon: Icons.menu_book_rounded,
  ),
  _OnboardingChapter(
    eyebrow: 'SCENE 3 OF 5 · LISTEN HANDS-FREE',
    title: 'Listen to your books',
    description:
        'Switch seamlessly between audiobooks, read-aloud narration, and voice notes with continuous synced playback.',
    fallbackIcon: Icons.headphones_rounded,
  ),
  _OnboardingChapter(
    eyebrow: 'SCENE 4 OF 5 · PROGRESS & STREAKS',
    title: 'Watch your journey grow',
    description:
        'Stay inspired with yearly reading goals, daily streaks, rich visual statistics, and annual reading wrap-ups.',
    fallbackIcon: Icons.auto_graph_rounded,
  ),
  _OnboardingChapter(
    eyebrow: 'SCENE 5 OF 5 · ENTER BOOKLYNN',
    title: 'Enter your reading sanctuary',
    description:
        'Your library, progress, shelves, and audio bookmarks stay in sync across every device via your Booklynn account.',
    fallbackIcon: Icons.auto_awesome_rounded,
  ),
];

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({
    super.key,
    this.redirectTo,
  });

  final String? redirectTo;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  late final PageController _pageController;
  late final OnboardingSceneController _sceneController;
  SanctuarySceneContext? _sceneContext;
  int _currentIndex = 0;

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
    _sceneController = _CaptureOnboardingSceneController(
      onReady: (ctx) => _sceneContext = ctx,
    );
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  String _routeWithRedirect(String path) {
    final redirect = widget.redirectTo;
    if (redirect == null || redirect.isEmpty) return path;
    return Uri(
      path: path,
      queryParameters: {'redirect': redirect},
    ).toString();
  }

  void _onPageChanged(int index) {
    setState(() => _currentIndex = index);
    _sceneController.setStep(index, context: _sceneContext);
  }

  Future<void> _goToPage(int index) async {
    final target = index.clamp(0, _chapters.length - 1);
    if (_pageController.hasClients) {
      await _pageController.animateToPage(
        target,
        duration: BooklynnDurations.medium,
        curve: Curves.easeOutCubic,
      );
    } else {
      _onPageChanged(target);
    }
  }

  Future<void> _completeAndNavigate(String path) async {
    await OnboardingPreferences.markCompleted();
    if (!mounted) return;
    context.go(_routeWithRedirect(path));
  }

  @override
  Widget build(BuildContext context) {
    final palette = BooklynnPalette.of(context);
    final isLast = _currentIndex == _chapters.length - 1;
    final chapter = _chapters[_currentIndex];
    final size = MediaQuery.sizeOf(context);
    final isWide = size.width >= 680;

    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          SanctuaryViewport(
            controller: _sceneController,
            preferredQuality: RenderQualityTier.balanced,
            fallbackBuilder: (context, status) => _OnboardingFallback(
              palette: palette,
              icon: chapter.fallbackIcon,
              isFallback: status == SanctuaryRenderStatus.fallback,
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: BooklynnSpacing.lg,
                vertical: BooklynnSpacing.md,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  PointerInterceptor(
                    child: Row(
                      children: [
                      if (_currentIndex > 0)
                        IconButton.filledTonal(
                          tooltip: 'Previous step',
                          onPressed: () => _goToPage(_currentIndex - 1),
                          style: IconButton.styleFrom(
                            backgroundColor:
                                palette.surface.withValues(alpha: 0.90),
                            foregroundColor: palette.ink,
                          ),
                          icon: const Icon(Icons.arrow_back_rounded),
                        )
                      else
                        IconButton.filledTonal(
                          tooltip: 'Back to Landing',
                          onPressed: () =>
                              context.go(_routeWithRedirect('/landing')),
                          style: IconButton.styleFrom(
                            backgroundColor:
                                palette.surface.withValues(alpha: 0.90),
                            foregroundColor: palette.ink,
                          ),
                          icon: const Icon(Icons.arrow_back_rounded),
                        ),
                      const Spacer(),
                      TextButton(
                        onPressed: () => _completeAndNavigate('/signup'),
                        style: TextButton.styleFrom(
                          backgroundColor:
                              palette.surface.withValues(alpha: 0.85),
                          foregroundColor: palette.ink,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 10,
                          ),
                          shape: const StadiumBorder(),
                        ),
                        child: Text(
                          'Skip',
                          style: BooklynnTypography.label(
                            context,
                            size: 13.5,
                            color: palette.ink,
                          ),
                        ),
                      ),
                    ],
                  ),
                  ),
                  const Spacer(),
                  Center(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: isWide ? 520 : double.infinity,
                      ),
                      child: PointerInterceptor(
                        child: Container(
                        padding: const EdgeInsets.all(BooklynnSpacing.lg),
                        decoration: BoxDecoration(
                          color: palette.surface.withValues(alpha: 0.93),
                          borderRadius: BorderRadius.circular(
                            BooklynnSpacing.radiusSheet,
                          ),
                          border: Border.all(color: palette.border),
                          boxShadow: [
                            BoxShadow(
                              color: palette.shadow,
                              blurRadius: 30,
                              offset: const Offset(0, 14),
                            ),
                          ],
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            SizedBox(
                              height: isWide ? 176 : 196,
                              child: PageView.builder(
                                controller: _pageController,
                                itemCount: _chapters.length,
                                onPageChanged: _onPageChanged,
                                itemBuilder: (context, idx) {
                                  final item = _chapters[idx];
                                  return Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        item.eyebrow,
                                        style: BooklynnTypography.label(
                                          context,
                                          size: 11.5,
                                          color: palette.accent,
                                        ),
                                      ),
                                      const SizedBox(height: BooklynnSpacing.xs),
                                      Text(
                                        item.title,
                                        style: BooklynnTypography.display(
                                          context,
                                          size: 24,
                                        ),
                                      ),
                                      const SizedBox(height: BooklynnSpacing.xs),
                                      Text(
                                        item.description,
                                        maxLines: 3,
                                        overflow: TextOverflow.ellipsis,
                                        style: BooklynnTypography.body(
                                          context,
                                          size: 14,
                                        ),
                                      ),
                                    ],
                                  );
                                },
                              ),
                            ),
                            const SizedBox(height: BooklynnSpacing.sm),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: List.generate(_chapters.length, (i) {
                                final selected = i == _currentIndex;
                                return GestureDetector(
                                  onTap: () => _goToPage(i),
                                  child: AnimatedContainer(
                                    duration: BooklynnDurations.fast,
                                    margin: const EdgeInsets.symmetric(
                                      horizontal: 4,
                                    ),
                                    width: selected ? 26 : 8,
                                    height: 8,
                                    decoration: BoxDecoration(
                                      color: selected
                                          ? palette.accent
                                          : palette.accentSoft,
                                      borderRadius: BorderRadius.circular(99),
                                    ),
                                  ),
                                );
                              }),
                            ),
                            const SizedBox(height: BooklynnSpacing.md),
                            if (!isLast)
                              Row(
                                children: [
                                  if (_currentIndex > 0) ...[
                                    Expanded(
                                      child: OutlinedButton(
                                        onPressed: () =>
                                            _goToPage(_currentIndex - 1),
                                        style: OutlinedButton.styleFrom(
                                          minimumSize:
                                              const Size.fromHeight(48),
                                          side: BorderSide(color: palette.border),
                                        ),
                                        child: Text(
                                          'Previous',
                                          style: BooklynnTypography.label(
                                            context,
                                            size: 14,
                                            color: palette.ink,
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: BooklynnSpacing.sm),
                                  ],
                                  Expanded(
                                    flex: 2,
                                    child: FilledButton(
                                      onPressed: () =>
                                          _goToPage(_currentIndex + 1),
                                      style: FilledButton.styleFrom(
                                        minimumSize: const Size.fromHeight(48),
                                      ),
                                      child: Text(
                                        'Next',
                                        style: BooklynnTypography.label(
                                          context,
                                          size: 15,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              )
                            else
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  FilledButton(
                                    onPressed: () =>
                                        _completeAndNavigate('/signup'),
                                    style: FilledButton.styleFrom(
                                      minimumSize: const Size.fromHeight(50),
                                    ),
                                    child: Text(
                                      'Create Account',
                                      style: BooklynnTypography.label(
                                        context,
                                        size: 15.5,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: BooklynnSpacing.xs),
                                  OutlinedButton(
                                    onPressed: () =>
                                        _completeAndNavigate('/login'),
                                    style: OutlinedButton.styleFrom(
                                      minimumSize: const Size.fromHeight(46),
                                      side: BorderSide(color: palette.border),
                                    ),
                                    child: Text(
                                      'I already have an account · Log In',
                                      style: BooklynnTypography.label(
                                        context,
                                        size: 14,
                                        color: palette.ink,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                          ],
                        ),
                      ),
                    ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CaptureOnboardingSceneController extends OnboardingSceneController {
  _CaptureOnboardingSceneController({required this.onReady});

  final ValueChanged<SanctuarySceneContext> onReady;

  @override
  Future<void> onBuildScene(SanctuarySceneContext context) async {
    onReady(context);
    await super.onBuildScene(context);
  }
}

class _OnboardingFallback extends StatelessWidget {
  const _OnboardingFallback({
    required this.palette,
    required this.icon,
    required this.isFallback,
  });

  final BooklynnPalette palette;
  final IconData icon;
  final bool isFallback;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(gradient: palette.backgroundGradient),
      child: isFallback
          ? Align(
              alignment: const Alignment(0, -0.35),
              child: Container(
                width: 150,
                height: 150,
                decoration: BoxDecoration(
                  color: palette.surface.withValues(alpha: 0.8),
                  shape: BoxShape.circle,
                  border: Border.all(color: palette.border),
                  boxShadow: [
                    BoxShadow(
                      color: palette.shadow,
                      blurRadius: 24,
                      offset: const Offset(0, 12),
                    ),
                  ],
                ),
                child: Icon(icon, size: 64, color: palette.accent),
              ),
            )
          : const SizedBox.shrink(),
    );
  }
}
