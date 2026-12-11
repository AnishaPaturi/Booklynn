import 'package:flutter_test/flutter_test.dart';
import 'package:reading_sanctuary_app/features/search/presentation/screens/search_screen.dart';
import 'package:reading_sanctuary_app/features/virtual_books/domain/virtual_book.dart';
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

  test('unknown and invalid dimensions are estimated and bounded', () {
    final short =
        BookDimensions.resolve(pages: 120, binding: BookBinding.paperback);
    final long =
        BookDimensions.resolve(pages: 600, binding: BookBinding.paperback);
    final verified = BookDimensions.resolve(
      pages: 120,
      binding: BookBinding.hardcover,
      width: 170,
      height: 240,
      thickness: 22,
    );
    final invalid = BookDimensions.resolve(
      pages: 100000,
      binding: BookBinding.hardcover,
      width: double.nan,
      height: 0,
      thickness: -1,
    );
    expect(short.thickness, lessThan(long.thickness));
    expect(verified.estimated, isFalse);
    expect(verified.thickness, 22);
    expect(invalid.estimated, isTrue);
    expect(invalid.thickness, 160);
  });

  test('all six mesh faces point outwards and partition the closed book', () {
    final virtual = VirtualBook.fromBook(book);
    expect(virtual.front.origin, ArtworkOrigin.generated);
    final mesh = virtual.buildGeometry();
    expect(mesh.map((box) => box.part), BookMeshPart.values);
    for (final box in mesh) {
      for (final face in BookFace.values) {
        final (a, b, c, _) = box.vertices(face);
        final (ax, ay, az) = (b.$1 - a.$1, b.$2 - a.$2, b.$3 - a.$3);
        final (bx, by, bz) = (c.$1 - a.$1, c.$2 - a.$2, c.$3 - a.$3);
        final (nx, ny, nz) = box.normal(face);
        final dot = (ay * bz - az * by) * nx +
            (az * bx - ax * bz) * ny +
            (ax * by - ay * bx) * nz;
        expect(dot, greaterThan(0), reason: '${box.part} / $face');
      }
    }
  });
}
