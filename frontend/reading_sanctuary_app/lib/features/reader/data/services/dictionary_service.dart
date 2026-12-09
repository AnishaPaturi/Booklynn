import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';
import 'package:reading_sanctuary_app/core/account_preferences.dart';

class DictionaryLaunchResult {
  final bool launched;
  final String? appName;

  const DictionaryLaunchResult({required this.launched, this.appName});
}

class WordDefinitionResult {
  final String word;
  final String? phonetic;
  final String? partOfSpeech;
  final List<String> definitions;
  final String? example;

  const WordDefinitionResult({
    required this.word,
    this.phonetic,
    this.partOfSpeech,
    required this.definitions,
    this.example,
  });
}

class VocabularyEntry {
  final String word;
  final String? definition;
  final String? bookTitle;
  final DateTime savedAt;

  const VocabularyEntry({
    required this.word,
    this.definition,
    this.bookTitle,
    required this.savedAt,
  });

  Map<String, dynamic> toJson() => {
        'word': word,
        if (definition != null) 'definition': definition,
        if (bookTitle != null) 'bookTitle': bookTitle,
        'savedAt': savedAt.toIso8601String(),
      };

  factory VocabularyEntry.fromJson(Map<String, dynamic> json) =>
      VocabularyEntry(
        word: json['word']?.toString() ?? '',
        definition: json['definition']?.toString(),
        bookTitle: json['bookTitle']?.toString(),
        savedAt: DateTime.tryParse(json['savedAt']?.toString() ?? '') ??
            DateTime.now(),
      );
}

class DictionaryService {
  static const MethodChannel _safChannel =
      MethodChannel('reading_sanctuary/saf');
  static const String _vocabKey = 'sanctuary_saved_vocabulary_v1';

  final http.Client _httpClient;

  DictionaryService({http.Client? httpClient})
      : _httpClient = httpClient ?? http.Client();

  String normalizeWord(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    final firstToken = trimmed.split(RegExp(r'\s+')).first;
    return firstToken.replaceAll(
        RegExp(r'^[^\p{L}\p{N}]+|[^\p{L}\p{N}]+$', unicode: true), '');
  }

  Future<DictionaryLaunchResult> lookupInInstalledApp(String text) async {
    final query = text.trim();
    if (query.isEmpty || kIsWeb || !(Platform.isAndroid || Platform.isIOS)) {
      return const DictionaryLaunchResult(launched: false);
    }
    try {
      final raw =
          await _safChannel.invokeMethod('lookupDictionary', {'text': query});
      if (raw is Map) {
        return DictionaryLaunchResult(
          launched: raw['launched'] == true,
          appName: raw['app']?.toString(),
        );
      }
    } catch (_) {}
    return const DictionaryLaunchResult(launched: false);
  }

  Future<DictionaryLaunchResult> translateInInstalledApp(String text) async {
    final query = text.trim();
    if (query.isEmpty) {
      return const DictionaryLaunchResult(launched: false);
    }
    if (kIsWeb || (!kIsWeb && Platform.isIOS)) {
      final uri = Uri.https(
        'translate.google.com',
        '/',
        {'sl': 'auto', 'text': query},
      );
      try {
        final launched = await launchUrl(
          uri,
          mode: LaunchMode.externalApplication,
          webOnlyWindowName: '_blank',
        );
        return DictionaryLaunchResult(
          launched: launched,
          appName: 'Google Translate',
        );
      } catch (_) {
        return const DictionaryLaunchResult(launched: false);
      }
    }
    if (!Platform.isAndroid) {
      return const DictionaryLaunchResult(launched: false);
    }
    try {
      final raw =
          await _safChannel.invokeMethod('translateText', {'text': query});
      if (raw is Map) {
        return DictionaryLaunchResult(
          launched: raw['launched'] == true,
          appName: raw['app']?.toString(),
        );
      }
    } catch (_) {}
    return const DictionaryLaunchResult(launched: false);
  }

  Future<WordDefinitionResult?> fetchDefinition(String rawWord) async {
    final word = normalizeWord(rawWord).toLowerCase();
    if (word.isEmpty) return null;
    try {
      final uri = Uri.parse(
        'https://api.dictionaryapi.dev/api/v2/entries/en/${Uri.encodeComponent(word)}',
      );
      final response =
          await _httpClient.get(uri).timeout(const Duration(seconds: 5));
      if (response.statusCode != 200) return null;

      final decoded = jsonDecode(
        utf8.decode(response.bodyBytes, allowMalformed: true),
      );
      if (decoded is! List || decoded.isEmpty) return null;
      final first = decoded.first;
      if (first is! Map) return null;

      final phonetic = first['phonetic']?.toString();
      String? partOfSpeech;
      String? example;
      final definitions = <String>[];

      final meanings = first['meanings'];
      if (meanings is List) {
        for (final m in meanings) {
          if (m is! Map) continue;
          partOfSpeech ??= m['partOfSpeech']?.toString();
          final defs = m['definitions'];
          if (defs is List) {
            for (final d in defs) {
              if (d is! Map) continue;
              final defText = d['definition']?.toString();
              if (defText != null && defText.isNotEmpty) {
                definitions.add(defText);
              }
              example ??= d['example']?.toString();
              if (definitions.length >= 4) break;
            }
          }
          if (definitions.length >= 4) break;
        }
      }

      if (definitions.isEmpty) return null;
      return WordDefinitionResult(
        word: first['word']?.toString() ?? word,
        phonetic: phonetic,
        partOfSpeech: partOfSpeech,
        definitions: definitions,
        example: example,
      );
    } catch (_) {
      return null;
    }
  }

  Future<List<VocabularyEntry>> getSavedVocabulary() async {
    try {
      final prefs = await AccountPreferences.getInstance();
      final raw = prefs.getString(_vocabKey);
      if (raw == null || raw.isEmpty) return const [];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map>()
          .map((m) => VocabularyEntry.fromJson(Map<String, dynamic>.from(m)))
          .where((e) => e.word.isNotEmpty)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> saveWord({
    required String word,
    String? definition,
    String? bookTitle,
  }) async {
    final cleaned = normalizeWord(word);
    if (cleaned.isEmpty) return;
    final list = List<VocabularyEntry>.from(await getSavedVocabulary());
    list.removeWhere((e) => e.word.toLowerCase() == cleaned.toLowerCase());
    list.insert(
      0,
      VocabularyEntry(
        word: cleaned,
        definition: definition,
        bookTitle: bookTitle,
        savedAt: DateTime.now(),
      ),
    );
    try {
      final prefs = await AccountPreferences.getInstance();
      await prefs.setString(
        _vocabKey,
        jsonEncode(list.map((e) => e.toJson()).toList()),
      );
    } catch (_) {}
  }

  Future<void> removeWord(String word) async {
    final list = List<VocabularyEntry>.from(await getSavedVocabulary());
    list.removeWhere((e) => e.word.toLowerCase() == word.toLowerCase());
    try {
      final prefs = await AccountPreferences.getInstance();
      await prefs.setString(
        _vocabKey,
        jsonEncode(list.map((e) => e.toJson()).toList()),
      );
    } catch (_) {}
  }
}
