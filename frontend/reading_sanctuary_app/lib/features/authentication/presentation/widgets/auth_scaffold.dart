import 'package:flutter/material.dart';

import '../../../../core/design/booklynn_tokens.dart';
import '../theme/auth_palette.dart';

class AuthScaffold extends StatelessWidget {
  final String? headerAsset;
  final String title;
  final String subtitle;
  final VoidCallback? onBack;
  final Widget child;

  const AuthScaffold({
    super.key,
    this.headerAsset,
    this.title = 'Welcome to Booklynn',
    this.subtitle = 'Your personal reading sanctuary',
    this.onBack,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final isCompact = media.size.width < 520;
    final palette = BooklynnPalette.of(context);
    final reducedMotion = media.disableAnimations;

    return Theme(
      data: Theme.of(context).copyWith(
        textSelectionTheme: TextSelectionThemeData(
          cursorColor: palette.accentDeep,
          selectionColor: palette.accent.withValues(alpha: 0.25),
          selectionHandleColor: palette.accentDeep,
        ),
      ),
      child: Scaffold(
        backgroundColor: palette.canvasBottom,
        body: Container(
          width: double.infinity,
          height: double.infinity,
          decoration: BoxDecoration(gradient: palette.backgroundGradient),
          child: SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    BooklynnSpacing.md,
                    BooklynnSpacing.sm,
                    BooklynnSpacing.md,
                    0,
                  ),
                  child: Row(
                    children: [
                      if (onBack != null)
                        IconButton.filledTonal(
                          tooltip: 'Back',
                          onPressed: onBack,
                          style: IconButton.styleFrom(
                            backgroundColor:
                                palette.surface.withValues(alpha: 0.90),
                            foregroundColor: palette.ink,
                          ),
                          icon: const Icon(Icons.arrow_back_rounded),
                        )
                      else
                        const SizedBox(width: 44),
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: palette.surface.withValues(alpha: 0.88),
                          borderRadius: BorderRadius.circular(99),
                          border: Border.all(color: palette.border),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(7),
                              child: Image.asset(
                                'assets/images/booklynn_logo.png',
                                width: 20,
                                height: 20,
                                errorBuilder: (_, __, ___) => Icon(
                                  Icons.menu_book_rounded,
                                  size: 18,
                                  color: palette.accent,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'Booklynn',
                              style: BooklynnTypography.display(
                                context,
                                size: 16,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Spacer(),
                      const SizedBox(width: 44),
                    ],
                  ),
                ),
                Expanded(
                  child: Center(
                    child: SingleChildScrollView(
                      physics: const AlwaysScrollableScrollPhysics(
                        parent: BouncingScrollPhysics(),
                      ),
                      padding: EdgeInsets.symmetric(
                        horizontal: isCompact ? 16 : 24,
                        vertical: isCompact ? 14 : 24,
                      ),
                      child: TweenAnimationBuilder<double>(
                        duration: reducedMotion
                            ? Duration.zero
                            : BooklynnDurations.medium,
                        curve: Curves.easeOutCubic,
                        tween: Tween(begin: 0.0, end: 1.0),
                        builder: (context, value, cardChild) {
                          return Opacity(
                            opacity: value,
                            child: Transform.translate(
                              offset: Offset(0, (1 - value) * 14),
                              child: cardChild,
                            ),
                          );
                        },
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 440),
                          child: Container(
                            decoration: BoxDecoration(
                              color: AuthPalette.cardSurfaceOf(context),
                              borderRadius: BorderRadius.circular(
                                BooklynnSpacing.radiusSheet,
                              ),
                              border: Border.all(color: palette.border),
                              boxShadow: [
                                BoxShadow(
                                  color: palette.shadow,
                                  blurRadius: 34,
                                  offset: const Offset(0, 16),
                                ),
                                BoxShadow(
                                  color: palette.highlightGlow,
                                  blurRadius: 8,
                                  offset: const Offset(0, -2),
                                ),
                              ],
                            ),
                            padding: const EdgeInsets.fromLTRB(18, 22, 18, 20),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                  ),
                                  child: Column(
                                    children: [
                                      if (headerAsset != null)
                                        Container(
                                          width: 64,
                                          height: 64,
                                          margin: const EdgeInsets.only(
                                            bottom: 12,
                                          ),
                                          decoration: BoxDecoration(
                                            color: palette.accentSoft,
                                            borderRadius:
                                                BorderRadius.circular(20),
                                            border: Border.all(
                                              color: palette.border,
                                            ),
                                          ),
                                          child: ClipRRect(
                                            borderRadius:
                                                BorderRadius.circular(18),
                                            child: Image.asset(
                                              'assets/images/booklynn_logo.png',
                                              fit: BoxFit.cover,
                                              errorBuilder: (_, __, ___) =>
                                                  Icon(
                                                Icons.auto_stories_rounded,
                                                size: 32,
                                                color: palette.accent,
                                              ),
                                            ),
                                          ),
                                        ),
                                      Text(
                                        title,
                                        textAlign: TextAlign.center,
                                        style: BooklynnTypography.display(
                                          context,
                                          size: 26,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        subtitle,
                                        textAlign: TextAlign.center,
                                        style: BooklynnTypography.body(
                                          context,
                                          size: 14,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 18),
                                Container(
                                  padding:
                                      const EdgeInsets.fromLTRB(18, 20, 18, 22),
                                  decoration: BoxDecoration(
                                    color: AuthPalette.cardInnerOf(context),
                                    borderRadius: BorderRadius.circular(
                                      BooklynnSpacing.radiusCard,
                                    ),
                                    border: Border.all(
                                      color: palette.border
                                          .withValues(alpha: 0.7),
                                    ),
                                  ),
                                  child: child,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
