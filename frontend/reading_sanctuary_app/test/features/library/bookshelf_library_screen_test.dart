import 'package:reading_sanctuary_app/features/home/presentation/providers/home_reading_progress_provider.dart';
import 'package:reading_sanctuary_app/features/reader/domain/reading_progress.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reading_sanctuary_app/core/network/api_client.dart';
import 'package:reading_sanctuary_app/core/widgets/clay_components.dart';
import 'package:reading_sanctuary_app/features/bookshelf/data/models/bookshelf_model.dart';
import 'package:reading_sanctuary_app/features/bookshelf/data/repositories/bookshelf_repository.dart';
import 'package:reading_sanctuary_app/features/bookshelf/data/services/bookshelf_api_service.dart';
import 'package:reading_sanctuary_app/features/bookshelf/presentation/providers/bookshelf_provider.dart';
import 'package:reading_sanctuary_app/features/bookshelf/presentation/screens/bookshelves_screen.dart';
import 'package:reading_sanctuary_app/features/bookshelf/presentation/widgets/bookshelf_section.dart';
import 'package:reading_sanctuary_app/features/bookshelf/presentation/widgets/empty_library_state.dart';
import 'package:reading_sanctuary_app/features/bookshelf/presentation/widgets/library_header.dart';
import 'package:reading_sanctuary_app/features/bookshelf/presentation/widgets/library_statistics.dart';
import 'package:reading_sanctuary_app/features/bookshelf/presentation/widgets/library_toolbar.dart';
import 'package:reading_sanctuary_app/features/home/presentation/widgets/reader_sidebar.dart';
import 'package:reading_sanctuary_app/features/library/library_screen.dart';
import 'package:reading_sanctuary_app/shared/models/book.dart';
import 'package:reading_sanctuary_app/shared/services/book_repository.dart';
import 'package:reading_sanctuary_app/shared/services/providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ImmediateBookRepository implements BookRepository {
  final List<Book> _books;
  ImmediateBookRepository([List<Book>? books]) : _books = books ?? MockBookRepository.sample();

  @override
  Future<List<Book>> getBooks() async => List.unmodifiable(_books);
  @override
  Future<void> updateStatus(String id, ReadingStatus status, {DateTime? dnfDate, String? dnfNotes, String? dnfReason}) async {}
  @override
  Future<void> updateProgress(String id, double progress) async {}
  @override
  Future<void> setPage(String id, int page) async {}
  @override
  Future<void> updateBookDetails(Book book) async {}
  @override
  Future<void> addBook(Book book) async {}
  @override
  Future<List<Book>> getDeletedBooks() async => [];
  @override
  Future<void> moveToDeleted(String id) async {}
  @override
  Future<void> restoreBook(String id) async {}
  @override
  Future<void> permanentlyDeleteBook(String id) async {}
}

class FakeBookshelfNotifier extends BookshelfListNotifier {
  FakeBookshelfNotifier(List<BookshelfModel> initial)
      : super(
          repository: BookshelfRepository(
            apiService: BookshelfApiService(
              apiClient: ApiClient(baseUrl: 'http://localhost', tokenProvider: () => null),
            ),
          ),
        ) {
    state = AsyncValue.data(initial);
  }

