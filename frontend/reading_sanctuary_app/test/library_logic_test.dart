import 'package:reading_sanctuary_app/features/discover/data/discover_repository.dart';
import 'package:reading_sanctuary_app/features/discover/discover_logic.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reading_sanctuary_app/core/utils/breakpoints.dart';
import 'package:reading_sanctuary_app/features/library/library_logic.dart';
import 'package:reading_sanctuary_app/shared/models/book.dart';
import 'package:reading_sanctuary_app/shared/services/book_repository.dart';

void main() {
  test('Library search matches author initials and terms across fields', () {
    final book = Book(
      id: 'hunter',
      title: 'The Hunter',
      author: 'L. J. Shen',
      genre: 'Romance',
      description: '',
      status: ReadingStatus.wantToRead,
      progress: 0,
      pages: 100,
      formats: const [BookFormat.ebook],
      addedAt: DateTime(2026),
      coverColors: const [],
      series: 'Boston Belles',
    );
    expect(matchesLibrarySearch(book, '  HUNTER  LJ Shen '), isTrue);
    expect(matchesLibrarySearch(book, 'Boston romance'), isTrue);
    expect(matchesLibrarySearch(book, 'Hunter Kent'), isFalse);
    expect(matchesLibrarySearch(book, ''), isTrue);
  });

  test(
      'matching text and audiobook editions share one entry and keep file ownership',
      () {
    Book edition(
            String id, String title, String author, BookFileFormat format) =>
        Book(
          id: id,
          title: title,
          author: author,
          genre: '',
          description: '',
          status: ReadingStatus.wantToRead,
          progress: 0,
          pages: 0,
          formats: [format.isAudio ? BookFormat.audiobook : BookFormat.ebook],
          addedAt: DateTime(2026),
          coverColors: const [],
          files: [
            BookFile(
                id: '$id-file',
                format: format,
                fileName: '$id.file',
                fileSize: 1)
          ],
        );
    final books = groupBookEditions([
      edition('text', 'The Hunter', 'L. J. Shen', BookFileFormat.epub),
      edition('audio', 'The Hunter (Unabridged)', 'LJ Shen', BookFileFormat.m4b),
      edition('different', 'Hunter', 'Another Author', BookFileFormat.pdf),
    ]);
    expect(books, hasLength(2));
    expect(books.first.files.map((file) => file.format),
        unorderedEquals([BookFileFormat.epub, BookFileFormat.m4b]));
    expect(
        books.first.files.firstWhere((file) => file.format.isAudio).ownerBookId,
        'audio');
  });

  test('Dissonance uses the PDF entry and cover when imported last', () {
    Book edition(BookFileFormat format) => Book(
          id: format.name,
          title: format.isAudio ? 'Dissonance GGL' : 'DISSONANCE',
          author: 'Adeline Humphreys',
          genre: '',
          description: '',
          status: ReadingStatus.wantToRead,
          progress: 0,
          pages: 0,
          addedAt: DateTime(2026),
          coverColors: const [],
          formats: [format.isAudio ? BookFormat.audiobook : BookFormat.ebook],
          coverImageUrl: 'https://example.com/${format.name}.png',
          files: [
            BookFile(
                id: format.name,
                format: format,
                fileName: format.name,
                fileSize: 1),
          ],
        );

    final audio = edition(BookFileFormat.m4b);
    final epub = edition(BookFileFormat.epub);
    final pdf = edition(BookFileFormat.pdf);
    expect(groupBookEditions([audio, epub]).single.id, epub.id);
    expect(
        bookEditionIdentity('The Hunter vlbs66', 'L. J. Shen'),
        isNot(bookEditionIdentity(
            'The Hunter: An Enemies to Lovers Romance', 'LJ Shen')));

    for (final order in [
      [audio, epub, pdf],
      [pdf, epub, audio]
    ]) {
      final book = groupBookEditions(order).single;
      expect(book.id, pdf.id);
      expect(book.effectiveCoverUrl, pdf.effectiveCoverUrl);
      expect(book.files.map((file) => file.ownerBookId),
          unorderedEquals([audio.id, epub.id, pdf.id]));
    }
  });

  progressTests();
  discoverTests();
  late List<Book> books;
  late MockBookRepository repo;

  setUp(() async {
    repo = MockBookRepository();
    books = await repo.getBooks();
  });

  test('sample data has at least 12 books',
      () => expect(books.length >= 12, true));

  test('search matches title, author and genre', () {
    expect(filterBooks(books, query: 'gatsby').length, 1);
    expect(filterBooks(books, query: 'clear').first.title, 'Atomic Habits');
    expect(filterBooks(books, query: 'mystery').length, 2);
    expect(filterBooks(books, query: 'zzz'), isEmpty);
  });

  test('status filters combine with search', () {
    final done = filterBooks(books, statuses: {ReadingStatus.completed});
    expect(done.every((b) => b.status == ReadingStatus.completed), true);
    expect(
        filterBooks(books,
            query: 'gatsby', statuses: {ReadingStatus.wantToRead}),
        isEmpty);
  });

  test('changing status to DNF keeps the book and its progress', () async {
    await repo.updateStatus('b1', ReadingStatus.dnf);
    final b = (await repo.getBooks()).firstWhere((x) => x.id == 'b1');
    expect(b.status, ReadingStatus.dnf);
    expect(b.progress, .42);
  });

  test('breakpoints', () {
    expect(Breakpoints.of(390), ScreenSize.mobile);
    expect(Breakpoints.of(768), ScreenSize.tablet);
    expect(Breakpoints.of(1440), ScreenSize.desktop);
  });
}

void progressTests() {
  test('updating progress on a TBR book moves it to Currently Reading',
      () async {
    final repo = MockBookRepository();
    await repo.updateProgress('b4', .5);
    final b = (await repo.getBooks()).firstWhere((x) => x.id == 'b4');
    expect(b.status, ReadingStatus.currentlyReading);
    expect(b.progress, .5);
  });
}

void discoverTests() {
  test('catalog filter: query, multi-trope (AND), rating, genre', () async {
    final catalog = await MockDiscoverRepository().getCatalog();
    expect(filterCatalog(catalog, query: 'hooverr'), isEmpty);
    expect(filterCatalog(catalog, query: 'hoover').single.title, 'Verity');
    final both =
        filterCatalog(catalog, tropes: {'Enemies to Lovers', 'Slow Burn'});
    expect(
        both.every((b) =>
            b.tropes.contains('Enemies to Lovers') &&
            b.tropes.contains('Slow Burn')),
        true);
    expect(
        filterCatalog(catalog, minRating: 4.2)
            .every((b) => b.avgRating! >= 4.2),
        true);
    expect(
        filterCatalog(catalog, genre: 'Fantasy')
            .every((b) => b.genre == 'Fantasy'),
        true);
  });

  test('addBook adds once as Want to Read, never duplicates', () async {
    final repo = MockBookRepository();
    final book = (await MockDiscoverRepository().getCatalog()).first;
    await repo.addBook(book);
    await repo.addBook(book);
    final all = await repo.getBooks();
    expect(all.where((b) => b.id == book.id).length, 1);
    expect(all.firstWhere((b) => b.id == book.id).status,
        ReadingStatus.wantToRead);
  });
}
