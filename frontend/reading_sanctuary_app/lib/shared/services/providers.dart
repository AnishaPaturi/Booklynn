import '../../features/audiobook/presentation/providers/audiobook_providers.dart';
import '../../features/audiobook/data/models/audiobook.dart';
import '../../core/sync/providers/sync_providers.dart';
import 'package:reading_sanctuary_app/features/authentication/presentation/providers/auth_provider.dart';
import '../../features/library/data/services/local_book_import_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/network/network_providers.dart';
import '../models/book.dart';
import 'book_repository.dart';
import 'http_book_repository.dart';

final bookRepositoryProvider = Provider<BookRepository>((ref) {
  ref.watch(authNotifierProvider.select((state) => state.user?.id));
  final audiobooks = usesAndroidLocalLibrary
      ? ref.watch(audiobookLocalDatasourceProvider)
      : null;
  return HttpBookRepository(
      apiClient: ref.watch(apiClientProvider),
      localOnly: usesAndroidLocalLibrary,
      syncLocalImports: usesAndroidLocalLibrary,
      deletedLegacyAudioBooks: audiobooks == null
          ? null
          : () async {
              await audiobooks.init();
              return [
                for (final audio in audiobooks.getAllAudiobooks())
                  if (audio.deletedAt != null)
                    Book(
                      id: 'local-audio:${audio.id}',
                      title: audio.title,
                      author: audio.author,
                      genre: audio.metadata['genre'] ?? '',
                      description: audio.description ?? '',
                      status: ReadingStatus.deleted,
                      deletedAt: audio.deletedAt,
                      progress: 0,
                      pages: 0,
                      addedAt: audio.dateAdded,
                      coverColors: const [],
                      formats: const [BookFormat.audiobook],
                    ),
              ];
            },
      legacyAudioBooks: audiobooks == null
          ? null
          : () async {
              await audiobooks.init();
              return [
                for (final audio in audiobooks.getAllAudiobooks())
                  if (audio.deletedAt == null &&
                      audio.metadata['hidden'] != 'true')
                    Book(
                      id: 'local-audio:${audio.id}',
                      title: audio.title,
                      author: audio.author,
                      genre: audio.metadata['genre'] ?? '',
                      description: audio.description ?? '',
                      status: switch (audio.status) {
                        AudiobookStatus.current =>
                          ReadingStatus.currentlyReading,
                        AudiobookStatus.completed => ReadingStatus.completed,
                        AudiobookStatus.notStarted => ReadingStatus.wantToRead,
                      },
                      progress:
                          audio.status == AudiobookStatus.completed ? 1.0 : 0.0,
                      pages: 0,
                      addedAt: audio.dateAdded,
                      coverColors: const [],
                      coverImageUrl: audio.coverPath,
                      audioDurationSeconds: audio.totalDurationMs > 0
                          ? audio.totalDurationMs ~/ 1000
                          : null,
                      formats: const [BookFormat.audiobook],
                      files: [
                        for (final track
                            in audiobooks.getTracksForBook(audio.id))
                          for (final format in BookFileFormat.values)
                            if (format.isAudio &&
                                format.extensionName ==
                                    track.format.toLowerCase() &&
                                track.filePath.isNotEmpty &&
                                !track.filePath.startsWith('http'))
                              BookFile(
                                id: track.filePath,
                                format: format,
                                fileName: track.fileName
                                        .toLowerCase()
                                        .endsWith('.${format.extensionName}')
                                    ? track.fileName
                                    : '${track.fileName}.${format.extensionName}',
                                fileSize: track.fileSizeBytes,
                              ),
                      ],
                    ),
              ]
                  .where((book) =>
                      book.files.isNotEmpty ||
                      book.status == ReadingStatus.completed)
                  .toList();
            });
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
    final repo = ref.read(bookRepositoryProvider);
    await repo.addBook(book);
    state = AsyncData(await repo.getBooks());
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