  @override
  Future<void> loadShelves({bool forceRefresh = false}) async {}
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  Widget buildTestableWidget({
    Size size = const Size(400, 850),
    List<Book> books = const [],
    List<BookshelfModel> initialShelves = const [],
    Widget screen = const BookshelvesScreen(),
    Map<String, ReadingProgress> progress = const {},
  }) {
    return ProviderScope(
      overrides: [
        homeProgressByFileIdProvider.overrideWithValue(progress),
        bookRepositoryProvider.overrideWithValue(ImmediateBookRepository(books)),
        bookshelfListNotifierProvider.overrideWith((ref) => FakeBookshelfNotifier(initialShelves)),
      ],
      child: MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(size: size),
          child: screen,
        ),
      ),
    );
  }

  testWidgets('Renders Booklynn Library mobile layout with header, statistics, and toolbar', (tester) async {
    tester.view.physicalSize = const Size(400, 850);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(buildTestableWidget(size: const Size(400, 850)));
    await tester.pumpAndSettle();

    // Verify LibraryHeader
    expect(find.byType(LibraryHeader), findsOneWidget);
    expect(find.text('My Book Shelves'), findsOneWidget);
    expect(find.text('A little world for your stories.'), findsOneWidget);
    expect(find.byIcon(Icons.menu_rounded), findsOneWidget);

    // Verify LibraryStatistics
    expect(find.byType(LibraryStatistics), findsOneWidget);
    expect(find.text('Total Books'), findsOneWidget);
    expect(find.text('Completed'), findsOneWidget);
    expect(find.text('Currently Reading / Listening'), findsOneWidget);

    // Verify LibraryToolbar & view switcher
    expect(find.byType(LibraryToolbar), findsOneWidget);
    expect(find.text('Your Bookshelves'), findsNothing);
    expect(find.text('Curated corners for your collection'), findsNothing);
    expect(find.text('Covers'), findsOneWidget);
    expect(find.text('Spines'), findsOneWidget);
    expect(find.text('Hybrid'), findsOneWidget);
    expect(find.text('New Shelf'), findsOneWidget);
    final toolbar = find.byType(LibraryToolbar);
    final labels = ['Manage', 'Add Books', 'New Shelf'].map((label) =>
        find.descendant(of: toolbar, matching: find.text(label))).toList();
    for (final label in labels) {
      expect(label, findsOneWidget);
    }
    expect(labels.map((label) => tester.getCenter(label).dy.round()).toSet(),
        hasLength(1));
    expect(find.text('Scan Spines'), findsNothing);


    // Scroll down to reveal EmptyLibraryState in mobile sliver viewport
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -450));
    await tester.pumpAndSettle();

    // Verify empty library state when no shelves and no books
    expect(find.byType(EmptyLibraryState), findsOneWidget);
    expect(find.text('Your Bookshelf Awaits'), findsOneWidget);
    expect(find.text('Create a Bookshelf'), findsOneWidget);

    // Verify ClayBottomNav on mobile
    expect(find.byType(ClayBottomNav), findsOneWidget);
  });

  testWidgets('Counts saved listening once per title in the active shelf',
      (tester) async {
    tester.view.physicalSize = const Size(400, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    Book makeBook(String id, ReadingStatus status, {bool audio = false}) => Book(
          id: id,
          title: id,
          author: 'Author',
          genre: '',
          description: '',
          status: status,
          progress: 0,
          pages: 100,
          formats: [BookFormat.ebook, if (audio) BookFormat.audiobook],
          files: [
            if (audio)
              BookFile(
                id: '$id-audio',
                format: BookFileFormat.m4b,
                fileName: '$id.m4b',
                fileSize: 1000,
              ),
          ],
          addedAt: DateTime(2026),
          coverColors: const [],
        );

    await tester.pumpWidget(buildTestableWidget(
      books: [
        makeBook('Listening', ReadingStatus.wantToRead, audio: true),
        makeBook('Reading and listening', ReadingStatus.currentlyReading, audio: true),
        makeBook('Completed title', ReadingStatus.completed, audio: true),
        makeBook('Unread title', ReadingStatus.wantToRead),
      ],
      progress: {
        for (final id in ['Listening', 'Reading and listening', 'Completed title'])
          '$id-audio': ReadingProgress(
            bookFileId: '$id-audio',
            format: 'M4B',
            audioPositionMs: 120000,
            audioDurationMs: 240000,
            progressPercentage: 50,
          ),
      },
    ));
    await tester.pumpAndSettle();

    final stats = tester.widget<LibraryStatistics>(find.byType(LibraryStatistics));
    expect(stats.totalBooks, 4);
    expect(stats.readCount, 1);
    expect(stats.readingCount, 2);
    expect(stats.wantToReadCount, 1);
    expect(find.text('25%'), findsOneWidget);
  });

  testWidgets('Renders custom bookshelves when provided', (tester) async {
    tester.view.physicalSize = const Size(400, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final testShelves = [
      const BookshelfModel(
        id: 'shelf-1',
        name: 'Dark Romance Obsession',
        description: 'Enemies to lovers and morally grey characters',
        themeColor: '#1F1A24',
        accentColor: '#9C27B0',
        icon: 'favorite',
        layoutStyle: 'shelf',
        bookCount: 2,
        bookIds: ['b1', 'b2'],
      ),
      const BookshelfModel(
        id: 'shelf-2',
        name: 'My TBR Sanctuary',
        description: 'Waiting to be explored',
        themeColor: '#2C221E',
        accentColor: '#D4AF37',
        icon: 'book',
        layoutStyle: 'gallery',
        bookCount: 1,
        bookIds: ['b3'],
      ),
    ];

    await tester.pumpWidget(buildTestableWidget(
      size: const Size(400, 1400),
      initialShelves: testShelves,
    ));
    await tester.pumpAndSettle();

    // Verify bookshelf sections are present
    expect(find.byType(BookshelfSection), findsWidgets);
    expect(find.text('Dark Romance Obsession'), findsOneWidget);
    expect(find.text('My TBR Sanctuary'), findsOneWidget);
    expect(find.byType(EmptyLibraryState), findsNothing);
  });

  testWidgets('Desktop layout renders ReaderSidebar with My Library active and hides bottom nav', (tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(buildTestableWidget(size: const Size(1200, 900)));
    await tester.pumpAndSettle();

    expect(find.byType(ReaderSidebar), findsOneWidget);
    expect(find.text('Library'), findsWidgets);
    expect(find.byType(ClayBottomNav), findsNothing);
  });

  testWidgets('LibraryScreen mobile layout renders clay UI without toolbar overflow', (tester) async {
    tester.view.physicalSize = const Size(400, 850);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(buildTestableWidget(
      size: const Size(400, 850),
      screen: const LibraryScreen(),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Library'), findsWidgets);
    expect(find.text('Add Books'), findsOneWidget);
    expect(find.text('AI Discover'), findsOneWidget);
    expect(find.text('Scan Folders'), findsOneWidget);
    expect(find.text('Sort'), findsOneWidget);
    expect(find.text('Filter'), findsOneWidget);
    expect(find.text('All Books'), findsOneWidget);
    expect(find.text('Reading'), findsOneWidget);
    expect(find.text('TBR'), findsOneWidget);
    expect(find.text('Completed'), findsOneWidget);
    expect(find.byType(ClayBottomNav), findsOneWidget);

    // Tap Reading quick filter chip
    await tester.tap(find.text('Reading'));
    await tester.pumpAndSettle();
  });
  testWidgets('Mobile Library searches and clears results with labeled controls',
      (tester) async {
    tester.view.physicalSize = const Size(400, 850);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    final samples = MockBookRepository.sample();
    await tester.pumpWidget(buildTestableWidget(
      books: [
        samples.first.copyWith(title: 'The Hunter', author: 'L. J. Shen'),
        samples.last.copyWith(title: 'God of Ruin', author: 'Rina Kent'),
      ],
      screen: const LibraryScreen(),
    ));
    await tester.pumpAndSettle();

    final scanFolders = find.text('Scan Folders');
    final manual = find.text('Add Manually');
    final deleted = find.text('Deleted');
    expect(scanFolders, findsOneWidget);
    expect(manual, findsOneWidget);
    expect(deleted, findsOneWidget);
    expect(tester.getCenter(scanFolders).dy, tester.getCenter(manual).dy);
    expect(find.byTooltip('Downloads'), findsNothing);

    final search = find.byType(TextField);
    await tester.enterText(search, 'Hunter LJ Shen');
    await tester.pumpAndSettle();
    expect(find.text('The Hunter'), findsWidgets);
    expect(find.text('God of Ruin'), findsNothing);

    await tester.tap(find.byIcon(Icons.clear));
    await tester.pumpAndSettle();
    expect(find.text('God of Ruin'), findsWidgets);
  });

}
