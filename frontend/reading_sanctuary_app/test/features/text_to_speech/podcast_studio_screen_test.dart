import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reading_sanctuary_app/features/text_to_speech/presentation/screens/podcast_studio_screen.dart';

void main() {
  testWidgets('renders clay Podcast studio fields, dropdowns, and primary CTA',
      (tester) async {
    tester.view.physicalSize = const Size(400, 850);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: PodcastStudioScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byTooltip('Open menu'), findsOneWidget);
    expect(find.byTooltip('Back'), findsOneWidget);
    expect(find.text('Podcast studio'), findsOneWidget);
    expect(find.text('Episode topic'), findsOneWidget);
    expect(find.text('Format'), findsOneWidget);
    expect(find.text('Conversation'), findsOneWidget);
    expect(find.text('Depth'), findsOneWidget);
    expect(find.text('Overview'), findsOneWidget);
    expect(find.text('Generate episode'), findsOneWidget);
  });

  testWidgets('allows changing format/depth and validates empty topic',
      (tester) async {
    tester.view.physicalSize = const Size(400, 850);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: PodcastStudioScreen()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Conversation'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Debate').last);
    await tester.pumpAndSettle();
    expect(find.text('Debate'), findsOneWidget);

    await tester.tap(find.text('Overview'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Deeper discussion').last);
    await tester.pumpAndSettle();
    expect(find.text('Deeper discussion'), findsOneWidget);

    await tester.tap(find.text('Generate episode'));
    await tester.pumpAndSettle();
    expect(find.text('Enter a topic to generate an episode.'), findsOneWidget);
  });

  testWidgets('renders supplied book title instead of topic input',
      (tester) async {
    tester.view.physicalSize = const Size(400, 850);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: PodcastStudioScreen(title: 'The Midnight Library'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('The Midnight Library'), findsOneWidget);
    expect(find.text('Episode topic'), findsNothing);
  });
}
