import 'dart:ui' as ui;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reading_sanctuary_app/features/bookshelf/presentation/widgets/figurine_studio_modal.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('Rina Kent Universe appends 32 figures without moving saved artwork',
      () {
    expect(figurinePresets[108].characterName, 'Garrett Graham');
    final figures = figurinePresets.skip(109).take(32).toList();
    expect(figures.length, 32);
    expect(figures.first.characterName, 'Levi King');
    expect(figures[15].characterName, 'Killian Carson');
    expect(figures[16].characterName, 'Creighton King');
    expect(figures.last.characterName, 'Marcus Osborn');
    expect(figures.where((f) => f.bookTitle.contains('God of Fury')).length, 2);
  });

  testWidgets('21 historical mesh designs render and survive saving in order',
      (tester) async {
    const names = [
      'Mira',
      'Jasper',
      'Iris',
      'Rowan',
      'Noor',
      'Theo',
      'Lyra',
      'Kai',
      'Zara',
      'Finn'
    ];
    final originals = figurinePresets.skip(141);
    expect(originals.map((f) => f.characterName), [
      for (final house in ['Moonvale', 'Emberfall'])
        for (final name in names) '$name $house',
      'Mira Mosswood',
    ]);
    final hashes = <int>{};
    for (final figure in originals) {
      final saved = FigurineSpec.fromBackendMap(figure.toStorageJson());
      expect(saved.artwork, -1);
      expect(saved.characterName, figure.characterName);
      expect(saved.pose, figure.pose);
      expect(saved.heldAccessory, figure.heldAccessory);
      expect(saved.outfitColor, figure.outfitColor);
      await tester.pumpWidget(Center(child: RiggedFigurineWidget(spec: saved)));
      final painter =
          tester.widget<CustomPaint>(find.byType(CustomPaint)).painter!;
      final recorder = ui.PictureRecorder();
      painter.paint(ui.Canvas(recorder), const ui.Size(86, 110));
      final picture = recorder.endRecording();
      final image = picture.toImageSync(86, 110);
      final bytes = await tester.runAsync(() => image.toByteData());
      expect(hashes.add(Object.hashAll(bytes!.buffer.asUint8List())), isTrue,
          reason: saved.characterName);
      image.dispose();
      picture.dispose();
    }
  });

  test('162 unique names and 141 distinct illustrated previews', () async {
    expect(figurinePresets.length, 162);
    expect(figurinePresets.map((f) => f.characterName).toSet().length, 162);
    final hashes = <int>{};
    for (final figure in figurinePresets.take(141)) {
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
