import 'dart:async';
import '../../../../core/account_preferences.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../shared/models/book.dart';
import '../../../../shared/services/providers.dart';
import '../../data/datasources/audiobook_local_datasource.dart';
import '../../data/models/audiobook.dart';
import 'audiobook_providers.dart';

class AudiobookLibraryFilter {
  final String query;
  final AudiobookStatus? status;
  final bool gridView;
  final String sortBy; // 'recentlyAdded', 'recentlyPlayed', 'title', 'author'

  const AudiobookLibraryFilter({
    this.query = '',
    this.status,
    this.gridView = true,
    this.sortBy = 'recentlyAdded',
  });

  AudiobookLibraryFilter copyWith({
    String? query,
    AudiobookStatus? status,
    bool clearStatus = false,
    bool? gridView,
    String? sortBy,
  }) {
    return AudiobookLibraryFilter(
      query: query ?? this.query,
      status: clearStatus ? null : (status ?? this.status),
      gridView: gridView ?? this.gridView,
      sortBy: sortBy ?? this.sortBy,
    );
  }
}

class AudiobookLibraryFilterNotifier
    extends StateNotifier<AudiobookLibraryFilter> {
  AudiobookLibraryFilterNotifier() : super(const AudiobookLibraryFilter());

  void setQuery(String q) => state = state.copyWith(query: q);
  void setStatus(AudiobookStatus? s) =>
      state = state.copyWith(status: s, clearStatus: s == null);
  void toggleGridView() => state = state.copyWith(gridView: !state.gridView);
  void setGridView(bool grid) => state = state.copyWith(gridView: grid);
  void setSortBy(String sort) => state = state.copyWith(sortBy: sort);
}

final audiobookLibraryFilterProvider = StateNotifierProvider<
    AudiobookLibraryFilterNotifier, AudiobookLibraryFilter>((ref) {
  return AudiobookLibraryFilterNotifier();
});

class AudiobookLibraryState {
  final List<Audiobook> allBooks;
  final bool isLoading;
  final String? errorMessage;

  const AudiobookLibraryState({
    this.allBooks = const [],
    this.isLoading = false,
    this.errorMessage,
  });
}

class AudiobookLibraryNotifier extends StateNotifier<AudiobookLibraryState> {
  final AudiobookLocalDatasource _datasource;
  final VoidCallback? _onLibraryChanged;
  final Future<void> Function()? _retryMetadata;

  AudiobookLibraryNotifier(this._datasource, {VoidCallback? onLibraryChanged,
      Future<void> Function()? retryMetadata})
      : _onLibraryChanged = onLibraryChanged,
        _retryMetadata = retryMetadata,
        super(const AudiobookLibraryState()) {
    refresh();
  }

  Future<void> refresh() async {
    state = AudiobookLibraryState(
      allBooks: state.allBooks,
      isLoading: true,
    );
    try {
      await _datasource.init();
      final now = DateTime.now();
      for (final book in _datasource.getAllAudiobooks()) {
        final deletedAt = book.deletedAt;
        if (deletedAt != null &&
            !deletedAt.add(Book.trashRetention).isAfter(now)) {
          await _datasource.deleteAudiobook(book.id);
        }
      }
      final books =
          List<Audiobook>.unmodifiable(_datasource.getAllAudiobooks());
      if (!mounted) return;
      state = AudiobookLibraryState(
        allBooks: books,
        isLoading: false,
      );
      final retry = _retryMetadata;
      if (retry != null) unawaited(retry());
    } catch (e) {
      if (!mounted) return;
      state = AudiobookLibraryState(
        allBooks: state.allBooks,
        isLoading: false,
        errorMessage: e.toString(),
      );
    }
  }

  Future<void> deleteAudiobook(String id) async {
    await _datasource.init();
    final book = _datasource.getAudiobook(id);
    if (book == null || book.deletedAt != null) return;
    await _datasource.updateAudiobook(book.copyWith(metadata: {
      ...book.metadata,
      'trashDeletedAt': DateTime.now().toUtc().toIso8601String(),
    }));
    await refresh();
    _onLibraryChanged?.call();
  }

  Future<void> restoreAudiobook(String id) async {
    await _datasource.init();
    final book = _datasource.getAudiobook(id);
    final deletedAt = book?.deletedAt;
    if (book == null ||
        deletedAt == null ||
        !deletedAt.add(Book.trashRetention).isAfter(DateTime.now())) {
      await refresh();
      throw StateError('This audiobook is no longer available to restore.');
    }
    await _datasource.updateAudiobook(book.copyWith(
      metadata: {...book.metadata}..remove('trashDeletedAt'),
    ));
    await refresh();
    _onLibraryChanged?.call();
  }

