import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../app/theme/app_theme.dart';
import '../../features/authentication/presentation/providers/auth_provider.dart';
import '../account_preferences.dart';
import '../sync/providers/sync_providers.dart';

/// Lighting presets for the Personal Study header card (`/profile`).
enum ProfileLightingPreset {
  warmLamp('Warm Reading Lamp'),
  daylight('Natural Daylight'),
  evening('Evening Ambience'),
  studio('Soft Studio Light');

  const ProfileLightingPreset(this.label);
  final String label;
}

/// Material & study themes for the Personal Study header card (`/profile`).
enum ProfileStudyTheme {
  oakStudy('Warm Oak Study'),
  darkWalnut('Dark Walnut Library'),
  lavenderSanctuary('Lavender Clay Sanctuary'),
  minimalStudio('Minimal Studio');

  const ProfileStudyTheme(this.label);
  final String label;
}

/// Featured shelf filter shown on the Profile screen's featured bookcase card.
enum ProfileFeaturedCollection {
  pinned('Pinned Favorites'),
  favorites('Top Rated'),
  currentlyReading('Currently Reading'),
  completed('Recently Completed');

  const ProfileFeaturedCollection(this.label);
  final String label;
}

/// Device-scoped accessibility and cache preferences stored locally per device.
@immutable
class DeviceAccessibilityPreferences {
  const DeviceAccessibilityPreferences({
    this.reducedMotionOverride,
    this.highContrast = false,
    this.screenReaderSummaries = true,
    this.cacheLimitMb = 128,
  });

  final bool? reducedMotionOverride;
  final bool highContrast;
  final bool screenReaderSummaries;
  final int cacheLimitMb;

  DeviceAccessibilityPreferences copyWith({
    bool? Function()? reducedMotionOverride,
    bool? highContrast,
    bool? screenReaderSummaries,
    int? cacheLimitMb,
  }) {
    return DeviceAccessibilityPreferences(
      reducedMotionOverride: reducedMotionOverride != null
          ? reducedMotionOverride()
          : this.reducedMotionOverride,
      highContrast: highContrast ?? this.highContrast,
      screenReaderSummaries:
          screenReaderSummaries ?? this.screenReaderSummaries,
      cacheLimitMb: (cacheLimitMb ?? this.cacheLimitMb).clamp(32, 512),
    );
  }

  Map<String, dynamic> toJson() => {
        'reducedMotionOverride': reducedMotionOverride,
        'highContrast': highContrast,
        'screenReaderSummaries': screenReaderSummaries,
        'cacheLimitMb': cacheLimitMb,
      };

