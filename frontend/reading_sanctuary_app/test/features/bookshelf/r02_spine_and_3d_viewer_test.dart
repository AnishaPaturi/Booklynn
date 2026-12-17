import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:reading_sanctuary_app/features/bookshelf/application/r02_spine_service.dart';
import 'package:reading_sanctuary_app/features/bookshelf/presentation/widgets/book_3d_viewer_modal.dart';
import 'package:reading_sanctuary_app/features/bookshelf/presentation/widgets/figurine_studio_modal.dart';
import 'package:reading_sanctuary_app/shared/models/book.dart';

Book _makeBook(String title, String author) => Book(
      id: title.toLowerCase().replaceAll(' ', '_'),
      title: title,
      author: author,
      genre: 'Romance',
      description: 'Test edition for $title by $author',
      status: ReadingStatus.wantToRead,
      progress: 0.0,
      pages: 380,
      formats: const [BookFormat.ebook],
      addedAt: DateTime(2026, 1, 1),
      coverColors: const [Color(0xFF6B52CB), Color(0xFF281B45)],
    );

void main() {
  testWidgets('R02 pipeline Stage D generates valid PNG spines for all 8 test titles',
      (tester) async {
    final service = R02SpineService();
    const titles = [
      ('Twisted Love', 'Ana Huang'),
      ('Terms and Conditions', 'Lauren Asher'),
      ('Delicate', 'Catherine Cowles'),
      ('Defy Me', 'Tahereh Mafi'),
      ('Pen', 'J.T. Geissinger'),
      ('Curve Ball', 'A.K. Landow'),
      ('Bone Year', "Ashley R. O'Donovan"),
      ('God of Fury', 'Rina Kent'),
    ];
    for (final (title, author) in titles) {
      final png = await tester.runAsync(
          () => service.generateDesignedSpine(_makeBook(title, author)));
      expect(png, isNotNull);
      expect(png!.length, greaterThan(500),
          reason: 'Expected valid PNG spine for $title');
    }
  });

  testWidgets('Book3dViewerModal renders interactive 3D faces, binding toggle, and Details button',
      (tester) async {
    final book = _makeBook('Bone Year', "Ashley R. O'Donovan");
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Book3dViewerModal(book: book),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Hardcover'), findsOneWidget);
    expect(find.text('Details'), findsOneWidget);
    expect(find.byIcon(Icons.center_focus_strong_rounded), findsOneWidget);
  });

  testWidgets('RiggedFigurineWidget renders articulated figurine poses',
      (tester) async {
    for (final pose in const [
      'STANDING',
      'SITTING_EDGE',
      'SITTING_BOOK_STACK',
      'DANGLING_LEGS',
      'LEANING',
    ]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: RiggedFigurineWidget(
                spec: FigurineSpec(
                  characterName: 'Reader Figurine',
                  pose: pose,
                  heldAccessory: 'open_book',
                ),
              ),
            ),
          ),
        ),
      );
      expect(find.byType(RiggedFigurineWidget), findsOneWidget);
    }
  });
}
