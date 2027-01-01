import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:reading_sanctuary_app/core/network/api_client.dart';
import 'package:reading_sanctuary_app/core/network/api_exception.dart';
import 'package:reading_sanctuary_app/features/book_discovery/services/local_device_books_service.dart';
import 'package:reading_sanctuary_app/shared/models/book.dart';
import 'package:reading_sanctuary_app/shared/services/http_book_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final book = Book(
    id: 'unsaved',
    title: 'Cloud fixture',
    author: 'A Reader',
    genre: '',
    description: '',
    status: ReadingStatus.completed,
    progress: 1,
    pages: 42,
    formats: const [BookFormat.ebook],
    addedAt: DateTime.utc(2026, 12, 11),
    completionDate: DateTime.utc(2026, 12, 10),
    coverColors: const [],
  );

  test('iOS cloud library uses the server ID and keeps no new device record',
      () async {
    SharedPreferences.setMockInitialValues({});
    final local = LocalDeviceBooksService();
    const remoteId = '17398174-7ea1-4b7b-bd26-e7df0c957466';
    Map<String, dynamic>? saved;
    final repository = HttpBookRepository(
      cloudMetadata: true,
      localDeviceBooksService: local,
      apiClient: ApiClient(
        baseUrl: 'https://example.test/api/v1',
        tokenProvider: () => 'signed-in',
        client: MockClient((request) async {
          expect(request.headers['Authorization'], 'Bearer signed-in');
          if (request.method == 'POST' && request.url.path.endsWith('/books')) {
            final body = jsonDecode(request.body) as Map<String, dynamic>;
            expect(body['readingStatus'], 'COMPLETED');
            expect(body['completedAt'], '2026-12-10');
            saved = {'id': remoteId, ...body, 'files': []};
            return http.Response(jsonEncode(saved), 201);
          }
          if (request.url.path.endsWith('/books')) {
            return http.Response(jsonEncode([saved]), 200);
          }
          if (request.url.path.endsWith('/reading')) {
            return http.Response(jsonEncode(saved), 200);
          }
          return http.Response('', 404);
        }),
      ),
    );

    expect(await repository.createCloudBook(book), remoteId);
    expect((await repository.getBooks()).single.id, remoteId);
    expect(await local.getAllStoredLocalBooks(), isEmpty);
    final prefs = await SharedPreferences.getInstance();
    expect(
        prefs.getKeys().where((key) => key.contains('sanctuary_dynamic_books')),
        isNotEmpty);
  });

  test('iOS cloud library surfaces save failure without a local fallback',
      () async {
    SharedPreferences.setMockInitialValues({});
    final local = LocalDeviceBooksService();
    final repository = HttpBookRepository(
      cloudMetadata: true,
      localDeviceBooksService: local,
      apiClient: ApiClient(
        baseUrl: 'https://example.test/api/v1',
        tokenProvider: () => 'signed-in',
        client: MockClient((_) async => http.Response('', 503)),
      ),
    );
    await expectLater(
        repository.addBook(book), throwsA(isA<ServerException>()));
    expect(await local.getAllStoredLocalBooks(), isEmpty);
  });
}
