import 'package:flutter/material.dart';

enum ReaderThemeMode {
  light,
  dark,
  nightContrast,
  sepia,
  sepiaContrast,
  twilight,
  console;

  String get label => switch (this) {
        light => 'Day',
        dark => 'Night',
        nightContrast => 'Night Contrast',
        sepia => 'Sepia',
        sepiaContrast => 'Sepia Contrast',
        twilight => 'Twilight',
        console => 'Console',
      };

  bool get isDark => switch (this) {
        dark || nightContrast || twilight || console => true,
        light || sepia || sepiaContrast => false,
      };

  ReaderThemeMode get toggledContrastMode => switch (this) {
        light => dark,
        sepia => nightContrast,
        sepiaContrast => nightContrast,
        dark => light,
        nightContrast => sepiaContrast,
        twilight => light,
        console => light,
      };

  Color get backgroundColor => switch (this) {
        light => const Color(0xFFF9F6E8),
        dark => const Color(0xFF17151D),
        nightContrast => const Color(0xFF000000),
        sepia => const Color(0xFFF2E4C6),
        sepiaContrast => const Color(0xFFFAF0D7),
        twilight => const Color(0xFF281B3E),
        console => const Color(0xFF102018),
      };

  Color get textColor => switch (this) {
        light => const Color(0xFF1E1A2B),
        dark => const Color(0xFFE8E0F0),
        nightContrast => const Color(0xFFFFFFFF),
        sepia => const Color(0xFF46301D),
        sepiaContrast => const Color(0xFF1E1207),
        twilight => const Color(0xFFF6F3FC),
        console => const Color(0xFFB0ECC1),
      };
}

enum ReaderMargin {
  narrow(16.0),
  medium(28.0),
  wide(48.0);

  final double horizontalPadding;
  const ReaderMargin(this.horizontalPadding);
}

enum ReaderFont {
  original('Embedded', null),
  alice('Alice', 'Alice, serif'),
  comfortaa('Comfortaa', 'Comfortaa, sans-serif'),
  merriweather('Merriweather', 'Merriweather, serif'),
  notoSerif('Noto Serif', "'Noto Serif', serif"),
  roboto('Roboto', 'Roboto, sans-serif'),
  robotoSlab('Roboto Slab', "'Roboto Slab', serif"),
  serif('Serif', 'serif'),
  sansSerif('Sans serif', 'sans-serif'),
  monospace('Monospace', 'monospace');

  const ReaderFont(this.label, this.css);
  final String label;
  final String? css;
}

enum ReaderWritingSystem {
  auto('Auto'),
  ltr('Left-to-Right'),
  rtl('Right-to-Left (Arabic/Hebrew)'),
  verticalRl('Vertical (CJK)');

  const ReaderWritingSystem(this.label);
  final String label;
}

enum ReaderTextAlignment {
  original('Original'),
  justify('Justify'),
  left('Left'),
  center('Center'),
  right('Right');

  const ReaderTextAlignment(this.label);
  final String label;
}

enum ReaderPageIndicator {
  line('Line'),
  pageNumber('Page'),
  percentage('Percentage'),
  disabled('Disabled');

  const ReaderPageIndicator(this.label);
  final String label;
}

enum ReaderTouchFlipScheme {
  scheme1('Scheme 1 (Left / Right)'),
  scheme2('Scheme 2 (Top / Bottom)'),
  scheme3('Scheme 3 (Tap anywhere forward)'),
  disabled('Disabled');

  const ReaderTouchFlipScheme(this.label);
  final String label;
}