  Future<void> permanentlyDeleteAudiobook(String id) async {
    await _datasource.init();
    if (_datasource.getAudiobook(id)?.deletedAt == null) return;
    await _datasource.deleteAudiobook(id);
    await refresh();
    _onLibraryChanged?.call();
  }
}

final audiobookLibraryLocalDatasourceProvider =
    Provider<AudiobookLocalDatasource>((ref) {
  return ref.watch(audiobookLocalDatasourceProvider);
});

final audiobookLibraryProvider =
    StateNotifierProvider<AudiobookLibraryNotifier, AudiobookLibraryState>(
        (ref) {
  final ds = ref.watch(audiobookLibraryLocalDatasourceProvider);
  return AudiobookLibraryNotifier(
    ds,
    onLibraryChanged: () => ref.invalidate(booksProvider),
    retryMetadata: () async {
      try {
        final service = ref.read(audiobookImportServiceProvider);
        final owner = await AccountPreferences.getInstance();
        await service.retryPendingMetadata(owner);
      } catch (_) {
        // Pending registrations remain queued when the provider is disposed.
      }
    },
  );
});

bool matchesAudiobookEdition(Book book, Audiobook audio) {
  if (book.deletedAt != null || book.status == ReadingStatus.deleted) {
    return false;
  }

  final identity = bookEditionIdentity(book.title, book.author);
  if (identity == null) return false;

  if (identity == bookEditionIdentity(audio.title, audio.author)) {
    return true;
  }

  String withoutArticle(String title) {
    return title.trim().replaceFirst(
          RegExp(r'^(?:the|an|a)\s+', caseSensitive: false),
          '',
        );
  }

  final bookTitle = withoutArticle(book.title);
  final audioTitle = withoutArticle(audio.title);

  final bookIdentity = bookEditionIdentity(bookTitle, book.author);
  final audioIdentity = bookEditionIdentity(audioTitle, audio.author);

  if (bookIdentity != null && bookIdentity == audioIdentity) {
    return true;
  }

  final parts = audioTitle.split(':');
  if (parts.length != 2 || bookTitle.contains(':')) {
    return false;
  }

  final series = book.series?.trim();
  if (series != null &&
      series.isNotEmpty &&
      bookEditionKey(series) != bookEditionKey(parts.last)) {
    return false;
  }

  return bookIdentity != null &&
      bookIdentity == bookEditionIdentity(parts.first, audio.author);
}

final visibleLocalAudiobooksProvider = Provider<List<Audiobook>>((ref) {
  return ref
      .watch(audiobookLibraryProvider)
      .allBooks
      .where(
          (book) => book.metadata['hidden'] != 'true' && book.deletedAt == null)
      .toList();
});

final standaloneLibraryAudiobooksProvider =
    Provider<Map<String, Audiobook>>((ref) {
  final library = ref.watch(booksProvider).valueOrNull ?? const <Book>[];
  return {
    for (final audio in ref.watch(visibleLocalAudiobooksProvider))
      if (library
              .where((book) => matchesAudiobookEdition(book, audio))
              .length !=
          1)
        'local-audio:${audio.id}': audio,
  };
});

final catalogBooksProvider = Provider<AsyncValue<List<Book>>>((ref) {
  final books = ref.watch(booksProvider);
  final local = ref.watch(standaloneLibraryAudiobooksProvider);
  final database = ref.watch(audiobookLibraryLocalDatasourceProvider);
  final visible = ref.watch(visibleLocalAudiobooksProvider);
  if (local.isEmpty && !books.hasValue) return books;
  return AsyncData(groupBookEditions([
    for (final book in books.valueOrNull ?? const <Book>[])
      if (visible.any((audio) =>
          matchesAudiobookEdition(book, audio) &&
          !local.containsKey('local-audio:${audio.id}')))
        book.copyWith(formats: {...book.formats, BookFormat.audiobook}.toList())
      else
        book,
    for (final entry in local.entries)
      Book(
        id: entry.key,
        title: entry.value.title,
        author: entry.value.author,
        genre: entry.value.metadata['genre'] ?? '',
        description: entry.value.description ?? '',
        status: switch (entry.value.status) {
          AudiobookStatus.current => ReadingStatus.currentlyReading,
          AudiobookStatus.completed => ReadingStatus.completed,
          AudiobookStatus.notStarted => ReadingStatus.wantToRead,
        },
        progress: entry.value.totalDurationMs > 0
            ? ((database.getProgress(entry.value.id)?.positionMs ?? 0) /
                    entry.value.totalDurationMs)
                .clamp(0.0, 1.0)
                .toDouble()
            : 0,
        pages: 0,
        formats: const [BookFormat.audiobook],
        addedAt: entry.value.dateAdded,
        coverColors: const [],
        coverImageUrl: entry.value.coverPath,
      ),
  ]));
});

