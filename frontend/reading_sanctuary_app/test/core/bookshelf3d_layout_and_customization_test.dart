import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reading_sanctuary_app/core/bookshelf3d/bookshelf3d.dart';
import 'package:reading_sanctuary_app/features/bookshelf/data/models/bookshelf_model.dart';
import 'package:reading_sanctuary_app/shared/models/book.dart';

Book _makeBook(
  int index, {
  ReadingStatus status = ReadingStatus.currentlyReading,
  int pages = 320,
  double progress = 0.30,
  DateTime? completionDate,
  List<DateTime> rereadCompletions = const [],
}) {
  return Book(
    id: 'book-$index',
    title: 'Volume ${_padded(index)} of Reading',
    author: 'Author ${index % 7}',
    genre: index.isEven ? 'Fiction' : 'History',
    description: 'Sample description for volume $index',
    pages: pages,
    progress: progress,
    status: status,
    formats: const [BookFormat.ebook],
    addedAt: DateTime(2025, 1, 1),
    coverColors: [
      Color(0xFF2E3A59 + (index * 417) % 0x00555555),
      const Color(0xFF1A1426),
    ],
    completionDate: completionDate,
    rereadCompletions: rereadCompletions,
  );
}

String _padded(int v) => v.toString().padLeft(2, '0');

