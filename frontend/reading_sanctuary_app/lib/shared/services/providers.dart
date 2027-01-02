import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import '../../core/account_preferences.dart';
import '../../features/journal/application/completed_journal_records.dart';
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
  Future<List<Book>> build() {
    final repo = ref.watch(bookRepositoryProvider);
    final owner = ref.watch(authNotifierProvider.select((state) => state.user?.id));
    return _loadWithArchive(repo, owner);
  }

  Future<List<Book>> _loadWithArchive(BookRepository repo, String? owner) async {
    final books = await repo.getBooks();
    // Journal persistence must not delay publication of library state.
    unawaited(_archiveBooks(books, owner));
    return books;
  }

  Future<void> _archiveBooks(List<Book> books, String? owner) async {
    try {
      final prefs = await AccountPreferences.forAccount(owner);
      await CompletedJournalArchive(prefs).reconcile(books);
    } catch (error) {
      debugPrint('Journal archive reconciliation failed: ${error.runtimeType}');
    }
  }

  Future<List<Book>> _refresh(BookRepository repo) {
    final owner = ref.read(authNotifierProvider).user?.id;
    return _loadWithArchive(repo, owner);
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
    // Completion and DNF must not remove local reading files.
    state = AsyncData(await _refresh(repo));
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
    state = AsyncData(await _refresh(repo));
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
    state = AsyncData(await _refresh(repo));
  }

  Future<void> setPage(String id, int page) async {
    final repo = ref.read(bookRepositoryProvider);
    await repo.setPage(id, page);
    state = AsyncData(await _refresh(repo));
  }

  Future<void> updateBookDetails(Book book) async {
    final repo = ref.read(bookRepositoryProvider);
    await repo.updateBookDetails(book);
    state = AsyncData(await _refresh(repo));
  }

  Future<void> moveToDeleted(String id) async {
    final repo = ref.read(bookRepositoryProvider);
    await repo.moveToDeleted(id);
    state = AsyncData(await _refresh(repo));
    ref.invalidate(deletedBooksProvider);
  }

  Future<void> restoreBook(String id) async {
    final repo = ref.read(bookRepositoryProvider);
    await repo.restoreBook(id);
    state = AsyncData(await _refresh(repo));
    ref.invalidate(deletedBooksProvider);
  }

  Future<void> permanentlyDeleteBook(String id) async {
    final repo = ref.read(bookRepositoryProvider);
    await repo.permanentlyDeleteBook(id);
    state = AsyncData(await _refresh(repo));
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
