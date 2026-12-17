import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

class OnboardingDraft {
  final int stepIndex; // 0..23 corresponding to Steps 1..24
  final String medium;
  final int annualGoal;
  final String environment;
  final String season;
  final String companion;
  final String wallAppearance;
  final String timber;
  final String lightingMode;
  final double lampBrightness;
  final bool shelfLighting;
  final List<String> decorations;
  final String plant;
  final String nameplateText;
  final String nameplateStyle;
  final String firstBookTitle;
  final String firstBookAuthor;
  final String firstBookStatus;
  final int weeklyGoalDays;
  final bool remindersEnabled;
  final String reminderTime;
  final List<String> motivations;
  final String avatarId;
  final String auraId;
  final String? avatarCustomB64;
  final String displayName;
  final String handle;
  final String bio;
  final String referralCode;
  final bool socialDiscovery;

  const OnboardingDraft({
    this.stepIndex = 0,
    this.medium = 'both',
    this.annualGoal = 24,
    this.environment = 'Sunlit Study',
    this.season = 'Autumn',
    this.companion = 'Tuxedo Cat',
    this.wallAppearance = 'Lavender Plaster',
    this.timber = 'Walnut',
    this.lightingMode = 'Warm',
    this.lampBrightness = 0.78,
    this.shelfLighting = true,
    this.decorations = const ['Brass Owl', 'Pillar Candle'],
    this.plant = 'Monstera',
    this.nameplateText = '',
    this.nameplateStyle = 'Antique Brass',
    this.firstBookTitle = '',
    this.firstBookAuthor = '',
    this.firstBookStatus = 'Currently Reading',
    this.weeklyGoalDays = 5,
    this.remindersEnabled = true,
    this.reminderTime = '20:00',
    this.motivations = const ['Cozy Escape', 'Build Daily Habit'],
    this.avatarId = 'reader',
    this.auraId = 'lavender',
    this.avatarCustomB64,
    this.displayName = '',
    this.handle = '',
    this.bio = '',
    this.referralCode = '',
    this.socialDiscovery = true,
  });

  OnboardingDraft copyWith({
    int? stepIndex,
    String? medium,
    int? annualGoal,
    String? environment,
    String? season,
    String? companion,
    String? wallAppearance,
    String? timber,
    String? lightingMode,
    double? lampBrightness,
    bool? shelfLighting,
    List<String>? decorations,
    String? plant,
    String? nameplateText,
    String? nameplateStyle,
    String? firstBookTitle,
    String? firstBookAuthor,
    String? firstBookStatus,
    int? weeklyGoalDays,
    bool? remindersEnabled,
    String? reminderTime,
    List<String>? motivations,
    String? avatarId,
    String? auraId,
    String? avatarCustomB64,
    String? displayName,
    String? handle,
    String? bio,
    String? referralCode,
    bool? socialDiscovery,
  }) {
    return OnboardingDraft(
      stepIndex: stepIndex ?? this.stepIndex,
      medium: medium ?? this.medium,
      annualGoal: annualGoal ?? this.annualGoal,
      environment: environment ?? this.environment,
      season: season ?? this.season,
      companion: companion ?? this.companion,
      wallAppearance: wallAppearance ?? this.wallAppearance,
      timber: timber ?? this.timber,
      lightingMode: lightingMode ?? this.lightingMode,
      lampBrightness: lampBrightness ?? this.lampBrightness,
      shelfLighting: shelfLighting ?? this.shelfLighting,
      decorations: decorations ?? this.decorations,
      plant: plant ?? this.plant,
      nameplateText: nameplateText ?? this.nameplateText,
      nameplateStyle: nameplateStyle ?? this.nameplateStyle,
      firstBookTitle: firstBookTitle ?? this.firstBookTitle,
      firstBookAuthor: firstBookAuthor ?? this.firstBookAuthor,
      firstBookStatus: firstBookStatus ?? this.firstBookStatus,
      weeklyGoalDays: weeklyGoalDays ?? this.weeklyGoalDays,
      remindersEnabled: remindersEnabled ?? this.remindersEnabled,
      reminderTime: reminderTime ?? this.reminderTime,
      motivations: motivations ?? this.motivations,
      avatarId: avatarId ?? this.avatarId,
      auraId: auraId ?? this.auraId,
      avatarCustomB64: avatarCustomB64 ?? this.avatarCustomB64,
      displayName: displayName ?? this.displayName,
      handle: handle ?? this.handle,
      bio: bio ?? this.bio,
      referralCode: referralCode ?? this.referralCode,
      socialDiscovery: socialDiscovery ?? this.socialDiscovery,
    );
  }

