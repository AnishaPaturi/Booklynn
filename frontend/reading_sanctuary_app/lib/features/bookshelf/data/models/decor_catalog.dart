import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:reading_sanctuary_app/core/account_preferences.dart';
import 'package:reading_sanctuary_app/core/network/api_client.dart';
import 'package:reading_sanctuary_app/core/network/network_providers.dart';

import '../../application/r02_spine_service.dart';

enum DecorCategory {
  plants('Plants'),
  lights('Lights & Candles'),
  curiosities('Curiosities'),
  cozy('Cozy Desk'),
  companions('Companions');

  final String label;
  const DecorCategory(this.label);
}

class DecorCatalogItem {
  final String id;
  final String label;
  final DecorCategory category;
  final double baseWidth;
  final double baseHeight;

  const DecorCatalogItem({
    required this.id,
    required this.label,
    required this.category,
    this.baseWidth = 64,
    this.baseHeight = 76,
  });

  String get assetPath => 'assets/images/decor/$id.png';
}

/// Canonical 30-item Booklynn transparent PNG shelf decoration catalog.
class DecorCatalog {
  DecorCatalog._();

  static const List<DecorCatalogItem> items = [
    // Plants
    DecorCatalogItem(id: 'monstera_pot', label: 'Monstera Pot', category: DecorCategory.plants, baseWidth: 66, baseHeight: 74),
    DecorCatalogItem(id: 'fern_pot', label: 'Fern Basket', category: DecorCategory.plants, baseWidth: 68, baseHeight: 72),
    DecorCatalogItem(id: 'flowering_cactus', label: 'Bloom Cactus', category: DecorCategory.plants, baseWidth: 64, baseHeight: 72),
    DecorCatalogItem(id: 'lavender_vase', label: 'Lavender Vase', category: DecorCategory.plants, baseWidth: 54, baseHeight: 78),
    DecorCatalogItem(id: 'bonsai_tree', label: 'Mini Bonsai', category: DecorCategory.plants, baseWidth: 72, baseHeight: 70),
    DecorCatalogItem(id: 'sunflower_vase', label: 'Sunflower Vase', category: DecorCategory.plants, baseWidth: 60, baseHeight: 80),

    // Lights & Candles
    DecorCatalogItem(id: 'taper_candle', label: 'Brass Taper', category: DecorCategory.lights, baseWidth: 42, baseHeight: 82),
    DecorCatalogItem(id: 'lavender_jar_candle', label: 'Jar Candle', category: DecorCategory.lights, baseWidth: 56, baseHeight: 64),
    DecorCatalogItem(id: 'glowing_lantern', label: 'Cozy Lantern', category: DecorCategory.lights, baseWidth: 54, baseHeight: 78),
    DecorCatalogItem(id: 'reading_desk_lamp', label: 'Desk Lamp', category: DecorCategory.lights, baseWidth: 66, baseHeight: 76),
    DecorCatalogItem(id: 'mushroom_lamp', label: 'Mushroom Lamp', category: DecorCategory.lights, baseWidth: 64, baseHeight: 68),
    DecorCatalogItem(id: 'moon_orb_lamp', label: 'Moonlight Orb', category: DecorCategory.lights, baseWidth: 62, baseHeight: 70),

    // Curiosities
    DecorCatalogItem(id: 'lavender_globe', label: 'Lavender Globe', category: DecorCategory.curiosities, baseWidth: 60, baseHeight: 76),
    DecorCatalogItem(id: 'sand_hourglass', label: 'Violet Hourglass', category: DecorCategory.curiosities, baseWidth: 48, baseHeight: 74),
    DecorCatalogItem(id: 'brass_telescope', label: 'Brass Telescope', category: DecorCategory.curiosities, baseWidth: 68, baseHeight: 76),
    DecorCatalogItem(id: 'vintage_typewriter', label: 'Typewriter', category: DecorCategory.curiosities, baseWidth: 68, baseHeight: 66),
    DecorCatalogItem(id: 'retro_camera', label: 'Retro Camera', category: DecorCategory.curiosities, baseWidth: 66, baseHeight: 56),
    DecorCatalogItem(id: 'mantel_clock', label: 'Mantel Clock', category: DecorCategory.curiosities, baseWidth: 66, baseHeight: 72),

    // Cozy Desk & Letters
    DecorCatalogItem(id: 'lavender_mug', label: 'Lavender Mug', category: DecorCategory.cozy, baseWidth: 58, baseHeight: 54),
    DecorCatalogItem(id: 'lavender_teapot', label: 'Floral Teapot', category: DecorCategory.cozy, baseWidth: 72, baseHeight: 60),
    DecorCatalogItem(id: 'latte_cup', label: 'Heart Latte', category: DecorCategory.cozy, baseWidth: 66, baseHeight: 52),
    DecorCatalogItem(id: 'wax_seal_letter', label: 'Wax-Seal Letter', category: DecorCategory.cozy, baseWidth: 62, baseHeight: 46),
    DecorCatalogItem(id: 'quill_inkwell', label: 'Quill & Inkwell', category: DecorCategory.cozy, baseWidth: 58, baseHeight: 72),
    DecorCatalogItem(id: 'treasure_chest', label: 'Keepsake Chest', category: DecorCategory.cozy, baseWidth: 70, baseHeight: 54),

    // Companions & Sculptures
    DecorCatalogItem(id: 'moon_black_cat', label: 'Crescent Cat', category: DecorCategory.companions, baseWidth: 54, baseHeight: 78),
    DecorCatalogItem(id: 'lavender_owl', label: 'Study Owl', category: DecorCategory.companions, baseWidth: 60, baseHeight: 70),
    DecorCatalogItem(id: 'sleeping_fox', label: 'Sleeping Fox', category: DecorCategory.companions, baseWidth: 74, baseHeight: 64),
    DecorCatalogItem(id: 'ribbon_bunny', label: 'Ribbon Bunny', category: DecorCategory.companions, baseWidth: 52, baseHeight: 78),
    DecorCatalogItem(id: 'classical_bust', label: 'Laurel Bust', category: DecorCategory.companions, baseWidth: 58, baseHeight: 82),
    DecorCatalogItem(id: 'sleepy_dragon', label: 'Dreaming Dragon', category: DecorCategory.companions, baseWidth: 70, baseHeight: 78),
  ];

