import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:reading_sanctuary_app/features/text_to_speech/presentation/screens/reading_assistant_screen.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  testWidgets(
      'ReadingAssistantScreen renders claymorphic layout without overflow',
      variant: TargetPlatformVariant.only(TargetPlatform.android),
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: ReadingAssistantScreen(
            title: 'Bone year',
            location: 'PDF page 209',
            excerpt: 'Sample excerpt text for page 209.',
            loadDocumentText: () async => (text: 'Full PDF', truncated: false),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Ask about\nthis reading...'), findsOneWidget);
    expect(find.text('Bone year'), findsOneWidget);
    expect(find.text('Context available: PDF page 209'), findsOneWidget);

    for (final label in const [
      'Summarize',
      'Summarize PDF',
      'Generate quiz',
      'Create podcast',
      'Describe image',
      'Rephrase',
      'Key points',
      'Explain',
      'Tutor me',
    ]) {
      expect(find.text(label), findsOneWidget);
    }

    expect(find.byTooltip('Back'), findsOneWidget);
    expect(find.byTooltip('Add research link'), findsOneWidget);
    expect(find.byTooltip('Search the web'), findsOneWidget);
    expect(find.byTooltip('Dictate question'), findsOneWidget);
    expect(find.byTooltip('Send question'), findsOneWidget);
    expect(find.text('Ask a question'), findsOneWidget);
  });
}
