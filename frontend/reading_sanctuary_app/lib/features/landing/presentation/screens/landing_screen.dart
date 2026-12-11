import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';

import '../../../../core/design/booklynn_tokens.dart';
import '../../../../core/rendering3d/rendering3d.dart';
import 'landing_scene_controller.dart';

class LandingScreen extends StatefulWidget {
  const LandingScreen({
    super.key,
    this.redirectTo,
  });

  final String? redirectTo;

  @override
  State<LandingScreen> createState() => _LandingScreenState();
}

class _LandingScreenState extends State<LandingScreen> {
  late final LandingSceneController _controller;
  String? _selectedBookTitle;

  @override
  void initState() {
    super.initState();
    _controller = LandingSceneController(
      onSelectedBookChanged: (title) {
        if (mounted) setState(() => _selectedBookTitle = title);
      },
    );
  }

  String _routeWithRedirect(String path) {
    final redirect = widget.redirectTo;
    if (redirect == null || redirect.isEmpty) return path;
    return Uri(
      path: path,
      queryParameters: {'redirect': redirect},
    ).toString();
  }

  @override
  Widget build(BuildContext context) {
    final palette = BooklynnPalette.of(context);
    final size = MediaQuery.sizeOf(context);
    final isWide = size.width >= 680;

    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          SanctuaryViewport(
            controller: _controller,
            enablePicking: true,
            preferredQuality: RenderQualityTier.balanced,
            fallbackBuilder: (context, status) => _LandingFallbackSurface(
              palette: palette,
              isFallback: status == SanctuaryRenderStatus.fallback,
            ),
          ),
          // Top Subtle Brand Header + Interactive Hint
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: BooklynnSpacing.lg,
                vertical: BooklynnSpacing.md,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: palette.surface.withValues(alpha: 0.88),
                          borderRadius: BorderRadius.circular(99),
                          border: Border.all(color: palette.border),
                          boxShadow: [
                            BoxShadow(
                              color: palette.shadow,
                              blurRadius: 16,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: Image.asset(
                                'assets/images/booklynn_logo.png',
                                width: 24,
                                height: 24,
                                errorBuilder: (_, __, ___) => Icon(
                                  Icons.menu_book_rounded,
                                  size: 20,
                                  color: palette.accent,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'Booklynn',
                              style: BooklynnTypography.display(
                                context,
                                size: 18,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Spacer(),
                      if (_selectedBookTitle != null)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: palette.accentSoft.withValues(alpha: 0.92),
                            borderRadius: BorderRadius.circular(99),
                            border: Border.all(color: palette.borderFocused),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.menu_book_rounded,
                                size: 14,
                                color: palette.accentDeep,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                _selectedBookTitle!,
                                style: BooklynnTypography.label(
                                  context,
                                  size: 12,
                                  color: palette.ink,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                  const Spacer(),
                  Center(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: isWide ? 480 : double.infinity,
                      ),
                      child: PointerInterceptor(
                        child: Container(
                        padding: const EdgeInsets.all(BooklynnSpacing.lg),
                        decoration: BoxDecoration(
                          color: palette.surface.withValues(alpha: 0.92),
                          borderRadius:
                              BorderRadius.circular(BooklynnSpacing.radiusSheet),
                          border: Border.all(color: palette.border),
                          boxShadow: [
                            BoxShadow(
                              color: palette.shadow,
                              blurRadius: 32,
                              offset: const Offset(0, 14),
                            ),
                          ],
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              'Your books. Your world.\nYour reading sanctuary.',
                              textAlign: TextAlign.center,
                              style: BooklynnTypography.display(
                                context,
                                size: isWide ? 28 : 25,
                              ),
                            ),
                            const SizedBox(height: BooklynnSpacing.xs),
                            Text(
                              'Organize shelves, read deeply, listen hands-free, and track every chapter across your devices.',
                              textAlign: TextAlign.center,
                              style: BooklynnTypography.body(
                                context,
                                size: 14,
                              ),
                            ),
                            const SizedBox(height: BooklynnSpacing.lg),
                            FilledButton.icon(
                              onPressed: () =>
                                  context.go(_routeWithRedirect('/onboarding')),
                              style: FilledButton.styleFrom(
                                minimumSize: const Size.fromHeight(52),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(
                                    BooklynnSpacing.radiusButton,
                                  ),
                                ),
                              ),
                              icon: const Icon(Icons.explore_rounded),
                              label: Text(
                                'Get Started',
                                style: BooklynnTypography.label(
                                  context,
                                  size: 16,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                            const SizedBox(height: BooklynnSpacing.sm),
                            Row(
                              children: [
                                Expanded(
                                  child: OutlinedButton(
                                    onPressed: () =>
                                        context.go(_routeWithRedirect('/login')),
                                    style: OutlinedButton.styleFrom(
                                      minimumSize: const Size.fromHeight(48),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(
                                          BooklynnSpacing.radiusButton,
                                        ),
                                      ),
                                      side: BorderSide(color: palette.border),
                                      backgroundColor: palette.surfaceElevated,
                                    ),
                                    child: Text(
                                      'Log In',
                                      style: BooklynnTypography.label(
                                        context,
                                        size: 15,
                                        color: palette.ink,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: BooklynnSpacing.sm),
                                Expanded(
                                  child: OutlinedButton(
                                    onPressed: () =>
                                        context.go(_routeWithRedirect('/signup')),
                                    style: OutlinedButton.styleFrom(
                                      minimumSize: const Size.fromHeight(48),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(
                                          BooklynnSpacing.radiusButton,
                                        ),
                                      ),
                                      side: BorderSide(
                                        color: palette.accent.withValues(alpha: 0.45),
                                      ),
                                      backgroundColor:
                                          palette.accentSoft.withValues(alpha: 0.42),
                                    ),
                                    child: Text(
                                      'Sign Up',
                                      style: BooklynnTypography.label(
                                        context,
                                        size: 15,
                                        color: palette.accentDeep,
                                      ),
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

class _LandingFallbackSurface extends StatelessWidget {
  const _LandingFallbackSurface({
    required this.palette,
    required this.isFallback,
  });

  final BooklynnPalette palette;
  final bool isFallback;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(gradient: palette.backgroundGradient),
      child: isFallback
          ? Align(
              alignment: const Alignment(0, -0.35),
              child: Container(
                width: 240,
                height: 200,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: palette.surface.withValues(alpha: 0.72),
                  borderRadius: BorderRadius.circular(28),
                  border: Border.all(color: palette.border),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.local_library_rounded,
                      size: 54,
                      color: palette.accent,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Booklynn Sanctuary',
                      style: BooklynnTypography.display(context, size: 20),
                    ),
                  ],
                ),
              ),
            )
          : const SizedBox.shrink(),
    );
  }
}
