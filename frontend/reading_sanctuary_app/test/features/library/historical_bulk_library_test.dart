import 'dart:convert';

import 'package:reading_sanctuary_app/features/analytics/application/authoritative_analytics_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:reading_sanctuary_app/core/network/api_client.dart';
import 'package:reading_sanctuary_app/features/book_discovery/services/local_device_books_service.dart';
import 'package:reading_sanctuary_app/shared/models/book.dart';
import 'package:reading_sanctuary_app/shared/services/http_book_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Loads 263 historical library books in one request', () async {
    SharedPreferences.setMockInitialValues({});

    final requests = <String>[];

    final rows = List.generate(263, (i) {
      final id = '00000000-0000-4000-8000-${i.toString().padLeft(12, '0')}';

      return {
        'book': {
          'id': id,
          'title': 'Historical Book $i',
          'author': 'Author $i',
          'readingStatus': 'COMPLETED',
          'currentPage': 0,
          'createdAt': '2026-12-24T00:00:00Z',
          'hasCover': false,
          'historicalImportKey': 'historical-$i',
        },
        'reading': {
          'bookId': id,
          'status': 'COMPLETED',
          'currentPage': 0,
          'rereadSessions': [],
          if (i == 0)
            'historicalCompletionMonths': ['2024-11', '2025-03', '2025-03'],
          'rereadCompletions': [],
        },
        'files': [],
      };
    });

    final repository = HttpBookRepository(
      cloudMetadata: true,
      localDeviceBooksService: LocalDeviceBooksService(),
      apiClient: ApiClient(
        baseUrl: 'https://example.test/api/v1',
        tokenProvider: () => 'signed-in',
        client: MockClient((request) async {
          requests.add(request.url.path);

          if (request.url.path.endsWith('/books/library')) {
            return http.Response(jsonEncode(rows), 200);
          }

          return http.Response('', 404);
        }),
      ),
    );

    final books = await repository.getBooks();

    expect(books.length, 263);
    expect(books.map((book) => book.id).toSet().length, 263);
    expect(
      books.every((book) => book.status == ReadingStatus.completed),
      isTrue,
    );
    expect(books.every((book) => book.files.isEmpty), isTrue);
    expect(requests, ['/api/v1/books/library']);

    // A cold restart without a server connection must still show the titles.
    final restarted = HttpBookRepository(
      cloudMetadata: true,
      localDeviceBooksService: LocalDeviceBooksService(),
      apiClient: ApiClient(
        baseUrl: 'https://example.test/api/v1',
        tokenProvider: () => 'signed-in',
        client: MockClient((_) async => throw StateError('offline')),
      ),
    );
    final cached = await restarted.getCachedBooks();
    expect(cached.length, 263);
    for (final library in [books, cached]) {
      final report = AuthoritativeAnalyticsService.reconcileLibrary(library);
      expect(report.completedByYear[2024], 1);
      expect(report.completedByYear[2025], 2);
    }
    expect(cached.every((book) => book.status == ReadingStatus.completed), isTrue);
  });
}
