import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

class OnboardingDraft {
  final int stepIndex; // Preserve legacy 24-step drafts. The new state clamps for its own flow.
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
  final String firstBookId;
  final String firstBookTitle;
  final String firstBookAuthor;
  final String firstBookStatus;
  final int? firstBookColorValue;
  final DateTime? finishedOn;
  final bool firstBookAdded;
  final int weeklyGoalDays;
  final bool weeklyGoalEnabled;
  final bool remindersEnabled;
  final String reminderPeriod;
  final String reminderTime;
  final int importedBookCount;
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
    this.environment = 'Sunlit Window',
    this.season = 'Autumn',
    this.companion = '',
    this.wallAppearance = 'enchanted',
    this.timber = 'oak',
    this.lightingMode = 'warm',
    this.lampBrightness = 0.78,
    this.shelfLighting = true,
    this.decorations = const [],
    this.plant = 'monstera_pot',
    this.nameplateText = '',
    this.nameplateStyle = 'Antique Brass',
    this.firstBookId = '',
    this.firstBookTitle = '',
    this.firstBookAuthor = '',
    this.firstBookStatus = 'reading',
    this.firstBookColorValue,
    this.finishedOn,
    this.firstBookAdded = false,
    this.weeklyGoalDays = 4,
    this.weeklyGoalEnabled = true,
    this.remindersEnabled = true,
    this.reminderPeriod = 'evening',
    this.reminderTime = '20:00',
    this.importedBookCount = 0,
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
    String? firstBookId,
    String? firstBookTitle,
    String? firstBookAuthor,
    String? firstBookStatus,
    int? firstBookColorValue,
    bool clearFirstBookColor = false,
    DateTime? finishedOn,
    bool clearFinishedOn = false,
    bool? firstBookAdded,
    int? weeklyGoalDays,
    bool? weeklyGoalEnabled,
    bool? remindersEnabled,
    String? reminderPeriod,
    String? reminderTime,
    int? importedBookCount,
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
      firstBookId: firstBookId ?? this.firstBookId,
      firstBookTitle: firstBookTitle ?? this.firstBookTitle,
      firstBookAuthor: firstBookAuthor ?? this.firstBookAuthor,
      firstBookStatus: firstBookStatus ?? this.firstBookStatus,
      firstBookColorValue: clearFirstBookColor
          ? null
          : (firstBookColorValue ?? this.firstBookColorValue),
      finishedOn: clearFinishedOn ? null : (finishedOn ?? this.finishedOn),
      firstBookAdded: firstBookAdded ?? this.firstBookAdded,
      weeklyGoalDays: weeklyGoalDays ?? this.weeklyGoalDays,
      weeklyGoalEnabled: weeklyGoalEnabled ?? this.weeklyGoalEnabled,
      remindersEnabled: remindersEnabled ?? this.remindersEnabled,
      reminderPeriod: reminderPeriod ?? this.reminderPeriod,
      reminderTime: reminderTime ?? this.reminderTime,
      importedBookCount: importedBookCount ?? this.importedBookCount,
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
        'firstBookId': firstBookId,
        'firstBookTitle': firstBookTitle,
        'firstBookAuthor': firstBookAuthor,
        'firstBookStatus': firstBookStatus,
        if (firstBookColorValue != null)
          'firstBookColorValue': firstBookColorValue,
        if (finishedOn != null) 'finishedOn': finishedOn!.toIso8601String(),
        'firstBookAdded': firstBookAdded,
        'weeklyGoalDays': weeklyGoalDays,
        'weeklyGoalEnabled': weeklyGoalEnabled,
        'remindersEnabled': remindersEnabled,
        'reminderPeriod': reminderPeriod,
        'reminderTime': reminderTime,
        'importedBookCount': importedBookCount,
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
    final finishedRaw = json['finishedOn']?.toString();
    return OnboardingDraft(
      stepIndex: (json['stepIndex'] as num?)?.toInt().clamp(0, 23) ?? 0,
      medium: json['medium']?.toString() ?? 'both',
      annualGoal: (json['annualGoal'] as num?)?.toInt().clamp(0, 366) ?? 24,
      environment: json['environment']?.toString() ?? 'Sunlit Window',
      season: json['season']?.toString() ?? 'Autumn',
      companion: json['companion']?.toString() ?? '',
      wallAppearance: json['wallAppearance']?.toString() ?? 'enchanted',
      timber: json['timber']?.toString() ?? 'oak',
      lightingMode: json['lightingMode']?.toString() ?? 'warm',
      lampBrightness:
          (json['lampBrightness'] as num?)?.toDouble().clamp(0.1, 1.0) ?? 0.78,
      shelfLighting: json['shelfLighting'] as bool? ?? true,
      decorations: (json['decorations'] as List?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      plant: json['plant']?.toString() ?? 'monstera_pot',
      nameplateText: json['nameplateText']?.toString() ?? '',
      nameplateStyle: json['nameplateStyle']?.toString() ?? 'Antique Brass',
      firstBookId: json['firstBookId']?.toString() ?? '',
      firstBookTitle: json['firstBookTitle']?.toString() ?? '',
      firstBookAuthor: json['firstBookAuthor']?.toString() ?? '',
      firstBookStatus: json['firstBookStatus']?.toString() ?? 'reading',
      firstBookColorValue: (json['firstBookColorValue'] as num?)?.toInt(),
      finishedOn: finishedRaw != null ? DateTime.tryParse(finishedRaw) : null,
      firstBookAdded: json['firstBookAdded'] as bool? ?? false,
      weeklyGoalDays:
          (json['weeklyGoalDays'] as num?)?.toInt().clamp(1, 7) ?? 4,
      weeklyGoalEnabled: json['weeklyGoalEnabled'] as bool? ?? true,
      remindersEnabled: json['remindersEnabled'] as bool? ?? true,
      reminderPeriod: json['reminderPeriod']?.toString() ?? 'evening',
      reminderTime: json['reminderTime']?.toString() ?? '20:00',
      importedBookCount: (json['importedBookCount'] as num?)?.toInt() ?? 0,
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

/// Device-level preference tracking completion status and saving in-progress
/// onboarding state so a restart resumes at the exact step.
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
