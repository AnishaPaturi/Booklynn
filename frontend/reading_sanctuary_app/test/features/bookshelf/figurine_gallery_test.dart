import 'dart:ui' as ui;
import 'package:flutter_test/flutter_test.dart';
import 'package:reading_sanctuary_app/features/bookshelf/presentation/widgets/figurine_studio_modal.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('All 109 figures have distinct names and render distinct previews',
      () async {
    expect(figurinePresets.length, 109);
    expect(figurinePresets.map((f) => f.characterName).toSet().length, 109);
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