  factory DeviceAccessibilityPreferences.fromJson(Map<String, dynamic> json) {
    return DeviceAccessibilityPreferences(
      reducedMotionOverride: json['reducedMotionOverride'] is bool
          ? json['reducedMotionOverride'] as bool
          : null,
      highContrast: json['highContrast'] == true,
      screenReaderSummaries: json['screenReaderSummaries'] != false,
      cacheLimitMb:
          ((json['cacheLimitMb'] as num?)?.toInt() ?? 128).clamp(32, 512),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DeviceAccessibilityPreferences &&
          runtimeType == other.runtimeType &&
          reducedMotionOverride == other.reducedMotionOverride &&
          highContrast == other.highContrast &&
          screenReaderSummaries == other.screenReaderSummaries &&
          cacheLimitMb == other.cacheLimitMb;

  @override
  int get hashCode => Object.hash(
        reducedMotionOverride,
        highContrast,
        screenReaderSummaries,
        cacheLimitMb,
      );
}

/// Account-scoped Booklynn experience preferences stored per user via
/// [AccountPreferences] (`booklynn.account.<userId>.`). Never mixes data across
/// accounts and never touches book records, reading progress, or credentials.
@immutable
class AccountExperiencePreferences {
  const AccountExperiencePreferences({
    this.schemaVersion = 1,
    this.themeChoice = AppThemeChoice.parchment,
    this.autoSyncEnabled = true,
    this.wifiOnlySync = false,
    this.profileLighting = ProfileLightingPreset.warmLamp,
    this.profileStudyTheme = ProfileStudyTheme.oakStudy,
    this.profileFeaturedCollection = ProfileFeaturedCollection.pinned,
    this.defaultReaderEnvironment = 'cozyDesk',
    this.readerFontFamily = 'Inter',
    this.readerFontScale = 1.0,
    this.bookshelfMaterial = 'oak',
    this.bookshelfArrangement = 'auto',
    this.dailyGoalReminderEnabled = true,
    this.privateAnalyticsMode = false,
  });

  final int schemaVersion;
  final AppThemeChoice themeChoice;
  final bool autoSyncEnabled;
  final bool wifiOnlySync;
  final ProfileLightingPreset profileLighting;
  final ProfileStudyTheme profileStudyTheme;
  final ProfileFeaturedCollection profileFeaturedCollection;
  final String defaultReaderEnvironment;
  final String readerFontFamily;
  final double readerFontScale;
  final String bookshelfMaterial;
  final String bookshelfArrangement;
  final bool dailyGoalReminderEnabled;
  final bool privateAnalyticsMode;

  AccountExperiencePreferences copyWith({
    int? schemaVersion,
    AppThemeChoice? themeChoice,
    bool? autoSyncEnabled,
    bool? wifiOnlySync,
    ProfileLightingPreset? profileLighting,
    ProfileStudyTheme? profileStudyTheme,
    ProfileFeaturedCollection? profileFeaturedCollection,
    String? defaultReaderEnvironment,
    String? readerFontFamily,
    double? readerFontScale,
    String? bookshelfMaterial,
    String? bookshelfArrangement,
    bool? dailyGoalReminderEnabled,
    bool? privateAnalyticsMode,
  }) {
    return AccountExperiencePreferences(
      schemaVersion: schemaVersion ?? this.schemaVersion,
      themeChoice: themeChoice ?? this.themeChoice,
      autoSyncEnabled: autoSyncEnabled ?? this.autoSyncEnabled,
      wifiOnlySync: wifiOnlySync ?? this.wifiOnlySync,
      profileLighting: profileLighting ?? this.profileLighting,
      profileStudyTheme: profileStudyTheme ?? this.profileStudyTheme,
      profileFeaturedCollection:
          profileFeaturedCollection ?? this.profileFeaturedCollection,
      defaultReaderEnvironment:
          defaultReaderEnvironment ?? this.defaultReaderEnvironment,
      readerFontFamily: readerFontFamily ?? this.readerFontFamily,
      readerFontScale:
          (readerFontScale ?? this.readerFontScale).clamp(0.8, 1.6),
      bookshelfMaterial: bookshelfMaterial ?? this.bookshelfMaterial,
      bookshelfArrangement: bookshelfArrangement ?? this.bookshelfArrangement,
      dailyGoalReminderEnabled:
          dailyGoalReminderEnabled ?? this.dailyGoalReminderEnabled,
      privateAnalyticsMode: privateAnalyticsMode ?? this.privateAnalyticsMode,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'schemaVersion': schemaVersion,
        'themeChoice': themeChoice.name,
        'autoSyncEnabled': autoSyncEnabled,
        'wifiOnlySync': wifiOnlySync,
        'profileLighting': profileLighting.name,
        'profileStudyTheme': profileStudyTheme.name,
        'profileFeaturedCollection': profileFeaturedCollection.name,
        'defaultReaderEnvironment': defaultReaderEnvironment,
        'readerFontFamily': readerFontFamily,
        'readerFontScale': readerFontScale,
        'bookshelfMaterial': bookshelfMaterial,
        'bookshelfArrangement': bookshelfArrangement,
        'dailyGoalReminderEnabled': dailyGoalReminderEnabled,
        'privateAnalyticsMode': privateAnalyticsMode,
      };

  static AccountExperiencePreferences fromJson(Map<String, dynamic>? raw) {
    if (raw == null) return const AccountExperiencePreferences();
    final rawTheme = raw['themeChoice']?.toString();
    final theme = rawTheme == AppThemeChoice.dark.name
        ? AppThemeChoice.dark
        : AppThemeChoice.parchment;
    final lighting = ProfileLightingPreset.values.firstWhere(
      (e) => e.name == raw['profileLighting']?.toString(),
      orElse: () => ProfileLightingPreset.warmLamp,
    );
    final studyTheme = ProfileStudyTheme.values.firstWhere(
      (e) => e.name == raw['profileStudyTheme']?.toString(),
      orElse: () => ProfileStudyTheme.oakStudy,
    );
    final featured = ProfileFeaturedCollection.values.firstWhere(
      (e) => e.name == raw['profileFeaturedCollection']?.toString(),
      orElse: () => ProfileFeaturedCollection.pinned,
    );
    final rawScale = (raw['readerFontScale'] as num?)?.toDouble() ?? 1.0;

    return AccountExperiencePreferences(
      schemaVersion: (raw['schemaVersion'] as num?)?.toInt() ?? 1,
      themeChoice: theme,
      autoSyncEnabled: raw['autoSyncEnabled'] as bool? ?? true,
      wifiOnlySync: raw['wifiOnlySync'] as bool? ?? false,
      profileLighting: lighting,
      profileStudyTheme: studyTheme,
      profileFeaturedCollection: featured,
      defaultReaderEnvironment: _allowedString(
        raw['defaultReaderEnvironment'],
        const {
          'cozyDesk',
          'naturalDaylight',
          'darkAcademia',
          'minimalStudio',
          'distractionFree',
        },
        'cozyDesk',
      ),
      readerFontFamily: _allowedString(
        raw['readerFontFamily'],
        const {'Inter', 'Lora', 'Georgia', 'Nunito'},
        'Inter',
      ),
      readerFontScale: rawScale.clamp(0.8, 1.6),
      bookshelfMaterial: _allowedString(
        raw['bookshelfMaterial'],
        const {'oak', 'walnut', 'cream', 'sage', 'matteBlack'},
        'oak',
      ),
      bookshelfArrangement: _allowedString(
        raw['bookshelfArrangement'],
        const {'auto', 'spine', 'cover'},
        'auto',
      ),
      dailyGoalReminderEnabled:
          raw['dailyGoalReminderEnabled'] as bool? ?? true,
      privateAnalyticsMode: raw['privateAnalyticsMode'] as bool? ?? false,
    );
  }

  static String _allowedString(
    Object? candidate,
    Set<String> allowed,
    String fallback,
  ) {
    final value = candidate?.toString();
    if (value != null && allowed.contains(value)) return value;
    return fallback;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AccountExperiencePreferences &&
          runtimeType == other.runtimeType &&
          schemaVersion == other.schemaVersion &&
          themeChoice == other.themeChoice &&
          autoSyncEnabled == other.autoSyncEnabled &&
          wifiOnlySync == other.wifiOnlySync &&
          profileLighting == other.profileLighting &&
          profileStudyTheme == other.profileStudyTheme &&
          profileFeaturedCollection == other.profileFeaturedCollection &&
          defaultReaderEnvironment == other.defaultReaderEnvironment &&
          readerFontFamily == other.readerFontFamily &&
          readerFontScale == other.readerFontScale &&
          bookshelfMaterial == other.bookshelfMaterial &&
          bookshelfArrangement == other.bookshelfArrangement &&
          dailyGoalReminderEnabled == other.dailyGoalReminderEnabled &&
          privateAnalyticsMode == other.privateAnalyticsMode;

  @override
  int get hashCode => Object.hash(
        schemaVersion,
        themeChoice,
        autoSyncEnabled,
        wifiOnlySync,
        profileLighting,
        profileStudyTheme,
        profileFeaturedCollection,
        defaultReaderEnvironment,
        readerFontFamily,
        readerFontScale,
        bookshelfMaterial,
        bookshelfArrangement,
        dailyGoalReminderEnabled,
        privateAnalyticsMode,
      );
}

const _devicePrefsKey = 'booklynn.device.render_preferences_v1';
const _accountPrefsKey = 'booklynn.account.experience_preferences_v1';

class DevicePreferencesNotifier
    extends StateNotifier<DeviceAccessibilityPreferences> {
  DevicePreferencesNotifier({
    DeviceAccessibilityPreferences initial =
        const DeviceAccessibilityPreferences(),
    bool autoLoad = true,
  }) : super(initial) {
    if (autoLoad) {
      unawaited(load());
    }
  }

  bool _loaded = false;

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_devicePrefsKey);
      if (raw == null || raw.isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        final parsed = DeviceAccessibilityPreferences.fromJson(decoded);
        if (mounted) {
          state = parsed;
        }
      }
    } catch (_) {
      // Fall back safely to defaults on malformed storage.
    }
  }

  Future<void> update(DeviceAccessibilityPreferences next) async {
    state = next;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_devicePrefsKey, jsonEncode(next.toJson()));
    } catch (_) {}
  }

  Future<void> setReducedMotionOverride(bool? value) =>
      update(state.copyWith(reducedMotionOverride: () => value));

  Future<void> setHighContrast(bool enabled) =>
      update(state.copyWith(highContrast: enabled));

  Future<void> setScreenReaderSummaries(bool enabled) =>
      update(state.copyWith(screenReaderSummaries: enabled));

  Future<void> setCacheLimitMb(int mb) =>
      update(state.copyWith(cacheLimitMb: mb));

  Future<void> resetToDefaults() =>
      update(const DeviceAccessibilityPreferences());
}

