import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:go_router/go_router.dart';
import 'package:reading_sanctuary_app/core/sync/providers/sync_providers.dart';
import 'package:reading_sanctuary_app/core/sync/services/local_storage_db.dart';
import 'package:reading_sanctuary_app/features/book_details/book_details_screen.dart';
import 'package:reading_sanctuary_app/features/offline/services/download_manager.dart';
import 'package:reading_sanctuary_app/shared/models/book.dart';
import 'package:reading_sanctuary_app/shared/services/http_book_repository.dart';
import 'package:reading_sanctuary_app/core/network/api_client.dart';
import 'package:reading_sanctuary_app/shared/services/providers.dart';

class _TestBookRepository extends HttpBookRepository {
  final List<Book> _books;
  _TestBookRepository(this._books)
      : super(apiClient: ApiClient(tokenProvider: () => null));

  Map<String, dynamic>? review;
  (String, bool)? favoriteUpdate;

  @override
  Future<Map<String, dynamic>?> getBookReview(String id) async => review;

  @override
  Future<void> saveBookReview(String id, Map<String, dynamic> value) async {
    review = value;
  }

  @override
  Future<void> setFavorite(String id, bool favorite) async {
    favoriteUpdate = (id, favorite);
  }

  @override
  Future<List<Book>> getBooks({void Function(List<Book>)? onMetadata}) async {
    final books = List<Book>.unmodifiable(_books);
    onMetadata?.call(books);
    return books;
  }

  @override
  Future<List<Book>> getCachedBooks() async => List.unmodifiable(_books);
  @override
  Future<void> updateStatus(String id, ReadingStatus status,
      {DateTime? dnfDate, String? dnfNotes, String? dnfReason}) async {}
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('book_details_ui_test_');
  });

  tearDown(() async {
    try {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    } catch (_) {}
  });

  testWidgets(
      'BookDetailsScreen renders native detail controls with formats, actions, and ratings',
      (tester) async {
    tester.view.physicalSize = const Size(400, 850);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final localDb = LocalStorageDb(customDirectoryPath: tempDir.path);
    final downloadManager = DownloadManager(
      localDb: localDb,
      customDownloadDirPath: tempDir.path,
    );
    await tester.runAsync(() async {
      await localDb.init();
      await downloadManager.init();
    });

    final book = Book(
      id: 'hunter-1',
      title: 'The Hunter',
      author: 'L.J. Shen',
      genre: 'en',
      pages: 250,
      progress: 0.0,
      status: ReadingStatus.wantToRead,
      coverColors: const [Color(0xFF6C5CE7), Color(0xFF4E37A4)],
      formats: const [BookFormat.ebook, BookFormat.audiobook],
      files: const [
        BookFile(
            id: 'hunter-epub',
            format: BookFileFormat.epub,
            fileName: 'hunter.epub',
            fileSize: 2048),
      ],
      addedAt: DateTime(2026, 11, 23),
      description: 'Boston Belles Book 1.',
    );

    final router = GoRouter(routes: [
      GoRoute(
          path: '/',
          builder: (_, __) => const BookDetailsScreen(bookId: 'hunter-1')),
      GoRoute(
        path: '/reader/:bookId/:fileId',
        builder: (_, state) =>
            Scaffold(body: Text('Opening ${state.pathParameters['fileId']}')),
      ),
    ]);
    addTearDown(router.dispose);

    final repository = _TestBookRepository([book]);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          bookRepositoryProvider.overrideWithValue(repository),
          localStorageDbProvider.overrideWithValue(localDb),
          downloadManagerProvider.overrideWith((ref) => downloadManager),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.arrow_back_rounded), findsOneWidget);
    expect(find.text('Edit'), findsWidgets);
    expect(find.byTooltip('More actions'), findsOneWidget);
    await tester.tap(find.byTooltip('More actions'));
    await tester.pumpAndSettle();
    expect(find.text('Move to Deleted'), findsOneWidget);
    Navigator.of(tester.element(find.text('Move to Deleted'))).pop();
    await tester.pumpAndSettle();
    expect(find.byTooltip('Add favorite'), findsOneWidget);
    await tester.tap(find.byTooltip('Add favorite'));
    await tester.pumpAndSettle();
    expect(repository.favoriteUpdate, ('hunter-1', true));
    expect(find.byTooltip('Remove favorite'), findsOneWidget);

    expect(find.text('The Hunter'), findsWidgets);
    expect(find.text('L.J. Shen'), findsOneWidget);
    expect(find.text('en'), findsOneWidget);
    expect(find.text('250 pages'), findsOneWidget);

    expect(find.text('Available Formats'), findsOneWidget);
    expect(find.text('PDF'), findsOneWidget);
    expect(find.text('EPUB'), findsOneWidget);
    expect(find.text('Audiobook'), findsOneWidget);
    expect(find.text('Narration'), findsOneWidget);
    expect(find.text('Standard TTS'), findsOneWidget);
    expect(find.text('AI Multi-Voice'), findsOneWidget);

    expect(find.text('Read Now'), findsOneWidget);
    expect(find.text('Text-to-Speech'), findsOneWidget);
    expect(find.text('Update page'), findsOneWidget);

    expect(find.text('Overall Rating'), findsOneWidget);
    expect(find.text('Spice Rating'), findsOneWidget);
    expect(find.text('Fluff Rating'), findsOneWidget);
    expect(find.text('Tear Rating'), findsOneWidget);
    expect(find.text('Humor Rating'), findsOneWidget);
    expect(find.text('Would you read this book again?'), findsOneWidget);
    expect(find.text('Yes'), findsOneWidget);
    expect(find.text('No'), findsOneWidget);

    await tester.drag(
      find.byType(SingleChildScrollView),
      const Offset(0, -600),
    );
    await tester.pumpAndSettle();

    expect(find.text('About the Book'), findsOneWidget);
    expect(find.text('Acquisition & Edition'), findsNothing);
    expect(find.text('Reading Timeline'), findsOneWidget);
    expect(find.text('Reading Status'), findsOneWidget);
    expect(find.text('Currently Reading'), findsOneWidget);
    expect(find.text('Completed'), findsOneWidget);

    await tester.ensureVisible(find.byTooltip('Spice 3 of 5'));
    await tester.tap(find.byTooltip('Spice 3 of 5'));
    final reviewField = find.widgetWithText(TextField, 'Your review');
    await tester.ensureVisible(reviewField);
    await tester.enterText(reviewField, 'A memorable story');
    await tester.ensureVisible(find.text('Save review'));
    await tester.tap(find.text('Save review'));
    await tester.pumpAndSettle();
    expect(repository.review?['spice'], 3);
    expect(repository.review?['review'], 'A memorable story');

    await tester.ensureVisible(find.text('Read Now'));
    await tester.tap(find.text('Read Now'));
    await tester.pumpAndSettle();
    expect(find.text('Opening hunter-epub'), findsOneWidget);
  });
}