class ReaderSettings {
  final ReaderThemeMode themeMode;
  final double fontSize;
  final double lineSpacing;
  final ReaderMargin margin;
  final bool pageMarginsEnabled;
  final TextAlign textAlign;
  final bool originalAlignment;
  final Axis pageLayout;
  final ReaderFont font;
  final String? customFontFamily;
  final bool bold;
  final int fontWeight; // 300..800
  final double paragraphSpacing;
  final double paragraphIndent;
  final bool hyphenation;
  final bool twoPageLandscape;
  final bool flipAnimation;
  final bool volumeButtonsFlip;
  final ReaderPageIndicator horizontalIndicator;
  final ReaderTouchFlipScheme horizontalTouchScheme;
  final ReaderPageIndicator verticalIndicator;
  final ReaderTouchFlipScheme verticalTouchScheme;
  final bool fullScreenMode;
  final bool keepScreenOn;
  final ReaderWritingSystem writingSystem;
  final bool hasThemeOverride;

  const ReaderSettings({
    this.themeMode = ReaderThemeMode.nightContrast,
    this.fontSize = 18.0,
    this.lineSpacing = 1.6,
    this.margin = ReaderMargin.medium,
    this.pageMarginsEnabled = true,
    this.textAlign = TextAlign.left,
    this.originalAlignment = false,
    this.pageLayout = Axis.vertical,
    this.font = ReaderFont.original,
    this.customFontFamily,
    this.bold = false,
    this.fontWeight = 400,
    this.paragraphSpacing = 0,
    this.paragraphIndent = 0,
    this.hyphenation = false,
    this.twoPageLandscape = false,
    this.flipAnimation = true,
    this.volumeButtonsFlip = false,
    this.horizontalIndicator = ReaderPageIndicator.pageNumber,
    this.horizontalTouchScheme = ReaderTouchFlipScheme.disabled,
    this.verticalIndicator = ReaderPageIndicator.percentage,
    this.verticalTouchScheme = ReaderTouchFlipScheme.disabled,
    this.fullScreenMode = false,
    this.keepScreenOn = false,
    this.writingSystem = ReaderWritingSystem.auto,
    this.hasThemeOverride = false,
  });

  double get effectiveHorizontalPadding =>
      pageMarginsEnabled ? margin.horizontalPadding : 0.0;

  int get effectiveFontWeightValue =>
      bold && fontWeight == 400 ? 700 : fontWeight.clamp(300, 800);

  FontWeight get effectiveFontWeight => switch (effectiveFontWeightValue) {
        <= 300 => FontWeight.w300,
        <= 400 => FontWeight.w400,
        <= 500 => FontWeight.w500,
        <= 600 => FontWeight.w600,
        <= 700 => FontWeight.w700,
        _ => FontWeight.w800,
      };

  ReaderTextAlignment get activeTextAlignment {
    if (originalAlignment) return ReaderTextAlignment.original;
    return switch (textAlign) {
      TextAlign.justify => ReaderTextAlignment.justify,
      TextAlign.center => ReaderTextAlignment.center,
      TextAlign.right || TextAlign.end => ReaderTextAlignment.right,
      _ => ReaderTextAlignment.left,
    };
  }

  ReaderPageIndicator get activeIndicator =>
      pageLayout == Axis.horizontal ? horizontalIndicator : verticalIndicator;

  ReaderTouchFlipScheme get activeTouchScheme => pageLayout == Axis.horizontal
      ? horizontalTouchScheme
      : verticalTouchScheme;

  String? get effectiveCssFontFamily => (customFontFamily != null &&
          customFontFamily!.trim().isNotEmpty)
      ? "'${customFontFamily!.replaceAll("'", "")}', ${font.css ?? 'sans-serif'}"
      : font.css;

  String? get effectiveFlutterFontFamily {
    if (customFontFamily != null && customFontFamily!.trim().isNotEmpty) {
      return customFontFamily!.trim();
    }
    return switch (font) {
      ReaderFont.original => null,
      ReaderFont.alice => 'Alice',
      ReaderFont.comfortaa => 'Comfortaa',
      ReaderFont.merriweather => 'Merriweather',
      ReaderFont.notoSerif => 'Noto Serif',
      ReaderFont.roboto => 'Roboto',
      ReaderFont.robotoSlab => 'Roboto Slab',
      ReaderFont.serif => 'serif',
      ReaderFont.sansSerif => 'sans-serif',
      ReaderFont.monospace => 'monospace',
    };
  }

