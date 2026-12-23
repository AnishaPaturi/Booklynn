import 'dart:convert';
import 'package:reading_sanctuary_app/core/account_preferences.dart';
import '../models/bookshelf_model.dart';
import '../services/bookshelf_api_service.dart';

class BookshelfRepository {
  late final _accountStore = _preferences();
  final Future<AccountPreferences> Function() _preferences;
  final BookshelfApiService? _apiService;
  static const String _storageKey = 'sanctuary_bookshelves_v2';

  BookshelfRepository({
    BookshelfApiService? apiService,
    Future<AccountPreferences> Function()? preferences,
  })  : _apiService = apiService,
        _preferences = preferences ?? AccountPreferences.getInstance;

  bool _isLocalId(String id) =>
      id.startsWith('local_') || id.startsWith('local-audio:');

  BookshelfModel _retainLocalBooks(
      BookshelfModel remote, List<BookshelfModel> cached) {
    final ids = <String>{
      ...remote.bookIds,
      for (final shelf in cached)
        if (shelf.id == remote.id) ...shelf.bookIds.where(_isLocalId),
    }.toList();
    return remote.copyWith(bookIds: ids, bookCount: ids.length);
  }

  Future<List<BookshelfModel>> getShelves({bool forceRefresh = false}) async {
    final api = _apiService;
    if (api == null) return _loadCachedShelves();
    try {
      final cached = await _loadCachedShelves();
      final remote = (await api.fetchShelves())
          .map((shelf) => _retainLocalBooks(shelf, cached))
          .toList();
      remote.addAll(cached.where((shelf) =>
          _isLocalId(shelf.id) && !remote.any((item) => item.id == shelf.id)));
      await _cacheShelves(remote);
      return remote;
    } catch (_) {
      // Fallback to local storage if API call fails
      return _loadCachedShelves();
    }
  }

  Future<BookshelfModel> createShelf({
    required String name,
    String? description,
    String? color,
    String? themeColor,
    String? accentColor,
    String? icon,
    String? backgroundStyle,
    String? layoutStyle,
    bool? isFavorite,
    int? sortOrder,
    String? arrangementConfig,
  }) async {
    final api = _apiService;
    if (api != null) {
      final created = await api.createShelf(
        name: name,
        description: description,
        color: color,
        themeColor: themeColor,
        accentColor: accentColor,
        icon: icon,
        backgroundStyle: backgroundStyle,
        layoutStyle: layoutStyle,
        isFavorite: isFavorite,
        sortOrder: sortOrder,
        arrangementConfig: arrangementConfig,
      );
      final current = await _loadCachedShelves();
      await _cacheShelves([...current, created]);
      return created;
    }
    // Fallback local shelf creation
    final localShelf = BookshelfModel(
      id: 'local_${DateTime.now().millisecondsSinceEpoch}',
      name: name.trim(),
      description: description?.trim(),
      color: color,
      themeColor: themeColor ?? color ?? '#2C221E',
      accentColor: accentColor ?? '#D4AF37',
      icon: icon ?? 'shelves',
      backgroundStyle: backgroundStyle ?? 'solid',
      layoutStyle: layoutStyle ?? 'shelf',
      isFavorite: isFavorite ?? false,
      sortOrder: sortOrder ?? 0,
      bookCount: 0,
      bookIds: const [],
      createdAt: DateTime.now(),
      arrangementConfig: arrangementConfig,
    );
    final current = await _loadCachedShelves();
    await _cacheShelves([...current, localShelf]);
    return localShelf;
  }

  Future<BookshelfModel> updateShelf({
    required String shelfId,
    String? name,
    String? description,
    String? color,
    String? themeColor,
    String? accentColor,
    String? icon,
    String? backgroundStyle,
    String? layoutStyle,
    bool? isFavorite,
    int? sortOrder,
    String? arrangementConfig,
  }) async {
    final api = _apiService;
    if (api != null) {
      final updated = await api.updateShelf(
        shelfId: shelfId,
        name: name,
        description: description,
        color: color,
        themeColor: themeColor,
        accentColor: accentColor,
        icon: icon,
        backgroundStyle: backgroundStyle,
        layoutStyle: layoutStyle,
        isFavorite: isFavorite,
        sortOrder: sortOrder,
        arrangementConfig: arrangementConfig,
      );
      final current = await _loadCachedShelves();
      final merged = _retainLocalBooks(updated, current);
      final next = current.map((s) => s.id == shelfId ? merged : s).toList();
      await _cacheShelves(next);
      return merged;
    }
    final current = await _loadCachedShelves();
    final idx = current.indexWhere((s) => s.id == shelfId);
    if (idx >= 0) {
      final existing = current[idx];
      final updated = existing.copyWith(
        name: name,
        description: description,
        color: color,
        themeColor: themeColor,
        accentColor: accentColor,
        icon: icon,
        backgroundStyle: backgroundStyle,
        layoutStyle: layoutStyle,
        isFavorite: isFavorite,
        sortOrder: sortOrder,
        arrangementConfig: arrangementConfig,
      );
      current[idx] = updated;
      await _cacheShelves(current);
      return updated;
    }
    throw Exception('Bookshelf not found');
  }

  Future<void> deleteShelf(String shelfId) async {
    await _apiService?.deleteShelf(shelfId);
    final current = await _loadCachedShelves();
    await _cacheShelves(current.where((s) => s.id != shelfId).toList());
  }

  Future<void> addBookToShelf(String shelfId, String bookId) async {
    if (!_isLocalId(shelfId) && !_isLocalId(bookId)) {
      await _apiService?.addBookToShelf(shelfId, bookId);
    }
    final current = await _loadCachedShelves();
    final updated = current.map((s) {
      if (s.id == shelfId) {
        if (!s.bookIds.contains(bookId)) {
          final nextIds = [...s.bookIds, bookId];
          return s.copyWith(bookIds: nextIds, bookCount: nextIds.length);
        }
      }
      return s;
    }).toList();
    await _cacheShelves(updated);
  }

  Future<void> removeBookFromShelf(String shelfId, String bookId) async {
    if (!_isLocalId(shelfId) && !_isLocalId(bookId)) {
      await _apiService?.removeBookFromShelf(shelfId, bookId);
    }
    final current = await _loadCachedShelves();
    final updated = current.map((s) {
      if (s.id == shelfId) {
        final nextIds = s.bookIds.where((id) => id != bookId).toList();
        return s.copyWith(bookIds: nextIds, bookCount: nextIds.length);
      }
      return s;
    }).toList();
    await _cacheShelves(updated);
  }

  Future<List<BookshelfModel>> _loadCachedShelves() async {
    try {
      final prefs = await _accountStore;
      final data = prefs.getString(_storageKey);
      if (data != null && data.isNotEmpty) {
        final decoded = jsonDecode(data);
        if (decoded is List) {
          return decoded
              .map((item) =>
                  BookshelfModel.fromJson(item as Map<String, dynamic>))
              .toList();
        }
      }
    } catch (_) {}
    return [];
  }

  Future<void> _cacheShelves(List<BookshelfModel> shelves) async {
    try {
      final prefs = await _accountStore;
      final encoded = jsonEncode(shelves.map((s) => s.toJson()).toList());
      await prefs.setString(_storageKey, encoded);
    } catch (_) {}
  }
}
