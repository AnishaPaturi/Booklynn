import '../../core/sync/providers/sync_providers.dart';
import 'package:reading_sanctuary_app/features/authentication/presentation/providers/auth_provider.dart';
import '../../features/library/data/services/local_book_import_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/network/api_config.dart';
import '../../core/network/network_providers.dart';
import '../models/book.dart';
import 'book_repository.dart';
import 'http_book_repository.dart';

final bookRepositoryProvider = Provider<BookRepository>((ref) {
  ref.watch(authNotifierProvider.select((state) => state.user?.id));
  return HttpBookRepository(
    apiClient: ref.watch(apiClientProvider),
    localOnly: usesMobileLocalLibrary,
    syncLocalImports: usesMobileLocalLibrary,
    cloudMetadata: ApiConfig.iosCloudLibrary,
  );
});

class BooksNotifier extends AsyncNotifier<List<Book>> {
  @override
  Future<List<Book>> build() => ref.watch(bookRepositoryProvider).getBooks();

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
    final previous =
        state.valueOrNull?.where((book) => book.id == id).firstOrNull;
    final repo = ref.read(bookRepositoryProvider);
    await repo.updateStatus(
      id,
      status,
      dnfDate: dnfDate,
      dnfReason: dnfReason,
      dnfNotes: dnfNotes,
    );
    if (previous != null &&
        (status == ReadingStatus.completed || status == ReadingStatus.dnf)) {
      final downloads = ref.read(downloadManagerProvider);
      for (final file in previous.files) {
        await downloads.deleteDownload(file.id);
      }
    }
    state = AsyncData(await repo.getBooks());
  }

  Future<void> addBook(Book book) async {
    await addBookAndGetId(book);
  }

  Future<String> addBookAndGetId(Book book) async {
    final repo = ref.read(bookRepositoryProvider);
    final String id;
    if (repo is HttpBookRepository && repo.cloudMetadata) {
      id = await repo.createCloudBook(book);
    } else {
      await repo.addBook(book);
      id = book.id;
    }
    state = AsyncData(await repo.getBooks());
    return id;
  }

  Future<void> setProgress(String id, double progress) async {
    final repo = ref.read(bookRepositoryProvider);
    await repo.updateProgress(id, progress);
    state = AsyncData(await repo.getBooks());
  }

  Future<void> setPage(String id, int page) async {
    final repo = ref.read(bookRepositoryProvider);
    await repo.setPage(id, page);
    state = AsyncData(await repo.getBooks());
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
