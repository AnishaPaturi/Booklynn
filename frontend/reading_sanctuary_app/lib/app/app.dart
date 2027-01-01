import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/preferences/booklynn_preferences.dart';
import 'locale_provider.dart';
import 'router.dart';
import 'theme/app_theme.dart';
import '../l10n/app_localizations.dart';

class AppScrollBehavior extends MaterialScrollBehavior {
  const AppScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => {
        PointerDeviceKind.touch,
        PointerDeviceKind.mouse,
        PointerDeviceKind.stylus,
        PointerDeviceKind.trackpad,
        PointerDeviceKind.unknown,
      };
}

class ReadingSanctuaryApp extends ConsumerWidget {
  const ReadingSanctuaryApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final choice = ref.watch(themeProvider);
    final locale = ref.watch(localeProvider);
    final highContrast = ref.watch(
      devicePreferencesProvider.select((prefs) => prefs.highContrast),
    );
    // Keep account preferences initialized without rebuilding the app on every change.
    ref.listen(accountPreferencesStateProvider, (_, __) {});
    final baseTheme =
        choice == AppThemeChoice.dark ? AppTheme.dark() : AppTheme.parchment();
    final effectiveTheme = highContrast
        ? baseTheme.copyWith(
            colorScheme: baseTheme.colorScheme.copyWith(
              outline: choice == AppThemeChoice.dark
                  ? Colors.white70
                  : const Color(0xFF2B234A),
            ),
          )
        : baseTheme;
    return MaterialApp.router(
      title: 'Booklynn',
      debugShowCheckedModeBanner: false,
      scrollBehavior: const AppScrollBehavior(),
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      theme: effectiveTheme,
      routerConfig: ref.watch(routerProvider),
    );
  }
}
