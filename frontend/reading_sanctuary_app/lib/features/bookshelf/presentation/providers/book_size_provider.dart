import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:reading_sanctuary_app/core/account_preferences.dart';
import 'package:reading_sanctuary_app/features/authentication/presentation/providers/auth_provider.dart';

import '../../../../core/network/network_providers.dart';

class BookSizeSettings {
  final Map<String, double> heightFactors; // bookId -> factor (e.g. 1.0)
  final Map<String, String> presets; // bookId -> 'S', 'M', 'L'
  final bool isResizeModeActive;
  final String? selectedBookId;
  final String viewMode; // 'covers', 'spines', or 'hybrid'
  // Individual placements, scoped by shelf ID and book ID.
  final Map<String, bool> hybridSpines;

  const BookSizeSettings({
    this.heightFactors = const {},
    this.presets = const {},
    this.isResizeModeActive = false,
    this.selectedBookId,
    this.viewMode = 'covers',
    this.hybridSpines = const {},
  });

  double factorFor(String bookId) => heightFactors[bookId] ?? 1.0;
  String presetFor(String bookId) => presets[bookId] ?? 'M';

  static String hybridPlacementKey(String shelfId, String bookId) =>
      jsonEncode([shelfId, bookId]);

  bool? hybridSpineFor(String shelfId, String bookId) =>
      hybridSpines[hybridPlacementKey(shelfId, bookId)];

  BookSizeSettings copyWith({
    Map<String, double>? heightFactors,
    Map<String, String>? presets,
    bool? isResizeModeActive,
    String? selectedBookId,
    bool clearSelectedBookId = false,
    String? viewMode,
    Map<String, bool>? hybridSpines,
  }) {
    return BookSizeSettings(
      heightFactors: heightFactors ?? this.heightFactors,
      presets: presets ?? this.presets,
      isResizeModeActive: isResizeModeActive ?? this.isResizeModeActive,
      selectedBookId:
          clearSelectedBookId ? null : (selectedBookId ?? this.selectedBookId),
      viewMode: viewMode ?? this.viewMode,
      hybridSpines: hybridSpines ?? this.hybridSpines,
    );
  }
}

class BookSizeNotifier extends StateNotifier<BookSizeSettings> {
  final Ref _ref;
  static const _storageKey = 'sanctuary_book_sizes';
  static const _viewModeKey = 'sanctuary_bookshelf_view_mode';
  static const _hybridKey = 'sanctuary_bookshelf_hybrid_placements_v1';
  final Future<AccountPreferences> _preferences;
  Future<void> _hybridWrites = Future<void>.value();

  BookSizeNotifier(this._ref, {String? owner})
      : _preferences = AccountPreferences.forAccount(owner),
        super(const BookSizeSettings()) {
    _loadFromCache();
  }

  Future<void> _loadFromCache() async {
    try {
      final prefs = await _preferences;
      if (!mounted) return;
      final vm = prefs.getString(_viewModeKey) ?? 'covers';
      final savedHybrid = <String, bool>{};
      try {
        final raw = jsonDecode(prefs.getString(_hybridKey) ?? '{}');
        if (raw is Map) {
          for (final entry in raw.entries) {
            if (entry.key is String && entry.value is bool) {
              savedHybrid[entry.key as String] = entry.value as bool;
            }
          }
        }
      } catch (_) {}
      state = state.copyWith(hybridSpines: {...savedHybrid, ...state.hybridSpines});

      final jsonStr = prefs.getString(_storageKey);
      if (jsonStr != null && jsonStr.isNotEmpty) {
        final decoded = jsonDecode(jsonStr) as Map<String, dynamic>;
        final factors = <String, double>{};
        final presets = <String, String>{};

        decoded.forEach((k, v) {
          if (v is Map) {
            factors[k] = (v['factor'] as num?)?.toDouble() ?? 1.0;
            presets[k] = v['preset']?.toString() ?? 'M';
          } else if (v is num) {
            factors[k] = v.toDouble();
            presets[k] = 'M';
          }
        });

        state = state.copyWith(
          heightFactors: factors,
          presets: presets,
          viewMode: vm,
        );
      } else {
        state = state.copyWith(viewMode: vm);
      }
    } catch (_) {}
  }

