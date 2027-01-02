import 'dart:io';
import 'package:flutter/foundation.dart';
import '../../core/account_preferences.dart';
import '../../features/book_discovery/services/local_device_books_service.dart';
import '../../features/reader/presentation/providers/reader_provider.dart'
    show authTokenProvider;
import 'package:reading_sanctuary_app/features/authentication/presentation/providers/auth_provider.dart';
import '../../features/library/data/services/local_book_import_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/network/api_config.dart';
import '../../core/network/network_providers.dart';
import '../models/book.dart';
import 'book_repository.dart';
import 'http_book_repository.dart';

final bookRepositoryProvider = Provider<BookRepository>((ref) {
  final isAuthenticated =
      ref.watch(authNotifierProvider.select((state) => state.isAuthenticated));
  final owner =
      ref.watch(authNotifierProvider.select((state) => state.user?.id));
  ref.watch(authTokenProvider);
  Future<AccountPreferences> preferences() =>
      AccountPreferences.forAccount(owner);
  final nativeLocal = !kIsWeb && (Platform.isAndroid || Platform.isIOS);
  return HttpBookRepository(
    apiClient: ref.watch(apiClientProvider).boundToCurrentSession(),
    preferences: preferences,
    localDeviceBooksService: LocalDeviceBooksService(preferences: preferences),
    localOnly: !isAuthenticated,
    syncLocalImports: nativeLocal || usesMobileLocalLibrary || ApiConfig.iosCloudLibrary,
    metadataOnlyImports: nativeLocal,
    cloudMetadata: ApiConfig.iosCloudLibrary,
  );
});

class BooksNotifier extends AsyncNotifier<List<Book>> {
  @override
  Future<List<Book>> build() async {
    final repo = ref.watch(bookRepositoryProvider);
    if (repo is! HttpBookRepository) return repo.getBooks();
    var disposed = false;
    ref.onDispose(() => disposed = true);
    final cacheClock = Stopwatch()..start();
    final cached = await repo.getCachedBooks();
    debugPrint('Booklynn perf library_cache_ms=${cacheClock.elapsedMilliseconds}');
    if (disposed) return cached;
    List<Book> baseline = cached;
    void publish(List<Book> fresh) {
      if (disposed) return;
      final current = state.valueOrNull;
      if (current == null || identical(current, baseline)) {
        state = AsyncData(fresh);
        baseline = fresh;
        return;
      }
      final oldById = {for (final book in baseline) book.id: book};
      final currentById = {for (final book in current) book.id: book};
      final freshIds = fresh.map((book) => book.id).toSet();
      final merged = <Book>[
        for (final book in fresh)
          if (!(oldById.containsKey(book.id) && !currentById.containsKey(book.id)))
            // Prefer a local edit made during this fetch, not the older snapshot.
            if (oldById.containsKey(book.id) &&
                !identical(oldById[book.id], currentById[book.id]))
              currentById[book.id] ?? book
            else
              book,
        for (final book in current)
          if (!freshIds.contains(book.id) && !oldById.containsKey(book.id)) book,
      ];
      state = AsyncData(merged);
      baseline = fresh;
    }
    if (cached.isEmpty) {
      final fetchClock = Stopwatch()..start();
      try {
        return await repo.getBooks(onMetadata: publish);
      } finally {
        debugPrint('Booklynn perf library_cold_fetch_ms=${fetchClock.elapsedMilliseconds}');
      }
    }
    // Let Riverpod publish the cached result before refreshing the library.
    Future<void>.delayed(Duration.zero, () async {
      if (disposed) return;
      final refreshClock = Stopwatch()..start();
      try {
        final fresh = await repo.getBooks(onMetadata: publish);
        publish(fresh);
      } catch (_) {
        // Keep the usable cached library when refresh fails.
      } finally {
        debugPrint('Booklynn perf library_refresh_ms=${refreshClock.elapsedMilliseconds}');
      }
    });
    return cached;
  }

  /// Publish the already-persisted local file without blocking on the network.
  void publishLocalImport(Book book) {
    final existing = state.valueOrNull ?? const <Book>[];
    state = AsyncData([book, ...existing.where((item) => item.id != book.id)]);
  }

