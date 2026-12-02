import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reading_sanctuary_app/features/text_to_speech/presentation/screens/voiceover_studio_screen.dart';
import 'package:reading_sanctuary_app/features/text_to_speech/presentation/widgets/tts_clay_widgets.dart';

void main() {
  testWidgets('renders clay Voiceover studio header, pills, and empty state',
      (tester) async {
    tester.view.physicalSize = const Size(400, 850);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      const MaterialApp(home: VoiceoverStudioScreen()),
    );
    await tester.pumpAndSettle();

    expect(find.byTooltip('Open menu'), findsOneWidget);
    expect(find.byTooltip('Back'), findsOneWidget);
    expect(find.text('Voiceover studio'), findsOneWidget);
    expect(find.text('Add script'), findsOneWidget);
    expect(find.text('Import PDF, DOCX or TXT'), findsOneWidget);
    expect(find.text('Export WAV'), findsOneWidget);
    expect(
      find.text('Add a script to build your narration timeline.'),
      findsOneWidget,
    );

    final exportButton = tester.widget<ClayActionPillButton>(
      find.widgetWithText(ClayActionPillButton, 'Export WAV'),
    );
    expect(exportButton.onPressed, isNull);
  });

  testWidgets('adding a script builds narration block cards and enables export',
      (tester) async {
    tester.view.physicalSize = const Size(400, 850);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      const MaterialApp(home: VoiceoverStudioScreen()),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Add script'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byType(TextField),
      'Opening line.\n\nSecond paragraph.',
    );
    await tester.tap(find.widgetWithText(ClayActionPillButton, 'Add'));
    await tester.pumpAndSettle();

    expect(find.text('Block 1'), findsOneWidget);
    expect(find.text('Opening line.'), findsOneWidget);
    expect(find.text('Block 2'), findsOneWidget);
    expect(find.text('Second paragraph.'), findsOneWidget);
    expect(
      find.text('Add a script to build your narration timeline.'),
      findsNothing,
    );

    final exportButton = tester.widget<ClayActionPillButton>(
      find.widgetWithText(ClayActionPillButton, 'Export WAV'),
    );
    expect(exportButton.onPressed, isNotNull);
  });
}
