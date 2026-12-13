import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:reading_sanctuary_app/core/bookshelf3d/bookshelf3d.dart';
import 'package:reading_sanctuary_app/core/rendering3d/rendering3d.dart';
import 'package:reading_sanctuary_app/features/annotations/data/annotation_api.dart';
import 'package:reading_sanctuary_app/features/annotations/data/annotation_repository.dart';
import 'package:reading_sanctuary_app/features/annotations/domain/annotation_type.dart';
import 'package:reading_sanctuary_app/features/annotations/domain/book_annotation.dart';
import 'package:reading_sanctuary_app/features/annotations/providers/annotation_providers.dart';
import 'package:reading_sanctuary_app/features/audiobook/presentation/providers/audiobook_library_provider.dart';
import 'package:reading_sanctuary_app/features/authentication/data/models/auth_user.dart';
import 'package:reading_sanctuary_app/features/authentication/data/services/session_storage.dart';
import 'package:reading_sanctuary_app/features/authentication/presentation/providers/auth_provider.dart';
import 'package:reading_sanctuary_app/features/bookshelf/data/models/bookshelf_model.dart';
import 'package:reading_sanctuary_app/features/bookshelf/data/repositories/bookshelf_repository.dart';
import 'package:reading_sanctuary_app/features/bookshelf/data/services/bookshelf_api_service.dart';
import 'package:reading_sanctuary_app/features/bookshelf/presentation/providers/bookshelf_provider.dart';
import 'package:reading_sanctuary_app/core/network/api_client.dart';
import 'package:reading_sanctuary_app/core/network/network_providers.dart';
import 'package:reading_sanctuary_app/features/reader/presentation/providers/reader_provider.dart'
    show authTokenProvider;
import 'package:reading_sanctuary_app/features/bookshelf/presentation/screens/bookshelf_detail_screen.dart';
import 'package:reading_sanctuary_app/features/bookshelf/presentation/screens/bookshelves_gallery_3d_view.dart';
import 'package:reading_sanctuary_app/features/dnf/screens/dnf_cinematic_screen.dart';
import 'package:reading_sanctuary_app/features/dnf/widgets/dnf_completion_card.dart';
import 'package:reading_sanctuary_app/features/tracker/presentation/screens/favorite_quotes_screen.dart';
import 'package:reading_sanctuary_app/features/tracker/presentation/screens/reading_tracker_screen.dart';
import 'package:reading_sanctuary_app/features/tracker/presentation/screens/saved_highlights_screen.dart';
import 'package:reading_sanctuary_app/shared/models/book.dart';
import 'package:reading_sanctuary_app/shared/services/providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../authentication/auth_provider_test.dart' show FakeAuthApiService;