  static DecorCatalogItem? byId(String id) {
    for (final item in items) {
      if (item.id == id) return item;
    }
    return null;
  }
}

/// Ordered shelf item slot representation: `{type, bookId or assetId, scale}`.
class ShelfItemSlot {
  final String type; // 'book' or 'decor'
  final String? bookId;
  final String? assetId;
  final double scale;

  const ShelfItemSlot({
    required this.type,
    this.bookId,
    this.assetId,
    this.scale = 1.0,
  });

  bool get isBook => type == 'book' && bookId != null;
  bool get isDecor => type == 'decor' && assetId != null;

  Map<String, dynamic> toJson() => {
        'type': type,
        if (bookId != null) 'bookId': bookId,
        if (assetId != null) 'assetId': assetId,
        'scale': scale,
      };

  factory ShelfItemSlot.fromJson(Map<String, dynamic> json) => ShelfItemSlot(
        type: json['type']?.toString() ?? 'decor',
        bookId: json['bookId']?.toString(),
        assetId: json['assetId']?.toString(),
        scale: (json['scale'] as num?)?.toDouble() ?? 1.0,
      );
}

class PlacedShelfDecor {
  final String instanceId;
  final String shelfId;
  final String assetId;
  /// Book index after which (or before which) this decor sits:
  /// 0 = before first book, N = after Nth book (at slot gap N).
  final int slotIndex;
  final double scale;

  const PlacedShelfDecor({
    required this.instanceId,
    required this.shelfId,
    required this.assetId,
    required this.slotIndex,
    this.scale = 1.0,
  });

  PlacedShelfDecor copyWith({
    String? instanceId,
    String? shelfId,
    String? assetId,
    int? slotIndex,
    double? scale,
  }) =>
      PlacedShelfDecor(
        instanceId: instanceId ?? this.instanceId,
        shelfId: shelfId ?? this.shelfId,
        assetId: assetId ?? this.assetId,
        slotIndex: slotIndex ?? this.slotIndex,
        scale: scale ?? this.scale,
      );

  Map<String, dynamic> toJson() => {
        'instanceId': instanceId,
        'shelfId': shelfId,
        'assetId': assetId,
        'slotIndex': slotIndex,
        'scale': scale,
      };

  factory PlacedShelfDecor.fromJson(Map<String, dynamic> json) =>
      PlacedShelfDecor(
        instanceId: json['instanceId']?.toString() ?? UniqueKey().toString(),
        shelfId: json['shelfId']?.toString() ?? '',
        assetId: json['assetId']?.toString() ?? DecorCatalog.items.first.id,
        slotIndex: (json['slotIndex'] as num?)?.toInt() ?? 0,
        scale: (json['scale'] as num?)?.toDouble().clamp(0.6, 1.5) ?? 1.0,
      );
}