  Future<void> setStatus(
    String id,
    ReadingStatus status, {
    DateTime? dnfDate,
    String? dnfReason,
    String? dnfNotes,
  }) async {
    if (status == ReadingStatus.deleted) {
      await moveToDeleted(id);
      return;
    }
    final repo = ref.read(bookRepositoryProvider);
    await repo.updateStatus(
      id,
      status,
      dnfDate: dnfDate,
      dnfReason: dnfReason,
      dnfNotes: dnfNotes,
    );
    state = AsyncData(await repo.getBooks());
  }

  Future<Book?> addBook(Book book) async {
    final repo = ref.read(bookRepositoryProvider);
    final Book created;
    if (repo is HttpBookRepository && repo.cloudMetadata) {
      final id = await repo.createCloudBook(book);
      created = book.copyWith(id: id);
    } else if (repo is HttpBookRepository) {
      created = await repo.addBookAndReturn(book);
    } else {
      await repo.addBook(book);
      created = book;
    }
    state = AsyncData(await repo.getBooks());
    return created;
  }

  Future<String> addBookAndGetId(Book book) async {
    final created = await addBook(book);
    return created?.id ?? book.id;
  }

  Future<void> setFavorite(Book book, bool favorite) async {
    final repo = ref.read(bookRepositoryProvider);
    if (repo is HttpBookRepository) {
      await repo.setFavorite(book.id, favorite);
    } else {
      await repo.updateBookDetails(book.copyWith(favorite: favorite));
    }
    final existing = state.valueOrNull;
    if (existing != null) {
      state = AsyncData([
        for (final current in existing)
          if (current.id == book.id)
            current.copyWith(favorite: favorite)
          else
            current,
      ]);
    }
  }

  Future<void> setProgress(String id, double progress) async {
    final repo = ref.read(bookRepositoryProvider);
    await repo.updateProgress(id, progress);
    final books = repo is HttpBookRepository
        ? await repo.getCachedBooks()
        : await repo.getBooks();
    if (identical(ref.read(bookRepositoryProvider), repo)) {
      state = AsyncData(books);
    }
  }

  Future<void> setPage(String id, int page) async {
    final repo = ref.read(bookRepositoryProvider);
    await repo.setPage(id, page);
    final books = repo is HttpBookRepository
        ? await repo.getCachedBooks()
        : await repo.getBooks();
    if (identical(ref.read(bookRepositoryProvider), repo)) {
      state = AsyncData(books);
    }
  }

  Future<void> updateBookDetails(Book book) async {
    final repo = ref.read(bookRepositoryProvider);
    await repo.updateBookDetails(book);
    state = AsyncData(await repo.getBooks());
  }

  Future<void> moveToDeleted(String id) async {
    final repo = ref.read(bookRepositoryProvider);
    await repo.moveToDeleted(id);
    state = AsyncData(await repo.getBooks());
    ref.invalidate(deletedBooksProvider);
  }

  Future<void> restoreBook(String id) async {
    final repo = ref.read(bookRepositoryProvider);
    await repo.restoreBook(id);
    state = AsyncData(await repo.getBooks());
    ref.invalidate(deletedBooksProvider);
  }

  Future<void> permanentlyDeleteBook(String id) async {
    final repo = ref.read(bookRepositoryProvider);
    await repo.permanentlyDeleteBook(id);
    state = AsyncData(await repo.getBooks());
    ref.invalidate(deletedBooksProvider);
  }
}

final booksProvider =
    AsyncNotifierProvider<BooksNotifier, List<Book>>(BooksNotifier.new);

final deletedBooksProvider = FutureProvider<List<Book>>((ref) async {
  final repo = ref.watch(bookRepositoryProvider);
  return repo.getDeletedBooks();
});

class SidebarCollapsed extends Notifier<bool> {
  @override
  bool build() => false;
  void toggle() => state = !state;
}

final sidebarCollapsedProvider =
    NotifierProvider<SidebarCollapsed, bool>(SidebarCollapsed.new);
