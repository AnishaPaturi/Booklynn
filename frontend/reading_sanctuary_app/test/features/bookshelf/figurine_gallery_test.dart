import 'dart:ui' as ui;
import 'package:flutter_test/flutter_test.dart';
import 'package:reading_sanctuary_app/features/bookshelf/presentation/widgets/figurine_studio_modal.dart';

void main() {
  test('All 100 figures have distinct names and render distinct previews', () async {
    expect(figurinePresets.length, 100);
    expect(figurinePresets.map((f) => f.characterName).toSet().length, 100);
    final hashes = <int>{};
    for (final figure in figurinePresets) {
      final recorder = ui.PictureRecorder();
      paintShelfFigure(ui.Canvas(recorder), const ui.Size(102, 102), figure);
      final picture = recorder.endRecording();
      final image = await picture.toImage(102, 102);
      final bytes = (await image.toByteData())!.buffer.asUint8List();
      expect(hashes.add(Object.hashAll(bytes)), isTrue, reason: figure.characterName);
      image.dispose();
      picture.dispose();
    }
  });
}
