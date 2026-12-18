import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Booklynn purple, lavender, and gold palette tokens scoped to the card-free
/// 14-step editorial onboarding experience.
abstract final class OB {
  static const bg = Color(0xFFF3EDFC);
  static const bgTop = Color(0xFFF7F2FD);
  static const bgBottom = Color(0xFFE9DEF8);
  static const surface = Color(0xFFFAF7FF);
  static const lavenderSoft = Color(0xFFE3D8F8);
  static const borderSubtle = Color(0xFFD6C7F2);

  static const purple = Color(0xFF523396);
  static const purpleBright = Color(0xFF7B57E4);
  static const gold = Color(0xFFC9953B);
  static const goldBright = Color(0xFFE8BE68);

  static const text = Color(0xFF2B234A);
  static const muted = Color(0xFF6E6685);

  static TextStyle get headline => GoogleFonts.cormorantGaramond(
        fontSize: 30,
        height: 1.08,
        fontWeight: FontWeight.w700,
        color: text,
      );

  static TextStyle get subtitle => GoogleFonts.cormorantGaramond(
        fontSize: 16,
        height: 1.25,
        fontStyle: FontStyle.italic,
        fontWeight: FontWeight.w500,
        color: muted,
      );

  static TextStyle get accentItalic => GoogleFonts.cormorantGaramond(
        fontSize: 30,
        height: 1.08,
        fontStyle: FontStyle.italic,
        fontWeight: FontWeight.w700,
        color: gold,
      );

  static TextStyle get label => GoogleFonts.nunito(
        fontSize: 13.5,
        fontWeight: FontWeight.w700,
        color: text,
      );

  static TextStyle get statValue => GoogleFonts.cormorantGaramond(
        fontSize: 36,
        height: 1.0,
        fontWeight: FontWeight.w700,
        color: purple,
      );
}
