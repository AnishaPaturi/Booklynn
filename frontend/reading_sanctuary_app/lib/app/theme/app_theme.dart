import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/design/booklynn_tokens.dart';
import '../../core/widgets/clay_components.dart';

enum AppThemeChoice { dark, parchment }

class ThemeController extends Notifier<AppThemeChoice> {
  @override
  AppThemeChoice build() =>
      AppThemeChoice.parchment; // Unified Home Page Porcelain aesthetic

  void toggle() => state = state == AppThemeChoice.dark
      ? AppThemeChoice.parchment
      : AppThemeChoice.dark;
  void set(AppThemeChoice c) => state = c;
}

final themeProvider =
    NotifierProvider<ThemeController, AppThemeChoice>(ThemeController.new);

abstract final class AppTheme {
  static ThemeData dark() => _buildDark();
  static ThemeData parchment() => _build();

  static ThemeData _buildDark() {
    const palette = BooklynnDarkPalette.instance;
    final scheme = ColorScheme.dark(
      primary: palette.accent,
      onPrimary: Colors.white,
      primaryContainer: palette.accentSoft,
      onPrimaryContainer: palette.ink,
      secondary: palette.coral,
      onSecondary: palette.canvasTop,
      tertiary: palette.sageMint,
      onTertiary: palette.canvasTop,
      surface: palette.surface,
      onSurface: palette.ink,
      surfaceContainerLowest: palette.canvasTop,
      surfaceContainerLow: palette.surface,
      surfaceContainer: palette.surfaceMuted,
      surfaceContainerHigh: palette.surfaceElevated,
      surfaceContainerHighest: palette.accentSoft,
      onSurfaceVariant: palette.inkMuted,
      outline: palette.border,
      outlineVariant: palette.border,
      error: palette.error,
      shadow: palette.shadow,
      surfaceTint: Colors.transparent,
    );
    final body = ThemeData.dark()
        .textTheme
        .apply(bodyColor: palette.ink, displayColor: palette.ink);
    TextStyle heading(TextStyle? base) => (base ?? const TextStyle()).copyWith(
          fontFamily: headingFont,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.25,
        );
    final textTheme = body.copyWith(
      displayLarge: heading(body.displayLarge),
      displayMedium: heading(body.displayMedium),
      displaySmall: heading(body.displaySmall),
      headlineLarge: heading(body.headlineLarge),
      headlineMedium: heading(body.headlineMedium),
      headlineSmall: heading(body.headlineSmall),
      titleLarge: heading(body.titleLarge),
      titleMedium: heading(body.titleMedium),
    );
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: scheme,
      scaffoldBackgroundColor: palette.canvasTop,
      canvasColor: palette.canvasTop,
      shadowColor: palette.shadow,
      textTheme: textTheme,
      dividerColor: palette.border,
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        foregroundColor: palette.ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleTextStyle: heading(textTheme.titleLarge).copyWith(fontSize: 23),
      ),
      cardTheme: CardThemeData(
        color: palette.surface,
        surfaceTintColor: Colors.transparent,
        shadowColor: palette.shadow,
        elevation: 4,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(color: palette.border),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: palette.surfaceMuted,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: palette.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: palette.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: palette.borderFocused, width: 1.5),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: scheme.surface,
        selectedColor: scheme.primaryContainer,
        secondarySelectedColor: scheme.primaryContainer,
        disabledColor: scheme.surfaceContainerLow,
        checkmarkColor: scheme.onPrimaryContainer,
        labelStyle: textTheme.labelLarge?.copyWith(
          color: scheme.onSurface,
          fontWeight: FontWeight.w600,
        ),
        shape: StadiumBorder(side: BorderSide(color: scheme.outlineVariant)),
        side: BorderSide(color: scheme.outlineVariant),
        surfaceTintColor: Colors.transparent,
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 44),
          foregroundColor: scheme.onSurface,
          backgroundColor: scheme.surface,
          side: BorderSide(color: scheme.outlineVariant),
          shape: const StadiumBorder(),
          textStyle: heading(body.labelLarge),
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: scheme.primary,
        linearTrackColor: scheme.primaryContainer,
        borderRadius: const BorderRadius.all(Radius.circular(99)),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: scheme.primary,
        foregroundColor: scheme.onPrimary,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(20)),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: palette.accent,
          foregroundColor: Colors.white,
          minimumSize: const Size(48, 44),
          shape: const StadiumBorder(),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: palette.accent,
          foregroundColor: Colors.white,
          minimumSize: const Size(48, 44),
          shape: const StadiumBorder(),
        ),
      ),
    );
  }

  /// Consistent typography matching the Home page (Inter with strong weight and negative letter spacing)
  static TextStyle serif(TextStyle? base,
          {FontWeight weight = FontWeight.w700}) =>
      GoogleFonts.inter(
          textStyle: base, fontWeight: weight, letterSpacing: -0.3);

  static const headingFont = 'Nunito';
  static const outline = Color(0xFFE5DAF5);
  static const shadow = Color(0x445D4D9B);

  static ThemeData _build() {
    const background = ClayColors.background;
    const surface = ClayColors.cardSurface;
    const ink = ClayColors.blackberrySlate;
    const lilac = ClayColors.royalLilac;
    const lavender = ClayColors.lightLilac;
    const scheme = ColorScheme.light(
      primary: lilac,
      onPrimary: Colors.white,
      primaryContainer: ClayColors.primaryContainer,
      onPrimaryContainer: ink,
      secondary: ClayColors.coral,
      onSecondary: ink,
      secondaryContainer: Color(0xFFFFE1D3),
      onSecondaryContainer: ink,
      tertiary: ClayColors.mint,
      onTertiary: ink,
      tertiaryContainer: Color(0xFFD6F1EA),
      onTertiaryContainer: ink,
      surface: surface,
      onSurface: ink,
      surfaceContainerLowest: Color(0xFFFFFDFF),
      surfaceContainerLow: surface,
      surfaceContainer: Color(0xFFF0E9FA),
      surfaceContainerHigh: Color(0xFFEAE0F8),
      surfaceContainerHighest: ClayColors.primaryContainer,
      onSurfaceVariant: ClayColors.textMuted,
      outline: Color(0xFF827795),
      outlineVariant: outline,
      error: Color(0xFFAA4057),
      shadow: shadow,
      surfaceTint: Colors.transparent,
    );

    final body =
        ThemeData.light().textTheme.apply(bodyColor: ink, displayColor: ink);
    TextStyle heading(TextStyle? base) => (base ?? const TextStyle()).copyWith(
          fontFamily: headingFont,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.25,
        );
    final textTheme = body.copyWith(
      displayLarge: heading(body.displayLarge),
      displayMedium: heading(body.displayMedium),
      displaySmall: heading(body.displaySmall),
      headlineLarge: heading(body.headlineLarge),
      headlineMedium: heading(body.headlineMedium),
      headlineSmall: heading(body.headlineSmall),
      titleLarge: heading(body.titleLarge),
      titleMedium: heading(body.titleMedium),
    );
    final cardShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(24),
      side: const BorderSide(color: outline),
    );
    final sheetShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(28),
    );
    final primaryButton = ElevatedButton.styleFrom(
      backgroundColor: lilac,
      foregroundColor: Colors.white,
      minimumSize: const Size(48, 44),
      shape: const StadiumBorder(),
      elevation: 4,
      shadowColor: shadow,
      surfaceTintColor: Colors.transparent,
      textStyle: heading(body.labelLarge),
    );
    const chipShape = StadiumBorder(side: BorderSide(color: outline));

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: background,
      canvasColor: background,
      shadowColor: shadow,
      textTheme: textTheme,
      dividerColor: outline,
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        foregroundColor: ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleTextStyle: heading(textTheme.titleLarge).copyWith(fontSize: 23),
      ),
      cardTheme: CardThemeData(
        color: surface,
        surfaceTintColor: Colors.transparent,
        shadowColor: shadow,
        elevation: 3,
        shape: cardShape,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        shadowColor: shadow,
        elevation: 12,
        shape: sheetShape,
        titleTextStyle: textTheme.headlineSmall,
        contentTextStyle: textTheme.bodyMedium,
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: surface,
        modalBackgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
        ),
        showDragHandle: true,
        dragHandleColor: lavender,
        dragHandleSize: Size(38, 5),
        elevation: 12,
        shadowColor: shadow,
        clipBehavior: Clip.antiAlias,
      ),
      drawerTheme: const DrawerThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        shadowColor: shadow,
        elevation: 10,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.horizontal(right: Radius.circular(30)),
        ),
        endShape: RoundedRectangleBorder(
          borderRadius: BorderRadius.horizontal(left: Radius.circular(30)),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(17),
          borderSide: const BorderSide(color: outline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(17),
          borderSide: const BorderSide(color: outline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(17),
          borderSide: const BorderSide(color: lilac, width: 1.5),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(style: primaryButton),
      filledButtonTheme: FilledButtonThemeData(style: primaryButton),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 44),
          backgroundColor: surface,
          side: const BorderSide(color: outline),
          foregroundColor: ink,
          shape: const StadiumBorder(),
          textStyle: heading(body.labelLarge),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: surface,
        selectedColor: ClayColors.primaryContainer,
        secondarySelectedColor: ClayColors.primaryContainer,
        disabledColor: background,
        checkmarkColor: const Color(0xFF4D3BB4),
        labelStyle: body.labelLarge?.copyWith(fontWeight: FontWeight.w600),
        shape: chipShape,
        side: const BorderSide(color: outline),
        elevation: 1,
        pressElevation: 3,
        shadowColor: shadow,
        surfaceTintColor: Colors.transparent,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? Colors.white
              : ClayColors.textMuted,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? lilac : lavender,
        ),
      ),
      sliderTheme: const SliderThemeData(
        activeTrackColor: lilac,
        inactiveTrackColor: lavender,
        thumbColor: lilac,
        trackHeight: 5,
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: lilac,
        linearTrackColor: lavender,
        borderRadius: BorderRadius.all(Radius.circular(99)),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: lilac,
        foregroundColor: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(20)),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: surface,
        surfaceTintColor: Colors.transparent,
        shadowColor: shadow,
        elevation: 6,
        shape: cardShape,
      ),
    );
  }
}