  ReaderSettings copyWith({
    ReaderThemeMode? themeMode,
    double? fontSize,
    double? lineSpacing,
    ReaderMargin? margin,
    bool? pageMarginsEnabled,
    TextAlign? textAlign,
    bool? originalAlignment,
    Axis? pageLayout,
    ReaderFont? font,
    String? customFontFamily,
    bool clearCustomFontFamily = false,
    bool? bold,
    int? fontWeight,
    double? paragraphSpacing,
    double? paragraphIndent,
    bool? hyphenation,
    bool? twoPageLandscape,
    bool? flipAnimation,
    bool? volumeButtonsFlip,
    ReaderPageIndicator? horizontalIndicator,
    ReaderTouchFlipScheme? horizontalTouchScheme,
    ReaderPageIndicator? verticalIndicator,
    ReaderTouchFlipScheme? verticalTouchScheme,
    bool? fullScreenMode,
    bool? keepScreenOn,
    ReaderWritingSystem? writingSystem,
    bool? hasThemeOverride,
  }) {
    return ReaderSettings(
      themeMode: themeMode ?? this.themeMode,
      fontSize: fontSize ?? this.fontSize,
      lineSpacing: lineSpacing ?? this.lineSpacing,
      margin: margin ?? this.margin,
      pageMarginsEnabled: pageMarginsEnabled ?? this.pageMarginsEnabled,
      textAlign: textAlign ?? this.textAlign,
      originalAlignment: originalAlignment ?? this.originalAlignment,
      pageLayout: pageLayout ?? this.pageLayout,
      font: font ?? this.font,
      customFontFamily: clearCustomFontFamily
          ? null
          : (customFontFamily ?? this.customFontFamily),
      bold: bold ?? this.bold,
      fontWeight: fontWeight ?? this.fontWeight,
      paragraphSpacing: paragraphSpacing ?? this.paragraphSpacing,
      paragraphIndent: paragraphIndent ?? this.paragraphIndent,
      hyphenation: hyphenation ?? this.hyphenation,
      twoPageLandscape: twoPageLandscape ?? this.twoPageLandscape,
      flipAnimation: flipAnimation ?? this.flipAnimation,
      volumeButtonsFlip: volumeButtonsFlip ?? this.volumeButtonsFlip,
      horizontalIndicator: horizontalIndicator ?? this.horizontalIndicator,
      horizontalTouchScheme:
          horizontalTouchScheme ?? this.horizontalTouchScheme,
      verticalIndicator: verticalIndicator ?? this.verticalIndicator,
      verticalTouchScheme: verticalTouchScheme ?? this.verticalTouchScheme,
      fullScreenMode: fullScreenMode ?? this.fullScreenMode,
      keepScreenOn: keepScreenOn ?? this.keepScreenOn,
      writingSystem: writingSystem ?? this.writingSystem,
      hasThemeOverride: hasThemeOverride ?? this.hasThemeOverride,
    );
  }

  Map<String, dynamic> toJson() => {
        'themeMode': themeMode.name,
        'fontSize': fontSize,
        'lineSpacing': lineSpacing,
        'margin': margin.name,
        'pageMarginsEnabled': pageMarginsEnabled,
        'textAlign': textAlign.name,
        'originalAlignment': originalAlignment,
        'pageLayout': pageLayout.name,
        'font': font.name,
        if (customFontFamily != null) 'customFontFamily': customFontFamily,
        'bold': bold,
        'fontWeight': fontWeight,
        'paragraphSpacing': paragraphSpacing,
        'paragraphIndent': paragraphIndent,
        'hyphenation': hyphenation,
        'twoPageLandscape': twoPageLandscape,
        'flipAnimation': flipAnimation,
        'volumeButtonsFlip': volumeButtonsFlip,
        'horizontalIndicator': horizontalIndicator.name,
        'horizontalTouchScheme': horizontalTouchScheme.name,
        'verticalIndicator': verticalIndicator.name,
        'verticalTouchScheme': verticalTouchScheme.name,
        'fullScreenMode': fullScreenMode,
        'keepScreenOn': keepScreenOn,
        'writingSystem': writingSystem.name,
      };

