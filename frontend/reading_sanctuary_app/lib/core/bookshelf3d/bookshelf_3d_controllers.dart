import 'dart:async';

import 'package:flutter/material.dart';

import '../rendering3d/rendering3d.dart';
import 'shelf_customization.dart';
import 'shelf_layout_engine.dart';
import 'virtual_book_spec.dart';

/// Shared Three.js scene controller for Screen 16 (`All Bookshelves` `/bookshelves`).
class BookshelfGallerySceneController extends SanctuarySceneController {
  BookshelfGallerySceneController({
    required this.shelvesPayload,
    this.focusedIndex = 0,
    this.onShelfPicked,
  });

  List<Map<String, dynamic>> shelvesPayload;
  int focusedIndex;
  final ValueChanged<String>? onShelfPicked;

  SanctuarySceneContext? _context;

  @override
  SanctuarySceneId get sceneId => SanctuarySceneId.bookshelfGallery;

  @override
  Map<String, dynamic>? buildScenePayload(SanctuarySceneContext context) => {
        'isDark': context.isDark,
        'shelves': shelvesPayload,
        'focusedIndex': focusedIndex,
      };

  @override
  Future<void> onBuildScene(SanctuarySceneContext context) async {
    _context = context;
    context.registry.trackGeometry('gallery_shelf_units');
  }

  void updateShelves(List<Map<String, dynamic>> shelves, {int? focusIndex}) {
    shelvesPayload = shelves;
    if (focusIndex != null) {
      focusedIndex = focusIndex;
    }
    final ctx = _context;
    if (ctx != null) {
      unawaited(
        ctx.engine.sendCommand('setSceneData', {
          'isDark': ctx.isDark,
          'shelves': shelvesPayload,
          'focusedIndex': focusedIndex,
        }),
      );
    }
  }

  void setFocusIndex(int index) {
    focusedIndex = index;
    final ctx = _context;
    if (ctx != null) {
      unawaited(ctx.engine.sendCommand('setFocusIndex', {'index': index}));
    }
  }

  @override
  void onPickEvent(
    SanctuarySceneContext context,
    Map<String, dynamic> payload,
  ) {
    if (payload['type'] == 'shelf') {
      final shelfId = payload['shelfId']?.toString();
      if (shelfId != null && shelfId.isNotEmpty && shelfId != 'empty') {
        onShelfPicked?.call(shelfId);
      }
    }
  }
}

/// Shared Three.js scene controller for physical bookshelves and virtual
/// collection galleries (`/bookshelf/:id`, `/tracker/tbr`, `/tracker/completed`,
/// and `/tracker/dnf`).
class BookshelfDetailSceneController extends SanctuarySceneController {
  BookshelfDetailSceneController({
    required this.layout,
    required this.config,
    this.mode = 'custom',
    this.activeBay = 0,
    this.onBookPicked,
  });

  ShelfLayoutResult layout;
  ShelfArrangementConfig config;
  String mode;
  int activeBay;
  final ValueChanged<String>? onBookPicked;

  SanctuarySceneContext? _context;
  String? _inspectedBookId;

  String? get inspectedBookId => _inspectedBookId;

  @override
  SanctuarySceneId get sceneId => SanctuarySceneId.bookshelfDetail;

  @override
  Map<String, dynamic>? buildScenePayload(SanctuarySceneContext context) =>
      _buildPayload(isDark: context.isDark);

  Map<String, dynamic> _buildPayload({required bool isDark}) => {
        'isDark': isDark,
        'mode': mode,
        'activeBay': activeBay,
        'totalBays': layout.totalBays,
        'bayWidthM': layout.bayWidthM,
        'compartmentHeightM': layout.compartmentHeightM,
        'compartmentDepthM': layout.compartmentDepthM,
        'boardThicknessM': layout.boardThicknessM,
        'compartmentsPerBay': layout.compartmentsPerBay,
        'material': {
          'baseColor': config.material.baseColorHex,
          'trimColor': config.material.trimColorHex,
          'roughness': config.material.roughness,
          'woodGrain': config.material.woodGrain,
        },
        'structure': {
          'hasSidePanels': config.structure.hasSidePanels,
          'hasBackPanel': config.structure.hasBackPanel,
        },
        'lighting': {
          'keyIntensity': config.lighting.keyIntensity,
          'ambientIntensity': config.lighting.ambientIntensity,
          'tintHex': config.lighting.tintHex,
        },
        'placements': [
          for (final p in layout.placements) p.toSceneJson(),
        ],
      };

  @override
  Future<void> onBuildScene(SanctuarySceneContext context) async {
    _context = context;
    context.registry
      ..trackGeometry('shelf_frame')
      ..trackGeometry('shelf_books_${layout.placements.length}');
  }

  void syncLayout(
    ShelfLayoutResult nextLayout,
    ShelfArrangementConfig nextConfig, {
    int? bayIndex,
  }) {
    layout = nextLayout;
    config = nextConfig;
    if (bayIndex != null) {
      activeBay = bayIndex;
    }
    final ctx = _context;
    if (ctx != null) {
      unawaited(
        ctx.engine.sendCommand(
          'setSceneData',
          _buildPayload(isDark: ctx.isDark),
        ),
      );
    }
  }

  void setActiveBay(int bayIndex) {
    activeBay = bayIndex;
    final ctx = _context;
    if (ctx != null) {
      unawaited(ctx.engine.sendCommand('setBay', {'bayIndex': bayIndex}));
    }
  }

