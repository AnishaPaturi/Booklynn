import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:reading_sanctuary_app/core/account_preferences.dart';
import 'package:reading_sanctuary_app/core/network/api_client.dart';
import 'package:reading_sanctuary_app/features/bookshelf/data/models/bookshelf_model.dart';
import 'package:reading_sanctuary_app/features/bookshelf/data/repositories/bookshelf_repository.dart';
import 'package:reading_sanctuary_app/features/bookshelf/data/services/bookshelf_api_service.dart';

class FakeShelfApi extends BookshelfApiService {
  FakeShelfApi()
      : super(
          apiClient: ApiClient(
            baseUrl: 'http://localhost',
            tokenProvider: () => null,
          ),
        );

  final calls = <String>[];

  @override
  Future<List<BookshelfModel>> fetchShelves() async => [
        for (final id in ['shelf-a', 'shelf-b'])
          BookshelfModel.fromJson({
            'id': id,
            'name': id,
            'bookIds': <String>[],
            'bookCount': 0,
          }),
      ];

  @override
  Future<void> addBookToShelf(String shelfId, String bookId) async {
    calls.add('add:$shelfId:$bookId');
  }

  @override
  Future<void> removeBookFromShelf(String shelfId, String bookId) async {
    calls.add('remove:$shelfId:$bookId');
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeShelfApi api;
  late BookshelfRepository repository;

  Future<BookshelfRepository> openRepository() async {
    final prefs = await SharedPreferences.getInstance();
    return BookshelfRepository(
      apiService: api,
      preferences: () async => AccountPreferences(prefs, 'test-reader'),
    );
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    api = FakeShelfApi();
    repository = await openRepository();
    await repository.getShelves();
  });

  for (final id in [
    'local_epub',
    'local_pdf',
    'local-audio:sample',
  ]) {
    test('Local assignment survives refresh and reopening: $id', () async {
      await repository.addBookToShelf('shelf-a', id);

      final reopened = await openRepository();
      final shelves = await reopened.getShelves(forceRefresh: true);

      expect(shelves.first.bookIds, contains(id));
      expect(shelves.first.bookCount, 1);
      expect(api.calls, isEmpty);
    });
  }

  test('Local book moves between custom shelves', () async {
    const id = 'local_book';
    await repository.addBookToShelf('shelf-a', id);
    await repository.addBookToShelf('shelf-b', id);
    await repository.removeBookFromShelf('shelf-a', id);

    final shelves = await repository.getShelves();

    expect(shelves.first.bookIds, isNot(contains(id)));
    expect(shelves.last.bookIds, contains(id));
    expect(api.calls, isEmpty);
  });

  test('Duplicate assignment does not duplicate membership', () async {
    await repository.addBookToShelf('shelf-a', 'local_book');
    await repository.addBookToShelf('shelf-a', 'local_book');

    final shelves = await repository.getShelves();
    expect(shelves.first.bookCount, 1);
  });

  test('Cloud books still use backend membership API', () async {
    const id = '12345678-1234-1234-1234-123456789abc';

    await repository.addBookToShelf('shelf-a', id);
    await repository.removeBookFromShelf('shelf-a', id);

    expect(api.calls, [
      'add:shelf-a:$id',
      'remove:shelf-a:$id',
    ]);
  });
}