Future<void> _pumpFrames(WidgetTester tester, [int count = 6]) async {
  for (var i = 0; i < count; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

class _TestAuthNotifier extends AuthNotifier {
  _TestAuthNotifier()
      : super(
          apiService: FakeAuthApiService(),
          tokenNotifier: StateController('test-token'),
          sessionStorage: InMemoryAuthSessionStorage(),
          googleSignInFactory: () => GoogleSignIn(),
        ) {
    state = const AuthState(
      user: AuthUser(
        id: 'user-1',
        email: 'reader@booklynn.app',
        token: 'test-token',
      ),
    );
  }

  void switchAccount() {
    state = const AuthState(
      user: AuthUser(
        id: 'user-2',
        email: 'second@booklynn.app',
        token: 'second-token',
      ),
    );
  }
}

class _FakePhase3EngineHandle implements SanctuaryEngineHandle {
  final List<String> calls = [];
  final List<(String, Map<String, dynamic>?)> commands = [];
  SanctuaryEngineEventCallback? _onEvent;

  void bindEventSink(SanctuaryEngineEventCallback sink) {
    _onEvent = sink;
  }

  void simulateBookPick(String bookId) {
    _onEvent?.call('pick', {'type': 'book', 'bookId': bookId});
  }

  @override
  Future<void> loadScene(
    SanctuarySceneId scene, {
    required bool isDark,
    required RenderQualityConfig quality,
    int initialStep = 0,
    Map<String, dynamic>? sceneData,
  }) async {
    calls.add('loadScene:${scene.name}:dark=$isDark');
    _onEvent?.call('ready', {'scene': scene.name});
  }

  @override
  Future<void> sendCommand(
    String method, [
    Map<String, dynamic>? payload,
  ]) async {
    commands.add((method, payload));
    calls.add('command:$method');
  }

  @override
  Future<void> setStep(int step) async {
    calls.add('setStep:$step');
  }

  @override
  Future<void> sendDrag(double dx, double dy) async {}

  @override
  Future<void> pickNormalized(double normX, double normY) async {}

  @override
  Future<void> pause() async => calls.add('pause');

  @override
  Future<void> resume() async => calls.add('resume');

  @override
  Future<void> dispose() async => calls.add('dispose');
}

class _FakePhase3Backend implements Sanctuary3DBackend {
  _FakePhase3Backend(this.handle);
  final _FakePhase3EngineHandle handle;

  @override
  Future<SanctuaryEngineHandle?> createHandle() async => handle;

  @override
  Widget buildEngineWidget(
    SanctuaryEngineHandle handle, {
    required SanctuaryEngineEventCallback onEvent,
    required ValueChanged<Object> onError,
  }) {
    if (handle is _FakePhase3EngineHandle) {
      handle.bindEventSink(onEvent);
    }
    return const SizedBox.expand(key: ValueKey('phase3-fake-3d-canvas'));
  }
}

class _TestBooksNotifier extends BooksNotifier {
  _TestBooksNotifier(this._initial, {this.failNextStatusUpdate = false});

  List<Book> _initial;
  bool failNextStatusUpdate;
  int statusCalls = 0;

  @override
  Future<List<Book>> build() async => _initial;

  @override
  Future<void> setStatus(
    String id,
    ReadingStatus status, {
    DateTime? dnfDate,
    String? dnfReason,
    String? dnfNotes,
  }) async {
    statusCalls++;
    if (failNextStatusUpdate) {
      throw Exception('Simulated Railway network failure');
    }
    _initial = _initial.map((b) {
      if (b.id != id) return b;
      return b.copyWith(
        status: status,
        dnfDate: dnfDate ?? b.dnfDate,
        dnfReason: dnfReason ?? b.dnfReason,
        dnfNotes: dnfNotes ?? b.dnfNotes,
      );
    }).toList();
    state = AsyncData(_initial);
  }
}

class _TestBookshelfListNotifier extends BookshelfListNotifier {
  _TestBookshelfListNotifier(List<BookshelfModel> initial)
      : super(
          repository: BookshelfRepository(
            apiService: BookshelfApiService(
              apiClient: ApiClient(
                baseUrl: 'http://localhost',
                tokenProvider: () => null,
              ),
            ),
          ),
        ) {
    state = AsyncData(initial);
  }

  final List<String> updatedArrangementConfigs = [];
  final List<String> removedPairs = [];
  final List<String> deletedShelfIds = [];

  @override
  Future<void> loadShelves({bool forceRefresh = false}) async {}

  @override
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
    if (arrangementConfig != null) {
      updatedArrangementConfigs.add(arrangementConfig);
    }
    final current = state.valueOrNull ?? const [];
    final updated = current.map((s) {
      if (s.id != shelfId) return s;
      return s.copyWith(
        name: name ?? s.name,
        layoutStyle: layoutStyle ?? s.layoutStyle,
        sortOrder: sortOrder ?? s.sortOrder,
        arrangementConfig: arrangementConfig ?? s.arrangementConfig,
      );
    }).toList();
    state = AsyncData(updated);
    return updated.firstWhere((s) => s.id == shelfId);
  }

  @override
  Future<void> removeBookFromShelf(String shelfId, String bookId) async {
    removedPairs.add('$shelfId:$bookId');
    final current = state.valueOrNull ?? const [];
    state = AsyncData(
      current.map((s) {
        if (s.id != shelfId) return s;
        final nextIds = s.bookIds.where((id) => id != bookId).toList();
        return s.copyWith(bookIds: nextIds, bookCount: nextIds.length);
      }).toList(),
    );
  }

  @override
  Future<bool> deleteShelf(String shelfId) async {
    deletedShelfIds.add(shelfId);
    final current = state.valueOrNull ?? const [];
    state = AsyncData(current.where((s) => s.id != shelfId).toList());
    return true;
  }
}

class _FakeMemoryAnnotationApi implements AnnotationApi {
  final List<BookAnnotation> items = [];

  @override
  Future<List<BookAnnotation>> getAnnotationsByBookFile(
    String bookFileId,
  ) async =>
      items.where((a) => a.bookFileId == bookFileId).toList();

  @override
  Future<List<BookAnnotation>> getAnnotationsByBook(String bookId) async =>
      items.where((a) => a.bookId == bookId).toList();

  @override
  Future<List<BookAnnotation>> getQuotes({String? bookId}) async =>
      items.where((a) => a.type == AnnotationType.quote).toList();

  @override
  Future<BookAnnotation> createAnnotation(BookAnnotation annotation) async {
    final saved = annotation.copyWith(
      id: 'srv-${items.length + 1}',
      isPendingSync: false,
    );
    items.add(saved);
    return saved;
  }

  @override
  Future<BookAnnotation> updateAnnotation(
    String id, {
    String? noteText,
    String? color,
  }) async {
    final idx = items.indexWhere((a) => a.id == id);
    if (idx != -1) {
      items[idx] = items[idx].copyWith(noteText: noteText, color: color);
      return items[idx];
    }
    return items.first;
  }

  @override
  Future<void> deleteAnnotation(String id) async {
    items.removeWhere((a) => a.id == id);
  }
}

Book _sampleBook(
  String id, {
  required String title,
  required ReadingStatus status,
  int pages = 320,
  double progress = 0.4,
  String? dnfReason,
  DateTime? completionDate,
  List<DateTime> rereadCompletions = const [],
}) {
  return Book(
    id: id,
    title: title,
    author: 'Ada Lovelace',
    genre: 'Science',
    description: 'Sample collection test volume',
    pages: pages,
    progress: progress,
    status: status,
    formats: const [BookFormat.ebook],
    addedAt: DateTime(2025, 1, 1),
    coverColors: const [Color(0xFF4B3D60), Color(0xFF281F36)],
    dnfReason: dnfReason,
    completionDate: completionDate,
    rereadCompletions: rereadCompletions,
    files: [
      BookFile(
        id: 'file-$id',
        format: BookFileFormat.epub,
        fileName: '$id.epub',
        fileSize: 2048,
      ),
    ],
  );
}

void main() {
  test('a held shelf repository cannot access the next signed-in account',
      () async {
    SharedPreferences.setMockInitialValues({});
    final headers = <String?>[];
    final container = ProviderContainer(overrides: [
      authNotifierProvider.overrideWith((ref) => _TestAuthNotifier()),
      apiClientProvider.overrideWith((ref) {
        final token = ref.read(authTokenProvider.notifier);
        return ApiClient(
          baseUrl: 'https://api.example.com/api/v1',
          tokenProvider: () => token.state,
          client: MockClient((request) async {
            headers.add(request.headers['Authorization']);
            return http.Response('[]', 200);
          }),
        );
      }),
    ]);
    addTearDown(container.dispose);
    final session = container.read(authTokenProvider.notifier);
    session.state = 'test-token';
    final oldRepository = container.read(bookshelfRepositoryProvider);

    session.state = 'second-token';
    (container.read(authNotifierProvider.notifier) as _TestAuthNotifier)
        .switchAccount();
    final currentRepository = container.read(bookshelfRepositoryProvider);
    expect(identical(oldRepository, currentRepository), isFalse);
    await oldRepository.getShelves();
    await currentRepository.getShelves();
    expect(headers, [null, 'Bearer second-token']);
  });

  late _FakePhase3EngineHandle fakeEngine;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    fakeEngine = _FakePhase3EngineHandle();
    Sanctuary3DRenderRuntime.forceFallbackInTests = false;
    Sanctuary3DRenderRuntime.backend = _FakePhase3Backend(fakeEngine);
  });

  tearDown(() {
    Sanctuary3DRenderRuntime.forceFallbackInTests = false;
    Sanctuary3DRenderRuntime.backend = const ThreeJsWebViewBackend();
  });

  testWidgets(
      'Screen 16 All Bookshelves renders 3D gallery & keeps books when deleting shelf',
      (tester) async {
    final books = [
      _sampleBook('b1', title: 'Dune', status: ReadingStatus.completed),
      _sampleBook('b2', title: 'Foundation', status: ReadingStatus.toRead),
    ];
    final shelvesNotifier = _TestBookshelfListNotifier([
      const BookshelfModel(
        id: 's1',
        name: 'Sci-Fi Sanctuary',
        bookIds: ['b1', 'b2'],
        bookCount: 2,
      ),
    ]);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          booksProvider.overrideWith(() => _TestBooksNotifier(books)),
          catalogBooksProvider.overrideWith((ref) => AsyncData(books)),
          bookshelfListNotifierProvider.overrideWith((ref) => shelvesNotifier),
        ],
        child: const MaterialApp(
          home: BookshelvesGallery3DView(
            activeRoute: '/bookshelves',
            showSidebar: false,
          ),
        ),
      ),
    );
    await _pumpFrames(tester);

    expect(find.byType(SanctuaryViewport), findsOneWidget);
    expect(fakeEngine.calls, contains('loadScene:bookshelfGallery:dark=false'));
    expect(find.text('Sci-Fi Sanctuary'), findsWidgets);
    expect(find.textContaining('2 books'), findsWidgets);

    await tester.tap(find.byTooltip('Delete Bookshelf'));
    await _pumpFrames(tester);

    expect(
      find.textContaining('books will remain safely in your library'),
      findsOneWidget,
    );
    await tester.tap(find.text('Delete'));
    await _pumpFrames(tester);

    expect(shelvesNotifier.deletedShelfIds, ['s1']);
  });

  testWidgets(
      'Screen 17 Individual Bookshelf supports 3D inspect X/Y/Z, arrange save, and preserves books',
      (tester) async {
    final books = List.generate(
      4,
      (i) => _sampleBook(
        'b$i',
        title: 'Shelf Book $i',
        status: ReadingStatus.currentlyReading,
      ),
    );
    const shelf = BookshelfModel(
      id: 's-detail',
      name: 'Study',
      bookIds: ['b0', 'b1', 'b2', 'b3'],
      bookCount: 4,
    );
    final shelvesNotifier = _TestBookshelfListNotifier([shelf]);
    final booksNotifier = _TestBooksNotifier(books);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          booksProvider.overrideWith(() => booksNotifier),
          catalogBooksProvider.overrideWith((ref) => AsyncData(books)),
          bookshelfListNotifierProvider.overrideWith((ref) => shelvesNotifier),
        ],
        child: const MaterialApp(
          home: BookshelfDetailScreen(shelfId: 's-detail'),
        ),
      ),
    );
    await _pumpFrames(tester);

    expect(find.byType(SanctuaryViewport), findsOneWidget);
    expect(fakeEngine.calls, contains('loadScene:bookshelfDetail:dark=false'));

    // Simulate 3D pick of book b0
    fakeEngine.simulateBookPick('b0');
    await _pumpFrames(tester);

    expect(find.byType(Book3DInspectionOverlay), findsOneWidget);
    expect(find.text('Shelf Book 0'), findsWidgets);

    // X / Y / Z axis rotation controls dispatch commands to Three.js engine
    await tester.tap(find.text('Turn Cover'));
    await tester.tap(find.text('Tilt X'));
    await tester.tap(find.text('Roll Z'));
    await tester.pump();
    expect(
      fakeEngine.commands.where((c) => c.$1 == 'rotateInspected').length,
      3,
    );

    // Remove from Shelf removes membership without deleting authoritative book
    await tester.tap(find.text('Remove from Shelf'));
    await _pumpFrames(tester);
    expect(shelvesNotifier.removedPairs, ['s-detail:b0']);
    expect(books.length, 4);

    // Enter Arrange Mode and save arrangement
    await tester.tap(find.byTooltip('Arrange Books'));
    await _pumpFrames(tester);
    expect(find.text('Save Arrangement'), findsOneWidget);

    await tester.tap(find.text('Save Arrangement'));
    await _pumpFrames(tester);
    expect(shelvesNotifier.updatedArrangementConfigs.length, 1);
  });

  testWidgets(
      'Screens 18–21 ReadingTrackerScreen renders genuine 3D hubs per collection status',
      (tester) async {
    final books = [
      _sampleBook(
        'r1',
        title: 'Active Book',
        status: ReadingStatus.currentlyReading,
        pages: 300,
        progress: 0.4,
      ),
      _sampleBook('t1', title: 'Queued Book', status: ReadingStatus.toRead),
      _sampleBook(
        'c1',
        title: 'Finished Book',
        status: ReadingStatus.completed,
        completionDate: DateTime(2025, 6, 15),
        rereadCompletions: [DateTime(2025, 6, 15)],
      ),
      _sampleBook(
        'd1',
        title: 'Paused Book',
        status: ReadingStatus.dnf,
        dnfReason: 'Too slow',
      ),
    ];

    Future<void> pumpTracker(
      ReadingStatus status,
      String title,
      _TestBooksNotifier notifier,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          key: ValueKey(status),
          overrides: [booksProvider.overrideWith(() => notifier)],
          child: MaterialApp(
            home: ReadingTrackerScreen(
              key: ValueKey(status),
              title: title,
              statusFilter: status,
            ),
          ),
        ),
      );
      await _pumpFrames(tester);
    }

    // 18. Currently Reading
    await pumpTracker(
      ReadingStatus.currentlyReading,
      'Currently Reading',
      _TestBooksNotifier(books),
    );
    expect(find.byType(SanctuaryViewport), findsOneWidget);
    expect(fakeEngine.calls, contains('loadScene:readingDesk:dark=false'));
    expect(find.text('Active Book · 40%'), findsOneWidget);

    // 19. Want to Read / TBR: tap book chip to inspect & Start Reading without duplicate record
    final tbrNotifier = _TestBooksNotifier(books);
    await pumpTracker(ReadingStatus.toRead, 'Want to Read', tbrNotifier);
    expect(find.byType(SanctuaryViewport), findsOneWidget);
    await tester.tap(find.text('Queued Book · 40%'));
    await _pumpFrames(tester);
    expect(find.text('Start Reading'), findsOneWidget);
    await tester.tap(find.text('Start Reading'));
    await _pumpFrames(tester);
    expect(tbrNotifier.statusCalls, 1);
    expect(books.where((b) => b.id == 't1').length, 1);

    // 20. Completed Books: year filter + inspect reveals Start Rereading
    await pumpTracker(
      ReadingStatus.completed,
      'Completed Books',
      _TestBooksNotifier(books),
    );
    expect(find.text('2025'), findsWidgets);
    await tester.tap(find.text('Finished Book · 40%'));
    await _pumpFrames(tester);
    expect(find.text('Start Rereading'), findsOneWidget);

    // 21. DNF Archive: inspect reveals DNF reason & Resume Reading
    final dnfNotifier = _TestBooksNotifier(books);
    await pumpTracker(ReadingStatus.dnf, 'Did Not Finish', dnfNotifier);
    await tester.tap(find.text('Paused Book · 40%'));
    await _pumpFrames(tester);
    expect(find.text('Paused reason: Too slow'), findsOneWidget);
    expect(find.text('Resume Reading'), findsOneWidget);
    await tester.tap(find.text('Resume Reading'));
    await _pumpFrames(tester);
    expect(dnfNotifier.statusCalls, 1);
  });

  testWidgets(
      'Screen 22 DNF Cinematic Experience gates completion behind backend persistence and handles failure',
      (tester) async {
    final targetBook = _sampleBook(
      'dnf-1',
      title: 'Long Treatise',
      status: ReadingStatus.currentlyReading,
      pages: 400,
      progress: 0.25,
    );

    final failingNotifier = _TestBooksNotifier(
      [targetBook],
      failNextStatusUpdate: true,
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [booksProvider.overrideWith(() => failingNotifier)],
        child: MaterialApp(
          home: DnfCinematicScreen(book: targetBook),
        ),
      ),
    );
    await _pumpFrames(tester, 10);

    expect(find.byType(SanctuaryViewport), findsOneWidget);
    expect(fakeEngine.calls, contains('loadScene:dnfCinematic:dark=false'));

    await tester.tap(find.text('Skip Animation'));
    await _pumpFrames(tester);

    await tester.tap(find.text('Confirm DNF'));
    await _pumpFrames(tester);

    expect(find.byType(DnfCompletionCard), findsNothing);
    expect(find.text('Retry DNF Save'), findsOneWidget);

    // Retry succeeds after clearing failure flag
    failingNotifier.failNextStatusUpdate = false;
    await tester.tap(find.text('Retry DNF Save'));
    await _pumpFrames(tester);

    expect(find.byType(DnfCompletionCard), findsOneWidget);
  });

  testWidgets(
      'Screens 23 & 24 SavedHighlightsScreen & FavoriteQuotesScreen are pure native Flutter UI and keep highlights & quotes independent',
      (tester) async {
    final memoryApi = _FakeMemoryAnnotationApi();
    final repo = DefaultAnnotationRepository(api: memoryApi);
    final sampleBook = _sampleBook(
      'hq-1',
      title: 'Meditations',
      status: ReadingStatus.currentlyReading,
    );

    await repo.saveAnnotation(
      BookAnnotation(
        id: 'h-local-1',
        bookId: 'hq-1',
        bookFileId: 'file-hq-1',
        type: AnnotationType.highlight,
        selectedText: 'The impediment to action advances action.',
        pageNumber: 42,
        color: '#F5E7A8',
        createdAt: DateTime(2025, 4, 1),
        updatedAt: DateTime(2025, 4, 1),
      ),
    );
    await repo.saveAnnotation(
      BookAnnotation(
        id: 'q-local-1',
        bookId: 'hq-1',
        bookFileId: 'file-hq-1',
        type: AnnotationType.quote,
        selectedText: 'Waste no more time arguing what a good man should be.',
        pageNumber: 18,
        createdAt: DateTime(2025, 4, 2),
        updatedAt: DateTime(2025, 4, 2),
      ),
    );

    // Screen 23 — Saved Highlights
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authNotifierProvider.overrideWith((ref) => _TestAuthNotifier()),
          booksProvider.overrideWith(() => _TestBooksNotifier([sampleBook])),
          annotationApiProvider.overrideWithValue(memoryApi),
          annotationRepositoryProvider.overrideWithValue(repo),
        ],
        child: const MaterialApp(home: SavedHighlightsScreen()),
      ),
    );
    await _pumpFrames(tester);

    expect(find.byType(SanctuaryViewport), findsNothing);
    expect(
      find.textContaining('The impediment to action advances action.'),
      findsOneWidget,
    );

    // Screen 24 — Favorite Quotes (strictly native, no 3D viewport)
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authNotifierProvider.overrideWith((ref) => _TestAuthNotifier()),
          booksProvider.overrideWith(() => _TestBooksNotifier([sampleBook])),
          annotationApiProvider.overrideWithValue(memoryApi),
          annotationRepositoryProvider.overrideWithValue(repo),
        ],
        child: const MaterialApp(home: FavoriteQuotesScreen()),
      ),
    );
    await _pumpFrames(tester);

    expect(find.byType(SanctuaryViewport), findsNothing);
    expect(
      find.textContaining('Waste no more time arguing'),
      findsOneWidget,
    );

    // Deleting quote via popup menu does NOT delete highlight
    await tester.tap(find.byType(PopupMenuButton<String>).first);
    await _pumpFrames(tester);
    await tester.tap(find.text('Remove Quote'));
    await _pumpFrames(tester);

    expect(
      memoryApi.items.any((a) => a.type == AnnotationType.highlight),
      isTrue,
    );
    expect(
      memoryApi.items.any((a) => a.type == AnnotationType.quote),
      isFalse,
    );
  });
}
