import 'package:flutter/material.dart';
import 'package:reading_sanctuary_app/core/widgets/clay_components.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reading_sanctuary_app/features/home/presentation/widgets/reader_sidebar.dart';
import 'package:reading_sanctuary_app/features/journal/presentation/journal_screen.dart';
import 'package:reading_sanctuary_app/shared/models/book.dart';
import 'package:reading_sanctuary_app/shared/services/book_repository.dart';
import 'package:reading_sanctuary_app/shared/services/providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  Widget wrapScreen({
    bool openNew = false,
    Size size = const Size(412, 892),
    List<Book>? books,
  }) {
    final repo = MockBookRepository(
      books ??
          [
            Book(
              id: 'b1',
              title: 'The Hunter',
              author: 'L.J. Shen',
              genre: 'Romance',
              description: 'Boston Belles, Book 1',
              status: ReadingStatus.currentlyReading,
              progress: 0.4,
              pages: 400,
              formats: const [BookFormat.ebook],
              addedAt: DateTime(2026, 11, 27),
              coverColors: const [Color(0xFF4B2E94), Color(0xFF2B1C47)],
            ),
          ],
    );

    return ProviderScope(
      overrides: [
        bookRepositoryProvider.overrideWithValue(repo),
      ],
      child: MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(size: size),
          child: JournalScreen(openNew: openNew),
        ),
      ),
    );
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('JournalScreen', () {
    testWidgets('renders Reading Journal header, search bar, empty state, and New Entry button',
        (tester) async {
      tester.view.physicalSize = const Size(412, 892);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(wrapScreen());
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();

      expect(find.text('Reading Journal'), findsOneWidget);
      expect(find.byType(ClayBottomNav), findsNothing);
      expect(
        find.text('Search your thoughts, book titles...'),
        findsOneWidget,
      );
      expect(find.widgetWithText(ChoiceChip, 'Completed books'), findsOneWidget);
      expect(tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Completed books')).selected, isTrue);
      await tester.tap(find.text('Personal notes'));
      await tester.pumpAndSettle();
      expect(find.text('No journal entries yet'), findsOneWidget);
      expect(find.text('New Entry'), findsOneWidget);
      expect(find.byIcon(Icons.menu_rounded), findsOneWidget);
      expect(find.byIcon(Icons.add_rounded), findsOneWidget);
    });

    testWidgets('opens New Journal Entry dialog and saves a new entry',
        (tester) async {
      tester.view.physicalSize = const Size(412, 892);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(wrapScreen());
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();

      await tester.tap(find.text('New Entry'));
      await tester.pumpAndSettle();

      expect(find.text('New Journal Entry'), findsOneWidget);
      expect(
        find.text('Entry Title (e.g. Chapter 4 Thoughts)'),
        findsOneWidget,
      );
      expect(find.text('The Hunter'), findsOneWidget);
      expect(find.text('Mood:'), findsOneWidget);
      expect(find.text('Inspiring'), findsOneWidget);
      expect(find.text('Cancel'), findsOneWidget);
      expect(find.text('Save'), findsOneWidget);

      await tester.enterText(
        find.widgetWithText(TextField, 'Entry Title (e.g. Chapter 4 Thoughts)'),
        'Chapter 4 Reflection',
      );
      await tester.enterText(
        find.widgetWithText(
          TextField,
          'What are you thinking? Key takeaways, favourite quotes, or emotional reactions...',
        ),
        'Such a gripping turning point in the story.',
      );

      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(find.text('New Journal Entry'), findsNothing);
      expect(find.text('Chapter 4 Reflection'), findsOneWidget);
      expect(
        find.text('Such a gripping turning point in the story.'),
        findsOneWidget,
      );
    });

    testWidgets('renders sidebar on wide screen', (tester) async {
      tester.view.physicalSize = const Size(1100, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(wrapScreen(size: const Size(1100, 900)));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();

      expect(find.byType(ReaderSidebar), findsOneWidget);
      expect(find.byIcon(Icons.menu_rounded), findsNothing);
    });
  });
}
