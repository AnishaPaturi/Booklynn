import 'dart:convert';

import 'package:flutter/material.dart';

import '../../features/bookshelf/data/models/bookshelf_model.dart';

enum ShelfMaterialPreset {
  naturalOak(
    'natural_oak',
    'Natural Oak',
    Color(0xFFC2956B),
    Color(0xFF9C724E),
    0.72,
    true,
  ),
  darkWalnut(
    'dark_walnut',
    'Dark Walnut',
    Color(0xFF5D3D2E),
    Color(0xFF3E261B),
    0.66,
    true,
  ),
  whitePainted(
    'white_painted',
    'White Painted Wood',
    Color(0xFFF3EFF8),
    Color(0xFFDAD2EA),
    0.48,
    false,
  ),
  matteBlack(
    'matte_black',
    'Matte Black',
    Color(0xFF23212B),
    Color(0xFF15131B),
    0.82,
    false,
  ),
  warmCream(
    'warm_cream',
    'Warm Cream',
    Color(0xFFEADFCC),
    Color(0xFFCABAA4),
    0.64,
    false,
  ),
  sageGreen(
    'sage_green',
    'Sage Green',
    Color(0xFF7B9483),
    Color(0xFF596F60),
    0.68,
    false,
  );

  final String key;
  final String label;
  final Color baseColor;
  final Color trimColor;
  final double roughness;
  final bool woodGrain;

  const ShelfMaterialPreset(
    this.key,
    this.label,
    this.baseColor,
    this.trimColor,
    this.roughness,
    this.woodGrain,
  );

  String get baseColorHex {
    final rgb = baseColor.toARGB32() & 0x00FFFFFF;
    return '#${rgb.toRadixString(16).padLeft(6, '0').toUpperCase()}';
  }

  String get trimColorHex {
    final rgb = trimColor.toARGB32() & 0x00FFFFFF;
    return '#${rgb.toRadixString(16).padLeft(6, '0').toUpperCase()}';
  }

  static ShelfMaterialPreset fromKey(String? key) {
    for (final item in ShelfMaterialPreset.values) {
      if (item.key == key) return item;
    }
    return ShelfMaterialPreset.naturalOak;
  }
}

enum ShelfStructurePreset {
  traditional('traditional', 'Traditional Bookcase', true, true),
  floating('floating', 'Floating Shelves', false, false),
  modular('modular', 'Modular Bookshelf', true, false),
  displayCabinet('cabinet', 'Display Cabinet', true, true),
  minimalist('minimalist', 'Minimalist Bookcase', true, false);

  final String key;
  final String label;
  final bool hasSidePanels;
  final bool hasBackPanel;

  const ShelfStructurePreset(
    this.key,
    this.label,
    this.hasSidePanels,
    this.hasBackPanel,
  );

  static ShelfStructurePreset fromKey(String? key) {
    for (final item in ShelfStructurePreset.values) {
      if (item.key == key) return item;
    }
    return ShelfStructurePreset.traditional;
  }
}

enum ShelfLightingPreset {
  naturalDaylight('daylight', 'Natural Daylight', 1.75, 0.92, '#FFF8EE'),
  warmReadingLamp('warm_lamp', 'Warm Reading Lamp', 1.45, 0.72, '#FFD28E'),
  eveningAmbience('evening', 'Evening Ambience', 1.15, 0.55, '#9F8FEF'),
  softStudio('studio', 'Soft Studio', 1.65, 0.88, '#F6F1FC');

  final String key;
  final String label;
  final double keyIntensity;
  final double ambientIntensity;
  final String tintHex;

  const ShelfLightingPreset(
    this.key,
    this.label,
    this.keyIntensity,
    this.ambientIntensity,
    this.tintHex,
  );

  static ShelfLightingPreset fromKey(String? key) {
    for (final item in ShelfLightingPreset.values) {
      if (item.key == key) return item;
    }
    return ShelfLightingPreset.naturalDaylight;
  }
}

enum BookArrangementMode {
  automatic('automatic', 'Automatic'),
  manual('manual', 'Manual Arrangement'),
  spineFacing('spine_facing', 'Spine Facing'),
  frontCoverFacing('cover_facing', 'Front-Cover Display'),
  horizontalStacks('horizontal_stacks', 'Horizontal Stacks');

  final String key;
  final String label;
  const BookArrangementMode(this.key, this.label);

  static BookArrangementMode fromKey(String? key) {
    for (final item in BookArrangementMode.values) {
      if (item.key == key) return item;
    }
    return BookArrangementMode.automatic;
  }
}

enum ShelfSortCriterion {
  recent('recent', 'Recently Added'),
  title('title', 'Title (A–Z)'),
  author('author', 'Author (A–Z)'),
  readingStatus('status', 'Reading Status'),
  completionDate('completion_date', 'Completion Date'),
  height('height', 'Book Height'),
  thickness('thickness', 'Book Thickness'),
  coverColor('cover_color', 'Cover Color');

  final String key;
  final String label;
  const ShelfSortCriterion(this.key, this.label);

  static ShelfSortCriterion fromKey(String? key) {
    for (final item in ShelfSortCriterion.values) {
      if (item.key == key) return item;
    }
    return ShelfSortCriterion.recent;
  }
}

enum BookDisplayOrientation {
  upright('upright'),
  coverFacing('cover_facing'),
  stacked('stacked'),
  leaning('leaning');

  final String key;
  const BookDisplayOrientation(this.key);

  static BookDisplayOrientation fromKey(String? key) {
    for (final item in BookDisplayOrientation.values) {
      if (item.key == key) return item;
    }
    return BookDisplayOrientation.upright;
  }
}

