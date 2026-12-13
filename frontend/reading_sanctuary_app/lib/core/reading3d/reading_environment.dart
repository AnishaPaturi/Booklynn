import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../account_preferences.dart';

/// Shared presets for Booklynn's hybrid 3D reading and narration environments.
enum ReadingEnvironmentPreset {
  cozyDesk('cozy_desk', 'Cozy Reading Desk', Color(0xFF4A3323), Color(0xFFFFC884)),
  naturalDaylight('natural_daylight', 'Natural Daylight', Color(0xFFE7DFD2), Color(0xFFFFF8EC)),
  darkAcademia('dark_academia', 'Dark Academia', Color(0xFF211618), Color(0xFFE3A857)),
  minimalStudio('minimal_studio', 'Minimal Studio', Color(0xFFEEEAF7), Color(0xFF7D67DA)),
  distractionFree('distraction_free', 'Distraction-Free', Color(0xFFF3EEFC), Color(0xFF6B599C));

  final String key;
  final String label;
  final Color deskColor;
  final Color accentColor;

  const ReadingEnvironmentPreset(
    this.key,
    this.label,
    this.deskColor,
    this.accentColor,
  );

  bool get renders3DEnvironment => this != ReadingEnvironmentPreset.distractionFree;

  static ReadingEnvironmentPreset fromKey(String? key) {
    for (final preset in ReadingEnvironmentPreset.values) {
      if (preset.key == key) return preset;
    }
    return ReadingEnvironmentPreset.cozyDesk;
  }
}

enum ReadingLightingMood {
  daylight('daylight', 'Daylight'),
  warmEvening('warm_evening', 'Warm Evening'),
  neutralStudio('neutral_studio', 'Neutral Studio'),
  lowLight('low_light', 'Low Light'),
  darkEnvironment('dark_env', 'Dark Room');

  final String key;
  final String label;
  const ReadingLightingMood(this.key, this.label);

  static ReadingLightingMood fromKey(String? key) {
    for (final mood in ReadingLightingMood.values) {
      if (mood.key == key) return mood;
    }
    return ReadingLightingMood.warmEvening;
  }
}

enum ReaderVisualMode {
  hybridImmersive('hybrid_immersive', 'Hybrid 3D'),
  distractionFree('distraction_free', 'Distraction-Free'),
  bookInspection('book_inspection', 'Inspect Book');

  final String key;
  final String label;
  const ReaderVisualMode(this.key, this.label);

  static ReaderVisualMode fromKey(String? key) {
    for (final mode in ReaderVisualMode.values) {
      if (mode.key == key) return mode;
    }
    return ReaderVisualMode.hybridImmersive;
  }
}

enum JournalNotebookMaterial {
  leather('leather', 'Classic Leather', Color(0xFF5A372B), Color(0xFFE5C47B)),
  cloth('cloth', 'Woven Cloth', Color(0xFF5B4B8A), Color(0xFFF3D58D)),
  hardcover('hardcover', 'Matte Hardcover', Color(0xFF282636), Color(0xFFD6CEEB)),
  minimalPaper('minimal_paper', 'Minimal Paper', Color(0xFFE6DEC8), Color(0xFF53483A)),
  darkAcademia('dark_academia', 'Dark Academia', Color(0xFF2E3D35), Color(0xFFDFB86C)),
  warmCream('warm_cream', 'Warm Cream', Color(0xFFF4EBDD), Color(0xFF7B634B)),
  sageGreen('sage_green', 'Sage Green', Color(0xFF6B8575), Color(0xFFF7EBD2));

  final String key;
  final String label;
  final Color coverColor;
  final Color foilColor;

  const JournalNotebookMaterial(
    this.key,
    this.label,
    this.coverColor,
    this.foilColor,
  );

  String get coverHex {
    final rgb = coverColor.toARGB32() & 0x00FFFFFF;
    return '#${rgb.toRadixString(16).padLeft(6, '0').toUpperCase()}';
  }

  String get foilHex {
    final rgb = foilColor.toARGB32() & 0x00FFFFFF;
    return '#${rgb.toRadixString(16).padLeft(6, '0').toUpperCase()}';
  }

  static JournalNotebookMaterial fromKey(String? key) {
    for (final mat in JournalNotebookMaterial.values) {
      if (mat.key == key) return mat;
    }
    return JournalNotebookMaterial.cloth;
  }
}

class ReadingEnvironmentState {
  const ReadingEnvironmentState({
    this.preset = ReadingEnvironmentPreset.cozyDesk,
    this.lightingMood = ReadingLightingMood.warmEvening,
    this.lightingIntensity = 0.78,
    this.pageTurnAnimationEnabled = true,
    this.environmentMotionEnabled = true,
    this.visualMode = ReaderVisualMode.hybridImmersive,
    this.journalMaterial = JournalNotebookMaterial.cloth,
    this.version = 1,
  });

  final ReadingEnvironmentPreset preset;
  final ReadingLightingMood lightingMood;
  final double lightingIntensity;
  final bool pageTurnAnimationEnabled;
  final bool environmentMotionEnabled;
  final ReaderVisualMode visualMode;
  final JournalNotebookMaterial journalMaterial;
  final int version;

  bool get shouldRender3DScene =>
      visualMode != ReaderVisualMode.distractionFree &&
      preset.renders3DEnvironment;

