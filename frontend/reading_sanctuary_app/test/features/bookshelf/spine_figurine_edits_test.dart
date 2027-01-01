import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:reading_sanctuary_app/core/network/api_client.dart';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reading_sanctuary_app/features/bookshelf/presentation/widgets/spine_crop_dialog.dart';
import 'package:reading_sanctuary_app/features/bookshelf/presentation/widgets/figurine_studio_modal.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('move one duplicate across shelves and delete only its placement', () async {
    SharedPreferences.setMockInitialValues({});
    final rows = [
      {'id': 'one', 'shelf_id': 'system:all', 'character_name': 'Same'},
      {'id': 'two', 'shelf_id': 'system:all', 'character_name': 'Same'},
    ];
    final api = ApiClient(
      baseUrl: 'https://example.invalid',
      tokenProvider: () => 'fixture',
      client: MockClient((request) async {
        if (request.method == 'DELETE') {
          expect(request.url.path, endsWith('/figurines/one'));
          rows.removeWhere((row) => row['id'] == 'one');
          return http.Response('{"deleted":true}', 200);
        }
        return http.Response(jsonEncode(rows), 200);
      }),
    );
    final store = ShelfFigurinesNotifier(apiClient: api, isAuthenticated: true);
    addTearDown(store.dispose);
    expect(await store.loadAll(), isTrue);
    final moved = store.state['system:all']!.first.copyWith(
      shelfId: 'system:completed', pendingSync: true);
    store.upsertLocal(moved, previousId: 'one', sourceShelfId: 'system:all');
    expect(await store.loadAll(), isTrue);
    expect(store.state['system:all']!.map((f) => f.id), ['two']);
    expect(store.state['system:completed']!.single.id, 'one');
    await store.deletePlacement(moved);
    expect(await store.loadAll(), isTrue);
    expect(store.state.values.expand((list) => list).map((f) => f.id), ['two']);
  });

  test('refresh retains offline drafts and replaces a local ID after retry',
      () async {
    SharedPreferences.setMockInitialValues({});
    final api = ApiClient(
        client: MockClient((_) async => http.Response(
            jsonEncode([
              {
                'id': 'remote',
                'shelf_id': 's',
                'character_name': 'Remote',
                'current_version': 3
              },
            ]),
            200)),
        baseUrl: 'https://example.invalid',
        tokenProvider: () => 'fixture');
    final store = ShelfFigurinesNotifier(apiClient: api, isAuthenticated: true);
    addTearDown(store.dispose);
    expect(await store.loadAll(), isTrue);
    final cloud = store.state['s']!.single;
    expect(cloud.version, 3);
    final draft = cloud.copyWith(pendingSync: true, characterName: 'Draft');
    store.upsertLocal(draft);
    store.upsertLocal(const FigurineSpec(
        characterName: 'New', shelfId: 's', pendingSync: true));
    expect(await store.loadAll(), isTrue);
    final figures = store.state['s']!;
    expect(figures.map((f) => f.characterName), ['Draft', 'New']);
    final cached = FigurineSpec.fromBackendMap(draft.toStorageJson());
    expect(cached.version, 3);
    expect(cached.pendingSync, isTrue);
    store.upsertLocal(figures.last.copyWith(id: 'saved', pendingSync: false),
        previousId: figures.last.id);
    expect(store.state['s']!.map((f) => f.id), ['remote', 'saved']);
  });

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