void main() {
  group('VirtualBookSpec & non-duplicating projection', () {
    test('projects authoritative Book without copying files or inflating size', () {
      final book = Book(
        id: 'b-auth-1',
        title: 'The Shadow of the Wind',
        author: 'Carlos Ruiz Zafón',
        genre: 'Literary Fiction',
        description: 'A literary mystery set in Barcelona.',
        pages: 487,
        progress: 0.5,
        status: ReadingStatus.currentlyReading,
        formats: const [BookFormat.ebook],
        addedAt: DateTime(2025, 1, 1),
        coverImageUrl: '/api/books/b-auth-1/cover',
        hasCover: true,
        coverColors: const [Color(0xFF3E2D4C)],
        rereadCompletions: [DateTime(2024, 5, 1), DateTime(2025, 2, 10)],
      );

      final spec = VirtualBookSpec.fromBook(
        book,
        baseUrl: 'https://api.example.com',
      );

      expect(spec.bookId, 'b-auth-1');
      expect(spec.editionKey, isNotEmpty);
      expect(spec.coverImageUrl, 'https://api.example.com/api/books/b-auth-1/cover');
      expect(spec.hasBookmark, isTrue);
      expect(spec.bookmarkFraction, closeTo(0.5, 0.001));
      expect(spec.heightM, inInclusiveRange(0.185, 0.275));
      expect(spec.thicknessM, inInclusiveRange(0.022, 0.058));
      expect(spec.rereadCount, 2);
    });
  });

  group('ShelfArrangementConfig & Neon storage sizing', () {
    test('serializes compact JSON and round-trips through BookshelfModel', () {
      const config = ShelfArrangementConfig(
        material: ShelfMaterialPreset.sageGreen,
        structure: ShelfStructurePreset.modular,
        lighting: ShelfLightingPreset.warmReadingLamp,
        arrangementMode: BookArrangementMode.manual,
        sortBy: ShelfSortCriterion.author,
        manualPlacements: [
          BookPlacementSpec(
            bookId: 'book-1',
            compartmentIndex: 0,
            orderIndex: 0,
            orientation: BookDisplayOrientation.coverFacing,
          ),
          BookPlacementSpec(
            bookId: 'book-2',
            compartmentIndex: 0,
            orderIndex: 1,
            orientation: BookDisplayOrientation.stacked,
          ),
        ],
        version: 3,
      );

      final encoded = config.toJsonString();
      final model = BookshelfModel(
        id: 'shelf-1',
        name: 'Favorites',
        arrangementConfig: encoded,
      );

      final jsonRoundTrip = BookshelfModel.fromJson(model.toJson());
      final restored = ShelfArrangementConfig.fromBookshelfModel(jsonRoundTrip);

      expect(restored.material, ShelfMaterialPreset.sageGreen);
      expect(restored.structure, ShelfStructurePreset.modular);
      expect(restored.lighting, ShelfLightingPreset.warmReadingLamp);
      expect(restored.arrangementMode, BookArrangementMode.manual);
      expect(restored.sortBy, ShelfSortCriterion.author);
      expect(restored.version, 3);
      expect(restored.manualPlacements.length, 2);
      expect(
        restored.manualPlacements.first.orientation,
        BookDisplayOrientation.coverFacing,
      );
      expect(
        restored.manualPlacements[1].orientation,
        BookDisplayOrientation.stacked,
      );
      expect(config.estimatedStorageBytes, lessThan(300));
    });

    test('infers legacy styling when arrangementConfig is null', () {
      const legacy = BookshelfModel(
        id: 'legacy-1',
        name: 'Warm Oak',
        backgroundStyle: 'parchment',
        layoutStyle: 'gallery',
      );

      final restored = ShelfArrangementConfig.fromBookshelfModel(legacy);
      expect(restored.material, ShelfMaterialPreset.warmCream);
      expect(restored.arrangementMode, BookArrangementMode.frontCoverFacing);
      expect(const ShelfArrangementConfig().estimatedStorageBytes, lessThan(140));
    });
  });

  group('ShelfLayoutEngine physical placement & collision safety', () {
    test('places upright books inside compartments without collisions', () {
      final specs = List.generate(
        15,
        (i) => VirtualBookSpec.fromBook(_makeBook(i)),
      );
      final layout = ShelfLayoutEngine.compute(
        books: specs,
        config: const ShelfArrangementConfig(
          arrangementMode: BookArrangementMode.automatic,
        ),
      );

      expect(layout.placements.length, 15);
      expect(layout.hasCollisions(), isFalse);
      expect(layout.totalBays, greaterThanOrEqualTo(1));
    });

    test('supports front-cover display and horizontal stacking cleanly', () {
      final specs = List.generate(
        12,
        (i) => VirtualBookSpec.fromBook(_makeBook(i, pages: 200 + i * 30)),
      );

      final coverLayout = ShelfLayoutEngine.compute(
        books: specs,
        config: const ShelfArrangementConfig(
          arrangementMode: BookArrangementMode.frontCoverFacing,
        ),
      );
      expect(coverLayout.placements.length, 12);
      expect(coverLayout.hasCollisions(), isFalse);
      expect(
        coverLayout.placements.every(
          (p) => p.orientation == BookDisplayOrientation.coverFacing,
        ),
        isTrue,
      );

      final stackedLayout = ShelfLayoutEngine.compute(
        books: specs,
        config: const ShelfArrangementConfig(
          arrangementMode: BookArrangementMode.horizontalStacks,
        ),
      );
      expect(stackedLayout.placements.length, 12);
      expect(stackedLayout.hasCollisions(), isFalse);
      expect(
        stackedLayout.placements.every(
          (p) => p.orientation == BookDisplayOrientation.stacked,
        ),
        isTrue,
      );
    });

    test('expands bays automatically for large 120-book collections with zero drops', () {
      final specs = List.generate(
        120,
        (i) => VirtualBookSpec.fromBook(_makeBook(i, pages: 260 + (i % 6) * 80)),
      );

      final layout = ShelfLayoutEngine.compute(
        books: specs,
        config: const ShelfArrangementConfig(),
      );

      expect(layout.placements.length, 120);
      expect(layout.totalBays, greaterThan(1));
      expect(layout.hasCollisions(), isFalse);
    });

    test('honors manual orientation mixes and all sort criteria cleanly', () {
      final books = List.generate(
        8,
        (i) => VirtualBookSpec.fromBook(
          _makeBook(
            i,
            status: ReadingStatus.values[i % 4],
            completionDate: DateTime(2025, 1 + i, 1),
          ),
        ),
      );

      final manualLayout = ShelfLayoutEngine.compute(
        books: books,
        config: const ShelfArrangementConfig(
          arrangementMode: BookArrangementMode.manual,
          manualPlacements: [
            BookPlacementSpec(
              bookId: 'book-2',
              compartmentIndex: 0,
              orderIndex: 0,
              orientation: BookDisplayOrientation.leaning,
            ),
            BookPlacementSpec(
              bookId: 'book-0',
              compartmentIndex: 0,
              orderIndex: 1,
              orientation: BookDisplayOrientation.stacked,
            ),
            BookPlacementSpec(
              bookId: 'book-1',
              compartmentIndex: 1,
              orderIndex: 0,
              orientation: BookDisplayOrientation.coverFacing,
            ),
          ],
        ),
      );

      expect(manualLayout.placements.length, 8);
      expect(manualLayout.hasCollisions(), isFalse);
      expect(manualLayout.placements.first.spec.bookId, 'book-2');
      expect(
        manualLayout.placements.first.orientation,
        BookDisplayOrientation.leaning,
      );

      for (final criterion in ShelfSortCriterion.values) {
        final sorted = ShelfLayoutEngine.compute(
          books: books,
          config: ShelfArrangementConfig(sortBy: criterion),
        );
        expect(sorted.placements.length, 8);
        expect(sorted.hasCollisions(), isFalse);
      }
    });
  });
}