  Future<void> _saveToCache() async {
    try {
      final prefs = await _preferences;
      await prefs.setString(_viewModeKey, state.viewMode);

      final map = <String, dynamic>{};
      state.heightFactors.forEach((k, v) {
        map[k] = {
          'factor': v,
          'preset': state.presets[k] ?? 'M',
        };
      });
      await prefs.setString(_storageKey, jsonEncode(map));
    } catch (_) {}
  }

  void toggleViewMode() {
    final next = switch (state.viewMode) {
      'covers' => 'spines',
      'spines' => 'hybrid',
      _ => 'covers',
    };
    state = state.copyWith(viewMode: next);
    _saveToCache();
  }

  void setViewMode(String mode) {
    if (mode != 'covers' && mode != 'spines' && mode != 'hybrid') return;
    if (state.viewMode == mode) return;
    state = state.copyWith(viewMode: mode);
    _saveToCache();
  }

  void toggleHybridPlacement(String shelfId, String bookId,
      {required bool currentlySpine}) {
    if (state.viewMode != 'hybrid' || state.isResizeModeActive) return;
    final key = BookSizeSettings.hybridPlacementKey(shelfId, bookId);
    final updated = {...state.hybridSpines, key: !currentlySpine};
    state = state.copyWith(hybridSpines: updated);
    // Snapshot and serialize writes so rapid taps cannot persist stale values.
    final snapshot = jsonEncode(updated);
    _hybridWrites = _hybridWrites.then((_) async {
      try {
        await (await _preferences).setString(_hybridKey, snapshot);
      } catch (_) {}
    });
  }

  void toggleResizeMode() {
    state = state.copyWith(
      isResizeModeActive: !state.isResizeModeActive,
      clearSelectedBookId: state.isResizeModeActive,
    );
  }

  void selectBook(String bookId) {
    if (!state.isResizeModeActive) return;
    state = state.copyWith(
      selectedBookId: state.selectedBookId == bookId ? null : bookId,
      clearSelectedBookId: state.selectedBookId == bookId,
    );
  }

  void setHeightFactor(String bookId, double factor) {
    final factors = Map<String, double>.from(state.heightFactors);
    factors[bookId] = factor.clamp(0.7, 1.4);
    state = state.copyWith(heightFactors: factors);
  }

  void setPreset(String bookId, String preset) {
    double factor;
    switch (preset.toUpperCase()) {
      case 'S':
        factor = 0.82;
        break;
      case 'L':
        factor = 1.25;
        break;
      case 'M':
      default:
        factor = 1.0;
        break;
    }

    final factors = Map<String, double>.from(state.heightFactors);
    final presets = Map<String, String>.from(state.presets);
    factors[bookId] = factor;
    presets[bookId] = preset.toUpperCase();

    state = state.copyWith(heightFactors: factors, presets: presets);
  }

  void autoResetSelected() {
    if (state.selectedBookId == null) return;
    final bookId = state.selectedBookId!;
    final factors = Map<String, double>.from(state.heightFactors)
      ..remove(bookId);
    final presets = Map<String, String>.from(state.presets)..remove(bookId);
    state = state.copyWith(heightFactors: factors, presets: presets);
  }

  void autoResetAll() {
    state = state.copyWith(heightFactors: const {}, presets: const {});
    _saveToCache();
  }

  Future<void> done() async {
    state =
        state.copyWith(isResizeModeActive: false, clearSelectedBookId: true);
    await _saveToCache();

    // Sync to backend if online
    try {
      final client = _ref.read(apiClientProvider);
      for (final entry in state.heightFactors.entries) {
        await client.post('/shelves/customizations', body: {
          'bookId': entry.key,
          'heightFactor': entry.value,
          'presetSize': state.presets[entry.key] ?? 'M',
        });
      }
    } catch (_) {}
  }
}

final bookSizeProvider =
    StateNotifierProvider<BookSizeNotifier, BookSizeSettings>((ref) {
  final owner = ref.watch(authNotifierProvider.select((state) => state.user?.id));
  return BookSizeNotifier(ref, owner: owner);
});
