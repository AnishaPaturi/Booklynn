import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../app/theme/app_theme.dart';
import '../../features/authentication/presentation/providers/auth_provider.dart';
import '../account_preferences.dart';
import '../rendering3d/quality_config.dart';
import '../rendering3d/sanctuary_backend.dart';
import '../sync/providers/sync_providers.dart';

export '../rendering3d/quality_config.dart'
    show DeviceRenderPreferences, RenderQualityMode;

/// Lighting presets for the 3D Personal Reading Sanctuary (`/profile`).
enum ProfileLightingPreset {
  warmLamp('Warm Reading Lamp'),
  daylight('Natural Daylight'),
  evening('Evening Ambience'),
  studio('Soft Studio Light');

  const ProfileLightingPreset(this.label);
  final String label;
}

/// Material & study themes for the 3D Personal Reading Sanctuary (`/profile`).
enum ProfileStudyTheme {
  oakStudy('Warm Oak Study'),
  darkWalnut('Dark Walnut Library'),
  lavenderSanctuary('Lavender Clay Sanctuary'),
  minimalStudio('Minimal Studio');

  const ProfileStudyTheme(this.label);
  final String label;
}

/// Camera focal presets inside the 3D Profile study.
enum ProfileCameraPreset {
  overview('Study Overview'),
  desk('Reading Desk'),
  shelf('Featured Shelf'),
  trophies('Achievements');

  const ProfileCameraPreset(this.label);
  final String label;
}

/// Featured shelf filter shown on the Profile screen's 3D bookcase.
enum ProfileFeaturedCollection {
  pinned('Pinned Favorites'),
  favorites('Top Rated'),
  currentlyReading('Currently Reading'),
  completed('Recently Completed');

  const ProfileFeaturedCollection(this.label);
  final String label;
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
    this.profileCameraPreset = ProfileCameraPreset.overview,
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
  final ProfileCameraPreset profileCameraPreset;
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
    ProfileCameraPreset? profileCameraPreset,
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
      profileCameraPreset: profileCameraPreset ?? this.profileCameraPreset,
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
        'profileCameraPreset': profileCameraPreset.name,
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
    final camPreset = ProfileCameraPreset.values.firstWhere(
      (e) => e.name == raw['profileCameraPreset']?.toString(),
      orElse: () => ProfileCameraPreset.overview,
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
      profileCameraPreset: camPreset,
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
          profileCameraPreset == other.profileCameraPreset &&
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
        profileCameraPreset,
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

class DevicePreferencesNotifier extends StateNotifier<DeviceRenderPreferences> {
  DevicePreferencesNotifier({
    DeviceRenderPreferences initial = const DeviceRenderPreferences(),
    bool autoLoad = true,
  }) : super(initial) {
    Sanctuary3DRenderRuntime.renderPreferences.value = initial;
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
        final parsed = DeviceRenderPreferences.fromJson(decoded);
        if (mounted) {
          state = parsed;
          Sanctuary3DRenderRuntime.renderPreferences.value = parsed;
        }
      }
    } catch (_) {
      // Fall back safely to defaults on malformed storage.
    }
  }

  Future<void> update(DeviceRenderPreferences next) async {
    state = next;
    Sanctuary3DRenderRuntime.renderPreferences.value = next;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_devicePrefsKey, jsonEncode(next.toJson()));
    } catch (_) {}
  }

  Future<void> setQualityMode(RenderQualityMode mode) =>
      update(state.copyWith(qualityMode: mode));

  Future<void> setMaxFps(int fps) =>
      update(state.copyWith(maxFps: fps <= 30 ? 30 : 60));

  Future<void> setShadowsEnabled(bool enabled) =>
      update(state.copyWith(shadowsEnabled: enabled));

  Future<void> setAntialiasEnabled(bool enabled) =>
      update(state.copyWith(antialiasEnabled: enabled));

  Future<void> setBatterySaver3D(bool enabled) =>
      update(state.copyWith(batterySaver3D: enabled));

  Future<void> setReducedMotionOverride(bool? value) =>
      update(state.copyWith(reducedMotionOverride: () => value));

  Future<void> setHighContrast(bool enabled) =>
      update(state.copyWith(highContrast: enabled));

  Future<void> setScreenReaderSummaries(bool enabled) =>
      update(state.copyWith(screenReaderSummaries: enabled));

  Future<void> setCacheLimitMb(int mb) =>
      update(state.copyWith(cacheLimitMb: mb));

  Future<void> resetToDefaults() => update(const DeviceRenderPreferences());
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

  Future<void> setProfileCameraPreset(ProfileCameraPreset preset) =>
      update(state.copyWith(profileCameraPreset: preset));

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
    DevicePreferencesNotifier, DeviceRenderPreferences>((ref) {
  return DevicePreferencesNotifier();
});

final accountPreferencesStateProvider = StateNotifierProvider<
    AccountExperiencePreferencesNotifier, AccountExperiencePreferences>((ref) {
  final userId = ref.watch(authNotifierProvider.select((s) => s.user?.id));
  return AccountExperiencePreferencesNotifier(ref, userId: userId);
});
