import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../data/models/reader_settings.dart';

final readerSettingsProvider =
    StateNotifierProvider<ReaderSettingsNotifier, ReaderSettings>((ref) {
  return ReaderSettingsNotifier();
});

class ReaderSettingsNotifier extends StateNotifier<ReaderSettings> {
  static const String _storageKey = 'sanctuary_reader_settings_v1';

  ReaderSettingsNotifier() : super(const ReaderSettings()) {
    _load();
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          if (!mounted) return;
          state = ReaderSettings.fromJson(Map<String, dynamic>.from(decoded));
        }
      }
    } catch (_) {}
  }

  Future<void> _save() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_storageKey, jsonEncode(state.toJson()));
    } catch (_) {}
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

  void updateTextAlign(TextAlign align) {
    state = state.copyWith(textAlign: align);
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
    state = state.copyWith(bold: bold);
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

  void updatePageLayout(Axis layout) {
    state = state.copyWith(pageLayout: layout);
    _save();
  }

  void updateWritingSystem(ReaderWritingSystem writingSystem) {
    state = state.copyWith(writingSystem: writingSystem);
    _save();
  }
}
