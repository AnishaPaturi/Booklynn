import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Shared visual design tokens for Booklynn's sanctuary identity, covering
/// light/dark UI palettes, typography, spacing, animation curves, and 3D PBR
/// material/lighting presets.
abstract final class BooklynnPalette {
  const BooklynnPalette._();

  static BooklynnPalette of(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark
        ? BooklynnDarkPalette.instance
        : BooklynnLightPalette.instance;
  }

  Brightness get brightness;
  Color get canvasTop;
  Color get canvasMid;
  Color get canvasBottom;
  Color get surface;
  Color get surfaceElevated;
  Color get surfaceMuted;
  Color get border;
  Color get borderFocused;
  Color get ink;
  Color get inkMuted;
  Color get accent;
  Color get accentDeep;
  Color get accentSoft;
  Color get warmGold;
  Color get coral;
  Color get sageMint;
  Color get paperCream;
  Color get leatherPlum;
  Color get woodWalnut;
  Color get woodOak;
  Color get error;
  Color get success;
  Color get shadow;
  Color get highlightGlow;

  LinearGradient get backgroundGradient => LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [canvasTop, canvasMid, canvasBottom],
      );
}

final class BooklynnLightPalette extends BooklynnPalette {
  const BooklynnLightPalette._() : super._();
  static const instance = BooklynnLightPalette._();

  @override
  Brightness get brightness => Brightness.light;
  @override
  Color get canvasTop => const Color(0xFFF6F1FC);
  @override
  Color get canvasMid => const Color(0xFFF1E9FA);
  @override
  Color get canvasBottom => const Color(0xFFE7DBF7);
  @override
  Color get surface => const Color(0xFFFAF8FF);
  @override
  Color get surfaceElevated => const Color(0xFFFFFFFF);
  @override
  Color get surfaceMuted => const Color(0xFFF0E9FA);
  @override
  Color get border => const Color(0xFFE1D5F6);
  @override
  Color get borderFocused => const Color(0xFF7B6AEF);
  @override
  Color get ink => const Color(0xFF2B234A);
  @override
  Color get inkMuted => const Color(0xFF6E6685);
  @override
  Color get accent => const Color(0xFF6C5CE7);
  @override
  Color get accentDeep => const Color(0xFF523396);
  @override
  Color get accentSoft => const Color(0xFFDDD6FE);
  @override
  Color get warmGold => const Color(0xFFFFD166);
  @override
  Color get coral => const Color(0xFFFF9E7D);
  @override
  Color get sageMint => const Color(0xFF8BD3C7);
  @override
  Color get paperCream => const Color(0xFFF7F0E3);
  @override
  Color get leatherPlum => const Color(0xFF5B45A8);
  @override
  Color get woodWalnut => const Color(0xFF7A533E);
  @override
  Color get woodOak => const Color(0xFFB4845E);
  @override
  Color get error => const Color(0xFFB33951);
  @override
  Color get success => const Color(0xFF2B7A69);
  @override
  Color get shadow => const Color(0x304B3A75);
  @override
  Color get highlightGlow => const Color(0xB3FFFFFF);
}

final class BooklynnDarkPalette extends BooklynnPalette {
  const BooklynnDarkPalette._() : super._();
  static const instance = BooklynnDarkPalette._();

  @override
  Brightness get brightness => Brightness.dark;
  @override
  Color get canvasTop => const Color(0xFF151123);
  @override
  Color get canvasMid => const Color(0xFF1D1732);
  @override
  Color get canvasBottom => const Color(0xFF261E42);
  @override
  Color get surface => const Color(0xFF241D3D);
  @override
  Color get surfaceElevated => const Color(0xFF2F264E);
  @override
  Color get surfaceMuted => const Color(0xFF1B1530);
  @override
  Color get border => const Color(0xFF423769);
  @override
  Color get borderFocused => const Color(0xFF9F90FF);
  @override
  Color get ink => const Color(0xFFF5F1FD);
  @override
  Color get inkMuted => const Color(0xFFB8AED2);
  @override
  Color get accent => const Color(0xFF8D7EFF);
  @override
  Color get accentDeep => const Color(0xFF6C5CE7);
  @override
  Color get accentSoft => const Color(0xFF3E336A);
  @override
  Color get warmGold => const Color(0xFFFFCE67);
  @override
  Color get coral => const Color(0xFFFFA082);
  @override
  Color get sageMint => const Color(0xFF7FC8BC);
  @override
  Color get paperCream => const Color(0xFFEBE0CC);
  @override
  Color get leatherPlum => const Color(0xFF6A56BC);
  @override
  Color get woodWalnut => const Color(0xFF53382A);
  @override
  Color get woodOak => const Color(0xFF8A6144);
  @override
  Color get error => const Color(0xFFFF7A90);
  @override
  Color get success => const Color(0xFF7AD7C1);
  @override
  Color get shadow => const Color(0x66080512);
  @override
  Color get highlightGlow => const Color(0x1EFFFFFF);
}

