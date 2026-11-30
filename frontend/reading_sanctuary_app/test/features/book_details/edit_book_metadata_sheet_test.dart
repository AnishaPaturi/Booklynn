import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:reading_sanctuary_app/features/book_details/widgets/edit_book_metadata_sheet.dart';
import 'package:reading_sanctuary_app/shared/models/book.dart';

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  for (final (saved, expected) in [
    ('INR', 'INR'),
    ('₹', 'INR'),
    ('CAD', 'CAD')
  ]) {
    testWidgets('metadata editor opens with currency $saved', (tester) async {
      final book = Book(
        id: 'book',
        title: 'The Hunter',
        author: 'L.J. Shen',
        genre: '',
        description: '',
        status: ReadingStatus.wantToRead,
        progress: 0,
        pages: 100,
        formats: const [],
        addedAt: DateTime(2026),
        coverColors: const [],
        currency: saved,
      );

      await tester.pumpWidget(ProviderScope(
        child: MaterialApp(
            home: Scaffold(body: EditBookMetadataSheet(book: book))),
      ));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Currency'),
        250,
        scrollable: find
            .descendant(
              of: find.byType(ListView),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.pumpAndSettle();

      final fields = tester.widgetList<DropdownButtonFormField<String>>(
        find.byType(DropdownButtonFormField<String>, skipOffstage: false),
      );
      expect(fields.map((field) => field.initialValue), contains(expected));
      expect(tester.takeException(), isNull);
    });
  }
}