  Map<String, dynamic> toJson() => {
        'stepIndex': stepIndex,
        'medium': medium,
        'annualGoal': annualGoal,
        'environment': environment,
        'season': season,
        'companion': companion,
        'wallAppearance': wallAppearance,
        'timber': timber,
        'lightingMode': lightingMode,
        'lampBrightness': lampBrightness,
        'shelfLighting': shelfLighting,
        'decorations': decorations,
        'plant': plant,
        'nameplateText': nameplateText,
        'nameplateStyle': nameplateStyle,
        'firstBookTitle': firstBookTitle,
        'firstBookAuthor': firstBookAuthor,
        'firstBookStatus': firstBookStatus,
        'weeklyGoalDays': weeklyGoalDays,
        'remindersEnabled': remindersEnabled,
        'reminderTime': reminderTime,
        'motivations': motivations,
        'avatarId': avatarId,
        'auraId': auraId,
        if (avatarCustomB64 != null) 'avatarCustomB64': avatarCustomB64,
        'displayName': displayName,
        'handle': handle,
        'bio': bio,
        'referralCode': referralCode,
        'socialDiscovery': socialDiscovery,
      };

  factory OnboardingDraft.fromJson(Map<String, dynamic> json) {
    return OnboardingDraft(
      stepIndex: (json['stepIndex'] as num?)?.toInt().clamp(0, 23) ?? 0,
      medium: json['medium']?.toString() ?? 'both',
      annualGoal: (json['annualGoal'] as num?)?.toInt().clamp(0, 366) ?? 24,
      environment: json['environment']?.toString() ?? 'Sunlit Study',
      season: json['season']?.toString() ?? 'Autumn',
      companion: json['companion']?.toString() ?? 'Tuxedo Cat',
      wallAppearance: json['wallAppearance']?.toString() ?? 'Lavender Plaster',
      timber: json['timber']?.toString() ?? 'Walnut',
      lightingMode: json['lightingMode']?.toString() ?? 'Warm',
      lampBrightness:
          (json['lampBrightness'] as num?)?.toDouble().clamp(0.1, 1.0) ?? 0.78,
      shelfLighting: json['shelfLighting'] as bool? ?? true,
      decorations: (json['decorations'] as List?)
              ?.map((e) => e.toString())
              .toList() ??
          const ['Brass Owl', 'Pillar Candle'],
      plant: json['plant']?.toString() ?? 'Monstera',
      nameplateText: json['nameplateText']?.toString() ?? '',
      nameplateStyle: json['nameplateStyle']?.toString() ?? 'Antique Brass',
      firstBookTitle: json['firstBookTitle']?.toString() ?? '',
      firstBookAuthor: json['firstBookAuthor']?.toString() ?? '',
      firstBookStatus:
          json['firstBookStatus']?.toString() ?? 'Currently Reading',
      weeklyGoalDays:
          (json['weeklyGoalDays'] as num?)?.toInt().clamp(1, 7) ?? 5,
      remindersEnabled: json['remindersEnabled'] as bool? ?? true,
      reminderTime: json['reminderTime']?.toString() ?? '20:00',
      motivations: (json['motivations'] as List?)
              ?.map((e) => e.toString())
              .toList() ??
          const ['Cozy Escape', 'Build Daily Habit'],
      avatarId: json['avatarId']?.toString() ?? 'reader',
      auraId: json['auraId']?.toString() ?? 'lavender',
      avatarCustomB64: json['avatarCustomB64']?.toString(),
      displayName: json['displayName']?.toString() ?? '',
      handle: json['handle']?.toString() ?? '',
      bio: json['bio']?.toString() ?? '',
      referralCode: json['referralCode']?.toString() ?? '',
      socialDiscovery: json['socialDiscovery'] as bool? ?? true,
    );
  }
}

/// Lightweight device-level preference tracking whether the user has finished
/// or skipped the Booklynn 24-step onboarding tour and saving any in-progress draft.
abstract final class OnboardingPreferences {
  static const String _completedKey = 'booklynn.onboarding.completed.v2';
  static const String _draftKey = 'booklynn.onboarding.draft.v1';

  static Future<bool> hasCompletedOnboarding() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(_completedKey) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> markCompleted() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_completedKey, true);
    } catch (_) {}
  }

  static Future<void> saveDraft(OnboardingDraft draft) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_draftKey, jsonEncode(draft.toJson()));
    } catch (_) {}
  }

  static Future<OnboardingDraft?> loadDraft() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_draftKey);
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return OnboardingDraft.fromJson(decoded);
      }
    } catch (_) {}
    return null;
  }

  static Future<void> clearDraft() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_draftKey);
    } catch (_) {}
  }

  static Future<void> reset() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_completedKey);
      await prefs.remove(_draftKey);
    } catch (_) {}
  }
}