class AccountExperiencePreferencesNotifier
    extends StateNotifier<AccountExperiencePreferences> {
  AccountExperiencePreferencesNotifier(
    this._ref, {
    required String? userId,
    AccountExperiencePreferences initial =
        const AccountExperiencePreferences(),
    bool autoLoad = true,
  })  : _userId = userId,
        super(initial) {
    if (autoLoad) {
      unawaited(load());
    }
  }

  final Ref _ref;
  final String? _userId;

  Future<void> load() async {
    try {
      final prefs = await AccountPreferences.forAccount(_userId);
      final raw = prefs.getString(_accountPrefsKey);
      if (raw == null || raw.isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic> && mounted) {
        final parsed = AccountExperiencePreferences.fromJson(decoded);
        state = parsed;
        _syncSideEffects(parsed);
      }
    } catch (_) {}
  }

  void _syncSideEffects(AccountExperiencePreferences prefs) {
    try {
      final currentTheme = _ref.read(themeProvider);
      if (currentTheme != prefs.themeChoice) {
        _ref.read(themeProvider.notifier).set(prefs.themeChoice);
      }
    } catch (_) {}
    try {
      final syncEngine = _ref.read(syncEngineProvider);
      if (prefs.autoSyncEnabled) {
        syncEngine.startAutoSync();
      } else {
        syncEngine.stopAutoSync();
      }
    } catch (_) {}
  }

  Future<void> update(AccountExperiencePreferences next) async {
    state = next;
    _syncSideEffects(next);
    try {
      final prefs = await AccountPreferences.forAccount(_userId);
      await prefs.setString(_accountPrefsKey, jsonEncode(next.toJson()));
    } catch (_) {}
  }

  Future<void> setThemeChoice(AppThemeChoice choice) =>
      update(state.copyWith(themeChoice: choice));

  Future<void> setAutoSyncEnabled(bool enabled) =>
      update(state.copyWith(autoSyncEnabled: enabled));

  Future<void> setWifiOnlySync(bool enabled) =>
      update(state.copyWith(wifiOnlySync: enabled));

  Future<void> setProfileLighting(ProfileLightingPreset preset) =>
      update(state.copyWith(profileLighting: preset));

  Future<void> setProfileStudyTheme(ProfileStudyTheme theme) =>
      update(state.copyWith(profileStudyTheme: theme));

  Future<void> setProfileFeaturedCollection(
    ProfileFeaturedCollection collection,
  ) =>
      update(state.copyWith(profileFeaturedCollection: collection));

  Future<void> setDefaultReaderEnvironment(String env) =>
      update(state.copyWith(defaultReaderEnvironment: env));

  Future<void> setReaderFontFamily(String family) =>
      update(state.copyWith(readerFontFamily: family));

  Future<void> setReaderFontScale(double scale) =>
      update(state.copyWith(readerFontScale: scale));

  Future<void> setBookshelfMaterial(String material) =>
      update(state.copyWith(bookshelfMaterial: material));

  Future<void> setBookshelfArrangement(String arrangement) =>
      update(state.copyWith(bookshelfArrangement: arrangement));

  Future<void> setDailyGoalReminderEnabled(bool enabled) =>
      update(state.copyWith(dailyGoalReminderEnabled: enabled));

  Future<void> setPrivateAnalyticsMode(bool enabled) =>
      update(state.copyWith(privateAnalyticsMode: enabled));

  /// Resets only UI/experience preferences cleanly without deleting library
  /// books, reading progress, sessions, annotations, or user accounts.
  Future<void> resetToDefaults() =>
      update(const AccountExperiencePreferences());
}

final devicePreferencesProvider = StateNotifierProvider<
    DevicePreferencesNotifier, DeviceAccessibilityPreferences>((ref) {
  return DevicePreferencesNotifier();
});

final accountPreferencesStateProvider = StateNotifierProvider<
    AccountExperiencePreferencesNotifier, AccountExperiencePreferences>((ref) {
  final userId = ref.watch(authNotifierProvider.select((s) => s.user?.id));
  return AccountExperiencePreferencesNotifier(ref, userId: userId);
});
