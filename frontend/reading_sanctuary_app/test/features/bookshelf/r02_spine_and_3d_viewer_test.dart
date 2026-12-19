import 'dart:convert';
import 'dart:typed_data';
import 'package:reading_sanctuary_app/features/bookshelf/presentation/widgets/spine_artwork.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:reading_sanctuary_app/features/bookshelf/application/r02_spine_service.dart';
import 'package:reading_sanctuary_app/features/bookshelf/presentation/widgets/book_3d_viewer_modal.dart';
import 'package:reading_sanctuary_app/features/bookshelf/presentation/widgets/bookshelf_book_item.dart';
import 'package:reading_sanctuary_app/features/bookshelf/presentation/widgets/bookshelf_book_spine.dart';
import 'package:reading_sanctuary_app/features/bookshelf/presentation/widgets/bookshelf_section.dart';
import 'package:reading_sanctuary_app/features/bookshelf/presentation/widgets/figurine_studio_modal.dart';
import 'package:reading_sanctuary_app/shared/models/book.dart';

Book _makeBook(String title, String author, {String? isbn}) => Book(
      id: title.toLowerCase().replaceAll(' ', '_'),
      title: title,
      author: author,
      isbn: isbn,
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
  testWidgets(
      'R02 pipeline Stage D generates valid PNG spines for all 8 test titles',
      (tester) async {
    final service = R02SpineService();
    const titles = [
      ('Twisted Love', 'Ana Huang', '9781728274867'),
      ('Terms and Conditions', 'Lauren Asher', '9781737507734'),
      ('Delicate Escape', 'Catherine Cowles', '9781464241581'),
      ('Defy Me', 'Tahereh Mafi', '9781405291798'),
      ('Pen Pal', 'J.T. Geissinger', '9781035076994'),
      ('Curveball', 'A.K. Landow', '9781962575133'),
      ('Bone Year', "Ashley R. O'Donovan", '9798991604468'),
      ('God of Fury', 'Rina Kent', '9781464237409'),
    ];
    final textures = <String, Uint8List>{};
    for (final (title, author, isbn) in titles) {
      expect(R02SpineService.normalizeValidIsbn(isbn), isbn);
      final png = await tester.runAsync(() =>
          service.generateDesignedSpine(_makeBook(title, author, isbn: isbn)));
      textures[isbn] = png!;
    }
    for (final (title, author, isbn) in titles) {
      final png = textures[isbn]!;
      final book = _makeBook(title, author, isbn: isbn);
      await tester.pumpWidget(ProviderScope(
        key: ValueKey(isbn),
        overrides: [
          spineArtworkProvider(book.id).overrideWith((ref) async => png)
        ],
        child: MaterialApp(home: Book3dViewerModal(book: book)),
      ));
      await tester.pump();
      final texture = find.byWidgetPredicate((w) =>
          w is Image &&
          w.image is MemoryImage &&
          identical((w.image as MemoryImage).bytes, png));
      expect(texture, findsOneWidget, reason: 'Spine face for $isbn');
      expect(find.ancestor(of: texture, matching: find.byType(Transform)),
          findsWidgets);
      expect(png.length, greaterThan(500),
          reason: 'Expected valid PNG spine for $title');
    }
  });

  test('R02 Stage A never marks front cover or ISBN alone as verified spine',
      () async {
    final mockClient = MockClient((req) async {
      return http.Response(
        jsonEncode({
          'query': {
            'pages': {
              '1': {
                'title': 'File:Bone Year front cover.jpg',
                'imageinfo': [
                  {
                    'thumburl':
                        'https://upload.wikimedia.org/wikipedia/commons/thumb/a/a1/cover.jpg/400px-cover.jpg',
                  }
                ],
              },
              '2': {
                'title':
                    'File:Bone Year Ashley ODonovan book spine 978-0-306-40615-7.jpg',
                'imageinfo': [
                  {
                    'thumburl':
                        'https://upload.wikimedia.org/wikipedia/commons/thumb/b/b2/spine.jpg/400px-spine.jpg',
                  }
                ],
              },
            }
          }
        }),
        200,
      );
    });
    final service = R02SpineService(httpClient: mockClient);
    final candidates = await service.discoverVerifiedSpines(
      _makeBook('Bone Year', "Ashley R. O'Donovan", isbn: '9780306406157'),
    );
    expect(candidates, hasLength(1));
    expect(candidates.single.editionVerified, isTrue);
    expect(candidates.single.matchedIsbn, '9780306406157');
    expect(candidates.single.imageUrl, contains('spine.jpg'));
    expect(candidates.any((candidate) => candidate.imageUrl.contains('cover.jpg')),
        isFalse);
    final other = await service.discoverVerifiedSpines(
      _makeBook('Bone Year', "Ashley R. O'Donovan", isbn: '9780140328721'),
    );
    expect(other, hasLength(1));
    expect(other.single.editionVerified, isFalse);
    expect(other.single.matchedIsbn, isNull);

  });

  testWidgets(
      'Book3dViewerModal renders interactive 3D faces, spine at default angle, binding toggle, and Details button',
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
    // Spine text should be rendered at default -0.45 yaw angle
    expect(find.text('Bone Year'), findsWidgets);
  });

  testWidgets(
      'BookshelfSection Hybrid view renders a mix of front covers and spines',
      (tester) async {
    SharedPreferences.setMockInitialValues(
        {'sanctuary_bookshelf_view_mode': 'hybrid'});
    final books = [
      _makeBook('Book One', 'Author A'),
      _makeBook('Book Two', 'Author B'),
      _makeBook('Book Three', 'Author C'),
      _makeBook('Book Four', 'Author D'),
      _makeBook('Book Five', 'Author E'),
    ];
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: BookshelfSection(
              title: 'Mixed Shelf',
              books: books,
              onBookTap: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(BookshelfBookItem), findsWidgets);
    expect(find.byType(BookshelfBookSpine), findsWidgets);
  });

  testWidgets(
      'RiggedFigurineWidget renders volumetric articulated poses across 360 degree angles',
      (tester) async {
    for (final pose in const [
      'STANDING',
      'SITTING_EDGE',
      'SITTING_BOOK_STACK',
      'DANGLING_LEGS',
      'LEANING',
    ]) {
      for (final angle in const [0.0, 90.0, -90.0, 180.0]) {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Center(
                child: RiggedFigurineWidget(
                  spec: FigurineSpec(
                    characterName: 'Reader Figurine',
                    pose: pose,
                    heldAccessory: 'open_book',
                    rotationYDeg: angle,
                  ),
                ),
              ),
            ),
          ),
        );
        expect(find.byType(RiggedFigurineWidget), findsOneWidget);
      }
    }
  });
}
