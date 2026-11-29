import 'package:flutter/material.dart';

enum ReaderThemeMode {
  light,
  sepia,
  dark,
  twilight,
  console;

  String get label => switch (this) {
        light => 'Day',
        sepia => 'Sepia',
        dark => 'Night',
        twilight => 'Twilight',
        console => 'Console',
      };

  Color get backgroundColor => switch (this) {
        light => const Color(0xFFF4F0FB),
        sepia => const Color(0xFFF2E4C6),
        dark => const Color(0xFF17151D),
        twilight => const Color(0xFFDDD4ED),
        console => const Color(0xFF102018),
      };

  Color get textColor => switch (this) {
        light => const Color(0xFF2E1A48),
        sepia => const Color(0xFF46301D),
        dark => const Color(0xFFE8E0F0),
        twilight => const Color(0xFF302448),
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
  original('Book default', null),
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

class ReaderSettings {
  final ReaderThemeMode themeMode;
  final double fontSize;
  final double lineSpacing;
  final ReaderMargin margin;
  final TextAlign textAlign;
  final Axis pageLayout;
  final ReaderFont font;
  final String? customFontFamily;
  final bool bold;
  final double paragraphSpacing;
  final double paragraphIndent;
  final bool hyphenation;
  final ReaderWritingSystem writingSystem;

  const ReaderSettings({
    this.themeMode = ReaderThemeMode.light,
    this.fontSize = 18.0,
    this.lineSpacing = 1.6,
    this.margin = ReaderMargin.medium,
    this.textAlign = TextAlign.left,
    this.pageLayout = Axis.vertical,
    this.font = ReaderFont.original,
    this.customFontFamily,
    this.bold = false,
    this.paragraphSpacing = 0,
    this.paragraphIndent = 0,
    this.hyphenation = false,
    this.writingSystem = ReaderWritingSystem.auto,
  });

  String? get effectiveCssFontFamily =>
      (customFontFamily != null && customFontFamily!.trim().isNotEmpty)
          ? "'${customFontFamily!.replaceAll("'", "")}', ${font.css ?? 'sans-serif'}"
          : font.css;

  ReaderSettings copyWith({
    ReaderThemeMode? themeMode,
    double? fontSize,
    double? lineSpacing,
    ReaderMargin? margin,
    TextAlign? textAlign,
    Axis? pageLayout,
    ReaderFont? font,
    String? customFontFamily,
    bool clearCustomFontFamily = false,
    bool? bold,
    double? paragraphSpacing,
    double? paragraphIndent,
    bool? hyphenation,
    ReaderWritingSystem? writingSystem,
  }) {
    return ReaderSettings(
      themeMode: themeMode ?? this.themeMode,
      fontSize: fontSize ?? this.fontSize,
      lineSpacing: lineSpacing ?? this.lineSpacing,
      margin: margin ?? this.margin,
      textAlign: textAlign ?? this.textAlign,
      pageLayout: pageLayout ?? this.pageLayout,
      font: font ?? this.font,
      customFontFamily: clearCustomFontFamily
          ? null
          : (customFontFamily ?? this.customFontFamily),
      bold: bold ?? this.bold,
      paragraphSpacing: paragraphSpacing ?? this.paragraphSpacing,
      paragraphIndent: paragraphIndent ?? this.paragraphIndent,
      hyphenation: hyphenation ?? this.hyphenation,
      writingSystem: writingSystem ?? this.writingSystem,
    );
  }

  Map<String, dynamic> toJson() => {
        'themeMode': themeMode.name,
        'fontSize': fontSize,
        'lineSpacing': lineSpacing,
        'margin': margin.name,
        'textAlign': textAlign.name,
        'pageLayout': pageLayout.name,
        'font': font.name,
        if (customFontFamily != null) 'customFontFamily': customFontFamily,
        'bold': bold,
        'paragraphSpacing': paragraphSpacing,
        'paragraphIndent': paragraphIndent,
        'hyphenation': hyphenation,
        'writingSystem': writingSystem.name,
      };

  factory ReaderSettings.fromJson(Map<String, dynamic> json) {
    return ReaderSettings(
      themeMode: ReaderThemeMode.values.firstWhere(
        (e) => e.name == json['themeMode'],
        orElse: () => ReaderThemeMode.light,
      ),
      fontSize: ((json['fontSize'] as num?)?.toDouble() ?? 18.0).clamp(12.0, 32.0),
      lineSpacing:
          ((json['lineSpacing'] as num?)?.toDouble() ?? 1.6).clamp(1.0, 2.5),
      margin: ReaderMargin.values.firstWhere(
        (e) => e.name == json['margin'],
        orElse: () => ReaderMargin.medium,
      ),
      textAlign: TextAlign.values.firstWhere(
        (e) => e.name == json['textAlign'],
        orElse: () => TextAlign.left,
      ),
      pageLayout: Axis.values.firstWhere(
        (e) => e.name == json['pageLayout'],
        orElse: () => Axis.vertical,
      ),
      font: ReaderFont.values.firstWhere(
        (e) => e.name == json['font'],
        orElse: () => ReaderFont.original,
      ),
      customFontFamily: json['customFontFamily']?.toString(),
      bold: json['bold'] as bool? ?? false,
      paragraphSpacing:
          ((json['paragraphSpacing'] as num?)?.toDouble() ?? 0).clamp(0, 32),
      paragraphIndent:
          ((json['paragraphIndent'] as num?)?.toDouble() ?? 0).clamp(0, 32),
      hyphenation: json['hyphenation'] as bool? ?? false,
      writingSystem: ReaderWritingSystem.values.firstWhere(
        (e) => e.name == json['writingSystem'],
        orElse: () => ReaderWritingSystem.auto,
      ),
    );
  }
}
