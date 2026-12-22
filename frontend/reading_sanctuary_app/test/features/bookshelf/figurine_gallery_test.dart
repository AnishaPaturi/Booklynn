import 'dart:ui' as ui;
import 'package:flutter_test/flutter_test.dart';
import 'package:reading_sanctuary_app/features/bookshelf/presentation/widgets/figurine_studio_modal.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('Rina Kent Universe appends 32 figures without moving saved artwork',
      () {
    expect(figurinePresets[108].characterName, 'Garrett Graham');
    final figures = figurinePresets.skip(109).toList();
    expect(figures.length, 32);
    expect(figures.first.characterName, 'Levi King');
    expect(figures[15].characterName, 'Killian Carson');
    expect(figures[16].characterName, 'Creighton King');
    expect(figures.last.characterName, 'Marcus Osborn');
    expect(figures.where((f) => f.bookTitle.contains('God of Fury')).length, 2);
  });

  test('All 141 figures have distinct names and render distinct previews',
      () async {
    expect(figurinePresets.length, 141);
    expect(figurinePresets.map((f) => f.characterName).toSet().length, 141);
    final hashes = <int>{};
    for (final figure in figurinePresets) {
      final recorder = ui.PictureRecorder();
      final art = await CollectibleArt.load(figure.artwork);
      expect(art.strips.length, greaterThan(40));
      final saved = FigurineSpec.fromBackendMap(
          figure.copyWith(relief: true, rotationYDeg: 55).toStorageJson());
      expect(saved.artwork, figure.artwork);
      expect(saved.relief, isTrue);
      final canvas = ui.Canvas(recorder);
      art.paint(canvas, const ui.Size(102, 102), figure);
      canvas.translate(102, 0);
      art.paint(canvas, const ui.Size(102, 102), saved);
      final picture = recorder.endRecording();
      final image = await picture.toImage(204, 102);
      final bytes = (await image.toByteData())!.buffer.asUint8List();
      expect(hashes.add(Object.hashAll(bytes)), isTrue,
          reason: figure.characterName);
      image.dispose();
      picture.dispose();
    }
  });
}
