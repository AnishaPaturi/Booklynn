import 'package:flutter_test/flutter_test.dart';
import 'package:reading_sanctuary_app/features/search/presentation/screens/search_screen.dart';
import 'package:reading_sanctuary_app/shared/models/book.dart';

void main() {
  final book = Book.fromJson({
    'id': 'fixture',
    'title': 'A Test Book',
    'author': 'Sample Writer',
    'isbn': '9780306406157',
    'totalPages': 300,
  });

  test('library search supports title, author and formatted ISBN', () {
    expect(matchesLibrarySearch(book, 'test book'), isTrue);
    expect(matchesLibrarySearch(book, ' SAMPLE WRITER '), isTrue);
    expect(matchesLibrarySearch(book, '978-0-306-40615-7'), isTrue);
    expect(matchesLibrarySearch(book, '   '), isTrue);
    expect(matchesLibrarySearch(book, '---'), isFalse);
    expect(matchesLibrarySearch(book, 'unrelated book'), isFalse);
  });

  test(
      'explicit unfavorite survives serialization without changing reading data',
      () {
    final completed =
        book.copyWith(status: ReadingStatus.completed, progress: 1, rating: 5);
    final unfavorited =
        Book.fromJson(completed.copyWith(favorite: false).toJson());
    expect(completed.isFavorite, isTrue);
    expect(unfavorited.isFavorite, isFalse);
    expect(unfavorited.status, ReadingStatus.completed);
    expect(unfavorited.progress, 1);
    expect(unfavorited.rating, 5);
  });
}
