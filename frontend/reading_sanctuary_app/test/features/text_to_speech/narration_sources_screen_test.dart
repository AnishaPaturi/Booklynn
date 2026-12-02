import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:reading_sanctuary_app/features/text_to_speech/data/services/narration_import_service.dart';
import 'package:reading_sanctuary_app/features/text_to_speech/presentation/screens/narration_sources_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets(
    'renders clay Read-aloud sources design and empty state on Android',
    variant: TargetPlatformVariant.only(TargetPlatform.android),
    (tester) async {
      tester.view.physicalSize = const Size(400, 850);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      SharedPreferences.setMockInitialValues({});

      await tester.pumpWidget(
        const MaterialApp(home: NarrationSourcesScreen()),
      );
      await tester.pumpAndSettle();

      expect(find.byTooltip('Open menu'), findsOneWidget);
      expect(find.byTooltip('Back'), findsOneWidget);
      expect(find.text('Read-aloud sources'), findsOneWidget);
      expect(find.byTooltip('Podcast studio'), findsOneWidget);
      expect(find.byTooltip('Voice writing'), findsOneWidget);

      expect(find.text('Document workspace'), findsOneWidget);
      expect(
        find.text('Dictate, search documents, and generate drafts'),
        findsOneWidget,
      );
      expect(find.text('Voiceover studio'), findsOneWidget);
      expect(
        find.text('Edit narration blocks and export a WAV file'),
        findsOneWidget,
      );
      expect(find.text('Meeting notes'), findsOneWidget);
      expect(
        find.text('Capture a transcript, generate a recap, and ask questions'),
        findsOneWidget,
      );
      expect(find.text('Import TXT or XLSX'), findsOneWidget);
      expect(find.text('Plain text and Excel workbooks'), findsOneWidget);
      expect(find.text('Import webpage or article'), findsOneWidget);
      expect(find.text('Paste notes or email'), findsOneWidget);

      expect(find.text('Saved sources'), findsOneWidget);
      expect(find.text('No sources imported yet.'), findsOneWidget);
    },
  );

  testWidgets('renders saved sources and navigates when tapped', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final service = NarrationImportService();
    final saved = await service.add(
      title: 'Morning Briefing',
      text: 'Today we review the reading sanctuary roadmap.',
      type: 'Pasted text',
    );

    final router = GoRouter(
      initialLocation: '/audiobooks/read-aloud',
      routes: [
        GoRoute(
          path: '/audiobooks/read-aloud',
          builder: (_, __) => const NarrationSourcesScreen(),
        ),
        GoRoute(
          path: '/audiobooks/read-aloud/:sourceId',
          builder: (_, state) => Scaffold(
            body: Text('Opened ${state.pathParameters['sourceId']}'),
          ),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();

    expect(find.text('Morning Briefing'), findsOneWidget);
    expect(find.text('Pasted text'), findsOneWidget);
    expect(find.text('No sources imported yet.'), findsNothing);

    await tester.tap(find.text('Morning Briefing'));
    await tester.pumpAndSettle();

    expect(find.text('Opened ${saved.id}'), findsOneWidget);
  });

  testWidgets('tapping Import webpage or article shows clay Import a webpage dialog',
      (tester) async {
    tester.view.physicalSize = const Size(400, 850);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    SharedPreferences.setMockInitialValues({});

    await tester.pumpWidget(
      const MaterialApp(home: NarrationSourcesScreen()),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Import webpage or article'));
    await tester.pumpAndSettle();

    expect(find.text('Import a webpage'), findsOneWidget);
    expect(find.text('HTTP or HTTPS link'), findsOneWidget);
    expect(find.text('Cancel'), findsOneWidget);
    expect(find.text('Import'), findsOneWidget);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Import a webpage'), findsNothing);
  });
}