class BookPlacementSpec {
  const BookPlacementSpec({
    required this.bookId,
    required this.compartmentIndex,
    required this.orderIndex,
    this.orientation = BookDisplayOrientation.upright,
  });

  final String bookId;
  final int compartmentIndex;
  final int orderIndex;
  final BookDisplayOrientation orientation;

  Map<String, dynamic> toJson() => {
        'b': bookId,
        'c': compartmentIndex,
        'o': orderIndex,
        'r': orientation.key,
      };

  factory BookPlacementSpec.fromJson(Map<String, dynamic> json) {
    return BookPlacementSpec(
      bookId: (json['b'] ?? json['bookId'] ?? '').toString(),
      compartmentIndex:
          ((json['c'] ?? json['compartmentIndex']) as num?)?.toInt() ?? 0,
      orderIndex: ((json['o'] ?? json['orderIndex']) as num?)?.toInt() ?? 0,
      orientation: BookDisplayOrientation.fromKey(
        (json['r'] ?? json['orientation'])?.toString(),
      ),
    );
  }
}

/// Compact, backend-serializable configuration describing a bookshelf's 3D
/// materials, structure, lighting mood, sorting rules, and optional manual
/// book placement.
class ShelfArrangementConfig {
  const ShelfArrangementConfig({
    this.material = ShelfMaterialPreset.naturalOak,
    this.structure = ShelfStructurePreset.traditional,
    this.lighting = ShelfLightingPreset.naturalDaylight,
    this.arrangementMode = BookArrangementMode.automatic,
    this.sortBy = ShelfSortCriterion.recent,
    this.manualPlacements = const [],
    this.version = 1,
  });

  final ShelfMaterialPreset material;
  final ShelfStructurePreset structure;
  final ShelfLightingPreset lighting;
  final BookArrangementMode arrangementMode;
  final ShelfSortCriterion sortBy;
  final List<BookPlacementSpec> manualPlacements;
  final int version;

  ShelfArrangementConfig copyWith({
    ShelfMaterialPreset? material,
    ShelfStructurePreset? structure,
    ShelfLightingPreset? lighting,
    BookArrangementMode? arrangementMode,
    ShelfSortCriterion? sortBy,
    List<BookPlacementSpec>? manualPlacements,
    int? version,
  }) {
    return ShelfArrangementConfig(
      material: material ?? this.material,
      structure: structure ?? this.structure,
      lighting: lighting ?? this.lighting,
      arrangementMode: arrangementMode ?? this.arrangementMode,
      sortBy: sortBy ?? this.sortBy,
      manualPlacements: manualPlacements ?? this.manualPlacements,
      version: version ?? this.version,
    );
  }

  Map<String, dynamic> toJson() => {
        'material': material.key,
        'structure': structure.key,
        'lighting': lighting.key,
        'arrangement': arrangementMode.key,
        'sortBy': sortBy.key,
        'version': version,
        if (arrangementMode == BookArrangementMode.manual &&
            manualPlacements.isNotEmpty)
          'placements': manualPlacements.map((p) => p.toJson()).toList(),
      };

  String toJsonString() => jsonEncode(toJson());

  int get estimatedStorageBytes => utf8.encode(toJsonString()).length;

  factory ShelfArrangementConfig.fromJson(Map<String, dynamic> json) {
    final rawPlacements = json['placements'];
    final placements = <BookPlacementSpec>[];
    if (rawPlacements is List) {
      for (final item in rawPlacements) {
        if (item is Map) {
          placements.add(
            BookPlacementSpec.fromJson(Map<String, dynamic>.from(item)),
          );
        }
      }
    }
    return ShelfArrangementConfig(
      material: ShelfMaterialPreset.fromKey(json['material']?.toString()),
      structure: ShelfStructurePreset.fromKey(json['structure']?.toString()),
      lighting: ShelfLightingPreset.fromKey(json['lighting']?.toString()),
      arrangementMode:
          BookArrangementMode.fromKey(json['arrangement']?.toString()),
      sortBy: ShelfSortCriterion.fromKey(json['sortBy']?.toString()),
      manualPlacements: placements,
      version: (json['version'] as num?)?.toInt() ?? 1,
    );
  }

  factory ShelfArrangementConfig.fromBookshelfModel(BookshelfModel model) {
    final raw = model.arrangementConfig;
    if (raw != null && raw.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          return ShelfArrangementConfig.fromJson(decoded);
        }
      } catch (_) {}
    }

    final material = switch (model.backgroundStyle.toLowerCase()) {
      'wood' => ShelfMaterialPreset.darkWalnut,
      'parchment' => ShelfMaterialPreset.warmCream,
      _ => _inferMaterialFromHex(model.themeColor),
    };
    final arrangement = switch (model.layoutStyle.toLowerCase()) {
      'gallery' => BookArrangementMode.frontCoverFacing,
      _ => BookArrangementMode.automatic,
    };

    return ShelfArrangementConfig(
      material: material,
      arrangementMode: arrangement,
    );
  }

  static ShelfMaterialPreset _inferMaterialFromHex(String hex) {
    final upper = hex.toUpperCase();
    if (upper.contains('1B3227') || upper.contains('365343')) {
      return ShelfMaterialPreset.sageGreen;
    }
    if (upper.contains('141A29') || upper.contains('1E283E')) {
      return ShelfMaterialPreset.matteBlack;
    }
    if (upper.contains('FAF8FF') || upper.contains('EDE5F8')) {
      return ShelfMaterialPreset.whitePainted;
    }
    if (upper.contains('2C221E') || upper.contains('321319')) {
      return ShelfMaterialPreset.darkWalnut;
    }
    return ShelfMaterialPreset.naturalOak;
  }
}
