import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/account_preferences.dart';

class JournalEntry {
  final String id;
  final String title;
  final String bookTitle;
  final String? bookId;
  final String content;
  final DateTime date;
  final DateTime? updatedAt;
  final double rating;
  final String mood;
  final List<String> tags;
  final String? notebookMaterial;

  const JournalEntry({
    required this.id,
    required this.title,
    required this.bookTitle,
    this.bookId,
    required this.content,
    required this.date,
    this.updatedAt,
    required this.rating,
    required this.mood,
    this.tags = const [],
    this.notebookMaterial,
  });

  JournalEntry copyWith({
    String? id,
    String? title,
    String? bookTitle,
    String? bookId,
    String? content,
    DateTime? date,
    DateTime? updatedAt,
    double? rating,
    String? mood,
    List<String>? tags,
    String? notebookMaterial,
  }) {
    return JournalEntry(
      id: id ?? this.id,
      title: title ?? this.title,
      bookTitle: bookTitle ?? this.bookTitle,
      bookId: bookId ?? this.bookId,
      content: content ?? this.content,
      date: date ?? this.date,
      updatedAt: updatedAt ?? this.updatedAt,
      rating: rating ?? this.rating,
      mood: mood ?? this.mood,
      tags: tags ?? this.tags,
      notebookMaterial: notebookMaterial ?? this.notebookMaterial,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'bookTitle': bookTitle,
        if (bookId != null) 'bookId': bookId,
        'content': content,
        'date': date.toIso8601String(),
        if (updatedAt != null) 'updatedAt': updatedAt!.toIso8601String(),
        'rating': rating,
        'mood': mood,
        if (tags.isNotEmpty) 'tags': tags,
        if (notebookMaterial != null) 'notebookMaterial': notebookMaterial,
      };

  factory JournalEntry.fromJson(Map<String, dynamic> json) {
    final rawTags = json['tags'];
    return JournalEntry(
      id: json['id']?.toString() ?? '',
      title: json['title']?.toString() ?? 'Journal Entry',
      bookTitle: json['bookTitle']?.toString() ?? 'General',
      bookId: json['bookId']?.toString(),
      content: json['content']?.toString() ?? '',
      date: DateTime.tryParse(json['date']?.toString() ?? '') ?? DateTime.now(),
      updatedAt: json['updatedAt'] != null
          ? DateTime.tryParse(json['updatedAt'].toString())
          : null,
      rating: (json['rating'] as num?)?.toDouble() ?? 5.0,
      mood: json['mood']?.toString() ?? 'Inspiring',
      tags: rawTags is List ? rawTags.map((e) => e.toString()).toList() : const [],
      notebookMaterial: json['notebookMaterial']?.toString(),
    );
  }
}

class JournalDraft {
  const JournalDraft({
    required this.title,
    required this.bookTitle,
    this.bookId,
    required this.content,
    required this.mood,
    this.rating = 5.0,
    this.tags = const [],
  });

  final String title;
  final String bookTitle;
  final String? bookId;
  final String content;
  final String mood;
  final double rating;
  final List<String> tags;

  bool get isMeaningful => title.trim().isNotEmpty || content.trim().isNotEmpty;

  Map<String, dynamic> toJson() => {
        'title': title,
        'bookTitle': bookTitle,
        if (bookId != null) 'bookId': bookId,
        'content': content,
        'mood': mood,
        'rating': rating,
        if (tags.isNotEmpty) 'tags': tags,
      };

  factory JournalDraft.fromJson(Map<String, dynamic> json) => JournalDraft(
        title: json['title']?.toString() ?? '',
        bookTitle: json['bookTitle']?.toString() ?? 'My Reading',
        bookId: json['bookId']?.toString(),
        content: json['content']?.toString() ?? '',
        mood: json['mood']?.toString() ?? 'Inspiring',
        rating: (json['rating'] as num?)?.toDouble() ?? 5.0,
        tags: (json['tags'] is List)
            ? (json['tags'] as List).map((e) => e.toString()).toList()
            : const [],
      );
}

class JournalNotifier extends StateNotifier<List<JournalEntry>> {
  static const String _storageKey = 'sanctuary_journal_entries';
  static const String _draftKey = 'sanctuary_journal_temp_draft_v1';

  JournalNotifier() : super([]) {
    _load();
  }

  Future<void> _load() async {
    try {
      final prefs = await AccountPreferences.getInstance();
      final data = prefs.getString(_storageKey);
      if (data != null && data.isNotEmpty) {
        final decoded = jsonDecode(data);
        if (decoded is List) {
          final list = decoded
              .map((item) =>
                  JournalEntry.fromJson(Map<String, dynamic>.from(item as Map)))
              .where((item) => item.id != '1' && item.id != '2')
              .toList();
          if (mounted) state = list;
          await _save();
          return;
        }
      }
    } catch (_) {}

    if (mounted) state = const [];
  }

  Future<void> _save() async {
    final prefs = await AccountPreferences.getInstance();
    final jsonList = state.map((e) => e.toJson()).toList();
    await prefs.setString(_storageKey, jsonEncode(jsonList));
  }

  Future<void> addEntry({
    required String title,
    required String bookTitle,
    String? bookId,
    required String content,
    required double rating,
    required String mood,
    List<String> tags = const [],
    String? notebookMaterial,
  }) async {
    final now = DateTime.now();
    final newEntry = JournalEntry(
      id: now.microsecondsSinceEpoch.toString(),
      title: title.trim(),
      bookTitle: bookTitle.trim(),
      bookId: bookId,
      content: content.trim(),
      date: now,
      updatedAt: now,
      rating: rating,
      mood: mood,
      tags: tags,
      notebookMaterial: notebookMaterial,
    );
    state = [newEntry, ...state];
    await _save();
    await clearDraft();
  }

  Future<void> updateEntry(
    String id, {
    required String title,
    required String bookTitle,
    String? bookId,
    required String content,
    required double rating,
    required String mood,
    List<String> tags = const [],
  }) async {
    final idx = state.indexWhere((e) => e.id == id);
    if (idx < 0) return;
    final next = state[idx].copyWith(
      title: title.trim(),
      bookTitle: bookTitle.trim(),
      bookId: bookId,
      content: content.trim(),
      updatedAt: DateTime.now(),
      rating: rating,
      mood: mood,
      tags: tags,
    );
    final updated = List<JournalEntry>.from(state);
    updated[idx] = next;
    state = updated;
    await _save();
  }

  Future<void> deleteEntry(String id) async {
    state = state.where((e) => e.id != id).toList();
    await _save();
  }

  Future<void> saveDraft(JournalDraft draft) async {
    try {
      final prefs = await AccountPreferences.getInstance();
      if (!draft.isMeaningful) {
        await prefs.remove(_draftKey);
        return;
      }
      await prefs.setString(_draftKey, jsonEncode(draft.toJson()));
    } catch (_) {}
  }

  Future<JournalDraft?> loadDraft() async {
    try {
      final prefs = await AccountPreferences.getInstance();
      final raw = prefs.getString(_draftKey);
      if (raw != null && raw.trim().isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          final draft =
              JournalDraft.fromJson(Map<String, dynamic>.from(decoded));
          if (draft.isMeaningful) return draft;
        }
      }
    } catch (_) {}
    return null;
  }

  Future<void> clearDraft() async {
    try {
      final prefs = await AccountPreferences.getInstance();
      await prefs.remove(_draftKey);
    } catch (_) {}
  }
}

final journalProvider =
    StateNotifierProvider<JournalNotifier, List<JournalEntry>>((ref) {
  return JournalNotifier();
});
