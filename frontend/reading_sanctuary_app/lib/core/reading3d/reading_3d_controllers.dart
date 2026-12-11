import 'dart:async';

import 'package:flutter/material.dart';

import '../bookshelf3d/virtual_book_spec.dart';
import '../rendering3d/rendering3d.dart';
import 'reading_environment.dart';

/// Shared Three.js Layer 1 controller for Screen 26 (`Hybrid 3D Book Reader`).
/// Coordinates physical book geometry, opening/closing transitions, curved
/// page-turning visuals, and Mode C closed-book inspection while keeping Layer 2
/// native text selection untouched.
class HybridReaderSceneController extends SanctuarySceneController {
  HybridReaderSceneController({
    required this.bookSpec,
    required this.environment,
  });

  VirtualBookSpec bookSpec;
  ReadingEnvironmentState environment;
  SanctuarySceneContext? _context;
  DateTime? _lastFlipAt;

  @override
  SanctuarySceneId get sceneId => SanctuarySceneId.hybridReader;

  @override
  Map<String, dynamic>? buildScenePayload(SanctuarySceneContext context) => {
        'isDark': context.isDark,
        'book': bookSpec.toSceneJson(),
        'environment': environment.toSceneJson(),
      };

  @override
  Future<void> onBuildScene(SanctuarySceneContext context) async {
    _context = context;
    context.registry
      ..trackGeometry('reading_desk')
      ..trackGeometry('hybrid_reader_book')
      ..trackGeometry('turning_page_mesh');
  }

  void syncEnvironment(ReadingEnvironmentState next) {
    environment = next;
    final ctx = _context;
    if (ctx != null) {
      unawaited(
        ctx.engine.sendCommand('setEnvironment', next.toSceneJson()),
      );
      unawaited(
        ctx.engine.sendCommand('setInspectMode', {
          'enabled': next.visualMode == ReaderVisualMode.bookInspection,
        }),
      );
    }
  }

  void updateBook(VirtualBookSpec nextSpec) {
    if (nextSpec.bookId == bookSpec.bookId &&
        nextSpec.title == bookSpec.title) {
      return;
    }
    bookSpec = nextSpec;
    final ctx = _context;
    if (ctx != null) {
      unawaited(
        ctx.engine.sendCommand('setSceneData', buildScenePayload(ctx)),
      );
    }
  }

  void openBook() {
    final ctx = _context;
    if (ctx != null) {
      unawaited(ctx.engine.sendCommand('openBook'));
    }
  }

  void closeBook() {
    final ctx = _context;
    if (ctx != null) {
      unawaited(ctx.engine.sendCommand('closeBook'));
    }
  }

  /// Triggers a curved 3D page-turn transition with duplicate-event throttling.
  void triggerPageTurn({required bool forward}) {
    if (!environment.pageTurnAnimationEnabled) return;
    final now = DateTime.now();
    if (_lastFlipAt != null &&
        now.difference(_lastFlipAt!).inMilliseconds < 180) {
      return;
    }
    _lastFlipAt = now;
    final ctx = _context;
    if (ctx != null) {
      unawaited(ctx.engine.sendCommand('flipPage', {'forward': forward}));
    }
  }

  void rotateInspected({double dx = 0, double dy = 0, double dz = 0}) {
    final ctx = _context;
    if (ctx != null) {
      unawaited(
        ctx.engine.sendCommand('rotateInspected', {
          'dx': dx,
          'dy': dy,
          'dz': dz,
        }),
      );
    }
  }

  void resetCamera() {
    final ctx = _context;
    if (ctx != null) {
      unawaited(ctx.engine.sendCommand('resetCamera'));
    }
  }

  @override
  void onDrag(SanctuarySceneContext context, Offset delta) {
    if (environment.visualMode == ReaderVisualMode.bookInspection) {
      rotateInspected(dx: delta.dx, dy: delta.dy);
      return;
    }
    if (environment.environmentMotionEnabled) {
      super.onDrag(context, delta);
    }
  }

  @override
  void onZoom(SanctuarySceneContext context, double scale) {
    if (environment.visualMode == ReaderVisualMode.bookInspection) {
      unawaited(context.engine.sendCommand('zoom', {'scale': scale}));
    }
  }
}

/// Shared Three.js controller for Screen 27 (`Read Aloud`).
class ReadAloudSceneController extends SanctuarySceneController {
  ReadAloudSceneController({
    required this.bookSpec,
    required this.environment,
  });

  VirtualBookSpec bookSpec;
  ReadingEnvironmentState environment;
  bool isSpeaking = false;
  double progressFraction = 0.0;
  int chapter = 1;
  SanctuarySceneContext? _context;

  @override
  SanctuarySceneId get sceneId => SanctuarySceneId.readAloud;

