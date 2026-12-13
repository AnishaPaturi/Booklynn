import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reading_sanctuary_app/core/bookshelf3d/virtual_book_spec.dart';
import 'package:reading_sanctuary_app/core/reading3d/reading3d.dart';
import 'package:reading_sanctuary_app/core/rendering3d/rendering3d.dart';
import 'package:reading_sanctuary_app/features/journal/application/journal_provider.dart';
import 'package:reading_sanctuary_app/shared/models/book.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _TestEngine implements SanctuaryEngineHandle {
  final List<(String, Map<String, dynamic>?)> commands = [];

  @override
  Future<void> loadScene(
    SanctuarySceneId scene, {
    required bool isDark,
    required RenderQualityConfig quality,
    int initialStep = 0,
    Map<String, dynamic>? sceneData,
  }) async {}

  @override
  Future<void> sendCommand(String method, [Map<String, dynamic>? payload]) async {
    commands.add((method, payload));
  }

  @override
  Future<void> setStep(int step) async {}

  @override
  Future<void> sendDrag(double dx, double dy) async {}

  @override
  Future<void> pickNormalized(double normX, double normY) async {}

  @override
  Future<void> pause() async {}

  @override
  Future<void> resume() async {}

  @override
  Future<void> dispose() async {}
}

VirtualBookSpec _bookSpec() => VirtualBookSpec.fromBook(
      Book(
        id: 'book-1',
        title: 'The Left Hand of Darkness',
        author: 'Ursula K. Le Guin',
        genre: 'Science Fiction',
        description: 'Classic sci-fi.',
        status: ReadingStatus.currentlyReading,
        progress: 0.45,
        pages: 304,
        formats: const [BookFormat.ebook],
        addedAt: DateTime(2025, 1, 1),
        coverColors: const [Color(0xFF42527A), Color(0xFF1F283D)],
      ),
    );

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('ReadingEnvironmentState & Notifier', () {
    test('serializes compact JSON and round-trips cleanly', () {
      const state = ReadingEnvironmentState(
        preset: ReadingEnvironmentPreset.darkAcademia,
        lightingMood: ReadingLightingMood.lowLight,
        lightingIntensity: 0.62,
        pageTurnAnimationEnabled: true,
        environmentMotionEnabled: false,
        visualMode: ReaderVisualMode.hybridImmersive,
        journalMaterial: JournalNotebookMaterial.leather,
      );

      final decoded = ReadingEnvironmentState.fromJson(
        Map<String, dynamic>.from(jsonDecode(jsonEncode(state.toJson())) as Map),
      );

      expect(decoded.preset, ReadingEnvironmentPreset.darkAcademia);
      expect(decoded.lightingMood, ReadingLightingMood.lowLight);
      expect(decoded.lightingIntensity, closeTo(0.62, 0.001));
      expect(decoded.pageTurnAnimationEnabled, isTrue);
      expect(decoded.environmentMotionEnabled, isFalse);
      expect(decoded.visualMode, ReaderVisualMode.hybridImmersive);
      expect(decoded.journalMaterial, JournalNotebookMaterial.leather);
      expect(state.estimatedStorageBytes, lessThan(260));
    });

    test('notifier switches presets, clamps lighting, and toggles distraction-free',
        () async {
      final notifier = ReadingEnvironmentNotifier();
      expect(notifier.state.shouldRender3DScene, isTrue);

      notifier.setPreset(ReadingEnvironmentPreset.naturalDaylight);
      expect(notifier.state.lightingMood, ReadingLightingMood.daylight);

      notifier.setLightingIntensity(9.0);
      expect(notifier.state.lightingIntensity, 1.0);

      notifier.setLightingIntensity(-2.0);
      expect(notifier.state.lightingIntensity, 0.15);

      notifier.setPreset(ReadingEnvironmentPreset.distractionFree);
      expect(notifier.state.visualMode, ReaderVisualMode.distractionFree);
      expect(notifier.state.shouldRender3DScene, isFalse);
    });
  });

  group('Phase 4 3D Scene Controllers', () {
    test('HybridReaderSceneController handles flip debounce, inspection, and environment',
        () async {
      final engine = _TestEngine();
      final registry = SanctuaryAssetRegistry();
      final textures = SanctuaryTextureFactory(registry);
      final materials = SanctuaryMaterialLibrary(registry, textures);
      final cameraRig = SanctuaryCameraRig();
      final lightingRig = SanctuaryLightingRig(registry);
      final ctx = SanctuarySceneContext(
        engine: engine,
        registry: registry,
        textures: textures,
        materials: materials,
        cameraRig: cameraRig,
        lightingRig: lightingRig,
        quality: RenderQualityConfig.forTier(
          RenderQualityTier.balanced,
          reducedMotion: false,
        ),
        isDark: false,
      );

      final controller = HybridReaderSceneController(
        bookSpec: _bookSpec(),
        environment: const ReadingEnvironmentState(),
      );
      await controller.onBuildScene(ctx);

      controller.triggerPageTurn(forward: true);
      controller.triggerPageTurn(forward: true); // debounced duplicate
      expect(
        engine.commands.where((c) => c.$1 == 'flipPage').length,
        1,
      );

      controller.syncEnvironment(
        const ReadingEnvironmentState(
          visualMode: ReaderVisualMode.bookInspection,
        ),
      );
      controller.rotateInspected(dx: 20, dy: 10, dz: 5);
      controller.onZoom(ctx, 1.4);
      controller.closeBook();

      expect(engine.commands.any((c) => c.$1 == 'rotateInspected'), isTrue);
      expect(engine.commands.any((c) => c.$1 == 'zoom'), isTrue);
      expect(engine.commands.any((c) => c.$1 == 'closeBook'), isTrue);
    });

    test('ReadAloudSceneController & JournalDeskSceneController dispatch updates cleanly',
        () async {
      final engine = _TestEngine();
      final registry = SanctuaryAssetRegistry();
      final textures = SanctuaryTextureFactory(registry);
      final materials = SanctuaryMaterialLibrary(registry, textures);
      final ctx = SanctuarySceneContext(
        engine: engine,
        registry: registry,
        textures: textures,
        materials: materials,
        cameraRig: SanctuaryCameraRig(),
        lightingRig: SanctuaryLightingRig(registry),
        quality: RenderQualityConfig.forTier(
          RenderQualityTier.balanced,
          reducedMotion: false,
        ),
        isDark: false,
      );

      final ttsController = ReadAloudSceneController(
        bookSpec: _bookSpec(),
        environment: const ReadingEnvironmentState(),
      );
      await ttsController.onBuildScene(ctx);
      ttsController.syncPlayback(
        speaking: true,
        progressPct: 35.0,
        currentChapter: 2,
      );
      expect(
        engine.commands.where((c) => c.$1 == 'setPlaybackState').length,
        1,
      );

      int? pickedIdx;
      final journalController = JournalDeskSceneController(
        notebooks: const [
          JournalNotebookSpec(
            key: 'Dune',
            title: 'Dune',
            subtitle: '2 entries',
            coverColorHex: '#5A372B',
            foilColorHex: '#E5C47B',
            entryCount: 2,
          ),
        ],
        environment: const ReadingEnvironmentState(),
        onNotebookPicked: (idx) => pickedIdx = idx,
      );
      await journalController.onBuildScene(ctx);
      journalController.onPickEvent(ctx, {'type': 'notebook', 'index': 0});
      expect(pickedIdx, 0);
    });
  });

  group('JournalNotifier CRUD and draft recovery', () {
    test('creates, updates, deletes entries and clears temporary drafts on save',
        () async {
      final notifier = JournalNotifier();
      await notifier.saveDraft(
        const JournalDraft(
          title: 'WIP Title',
          bookTitle: 'The Left Hand of Darkness',
          content: 'Draft body in progress',
          mood: 'Insightful',
        ),
      );
      final restoredDraft = await notifier.loadDraft();
      expect(restoredDraft?.title, 'WIP Title');

      await notifier.addEntry(
        title: 'Winter Reflections',
        bookTitle: 'The Left Hand of Darkness',
        bookId: 'book-1',
        content: 'Light is the left hand of darkness.',
        rating: 5.0,
        mood: 'Insightful',
        tags: const ['worldbuilding'],
      );

      expect(notifier.state.length, 1);
      expect(await notifier.loadDraft(), isNull);

      final created = notifier.state.first;
      await notifier.updateEntry(
        created.id,
        title: 'Revised Reflections',
        bookTitle: created.bookTitle,
        bookId: created.bookId,
        content: 'Updated thoughts.',
        rating: 4.5,
        mood: 'Inspiring',
      );
      expect(notifier.state.first.title, 'Revised Reflections');

      await notifier.deleteEntry(created.id);
      expect(notifier.state, isEmpty);
    });
  });
}