  ReadingEnvironmentState copyWith({
    ReadingEnvironmentPreset? preset,
    ReadingLightingMood? lightingMood,
    double? lightingIntensity,
    bool? pageTurnAnimationEnabled,
    bool? environmentMotionEnabled,
    ReaderVisualMode? visualMode,
    JournalNotebookMaterial? journalMaterial,
    int? version,
  }) {
    return ReadingEnvironmentState(
      preset: preset ?? this.preset,
      lightingMood: lightingMood ?? this.lightingMood,
      lightingIntensity: (lightingIntensity ?? this.lightingIntensity).clamp(0.15, 1.0),
      pageTurnAnimationEnabled:
          pageTurnAnimationEnabled ?? this.pageTurnAnimationEnabled,
      environmentMotionEnabled:
          environmentMotionEnabled ?? this.environmentMotionEnabled,
      visualMode: visualMode ?? this.visualMode,
      journalMaterial: journalMaterial ?? this.journalMaterial,
      version: version ?? this.version,
    );
  }

  Map<String, dynamic> toSceneJson() => {
        'preset': preset.key,
        'lightingMood': lightingMood.key,
        'lightingIntensity': lightingIntensity,
        'pageTurnAnimationEnabled': pageTurnAnimationEnabled,
        'environmentMotionEnabled': environmentMotionEnabled,
        'visualMode': visualMode.key,
      };

  Map<String, dynamic> toJson() => {
        ...toSceneJson(),
        'journalMaterial': journalMaterial.key,
        'version': version,
      };

  int get estimatedStorageBytes => utf8.encode(jsonEncode(toJson())).length;

  factory ReadingEnvironmentState.fromJson(Map<String, dynamic> json) {
    return ReadingEnvironmentState(
      preset: ReadingEnvironmentPreset.fromKey(json['preset']?.toString()),
      lightingMood:
          ReadingLightingMood.fromKey(json['lightingMood']?.toString()),
      lightingIntensity:
          ((json['lightingIntensity'] as num?)?.toDouble() ?? 0.78)
              .clamp(0.15, 1.0),
      pageTurnAnimationEnabled: json['pageTurnAnimationEnabled'] != false,
      environmentMotionEnabled: json['environmentMotionEnabled'] != false,
      visualMode: ReaderVisualMode.fromKey(json['visualMode']?.toString()),
      journalMaterial:
          JournalNotebookMaterial.fromKey(json['journalMaterial']?.toString()),
      version: (json['version'] as num?)?.toInt() ?? 1,
    );
  }
}

class ReadingEnvironmentNotifier extends StateNotifier<ReadingEnvironmentState> {
  static const String _storageKey = 'sanctuary_reading_environment_v1';

  ReadingEnvironmentNotifier() : super(const ReadingEnvironmentState()) {
    _load();
  }

  Future<void> _load() async {
    try {
      final prefs = await AccountPreferences.getInstance();
      final raw = prefs.getString(_storageKey);
      if (raw != null && raw.trim().isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic> && mounted) {
          state = ReadingEnvironmentState.fromJson(decoded);
        }
      }
    } catch (_) {}
  }

  Future<void> _save() async {
    try {
      final prefs = await AccountPreferences.getInstance();
      await prefs.setString(_storageKey, jsonEncode(state.toJson()));
    } catch (_) {}
  }

  void setPreset(ReadingEnvironmentPreset preset) {
    final nextMode = preset == ReadingEnvironmentPreset.distractionFree
        ? ReaderVisualMode.distractionFree
        : (state.visualMode == ReaderVisualMode.distractionFree
            ? ReaderVisualMode.hybridImmersive
            : state.visualMode);
    final nextMood = switch (preset) {
      ReadingEnvironmentPreset.naturalDaylight => ReadingLightingMood.daylight,
      ReadingEnvironmentPreset.darkAcademia => ReadingLightingMood.darkEnvironment,
      ReadingEnvironmentPreset.minimalStudio => ReadingLightingMood.neutralStudio,
      _ => ReadingLightingMood.warmEvening,
    };
    state = state.copyWith(
      preset: preset,
      lightingMood: nextMood,
      visualMode: nextMode,
    );
    _save();
  }

  void setLightingMood(ReadingLightingMood mood) {
    state = state.copyWith(lightingMood: mood);
    _save();
  }

  void setLightingIntensity(double intensity) {
    state = state.copyWith(lightingIntensity: intensity.clamp(0.15, 1.0));
    _save();
  }

  void setPageTurnAnimationEnabled(bool enabled) {
    state = state.copyWith(pageTurnAnimationEnabled: enabled);
    _save();
  }

  void setEnvironmentMotionEnabled(bool enabled) {
    state = state.copyWith(environmentMotionEnabled: enabled);
    _save();
  }

  void setVisualMode(ReaderVisualMode mode) {
    state = state.copyWith(visualMode: mode);
    _save();
  }

  void setJournalMaterial(JournalNotebookMaterial material) {
    state = state.copyWith(journalMaterial: material);
    _save();
  }
}

final readingEnvironmentProvider =
    StateNotifierProvider<ReadingEnvironmentNotifier, ReadingEnvironmentState>(
        (ref) {
  return ReadingEnvironmentNotifier();
});