  @override
  Map<String, dynamic>? buildScenePayload(SanctuarySceneContext context) => {
        'isDark': context.isDark,
        'book': bookSpec.toSceneJson(),
        'environment': environment.toSceneJson(),
        'playback': {
          'isSpeaking': isSpeaking,
          'progressFraction': progressFraction.clamp(0.0, 1.0),
          'chapter': chapter,
        },
      };

  @override
  Future<void> onBuildScene(SanctuarySceneContext context) async {
    _context = context;
    context.registry
      ..trackGeometry('read_aloud_desk')
      ..trackGeometry('read_aloud_book')
      ..trackGeometry('acoustic_rings');
  }

  void syncPlayback({
    required bool speaking,
    required double progressPct,
    required int currentChapter,
    VirtualBookSpec? nextBookSpec,
  }) {
    final nextFraction = (progressPct / 100.0).clamp(0.0, 1.0);
    if (nextBookSpec != null && nextBookSpec.title != bookSpec.title) {
      bookSpec = nextBookSpec;
      final ctx = _context;
      if (ctx != null) {
        unawaited(
          ctx.engine.sendCommand('setSceneData', buildScenePayload(ctx)),
        );
      }
      return;
    }

    if (isSpeaking == speaking &&
        (progressFraction - nextFraction).abs() < 0.005 &&
        chapter == currentChapter) {
      return;
    }

    isSpeaking = speaking;
    progressFraction = nextFraction;
    chapter = currentChapter;

    final ctx = _context;
    if (ctx != null) {
      unawaited(
        ctx.engine.sendCommand('setPlaybackState', {
          'isSpeaking': isSpeaking,
          'progressFraction': progressFraction,
          'chapter': chapter,
        }),
      );
    }
  }
}

class JournalNotebookSpec {
  const JournalNotebookSpec({
    required this.key,
    required this.title,
    required this.subtitle,
    required this.coverColorHex,
    required this.foilColorHex,
    required this.entryCount,
  });

  final String key;
  final String title;
  final String subtitle;
  final String coverColorHex;
  final String foilColorHex;
  final int entryCount;

  Map<String, dynamic> toJson() => {
        'key': key,
        'title': title,
        'subtitle': subtitle,
        'coverColor': coverColorHex,
        'foilColor': foilColorHex,
        'entryCount': entryCount,
      };
}

/// Shared Three.js controller for Screen 28 (`Journal`).
class JournalDeskSceneController extends SanctuarySceneController {
  JournalDeskSceneController({
    required this.notebooks,
    required this.environment,
    this.onNotebookPicked,
  });

  List<JournalNotebookSpec> notebooks;
  ReadingEnvironmentState environment;
  final ValueChanged<int>? onNotebookPicked;
  int focusIndex = 0;
  bool opened = false;
  SanctuarySceneContext? _context;
  String _lastSignature = '';

  @override
  SanctuarySceneId get sceneId => SanctuarySceneId.journalDesk;

  @override
  Map<String, dynamic>? buildScenePayload(SanctuarySceneContext context) => {
        'isDark': context.isDark,
        'focusIndex': focusIndex,
        'opened': opened,
        'environment': environment.toSceneJson(),
        'notebooks': [for (final nb in notebooks) nb.toJson()],
      };

  @override
  Future<void> onBuildScene(SanctuarySceneContext context) async {
    _context = context;
    context.registry
      ..trackGeometry('journal_desk')
      ..trackGeometry('journal_notebooks_${notebooks.length}');
  }

  void updateNotebooks(
    List<JournalNotebookSpec> next, {
    int? nextFocus,
    bool? isOpened,
    ReadingEnvironmentState? nextEnv,
  }) {
    notebooks = next;
    if (nextFocus != null) focusIndex = nextFocus;
    if (isOpened != null) opened = isOpened;
    if (nextEnv != null) environment = nextEnv;

    final sig =
        '${notebooks.map((n) => '${n.key}:${n.entryCount}:${n.coverColorHex}').join('|')}@${environment.preset.key}';
    if (sig == _lastSignature) return;
    _lastSignature = sig;

    final ctx = _context;
    if (ctx != null) {
      unawaited(
        ctx.engine.sendCommand('setSceneData', buildScenePayload(ctx)),
      );
    }
  }

  void setFocusIndex(int index) {
    focusIndex = index;
    final ctx = _context;
    if (ctx != null) {
      unawaited(ctx.engine.sendCommand('setFocusIndex', {'index': index}));
    }
  }

  void setOpened(bool value) {
    opened = value;
    final ctx = _context;
    if (ctx != null) {
      unawaited(ctx.engine.sendCommand('setOpened', {'opened': value}));
    }
  }

  @override
  void onPickEvent(
    SanctuarySceneContext context,
    Map<String, dynamic> payload,
  ) {
    if (payload['type'] == 'notebook') {
      final idx = (payload['index'] as num?)?.toInt();
      if (idx != null) {
        onNotebookPicked?.call(idx);
      }
    }
  }
}
