import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../data/models/reader_settings.dart';

final readerSettingsProvider =
    StateNotifierProvider<ReaderSettingsNotifier, ReaderSettings>((ref) {
  return ReaderSettingsNotifier();
});

final bookReaderSettingsProvider = StateNotifierProvider.autoDispose
    .family<ReaderSettingsNotifier, ReaderSettings, String>((ref, bookId) {
  return ReaderSettingsNotifier(bookId: bookId);
});

class ReaderSettingsNotifier extends StateNotifier<ReaderSettings> {
  static const String _storageKey = 'sanctuary_reader_settings_v1';

  final String? bookId;
  String get _key =>
      bookId == null ? _storageKey : '${_storageKey}_book:$bookId';

  ReaderSettingsNotifier({this.bookId}) : super(const ReaderSettings()) {
    _load();
  }

  Future<void> _load() async {
    final initial = state;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key) ?? prefs.getString(_storageKey);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          if (!mounted || !identical(state, initial)) return;
          state = ReaderSettings.fromJson(Map<String, dynamic>.from(decoded));
        }
      }
    } catch (_) {}
  }

  Future<void> _save() async {
    final snapshot = jsonEncode(state.toJson());
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key, snapshot);
    } catch (_) {}
  }

  void applyReadingPreset({required bool largeContrast}) {
    state = state.copyWith(
      themeMode: largeContrast ? ReaderThemeMode.dark : ReaderThemeMode.sepia,
      fontSize: largeContrast ? 30 : 21,
      lineSpacing: largeContrast ? 1.8 : 2.0,
      font: ReaderFont.sansSerif,
      clearCustomFontFamily: true,
      margin: ReaderMargin.medium,
      textAlign: TextAlign.start,
      bold: false,
      hyphenation: false,
      paragraphSpacing: 12,
      paragraphIndent: 0,
    );
    _save();
  }

  void updateTheme(ReaderThemeMode themeMode) {
    state = state.copyWith(themeMode: themeMode);
    _save();
  }

  void updateFontSize(double size) {
    state = state.copyWith(fontSize: size.clamp(12.0, 32.0));
    _save();
  }

  void updateLineSpacing(double spacing) {
    state = state.copyWith(lineSpacing: spacing.clamp(1.0, 2.5));
    _save();
  }

  void updateMargin(ReaderMargin margin) {
    state = state.copyWith(margin: margin);
    _save();
  }

  void updatePageMarginsEnabled(bool enabled) {
    state = state.copyWith(pageMarginsEnabled: enabled);
    _save();
  }

  void updateTextAlign(TextAlign align) {
    state = state.copyWith(textAlign: align, originalAlignment: false);
    _save();
  }

  void updateTextAlignment(ReaderTextAlignment alignment) {
    switch (alignment) {
      case ReaderTextAlignment.original:
        state = state.copyWith(originalAlignment: true);
      case ReaderTextAlignment.justify:
        state = state.copyWith(
            textAlign: TextAlign.justify, originalAlignment: false);
      case ReaderTextAlignment.left:
        state =
            state.copyWith(textAlign: TextAlign.left, originalAlignment: false);
      case ReaderTextAlignment.center:
        state = state.copyWith(
            textAlign: TextAlign.center, originalAlignment: false);
      case ReaderTextAlignment.right:
        state = state.copyWith(
            textAlign: TextAlign.right, originalAlignment: false);
    }
    _save();
  }

  void updateFont(ReaderFont font) {
    state = state.copyWith(font: font, clearCustomFontFamily: true);
    _save();
  }

  void updateCustomFontFamily(String? fontFamily) {
    if (fontFamily == null || fontFamily.trim().isEmpty) {
      state = state.copyWith(clearCustomFontFamily: true);
    } else {
      state = state.copyWith(customFontFamily: fontFamily.trim());
    }
    _save();
  }

  void updateBold(bool bold) {
    state = state.copyWith(bold: bold, fontWeight: bold ? 700 : 400);
    _save();
  }

  void updateFontWeight(int weight) {
    final clamped = weight.clamp(300, 800);
    state = state.copyWith(fontWeight: clamped, bold: clamped >= 600);
    _save();
  }

  void updateParagraphSpacing(double value) {
    state = state.copyWith(paragraphSpacing: value.clamp(0, 32));
    _save();
  }

  void updateParagraphIndent(double value) {
    state = state.copyWith(paragraphIndent: value.clamp(0, 32));
    _save();
  }

  void updateHyphenation(bool value) {
    state = state.copyWith(hyphenation: value);
    _save();
  }

  void updateTwoPageLandscape(bool value) {
    state = state.copyWith(twoPageLandscape: value);
    _save();
  }

  void updateFlipAnimation(bool value) {
    state = state.copyWith(flipAnimation: value);
    _save();
  }

  void updateVolumeButtonsFlip(bool value) {
    state = state.copyWith(volumeButtonsFlip: value);
    _save();
  }

  void updateHorizontalIndicator(ReaderPageIndicator indicator) {
    state = state.copyWith(horizontalIndicator: indicator);
    _save();
  }

  void updateHorizontalTouchScheme(ReaderTouchFlipScheme scheme) {
    state = state.copyWith(horizontalTouchScheme: scheme);
    _save();
  }

  void updateVerticalIndicator(ReaderPageIndicator indicator) {
    state = state.copyWith(verticalIndicator: indicator);
    _save();
  }

  void updateVerticalTouchScheme(ReaderTouchFlipScheme scheme) {
    state = state.copyWith(verticalTouchScheme: scheme);
    _save();
  }

  void updateFullScreenMode(bool value) {
    state = state.copyWith(fullScreenMode: value);
    _save();
  }

  void updateKeepScreenOn(bool value) {
    state = state.copyWith(keepScreenOn: value);
    _save();
  }

  void updatePageLayout(Axis layout) {
    state = state.copyWith(pageLayout: layout);
    _save();
  }

  void updateWritingSystem(ReaderWritingSystem writingSystem) {
    state = state.copyWith(writingSystem: writingSystem);
    _save();
  }
}
