import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reading_sanctuary_app/core/widgets/clay_components.dart';
import 'package:reading_sanctuary_app/features/text_to_speech/data/services/narration_import_service.dart';
import 'package:reading_sanctuary_app/features/text_to_speech/presentation/screens/voice_writing_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets(
      'renders clay Voice writing design, dropdown, fields, actions, and bottom nav',
      (tester) async {
    tester.view.physicalSize = const Size(400, 850);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    SharedPreferences.setMockInitialValues({});

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: VoiceWritingScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byTooltip('Open menu'), findsOneWidget);
    expect(find.byTooltip('Back'), findsOneWidget);
    expect(find.text('Voice writing'), findsOneWidget);

    expect(find.text('Draft format'), findsOneWidget);
    expect(find.text('Note'), findsOneWidget);
    expect(find.text('Title'), findsWidgets);
    expect(find.text('Draft'), findsOneWidget);

    expect(find.text('Dictate'), findsOneWidget);
    expect(find.text('Clean up and format'), findsOneWidget);
    expect(find.text('Speak to edit'), findsOneWidget);
    expect(find.text('Undo'), findsOneWidget);
    expect(find.text('Copy'), findsOneWidget);
    expect(find.text('Save as note'), findsOneWidget);
    expect(find.byType(ClayBottomNav), findsOneWidget);

    // Format dropdown works.
    await tester.tap(find.text('Note'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Email').last);
    await tester.pumpAndSettle();
    expect(find.text('Email'), findsOneWidget);
  });

  testWidgets('dictate, undo, copy, and save as note work in new layout',
      (tester) async {
    tester.view.physicalSize = const Size(400, 850);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    SharedPreferences.setMockInitialValues({});

    String? copiedText;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copiedText = (call.arguments as Map)['text'] as String;
      }
      return null;
    });
    addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null));

    const speechChannel = MethodChannel('reading_sanctuary/reader_speech');
    messenger.setMockMethodCallHandler(speechChannel, (call) async {
      if (call.method == 'dictateQuestion') {
        return 'First dictated line';
      }
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(speechChannel, null));

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: VoiceWritingScreen()),
      ),
    );
    await tester.pumpAndSettle();

    // Enter title and dictate draft.
    await tester.enterText(find.byType(TextField).first, 'Morning idea');
    await tester.tap(find.text('Dictate'));
    await tester.pumpAndSettle();

    expect(find.text('First dictated line'), findsOneWidget);

    // Copy draft.
    await tester.tap(find.text('Copy'));
    await tester.pumpAndSettle();
    expect(copiedText, 'First dictated line');
    expect(find.text('Copied draft.'), findsOneWidget);

    // Save as note.
    await tester.tap(find.text('Save as note'));
    await tester.pumpAndSettle();
    expect(find.text('Saved to Read-aloud sources.'), findsOneWidget);

    final saved = await NarrationImportService().list();
    expect(saved, hasLength(1));
    expect(saved.single.title, 'Morning idea');
    expect(saved.single.text, 'First dictated line');

    // Undo restores empty draft.
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('First dictated line'), findsNothing);
  });
}
