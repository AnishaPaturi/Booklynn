import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:reading_sanctuary_app/core/account_preferences.dart';

enum FileScanArea {
  everywhere('Everywhere on device'),
  downloads('Downloads'),
  selectedFolders('Selected folders');

  const FileScanArea(this.label);
  final String label;
}

class GeneralSettings {
  final bool readBookOnStartup;
  final bool autoStartScan;
  final FileScanArea scanArea;
  final bool showHiddenDotFiles;

  const GeneralSettings({
    this.readBookOnStartup = false,
    this.autoStartScan = false,
    this.scanArea = FileScanArea.everywhere,
    this.showHiddenDotFiles = false,
  });

  GeneralSettings copyWith({
    bool? readBookOnStartup,
    bool? autoStartScan,
    FileScanArea? scanArea,
    bool? showHiddenDotFiles,
  }) {
    return GeneralSettings(
      readBookOnStartup: readBookOnStartup ?? this.readBookOnStartup,
      autoStartScan: autoStartScan ?? this.autoStartScan,
      scanArea: scanArea ?? this.scanArea,
      showHiddenDotFiles: showHiddenDotFiles ?? this.showHiddenDotFiles,
    );
  }

  Map<String, dynamic> toJson() => {
        'readBookOnStartup': readBookOnStartup,
        'autoStartScan': autoStartScan,
        'scanArea': scanArea.name,
        'showHiddenDotFiles': showHiddenDotFiles,
      };

  factory GeneralSettings.fromJson(Map<String, dynamic> json) {
    return GeneralSettings(
      readBookOnStartup: json['readBookOnStartup'] as bool? ?? false,
      autoStartScan: json['autoStartScan'] as bool? ?? false,
      scanArea: FileScanArea.values.firstWhere(
        (e) => e.name == json['scanArea'],
        orElse: () => FileScanArea.everywhere,
      ),
      showHiddenDotFiles: json['showHiddenDotFiles'] as bool? ?? false,
    );
  }
}

class GeneralSettingsNotifier extends StateNotifier<GeneralSettings> {
  static const String _storageKey = 'sanctuary_general_settings_v1';

  GeneralSettingsNotifier() : super(const GeneralSettings()) {
    _load();
  }

  Future<void> _load() async {
    final initial = state;
    try {
      final prefs = await AccountPreferences.getInstance();
      final raw = prefs.getString(_storageKey);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          if (!mounted || !identical(state, initial)) return;
          state = GeneralSettings.fromJson(Map<String, dynamic>.from(decoded));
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

  void setReadBookOnStartup(bool value) {
    state = state.copyWith(readBookOnStartup: value);
    _save();
  }

  void setAutoStartScan(bool value) {
    state = state.copyWith(autoStartScan: value);
    _save();
  }

  void setScanArea(FileScanArea area) {
    state = state.copyWith(scanArea: area);
    _save();
  }

  void setShowHiddenDotFiles(bool value) {
    state = state.copyWith(showHiddenDotFiles: value);
    _save();
  }
}

final generalSettingsProvider =
    StateNotifierProvider<GeneralSettingsNotifier, GeneralSettings>((ref) {
  return GeneralSettingsNotifier();
});
