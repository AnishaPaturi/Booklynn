import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:reading_sanctuary_app/features/book_details/widgets/edit_book_metadata_sheet.dart';
import 'package:reading_sanctuary_app/shared/models/book.dart';

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  testWidgets('metadata editor omits purchase and edition fields',
      (tester) async {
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
      currency: 'INR',
    );

    await tester.pumpWidget(ProviderScope(
      child:
          MaterialApp(home: Scaffold(body: EditBookMetadataSheet(book: book))),
    ));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Reading Timeline'),
      250,
      scrollable: find
          .descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();

    for (final field in [
      'Currency',
      'Acquisition Method',
      'Publisher',
      'ISBN'
    ]) {
      expect(find.text(field, skipOffstage: false), findsNothing);
    }
    expect(tester.takeException(), isNull);
  });
}
