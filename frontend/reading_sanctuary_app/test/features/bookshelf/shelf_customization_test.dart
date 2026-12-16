import 'package:flutter_test/flutter_test.dart';
import 'package:reading_sanctuary_app/features/bookshelf/data/models/bookshelf_model.dart';
import 'package:reading_sanctuary_app/features/bookshelf/data/models/shelf_customization.dart';

void main() {
  test('ShelfArrangementConfig serializes compact JSON and round-trips through BookshelfModel', () {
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
        ),
      ],
    );

    final encoded = config.toJsonString();
    final model = BookshelfModel(
      id: 'shelf-1',
      name: 'Reading List',
      arrangementConfig: encoded,
    );
    final restored = ShelfArrangementConfig.fromBookshelfModel(model);

    expect(restored.material, ShelfMaterialPreset.sageGreen);
    expect(restored.structure, ShelfStructurePreset.modular);
    expect(restored.lighting, ShelfLightingPreset.warmReadingLamp);
    expect(restored.arrangementMode, BookArrangementMode.manual);
    expect(restored.sortBy, ShelfSortCriterion.author);
    expect(restored.manualPlacements, hasLength(2));
    expect(restored.manualPlacements.first.bookId, 'book-1');
  });
}
