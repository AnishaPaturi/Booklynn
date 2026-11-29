import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

class LocaleController extends Notifier<Locale?> {
  static const String _storageKey = 'sanctuary_app_locale';

  @override
  Locale? build() {
    _loadSavedLocale();
    return null;
  }

  Future<void> _loadSavedLocale() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final code = prefs.getString(_storageKey);
      if (code != null && code.trim().isNotEmpty) {
        state = Locale(code.trim());
      }
    } catch (_) {}
  }

  Future<void> setLocale(Locale? locale) async {
    state = locale;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (locale == null) {
        await prefs.remove(_storageKey);
      } else {
        await prefs.setString(_storageKey, locale.languageCode);
      }
    } catch (_) {}
  }

  static const Map<String, String> languageDisplayNames = {
    'en': 'English',
    'ar': 'العربية (Arabic)',
    'bn': 'বাংলা (Bengali)',
    'de': 'Deutsch (German)',
    'es': 'Español (Spanish)',
    'fr': 'Français (French)',
    'gu': 'ગુજરાતી (Gujarati)',
    'hi': 'हिन्दी (Hindi)',
    'id': 'Bahasa Indonesia',
    'it': 'Italiano (Italian)',
    'ja': '日本語 (Japanese)',
    'kn': 'ಕನ್ನಡ (Kannada)',
    'ko': '한국어 (Korean)',
    'ml': 'മലയാളം (Malayalam)',
    'mr': 'मराठी (Marathi)',
    'nl': 'Nederlands (Dutch)',
    'pa': 'ਪੰਜਾਬੀ (Punjabi)',
    'pl': 'Polski (Polish)',
    'pt': 'Português (Portuguese)',
    'ru': 'Русский (Russian)',
    'ta': 'தமிழ் (Tamil)',
    'te': 'తెలుగు (Telugu)',
    'tr': 'Türkçe (Turkish)',
    'vi': 'Tiếng Việt (Vietnamese)',
    'zh': '中文 (Chinese)',
  };

  static String labelFor(Locale? locale) {
    if (locale == null) return 'System Default';
    return languageDisplayNames[locale.languageCode] ??
        locale.languageCode.toUpperCase();
  }
}

final localeProvider = NotifierProvider<LocaleController, Locale?>(
  LocaleController.new,
);
