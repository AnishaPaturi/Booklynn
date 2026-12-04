import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../shared/models/book.dart';

List<Book> filterBooks(List<Book> books,
    {String query = '', Set<ReadingStatus> statuses = const {}}) {
  return books.where((b) {
    final matchesQuery = matchesLibrarySearch(b, query);
    final matchesStatus = statuses.isEmpty ||
        statuses.any((status) => status.canonical == b.status.canonical);
    return matchesQuery && matchesStatus;
  }).toList();
}

bool matchesLibrarySearch(Book book, String query) {
  final tokens =
      _searchWords(query).split(' ').where((word) => word.isNotEmpty);
  if (tokens.isEmpty) return true;

  final fields = [
    book.title,
    book.author,
    book.genre,
    book.publisher ?? '',
    book.isbn ?? '',
    book.series ?? '',
    ...book.tropes,
    ...book.files.expand((file) => [file.fileName, file.format.extensionName]),
    ...book.formats.map((format) => format.name),
  ].map(_searchWords).toList();
  final compactAuthors = _searchWords(book.author).replaceAll(' ', '');
  return tokens.every((token) =>
      fields.any((field) => field.contains(token)) ||
      (token.length >= 2 && compactAuthors.contains(token)));
}

String _searchWords(String value) => value
    .toLowerCase()
    .replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ')
    .trim();

final libraryQueryProvider = StateProvider<String>((ref) => '');
final libraryStatusFilterProvider =
    StateProvider<Set<ReadingStatus>>((ref) => {});
