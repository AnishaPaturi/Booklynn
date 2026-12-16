import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:reading_sanctuary_app/core/preferences/reading_environment.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('ReadingEnvironmentState serializes JSON and round-trips cleanly', () {
    const state = ReadingEnvironmentState(
      preset: ReadingEnvironmentPreset.darkAcademia,
      lightingMood: ReadingLightingMood.lowLight,
      lightingIntensity: 0.62,
      visualMode: ReaderVisualMode.ambientStudy,
      journalMaterial: JournalNotebookMaterial.leather,
    );

    final decoded = ReadingEnvironmentState.fromJson(
      Map<String, dynamic>.from(jsonDecode(jsonEncode(state.toJson())) as Map),
    );

    expect(decoded.preset, ReadingEnvironmentPreset.darkAcademia);
    expect(decoded.lightingMood, ReadingLightingMood.lowLight);
    expect(decoded.lightingIntensity, closeTo(0.62, 0.001));
    expect(decoded.visualMode, ReaderVisualMode.ambientStudy);
    expect(decoded.journalMaterial, JournalNotebookMaterial.leather);
  });
}
