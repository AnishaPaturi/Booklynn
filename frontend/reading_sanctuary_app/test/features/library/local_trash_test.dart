import 'package:flutter_test/flutter_test.dart';
import 'package:reading_sanctuary_app/core/network/api_client.dart';
import 'package:reading_sanctuary_app/features/book_discovery/services/local_device_books_service.dart';
import 'package:reading_sanctuary_app/shared/models/book.dart';
import 'package:reading_sanctuary_app/shared/services/http_book_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('local Trash expires after 30 days and restores recent books', () async {
    SharedPreferences.setMockInitialValues({});
    final local = LocalDeviceBooksService();
    final now = DateTime.now().toUtc();
    Book deleted(String id, DateTime date) => Book.fromJson({
          'id': 'local_$id',
          'title': id,
          'status': 'deleted',
          'previousStatus': 'completed',
          'deletedAt': date.toIso8601String(),
        });
    await local
        .saveLocalBook(deleted('expired', now.subtract(Book.trashRetention)));
    await local.saveLocalBook(
        deleted('recent', now.subtract(const Duration(days: 29))));
    final repository = HttpBookRepository(
      apiClient: ApiClient(
          tokenProvider: () => throw StateError('Network must not be called')),
      localDeviceBooksService: local,
      localOnly: true,
    );

    expect((await repository.getDeletedBooks()).map((book) => book.id),
        ['local_recent']);
    expect((await local.getAllStoredLocalBooks()).map((book) => book.id),
        ['local_recent']);
    await repository.restoreBook('local_recent');
    final restored = (await repository.getBooks()).single;
    expect(restored.status, ReadingStatus.completed);
    expect(restored.deletedAt, isNull);
    await repository.moveToDeleted(restored.id);
    await repository.permanentlyDeleteBook(restored.id);
    expect(await repository.getDeletedBooks(), isEmpty);
  });
}
