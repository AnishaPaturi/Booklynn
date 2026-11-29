import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class SystemFontService {
  static const MethodChannel _safChannel = MethodChannel('reading_sanctuary/saf');

  static const List<String> _fallbackSystemFonts = [
    'sans-serif',
    'serif',
    'monospace',
    'Roboto',
    'Noto Sans',
    'Noto Serif',
    'Noto Naskh Arabic',
    'Noto Sans Devanagari',
    'Noto Sans CJK SC',
    'Georgia',
    'Segoe UI',
    'Arial',
    'Times New Roman',
    'Consolas',
  ];

  Future<List<String>> getAvailableSystemFonts() async {
    if (!kIsWeb && Platform.isAndroid) {
      try {
        final raw = await _safChannel.invokeMethod('getSystemFonts');
        if (raw is List) {
          final parsed = raw
              .map((e) => e.toString().trim())
              .where((e) => e.isNotEmpty)
              .toSet()
              .toList()
            ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
          if (parsed.isNotEmpty) return parsed;
        }
      } catch (_) {}
    }
    return List<String>.from(_fallbackSystemFonts);
  }
}