abstract final class BooklynnSpacing {
  static const double xxs = 4;
  static const double xs = 8;
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 24;
  static const double xl = 32;
  static const double xxl = 44;

  static const double radiusInput = 22;
  static const double radiusButton = 26;
  static const double radiusCard = 28;
  static const double radiusSheet = 34;
}

abstract final class BooklynnDurations {
  static const Duration fast = Duration(milliseconds: 180);
  static const Duration medium = Duration(milliseconds: 360);
  static const Duration slow = Duration(milliseconds: 650);
  static const Duration sceneTransition = Duration(milliseconds: 850);
}

abstract final class BooklynnTypography {
  static TextStyle display(
    BuildContext context, {
    double size = 30,
    FontWeight weight = FontWeight.w800,
    Color? color,
    double height = 1.15,
    double letterSpacing = -0.5,
  }) {
    final palette = BooklynnPalette.of(context);
    return TextStyle(
      fontFamily: 'Nunito',
      fontSize: size,
      fontWeight: weight,
      height: height,
      letterSpacing: letterSpacing,
      color: color ?? palette.ink,
    );
  }

  static TextStyle body(
    BuildContext context, {
    double size = 15,
    FontWeight weight = FontWeight.w500,
    Color? color,
    double height = 1.45,
    double? letterSpacing,
  }) {
    final palette = BooklynnPalette.of(context);
    return GoogleFonts.inter(
      fontSize: size,
      fontWeight: weight,
      height: height,
      letterSpacing: letterSpacing,
      color: color ?? palette.inkMuted,
    );
  }

  static TextStyle label(
    BuildContext context, {
    double size = 14,
    FontWeight weight = FontWeight.w700,
    Color? color,
    double letterSpacing = 0.15,
  }) {
    final palette = BooklynnPalette.of(context);
    return GoogleFonts.inter(
      fontSize: size,
      fontWeight: weight,
      letterSpacing: letterSpacing,
      color: color ?? palette.ink,
    );
  }
}

/// PBR material specification used by the shared 3D material library.
class SanctuaryMaterialSpec {
  final Color baseColor;
  final double roughness;
  final double metallic;
  final Color emissiveColor;
  final double emissiveStrength;
  final double clearcoat;
  final double sheen;
  final bool doubleSided;

  const SanctuaryMaterialSpec({
    required this.baseColor,
    this.roughness = 0.7,
    this.metallic = 0.04,
    this.emissiveColor = const Color(0xFF000000),
    this.emissiveStrength = 0.0,
    this.clearcoat = 0.0,
    this.sheen = 0.0,
    this.doubleSided = false,
  });
}

abstract final class Booklynn3DMaterials {
  static const royalBookCloth = SanctuaryMaterialSpec(
    baseColor: Color(0xFF5C4AC7),
    roughness: 0.78,
    metallic: 0.04,
    sheen: 0.35,
  );

  static const goldFoil = SanctuaryMaterialSpec(
    baseColor: Color(0xFFE7B954),
    roughness: 0.24,
    metallic: 0.92,
    clearcoat: 0.25,
  );

  static const creamPaper = SanctuaryMaterialSpec(
    baseColor: Color(0xFFF6EFE0),
    roughness: 0.88,
    metallic: 0.0,
    doubleSided: true,
  );

  static const pageEdge = SanctuaryMaterialSpec(
    baseColor: Color(0xFFE7DEC9),
    roughness: 0.90,
    metallic: 0.0,
  );

  static const walnutWood = SanctuaryMaterialSpec(
    baseColor: Color(0xFF6B4836),
    roughness: 0.62,
    metallic: 0.04,
  );

  static const oakWood = SanctuaryMaterialSpec(
    baseColor: Color(0xFFB5865E),
    roughness: 0.66,
    metallic: 0.03,
  );

  static const brushedBrass = SanctuaryMaterialSpec(
    baseColor: Color(0xFFD6AE5A),
    roughness: 0.28,
    metallic: 0.88,
  );

  static const warmLampBulb = SanctuaryMaterialSpec(
    baseColor: Color(0xFFFFE6A8),
    roughness: 0.35,
    metallic: 0.0,
    emissiveColor: Color(0xFFFFD07A),
    emissiveStrength: 2.2,
  );

  static const ceramicClay = SanctuaryMaterialSpec(
    baseColor: Color(0xFFE8DED8),
    roughness: 0.68,
    metallic: 0.03,
    clearcoat: 0.12,
  );

  static const terracottaClay = SanctuaryMaterialSpec(
    baseColor: Color(0xFFD98168),
    roughness: 0.74,
    metallic: 0.03,
  );

  static const sageFoliage = SanctuaryMaterialSpec(
    baseColor: Color(0xFF5FA68E),
    roughness: 0.65,
    metallic: 0.02,
    doubleSided: true,
  );
}
