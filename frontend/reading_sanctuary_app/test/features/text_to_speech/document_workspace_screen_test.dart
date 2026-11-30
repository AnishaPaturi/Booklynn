import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reading_sanctuary_app/features/text_to_speech/data/services/narration_import_service.dart';
import 'package:reading_sanctuary_app/features/text_to_speech/presentation/screens/document_workspace_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('search combines passages from multiple saved sources',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final sources = NarrationImportService();
    await sources.add(
        title: 'Workshop schedule',
        text: 'The reading workshop starts on Monday at ten.',
        type: 'TXT');
    await sources.add(
        title: 'Supplies list',
        text: 'Priya will bring pencils for the workshop.',
        type: 'TXT');
    await sources.add(
        title: 'Unrelated notes',
        text: 'The conference room closes at seven.',
        type: 'TXT');

    await tester.pumpWidget(const ProviderScope(
      child: MaterialApp(home: DocumentWorkspaceScreen()),
    ));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'workshop');
    await tester.tap(find.widgetWithText(OutlinedButton, 'Search'));
    await tester.pumpAndSettle();

    final results = find.text('Matching passages (2)');
    await tester.scrollUntilVisible(results, 150,
        scrollable: find.byType(Scrollable).first);
    expect(results, findsOneWidget);
  });
}