  factory ReaderSettings.fromJson(Map<String, dynamic> json) {
    final boldFlag = json['bold'] as bool? ?? false;
    final parsedWeight =
        (json['fontWeight'] as num?)?.toInt() ?? (boldFlag ? 700 : 400);
    return ReaderSettings(
      themeMode: ReaderThemeMode.values.firstWhere(
        (e) => e.name == json['themeMode'],
        orElse: () => ReaderThemeMode.twilight,
      ),
      fontSize:
          ((json['fontSize'] as num?)?.toDouble() ?? 18.0).clamp(10.0, 36.0),
      lineSpacing:
          ((json['lineSpacing'] as num?)?.toDouble() ?? 1.6).clamp(1.0, 2.5),
      margin: ReaderMargin.values.firstWhere(
        (e) => e.name == json['margin'],
        orElse: () => ReaderMargin.medium,
      ),
      pageMarginsEnabled: json['pageMarginsEnabled'] as bool? ?? true,
      textAlign: TextAlign.values.firstWhere(
        (e) => e.name == json['textAlign'],
        orElse: () => TextAlign.left,
      ),
      originalAlignment: json['originalAlignment'] as bool? ?? false,
      pageLayout: Axis.values.firstWhere(
        (e) => e.name == json['pageLayout'],
        orElse: () => Axis.vertical,
      ),
      font: ReaderFont.values.firstWhere(
        (e) => e.name == json['font'],
        orElse: () => ReaderFont.original,
      ),
      customFontFamily: json['customFontFamily']?.toString(),
      bold: boldFlag,
      fontWeight: parsedWeight.clamp(300, 800),
      paragraphSpacing:
          ((json['paragraphSpacing'] as num?)?.toDouble() ?? 0).clamp(0, 32),
      paragraphIndent:
          ((json['paragraphIndent'] as num?)?.toDouble() ?? 0).clamp(0, 32),
      hyphenation: json['hyphenation'] as bool? ?? false,
      twoPageLandscape: json['twoPageLandscape'] as bool? ?? false,
      flipAnimation: json['flipAnimation'] as bool? ?? true,
      volumeButtonsFlip: json['volumeButtonsFlip'] as bool? ?? false,
      horizontalIndicator: ReaderPageIndicator.values.firstWhere(
        (e) => e.name == json['horizontalIndicator'],
        orElse: () => ReaderPageIndicator.pageNumber,
      ),
      horizontalTouchScheme: ReaderTouchFlipScheme.values.firstWhere(
        (e) => e.name == json['horizontalTouchScheme'],
        orElse: () => ReaderTouchFlipScheme.disabled,
      ),
      verticalIndicator: ReaderPageIndicator.values.firstWhere(
        (e) => e.name == json['verticalIndicator'],
        orElse: () => ReaderPageIndicator.percentage,
      ),
      verticalTouchScheme: ReaderTouchFlipScheme.values.firstWhere(
        (e) => e.name == json['verticalTouchScheme'],
        orElse: () => ReaderTouchFlipScheme.disabled,
      ),
      fullScreenMode: json['fullScreenMode'] as bool? ?? false,
      keepScreenOn: json['keepScreenOn'] as bool? ?? false,
      writingSystem: ReaderWritingSystem.values.firstWhere(
        (e) => e.name == json['writingSystem'],
        orElse: () => ReaderWritingSystem.auto,
      ),
    );
  }
}
