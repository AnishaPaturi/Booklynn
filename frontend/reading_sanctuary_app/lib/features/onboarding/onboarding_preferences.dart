import 'package:shared_preferences/shared_preferences.dart';

/// Lightweight device-level preference tracking whether the user has finished
/// or skipped the Booklynn 3D onboarding tour. Does not store any credentials.
abstract final class OnboardingPreferences {
  static const String _completedKey = 'booklynn.onboarding.completed.v2';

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

  static Future<void> reset() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_completedKey);
    } catch (_) {}
  }
}