class ShelfDecorNotifier extends StateNotifier<List<PlacedShelfDecor>> {
  final ApiClient? _apiClient;
  static const _storageKey = 'booklynn_shelf_decor_slots_v1';

  ShelfDecorNotifier(this._apiClient) : super(const []) {
    load();
  }

  Future<void> load() async {
    try {
      final prefs = await AccountPreferences.getInstance();
      final raw = prefs.getString(_storageKey);
      if (raw != null && raw.isNotEmpty) {
        final list = jsonDecode(raw) as List<dynamic>;
        state = list
            .whereType<Map>()
            .map((m) => PlacedShelfDecor.fromJson(Map<String, dynamic>.from(m)))
            .toList();
      }
    } catch (_) {}
  }

  Future<void> _persist() async {
    try {
      final prefs = await AccountPreferences.getInstance();
      await prefs.setString(
        _storageKey,
        jsonEncode(state.map((e) => e.toJson()).toList()),
      );
    } catch (_) {}
  }

  Future<void> addDecor({
    required String shelfId,
    required String assetId,
    required int slotIndex,
    double scale = 1.0,
  }) async {
    final instanceId =
        'decor-${DateTime.now().microsecondsSinceEpoch}-${state.length}';
    final placed = PlacedShelfDecor(
      instanceId: instanceId,
      shelfId: shelfId,
      assetId: assetId,
      slotIndex: slotIndex < 0 ? 0 : slotIndex,
      scale: scale.clamp(0.6, 1.5),
    );
    state = [...state, placed];
    await _persist();

    final cleanShelfUuid = shelfId.startsWith('custom:')
        ? shelfId.substring('custom:'.length)
        : shelfId;
    final client = _apiClient;
    if (client != null &&
        R02SpineService.isSyncableBookId(cleanShelfUuid) &&
        (client.tokenProvider()?.isNotEmpty ?? false)) {
      final item = DecorCatalog.byId(assetId);
      try {
        await client.post('/shelves-studio/$cleanShelfUuid/decorations', body: {
          'tierIndex': 0,
          'decorationKey': assetId,
          'displayName': item?.label ?? assetId,
          'is3d': false,
          'positionX': slotIndex.toDouble(),
          'positionY': 0.0,
          'scale': scale,
          'rotationDeg': 0.0,
        });
      } catch (_) {}
    }
  }

  Future<void> moveDecor(String instanceId, int newSlotIndex, {String? shelfId}) async {
    state = [
      for (final d in state)
        if (d.instanceId == instanceId)
          d.copyWith(shelfId: shelfId, slotIndex: newSlotIndex < 0 ? 0 : newSlotIndex)
        else
          d,
    ];
    await _persist();
  }

  Future<void> updateScale(String instanceId, double scale) async {
    state = [
      for (final d in state)
        if (d.instanceId == instanceId)
          d.copyWith(scale: scale.clamp(0.65, 1.45))
        else
          d,
    ];
    await _persist();
  }

  Future<void> removeDecor(String instanceId) async {
    state = state.where((d) => d.instanceId != instanceId).toList();
    await _persist();
  }

  /// Interleaves ordered books and placed decorations into one canonical
  /// bottom-aligned slot sequence `{type, bookId or assetId, scale}`.
  static List<ShelfItemSlot> buildShelfSlots({
    required List<String> bookIds,
    required List<PlacedShelfDecor> decor,
  }) {
    final byGap = <int, List<PlacedShelfDecor>>{};
    for (final d in decor) {
      final clamped = d.slotIndex.clamp(0, bookIds.length);
      byGap.putIfAbsent(clamped, () => []).add(d);
    }
    final slots = <ShelfItemSlot>[];
    for (var i = 0; i <= bookIds.length; i++) {
      final gapDecor = byGap[i];
      if (gapDecor != null) {
        for (final d in gapDecor) {
          slots.add(ShelfItemSlot(
            type: 'decor',
            assetId: d.assetId,
            scale: d.scale,
          ));
        }
      }
      if (i < bookIds.length) {
        slots.add(ShelfItemSlot(type: 'book', bookId: bookIds[i]));
      }
    }
    return slots;
  }
}

final shelfDecorProvider =
    StateNotifierProvider<ShelfDecorNotifier, List<PlacedShelfDecor>>((ref) {
  ApiClient? client;
  try {
    client = ref.read(apiClientProvider);
  } catch (_) {}
  return ShelfDecorNotifier(client);
});
