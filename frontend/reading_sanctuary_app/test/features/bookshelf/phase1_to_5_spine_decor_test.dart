import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:reading_sanctuary_app/core/network/api_client.dart';
import 'package:reading_sanctuary_app/features/bookshelf/application/cover_palette_service.dart';
import 'package:reading_sanctuary_app/features/bookshelf/application/r02_spine_service.dart';
import 'package:reading_sanctuary_app/features/bookshelf/data/models/decor_catalog.dart';
import 'package:reading_sanctuary_app/features/bookshelf/presentation/widgets/bookshelf_book_spine.dart';
import 'package:reading_sanctuary_app/features/bookshelf/presentation/widgets/shelf_decor_tray_sheet.dart';
import 'package:reading_sanctuary_app/features/bookshelf/presentation/widgets/spine_crop_dialog.dart';
import 'package:reading_sanctuary_app/shared/models/book.dart';
import 'package:shared_preferences/shared_preferences.dart';

Book _makeBook(
  String id, {
  String title = 'Test Book',
  String author = 'Author Name',
  int pages = 300,
  String? isbn,
  List<Color> coverColors = const [],
}) =>
    Book(
      id: id,
      title: title,
      author: author,
      genre: 'Fantasy',
      description: '',
      status: ReadingStatus.currentlyReading,
      progress: 0,
      pages: pages,
      isbn: isbn,
      formats: const [BookFormat.ebook],
      addedAt: DateTime(2026),
      coverColors: coverColors,
    );

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Phase 1 — Spines & Rainbow Hue Sort', () {
    test('spine width scales with book page count', () {
      final novella = _makeBook('b-thin', pages: 90);
      final epic = _makeBook('b-thick', pages: 880);
      expect(
        BookshelfBookSpine.widthFor(epic),
        greaterThan(BookshelfBookSpine.widthFor(novella) + 12),
      );
    });

    test('rainbow sort orders by HSL hue and separates neutrals', () {
      final red = _makeBook('r', coverColors: const [Color(0xFFE53935)]);
      final green = _makeBook('g', coverColors: const [Color(0xFF43A047)]);
      final blue = _makeBook('b', coverColors: const [Color(0xFF1E88E5)]);
      final white = _makeBook('w', coverColors: const [Color(0xFFFDFDFD)]);
      final black = _makeBook('k', coverColors: const [Color(0xFF121212)]);

      final books = [black, blue, white, green, red]
        ..sort(CoverPaletteService.compareForRainbow);

      expect(
        books.map((b) => b.id).toList(),
        equals(['r', 'g', 'b', 'w', 'k']),
      );
    });
  });

  group('Phase 2 — 30-Item Decor Catalog & Tray', () {
    test('has 30 unique catalog items and builds mixed book/decor slots', () {
      expect(DecorCatalog.items.length, 30);
      expect(DecorCatalog.items.map((e) => e.id).toSet().length, 30);

      final slots = ShelfDecorNotifier.buildShelfSlots(
        bookIds: const ['b1', 'b2', 'b3'],
        decor: const [
          PlacedShelfDecor(
            instanceId: 'd1',
            shelfId: 's1',
            assetId: 'monstera_pot',
            slotIndex: 1,
            scale: 0.9,
          ),
          PlacedShelfDecor(
            instanceId: 'd2',
            shelfId: 's1',
            assetId: 'moon_black_cat',
            slotIndex: 3,
            scale: 1.1,
          ),
        ],
      );

      expect(slots.length, 5);
      expect(slots[0].bookId, 'b1');
      expect(slots[1].isDecor, isTrue);
      expect(slots[1].assetId, 'monstera_pot');
      expect(slots[2].bookId, 'b2');
      expect(slots[3].bookId, 'b3');
      expect(slots[4].assetId, 'moon_black_cat');
    });

    testWidgets('ShelfDecorTraySheet places a decoration onto the active shelf',
        (tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: ShelfDecorTraySheet(
                shelfId: 'custom:s1',
                shelfTitle: 'Fantasy Nook',
                bookCount: 2,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Shelf Collectibles (192)'), findsOneWidget);
      expect(find.text('All (192)'), findsOneWidget);
      await tester.ensureVisible(find.text('Original Decor (30)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Original Decor (30)'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Plants'),
        200,
        scrollable: find
            .byWidgetPredicate(
              (widget) =>
                  widget is Scrollable &&
                  widget.axisDirection == AxisDirection.right,
            )
            .last,
      );
      await tester.ensureVisible(find.text('Plants'));
      await tester.pumpAndSettle();
      expect(find.text('Plants').hitTestable(), findsOneWidget);
      await tester.tap(find.text('Plants'));
      await tester.pumpAndSettle();
      expect(find.text('Monstera Pot'), findsOneWidget);

      await tester.tap(find.text('Monstera Pot'));
      await tester.pumpAndSettle();
      expect(find.text('Currently on this shelf (1)'), findsOneWidget);
    });
  });

  group('Phase 3 — 4-Corner Perspective Spine Warp', () {
    test('solves planar homography onto an angled trapezoidal quad', () {
      const quad = [
        Offset(0.25, 0.08), // TL
        Offset(0.62, 0.05), // TR
        Offset(0.74, 0.92), // BR
        Offset(0.30, 0.95), // BL
      ];
      final h = SpinePerspectiveMath.solveHomography(quad);
      expect(h, isNotNull);

      final mappedTL = SpinePerspectiveMath.project(h!, 0, 0);
      final mappedTR = SpinePerspectiveMath.project(h, 1, 0);
      final mappedBR = SpinePerspectiveMath.project(h, 1, 1);
      final mappedBL = SpinePerspectiveMath.project(h, 0, 1);

      expect(mappedTL.dx, closeTo(quad[0].dx, 1e-4));
      expect(mappedTL.dy, closeTo(quad[0].dy, 1e-4));
      expect(mappedTR.dx, closeTo(quad[1].dx, 1e-4));
      expect(mappedTR.dy, closeTo(quad[1].dy, 1e-4));
      expect(mappedBR.dx, closeTo(quad[2].dx, 1e-4));
      expect(mappedBR.dy, closeTo(quad[2].dy, 1e-4));
      expect(mappedBL.dx, closeTo(quad[3].dx, 1e-4));
      expect(mappedBL.dy, closeTo(quad[3].dy, 1e-4));
    });

    testWidgets('SpineCropDialog warps 4-corner selection to PNG bytes',
        (tester) async {
      final image = await tester.runAsync(() async {
        final rec = ui.PictureRecorder();
        final canvas = Canvas(rec);
        canvas.drawRect(
          const Rect.fromLTWH(0, 0, 240, 480),
          Paint()..color = const Color(0xFF472C9E),
        );
        final pic = rec.endRecording();
        try {
          return await pic.toImage(240, 480);
        } finally {
          pic.dispose();
        }
      });
      addTearDown(image!.dispose);

      List<int>? output;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (ctx) => TextButton(
              onPressed: () async {
                output = await showDialog<List<int>>(
                  context: ctx,
                  builder: (_) => SpineCropDialog(image: image),
                );
              },
              child: const Text('Crop Spine'),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Crop Spine'));
      await tester.pumpAndSettle();
      expect(find.text('4-Corner'), findsOneWidget);

      final lighting = tester.widget<Slider>(find.byType(Slider));
      expect(lighting.onChanged, isNotNull,
          reason: 'Lighting must be enabled before cropping');
      lighting.onChanged!(.1);
      await tester.pump();
      await tester.tap(find.text('Crop'));
      await tester.pump();
      // GPU readback and PNG encoding run outside the fake widget clock.
      for (var i = 0; i < 200 && output == null; i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 25)));
        await tester.pump(const Duration(milliseconds: 50));
      }

      expect(output, isNotNull);
      expect(output!.length, greaterThan(100));
      await tester.runAsync(() async {
        final codec =
            await ui.instantiateImageCodec(Uint8List.fromList(output!));
        final frame = await codec.getNextFrame();
        try {
          final image = frame.image;
          final data =
              await image.toByteData(format: ui.ImageByteFormat.rawRgba);
          final at = 4 * ((image.height ~/ 2) * image.width + image.width ~/ 2);
          expect(data!.getUint8(at), closeTo(0x47 * 1.1, 2));
          expect(data.getUint8(at + 2), closeTo(0x9e * 1.1, 2));
        } finally {
          frame.image.dispose();
          codec.dispose();
        }
      });
    });
  });

  group('Phase 4 & 5 — ISBN Privacy Sharing & Scan Filtering', () {
    test('validates ISBN-10 and ISBN-13 checksums', () {
      expect(
        R02SpineService.normalizeValidIsbn('978-1-63557-556-9'),
        '9781635575569',
      );
      expect(
        R02SpineService.normalizeValidIsbn('0-439-42089-X'),
        '043942089X',
      );
      expect(R02SpineService.normalizeValidIsbn('978-1-63557-556-0'), isNull);
    });

    test('native storage never shares spine images even with legacy opt-in',
        () async {
      var networkCalled = false;
      final client = MockClient((req) async {
        networkCalled = true;
        return http.Response('{"shared":true}', 200);
      });
      final service = R02SpineService(
        apiClient: ApiClient(
          baseUrl: 'http://localhost:8080/api/v1',
          tokenProvider: () => 'tok',
        ),
        httpClient: client,
      );
      final book = _makeBook('b1', isbn: '9781635575569');
      for (final optIn in [false, true]) {
        final shared = await service.shareSpineToCatalogue(
          book: book,
          imageBytes: Uint8List.fromList([1, 2, 3, 4]),
          optInConfirmed: optIn,
        );
        expect(shared, isFalse);
      }
      expect(networkCalled, isFalse);
    });

    test('filters out document scans from Wikimedia Commons results', () async {
      final mockClient = MockClient((req) async {
        if (req.url.host == 'commons.wikimedia.org') {
          return http.Response(
            jsonEncode({
              'query': {
                'pages': {
                  '1': {
                    'title': 'File:ACOTAR_archive.org_scan_title_page.pdf',
                    'imageinfo': [
                      {
                        'url':
                            'https://upload.wikimedia.org/wikipedia/commons/a/ab/ACOTAR_scan.pdf',
                        'mime': 'application/pdf',
                        'extmetadata': {
                          'ImageDescription': {'value': 'Title page scan'}
                        },
                      }
                    ],
                  },
                  '2': {
                    'title':
                        'File:A_Court_of_Thorns_and_Roses_Sarah_J_Maas_spine.jpg',
                    'imageinfo': [
                      {
                        'thumburl':
                            'https://upload.wikimedia.org/wikipedia/commons/thumb/c/cd/ACOTAR_spine.jpg/300px-ACOTAR_spine.jpg',
                        'mime': 'image/jpeg',
                        'extmetadata': {
                          'ImageDescription': {
                            'value':
                                'Hardcover spine of A Court of Thorns and Roses by Sarah J. Maas'
                          }
                        },
                      }
                    ],
                  },
                },
              },
            }),
            200,
          );
        }
        return http.Response('[]', 200);
      });

      final service = R02SpineService(httpClient: mockClient);
      final book = _makeBook(
        'acotar',
        title: 'A Court of Thorns and Roses',
        author: 'Sarah J. Maas',
      );
      final candidates = await service.discoverVerifiedSpines(book);
      expect(candidates.length, 1);
      expect(candidates.first.imageUrl, contains('ACOTAR_spine.jpg'));
      expect(candidates.first.editionVerified, isFalse);
      expect(candidates.first.matchedIsbn, isNull);
    });
  });
}