  void inspectBook(String? bookId) {
    _inspectedBookId = bookId;
    final ctx = _context;
    if (ctx != null) {
      unawaited(
        ctx.engine.sendCommand('inspectBook', {'bookId': bookId}),
      );
    }
  }

  void rotateInspected({double dx = 0, double dy = 0, double dz = 0}) {
    final ctx = _context;
    if (ctx == null || _inspectedBookId == null) return;
    unawaited(
      ctx.engine.sendCommand('rotateInspected', {'dx': dx, 'dy': dy, 'dz': dz}),
    );
  }

  void resetCamera() {
    _inspectedBookId = null;
    final ctx = _context;
    if (ctx != null) {
      unawaited(ctx.engine.sendCommand('resetCamera'));
    }
  }

  @override
  void onDrag(SanctuarySceneContext context, Offset delta) {
    if (_inspectedBookId != null) {
      unawaited(
        context.engine.sendCommand('rotateInspected', {
          'dx': delta.dx,
          'dy': delta.dy,
          'dz': 0.0,
        }),
      );
      return;
    }
    super.onDrag(context, delta);
  }

  @override
  void onPickEvent(
    SanctuarySceneContext context,
    Map<String, dynamic> payload,
  ) {
    if (payload['type'] == 'book') {
      final bookId = payload['bookId']?.toString();
      if (bookId != null && bookId.isNotEmpty) {
        inspectBook(bookId);
        onBookPicked?.call(bookId);
      }
    }
  }
}

/// Shared Three.js controller for Screen 18 (`Currently Reading` `/tracker/reading`).
class ReadingDeskSceneController extends SanctuarySceneController {
  ReadingDeskSceneController({
    required this.books,
    this.onBookPicked,
  });

  List<VirtualBookSpec> books;
  final ValueChanged<String>? onBookPicked;
  SanctuarySceneContext? _context;
  String? _inspectedBookId;

  @override
  SanctuarySceneId get sceneId => SanctuarySceneId.readingDesk;

  @override
  Map<String, dynamic>? buildScenePayload(SanctuarySceneContext context) => {
        'isDark': context.isDark,
        'books': [for (final b in books) b.toSceneJson()],
      };

  @override
  Future<void> onBuildScene(SanctuarySceneContext context) async {
    _context = context;
    context.registry
      ..trackGeometry('reading_desk')
      ..trackGeometry('reading_lamp')
      ..trackGeometry('active_books_${books.length}');
  }

  void syncBooks(List<VirtualBookSpec> nextBooks) {
    books = nextBooks;
    final ctx = _context;
    if (ctx != null) {
      unawaited(
        ctx.engine.sendCommand('setSceneData', {
          'isDark': ctx.isDark,
          'books': [for (final b in books) b.toSceneJson()],
        }),
      );
    }
  }

  void inspectBook(String? bookId) {
    _inspectedBookId = bookId;
    final ctx = _context;
    if (ctx != null) {
      unawaited(ctx.engine.sendCommand('inspectBook', {'bookId': bookId}));
    }
  }

  void rotateInspected({double dx = 0, double dy = 0, double dz = 0}) {
    final ctx = _context;
    if (ctx == null || _inspectedBookId == null) return;
    unawaited(
      ctx.engine.sendCommand('rotateInspected', {'dx': dx, 'dy': dy, 'dz': dz}),
    );
  }

  @override
  void onDrag(SanctuarySceneContext context, Offset delta) {
    if (_inspectedBookId != null) {
      unawaited(
        context.engine.sendCommand('rotateInspected', {
          'dx': delta.dx,
          'dy': delta.dy,
          'dz': 0.0,
        }),
      );
      return;
    }
    super.onDrag(context, delta);
  }

  @override
  void onPickEvent(
    SanctuarySceneContext context,
    Map<String, dynamic> payload,
  ) {
    if (payload['type'] == 'book') {
      final bookId = payload['bookId']?.toString();
      if (bookId != null && bookId.isNotEmpty) {
        inspectBook(bookId);
        onBookPicked?.call(bookId);
      }
    }
  }
}

/// Real-time 3D scene controller for Screen 22 (`DNF Cinematic` `/dnf/:id`).
class DnfCinematicSceneController extends SanctuarySceneController {
  DnfCinematicSceneController({
    required this.bookSpec,
    this.stage = 0,
  });

  final VirtualBookSpec bookSpec;
  int stage;
  SanctuarySceneContext? _context;

  @override
  SanctuarySceneId get sceneId => SanctuarySceneId.dnfCinematic;

  @override
  Map<String, dynamic>? buildScenePayload(SanctuarySceneContext context) => {
        'isDark': true,
        'book': bookSpec.toSceneJson(),
        'stage': stage,
      };

  @override
  Future<void> onBuildScene(SanctuarySceneContext context) async {
    _context = context;
    context.registry
      ..trackGeometry('dnf_pedestal')
      ..trackGeometry('dnf_hero_book');
  }

  void setStage(int nextStage) {
    stage = nextStage;
    final ctx = _context;
    if (ctx != null) {
      unawaited(ctx.engine.sendCommand('setStage', {'stage': stage}));
    }
  }

  @override
  void onDrag(SanctuarySceneContext context, Offset delta) {
    super.onDrag(context, delta);
    unawaited(
      context.engine.sendCommand('rotateInspected', {
        'dx': delta.dx,
        'dy': delta.dy,
      }),
    );
  }
}
