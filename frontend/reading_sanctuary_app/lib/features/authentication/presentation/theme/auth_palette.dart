import 'package:flutter/material.dart';

import '../../../../core/design/booklynn_tokens.dart';

abstract final class AuthPalette {
  // Light porcelain sanctuary tokens (preserved for existing references)
  static const Color backgroundLight = Color(0xFFF4F0FA);
  static const Color backgroundDark = Color(0xFFEDE5F8);
  static const Color phoneBody = Color(0xFFFAF8FF);
  static const Color cardSurface = Color(0xFFFAF8FF);
  static const Color cardInner = Color(0xFFFFFFFF);
  static const Color inputBackground = Color(0xFFFAF8FF);
  static const Color inputBorder = Color(0xFFEADBFA);
  static const Color inputBorderFocused = Color(0xFF9482E6);
  static const Color primaryPurple = Color(0xFF6C5CE7);
  static const Color primaryPurpleDark = Color(0xFF523396);
  static const Color iconBadge = Color(0xFF9482E6);
  static const Color iconColor = Colors.white;
  static const Color textDark = Color(0xFF2B234A);
  static const Color textMuted = Color(0xFF7A6894);
  static const Color textLink = Color(0xFF6C5CE7);
  static const Color eyeIcon = Color(0xFF7A6894);
  static const Color dividerLine = Color(0xFFEADBFA);
  static const Color buttonShadow = Color(0x416C5CE7);
  static const Color cardShadow = Color(0x1A4B3A75);

  static bool isDark(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark;

  static BooklynnPalette palette(BuildContext context) =>
      BooklynnPalette.of(context);

  static Color cardSurfaceOf(BuildContext context) =>
      palette(context).surface;

  static Color cardInnerOf(BuildContext context) =>
      palette(context).surfaceElevated;

  static Color inputBgOf(BuildContext context) =>
      isDark(context) ? BooklynnDarkPalette.instance.surface : inputBackground;

  static Color inputBorderOf(BuildContext context) =>
      palette(context).border;

  static Color inputFocusedOf(BuildContext context) =>
      palette(context).borderFocused;

  static Color primaryOf(BuildContext context) =>
      palette(context).accent;

  static Color primaryDeepOf(BuildContext context) =>
      palette(context).accentDeep;

  static Color textDarkOf(BuildContext context) =>
      palette(context).ink;

  static Color textMutedOf(BuildContext context) =>
      palette(context).inkMuted;
}