final attachedLibraryAudioProvider = Provider<Map<String, Book>>((ref) {
  final library = ref.watch(booksProvider).valueOrNull ?? const <Book>[];
  final local = ref.watch(visibleLocalAudiobooksProvider);
  return {
    for (final book in library)
      if (book.files.any(
              (file) => file.format.isAudio && file.id.trim().isNotEmpty) &&
          !local.any((audio) => matchesAudiobookEdition(book, audio)))
        'library-audio:${book.id}': book,
  };
});

final combinedAudiobooksProvider = Provider<List<Audiobook>>((ref) {
  return [
    ...ref.watch(visibleLocalAudiobooksProvider),
    for (final entry in ref.watch(attachedLibraryAudioProvider).entries)
      Audiobook(
        id: entry.key,
        title: entry.value.title,
        author: entry.value.author,
        description: entry.value.description,
        coverPath: entry.value.effectiveCoverUrl,
        totalDurationMs: entry.value.files
            .where((f) => f.format.isAudio)
            .fold<int>(0, (sum, f) => sum + (f.durationSeconds ?? 0) * 1000),
        totalTracks: entry.value.files
            .where((f) => f.format.isAudio && f.id.isNotEmpty)
            .length,
        status: switch (entry.value.status) {
          ReadingStatus.currentlyReading => AudiobookStatus.current,
          ReadingStatus.completed => AudiobookStatus.completed,
          _ => entry.value.progress > 0
              ? AudiobookStatus.current
              : AudiobookStatus.notStarted,
        },
        dateAdded: entry.value.addedAt,
      ),
  ];
});

int _compareAudiobooks(Audiobook a, Audiobook b, String sortBy) {
  int cmp;
  switch (sortBy) {
    case 'title':
      cmp = a.title.toLowerCase().compareTo(b.title.toLowerCase());
      break;
    case 'author':
      cmp = a.author.toLowerCase().compareTo(b.author.toLowerCase());
      if (cmp == 0) {
        cmp = a.title.toLowerCase().compareTo(b.title.toLowerCase());
      }
      break;
    case 'recentlyAdded':
    default:
      cmp = b.dateAdded.compareTo(a.dateAdded);
      break;
  }
  if (cmp != 0) return cmp;
  final dateCmp = b.dateAdded.compareTo(a.dateAdded);
  if (dateCmp != 0) return dateCmp;
  return a.id.compareTo(b.id);
}

/// Filters and deterministically sorts a copy of [source] without mutating it.
List<Audiobook> filterAndSortAudiobooks(
  List<Audiobook> source,
  AudiobookLibraryFilter filter, {
  AudiobookStatus? statusOverride,
}) {
  final effectiveStatus = statusOverride ?? filter.status;
  final trimmedQuery = filter.query.toLowerCase().trim();

  // Always allocate a fresh mutable list so unmodifiable sources are never sorted in place.
  final list = source.where((b) {
    if (b.metadata['hidden'] == 'true') return false;
    if (effectiveStatus != null && b.status != effectiveStatus) {
      return false;
    }
    if (trimmedQuery.isNotEmpty) {
      final titleMatch = b.title.toLowerCase().contains(trimmedQuery);
      final authorMatch = b.author.toLowerCase().contains(trimmedQuery);
      if (!titleMatch && !authorMatch) {
        return false;
      }
    }
    return true;
  }).toList();

  list.sort((a, b) => _compareAudiobooks(a, b, filter.sortBy));
  return List<Audiobook>.unmodifiable(list);
}

/// Filtered audiobooks derived provider
final filteredAudiobooksProvider = Provider<List<Audiobook>>((ref) {
  final source = ref.watch(combinedAudiobooksProvider);
  final filter = ref.watch(audiobookLibraryFilterProvider);
  return filterAndSortAudiobooks(source, filter);
});

/// Derived provider for Currently listening audiobooks
final currentAudiobooksProvider = Provider<List<Audiobook>>((ref) {
  final source = ref.watch(combinedAudiobooksProvider);
  final filter = ref.watch(audiobookLibraryFilterProvider);
  return filterAndSortAudiobooks(
    source,
    filter,
    statusOverride: AudiobookStatus.current,
  );
});

/// Derived provider for Not Started audiobooks
final notStartedAudiobooksProvider = Provider<List<Audiobook>>((ref) {
  final source = ref.watch(combinedAudiobooksProvider);
  final filter = ref.watch(audiobookLibraryFilterProvider);
  return filterAndSortAudiobooks(
    source,
    filter,
    statusOverride: AudiobookStatus.notStarted,
  );
});

/// Derived provider for Completed audiobooks
final completedAudiobooksProvider = Provider<List<Audiobook>>((ref) {
  final source = ref.watch(combinedAudiobooksProvider);
  final filter = ref.watch(audiobookLibraryFilterProvider);
  return filterAndSortAudiobooks(
    source,
    filter,
    statusOverride: AudiobookStatus.completed,
  );
});
