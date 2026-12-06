import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

class CustomFontEntry {
  final String family;
  final String fileName;
  final String base64Data;

  const CustomFontEntry({
    required this.family,
    required this.fileName,
    required this.base64Data,
  });

  Map<String, dynamic> toJson() => {
        'family': family,
        'fileName': fileName,
        'base64Data': base64Data,
      };

  factory CustomFontEntry.fromJson(Map<String, dynamic> json) {
    return CustomFontEntry(
      family: json['family']?.toString() ?? 'CustomFont',
      fileName: json['fileName']?.toString() ?? 'font.ttf',
      base64Data: json['base64Data']?.toString() ?? '',
    );
  }
}

class SystemFontService {
  static const MethodChannel _safChannel =
      MethodChannel('reading_sanctuary/saf');
  static const String _customFontsPrefsKey = 'sanctuary_my_fonts_v1';
  static final Set<String> _loadedFamilies = {};

  static const List<String> curatedDownloadableFonts = [
    'Alice',
    'Comfortaa',
    'Merriweather',
    'Noto Serif',
    'Roboto',
    'Roboto Slab',
  ];

  static const List<String> microsoftWordFonts = [
    'Calibri',
    'Cambria',
    'Georgia',
    'Times New Roman',
    'Garamond',
    'Arial',
    'Verdana',
    'Trebuchet MS',
    'Tahoma',
    'Consolas',
    'Courier New',
    'Palatino Linotype',
    'Book Antiqua',
    'Segoe UI',
  ];

  static const List<String> _fallbackSystemFonts = [
    'sans-serif',
    'serif',
    'monospace',
    'Alice',
    'Comfortaa',
    'Merriweather',
    'Roboto',
    'Roboto Slab',
    'Noto Sans',
    'Noto Serif',
    'Noto Naskh Arabic',
    'Noto Sans Devanagari',
    'Noto Sans CJK SC',
    ...microsoftWordFonts,
  ];

  Future<List<String>> getAvailableSystemFonts() async {
    final merged = <String>{
      ...curatedDownloadableFonts,
      ...microsoftWordFonts,
    };
    final custom = await getCustomFonts();
    for (final entry in custom) {
      merged.add(entry.family);
    }

    if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
      try {
        final raw = await _safChannel.invokeMethod('getSystemFonts');
        if (raw is List) {
          for (final item in raw) {
            final clean = item.toString().trim();
            if (clean.isNotEmpty) merged.add(clean);
          }
        }
      } catch (_) {}
    } else {
      merged.addAll(_fallbackSystemFonts);
    }

    final list = merged.toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return list;
  }

  /// Resolves a Google Font TextStyle safely (falling back to regular TextStyle in offline tests).
  static TextStyle? resolveFontStyle(
    String? family, {
    double? fontSize,
    FontWeight? fontWeight,
    Color? color,
    double? height,
  }) {
    if (family == null || family.trim().isEmpty) return null;
    final clean = family.trim();
    const googleMap = {
      'Alice',
      'Comfortaa',
      'Merriweather',
      'Noto Serif',
      'Roboto',
      'Roboto Slab',
    };
    if (googleMap.contains(clean)) {
      try {
        return GoogleFonts.getFont(
          clean,
          fontSize: fontSize,
          fontWeight: fontWeight,
          color: color,
          height: height,
        );
      } catch (_) {}
    }
    return TextStyle(
      fontFamily: clean,
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      height: height,
    );
  }

  Future<List<CustomFontEntry>> getCustomFonts() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_customFontsPrefsKey);
      if (raw == null || raw.isEmpty) return const [];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map>()
          .map((e) => CustomFontEntry.fromJson(Map<String, dynamic>.from(e)))
          .where((e) => e.family.isNotEmpty && e.base64Data.isNotEmpty)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> loadRegisteredCustomFonts() async {
    final entries = await getCustomFonts();
    for (final entry in entries) {
      await _registerInFlutter(entry);
    }
  }

  Future<void> _registerInFlutter(CustomFontEntry entry) async {
    if (_loadedFamilies.contains(entry.family)) return;
    try {
      final bytes = base64Decode(entry.base64Data);
      final loader = FontLoader(entry.family);
      loader.addFont(Future.value(ByteData.sublistView(bytes)));
      await loader.load();
      _loadedFamilies.add(entry.family);
    } catch (_) {}
  }

  Future<CustomFontEntry?> importCustomFont({String? customFamilyName}) async {
    final picked = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['ttf', 'otf'],
      withData: true,
    );
    if (picked == null || picked.files.isEmpty) return null;
    final file = picked.files.single;
    final bytes = file.bytes ??
        (file.path != null && !kIsWeb
            ? await File(file.path!).readAsBytes()
            : null);
    if (bytes == null || bytes.isEmpty) return null;

    final baseName = file.name.replaceAll(RegExp(r'\.(ttf|otf)$', caseSensitive: false), '');
    final family = (customFamilyName != null && customFamilyName.trim().isNotEmpty)
        ? customFamilyName.trim()
        : baseName.trim().isEmpty
            ? 'CustomFont'
            : baseName.trim();

    final entry = CustomFontEntry(
      family: family,
      fileName: file.name,
      base64Data: base64Encode(bytes),
    );
    await addCustomFontEntry(entry);
    return entry;
  }

  Future<void> addCustomFontEntry(CustomFontEntry entry) async {
    final existing = await getCustomFonts();
    final updated = [
      for (final item in existing)
        if (item.family != entry.family) item,
      entry,
    ];
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _customFontsPrefsKey,
      jsonEncode(updated.map((e) => e.toJson()).toList()),
    );
    await _registerInFlutter(entry);
  }

  Future<void> removeCustomFont(String family) async {
    final existing = await getCustomFonts();
    final updated = existing.where((e) => e.family != family).toList();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _customFontsPrefsKey,
      jsonEncode(updated.map((e) => e.toJson()).toList()),
    );
    _loadedFamilies.remove(family);
  }

  /// Detects document language label from metadata or text sample.
  static String detectDocumentLanguage({
    String? metadataLanguage,
    String? sampleText,
  }) {
    final sample = sampleText ?? '';
    if (RegExp(r'[\u0900-\u097F]').hasMatch(sample)) return 'Hindi / Devanagari';
    if (RegExp(r'[\u0600-\u06FF]').hasMatch(sample)) return 'Arabic';
    if (RegExp(r'[\u4E00-\u9FFF]').hasMatch(sample)) return 'Chinese (CJK)';
    if (RegExp(r'[\u3040-\u30FF]').hasMatch(sample)) return 'Japanese';
    if (RegExp(r'[\uAC00-\uD7AF]').hasMatch(sample)) return 'Korean';
    if (RegExp(r'[\u0400-\u04FF]').hasMatch(sample)) return 'Cyrillic / Russian';

    final meta = (metadataLanguage ?? '').trim();
    if (meta.isNotEmpty && meta.toLowerCase() != 'fiction') {
      return meta;
    }
    return 'English (Latin)';
  }
}
