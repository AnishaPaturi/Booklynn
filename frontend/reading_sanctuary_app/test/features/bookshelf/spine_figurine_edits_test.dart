import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reading_sanctuary_app/features/bookshelf/presentation/widgets/spine_crop_dialog.dart';
import 'package:reading_sanctuary_app/features/bookshelf/presentation/widgets/figurine_studio_modal.dart';

void main() {
  testWidgets('reference preview isolates draft until applied', (tester) async {
    FigurineSpec? result;
    const initial = FigurineSpec(characterName: 'Reader');
    await tester.pumpWidget(MaterialApp(
        home: Builder(
            builder: (context) => Scaffold(
                body: TextButton(
                    onPressed: () async {
                      result = await showDialog<FigurineSpec>(
                          context: context,
                          builder: (_) => const FigurineReferenceDialog(
                              original: initial, colors: [Color(0xff336699)]));
                    },
                    child: const Text('Open'))))));
    for (final action in ['Cancel', 'Apply']) {
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Eyes'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Use #336699'));
      await tester.pumpAndSettle();
      expect(result, isNull);
      await tester.tap(find.text(action));
      await tester.pumpAndSettle();
      if (action == 'Cancel') {
        expect(result, isNull);
      }
    }
    expect(result!.eyeColor, const Color(0xff336699));
    expect(result!.hairColor, initial.hairColor);
  });

  test('full jacket seams are detected in portrait and rotated input', () {
    final pixels = ByteData(200 * 300 * 4);
    expect(detectSpineEdges(pixels, 200, 300, 0), isNull);
    final turned = ByteData(200 * 300 * 4);
    for (var y = 0; y < 300; y++) {
      for (var x = 80; x < 120; x++) {
        pixels.setUint32((y * 200 + x) * 4, 0xeeeeeeff);
        turned.setUint32((x * 300 + y) * 4, 0xeeeeeeff);
      }
    }
    for (final quad in [
      detectSpineEdges(pixels, 200, 300, 0),
      detectSpineEdges(turned, 300, 200, 1)
    ]) {
      expect(quad, isNotNull);
      expect(quad!.first.dx, closeTo(.4, .01));
      expect(quad[1].dx, closeTo(.6, .01));
      expect(isConvexSpine(quad), isTrue);
      expect(isConvexSpine([quad[0], quad[2], quad[1], quad[3]]), isFalse);
    }
  });
  const original = FigurineSpec(
      characterName: 'Reader',
      heldAccessory: 'lantern',
      pose: 'LEANING',
      joints: {'Left knee': 15});
  test('sparse AI changes preserve unrelated controls', () {
    final edited = applyFigurinePatch(
        original,
        {
          'hairColor': '#123456',
          'targetTierIndex': 1,
          'joints': {'Right elbow': 35}
        },
        2);
    expect(edited.hairColor, const Color(0xff123456));
    expect(edited.pose, original.pose);
    expect(edited.heldAccessory, 'lantern');
    expect(edited.joints, {'Left knee': 15, 'Right elbow': 35});
    expect(edited.targetTierIndex, 1);
    expect(applyFigurinePatch(edited, {'heldAccessory': null}, 2).heldAccessory,
        isNull);
  });
  test('invalid operations reject the entire patch', () {
    for (final patch in <Map<String, dynamic>>[
      {'scale': 2},
      {'positionX': double.nan},
      {'pose': 'FLOAT'},
      {'targetTierIndex': 2},
      {'targetTierIndex': .5},
      {'hairColor': 'red'},
      {
        'joints': {'Left knee': 90}
      },
      {
        'joints': {'Tail': 1}
      }
    ]) {
      expect(
          () => applyFigurinePatch(original, patch, 2), throwsFormatException);
    }
  });
}
