import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reading_sanctuary_app/core/network/api_client.dart';
import 'package:reading_sanctuary_app/features/book_discovery/services/local_device_books_service.dart';
import 'package:reading_sanctuary_app/shared/models/book.dart';
import 'package:reading_sanctuary_app/shared/services/http_book_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _RealHttp extends HttpOverrides {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final linked in [false, true]) {
    test('${linked ? "Linked" : "Imported"} attachment uploads only once',
        () async {
      final previous = HttpOverrides.current;
      HttpOverrides.global = _RealHttp();
      addTearDown(() => HttpOverrides.global = previous);
      SharedPreferences.setMockInitialValues({});
      final folder = await Directory.systemTemp.createTemp('booklynn-sync-');
      addTearDown(() => folder.delete(recursive: true));
      final file = await File('${folder.path}/god-of-fury.epub')
          .writeAsString('fixture');
      final local = LocalDeviceBooksService();
      await local.saveLocalBook(Book(
        id: 'local_fixture',
        title: 'God of Fury',
        author: 'Rina Kent',
        genre: 'Fiction',
        description: '',
        status: ReadingStatus.wantToRead,
        progress: 0,
        pages: 0,
        addedAt: DateTime(2026),
        formats: const [BookFormat.ebook],
        coverColors: const [Colors.purple, Colors.white],
        files: [
          BookFile(
              id: file.path,
              fileName: 'god-of-fury.epub',
              fileSize: await file.length(),
              format: BookFileFormat.epub,
              storageKey: linked ? file.path : 'sha256:fixture'),
        ],
      ));
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final published = Completer<void>();
      var uploadCount = 0;
      server.listen((request) async {
        expect(
            request.headers.value('authorization'), 'Bearer fixture-account');
        request.response.headers.contentType = ContentType.json;
        switch (request.uri.path) {
          case '/books':
            request.response.write('[]');
          case '/books/reconcile':
            expect(
                request.uri.queryParameters['checksum'],
                linked
                    ? sha256.convert(utf8.encode('fixture')).toString()
                    : 'fixture');
            request.response.write('{"status":"NOT_FOUND"}');
          case '/books/upload':
            uploadCount++;
            final body = await utf8.decoder.bind(request).join();
            expect(body, contains('god-of-fury.epub'));
            request.response.write('{"uploadId":"fixture-upload"}');
          case '/books/confirm':
            final body =
                jsonDecode(await utf8.decoder.bind(request).join()) as Map;
            expect(body['title'], 'God of Fury');
            expect(body['author'], 'Rina Kent');
            request.response.write(
                '{"id":"remote-fixture","title":"God of Fury","author":"Rina Kent"}');
            if (!published.isCompleted) published.complete();
          default:
            request.response.statusCode = 404;
            request.response.write('{}');
        }
        await request.response.close();
      });
      final repo = HttpBookRepository(
        localOnly: true,
        syncLocalImports: true,
        apiClient: ApiClient(
          baseUrl: 'http://127.0.0.1:${server.port}',
          tokenProvider: () => 'fixture-account',
        ),
        localDeviceBooksService: local,
      );

      expect((await repo.getBooks()).single.id, 'local_fixture');
      await published.future.timeout(const Duration(seconds: 5));
      final prefs = await SharedPreferences.getInstance();
      final deadline = DateTime.now().add(const Duration(seconds: 3));
      while (prefs.getString('booklynn_cloud_attachments_v1') == null &&
          DateTime.now().isBefore(deadline)) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      expect(prefs.getString('booklynn_cloud_attachments_v1'),
          contains('remote-fixture'));
      expect((await repo.getBooks()).single.id, 'local_fixture');
      expect(uploadCount, 1);
    });
  }

  test('Sync uploads both legacy audiobooks and the web sees all formats',
      () async {
    final previous = HttpOverrides.current;
    HttpOverrides.global = _RealHttp();
    addTearDown(() => HttpOverrides.global = previous);
    SharedPreferences.setMockInitialValues({});
    final folder =
        await Directory.systemTemp.createTemp('booklynn-legacy-sync-');
    addTearDown(() => folder.delete(recursive: true));

    Future<Book> legacy(String title, String author) async {
      final file = await File('${folder.path}/$title.m4b').writeAsString(title);
      return Book(
        id: 'local-audio:$title',
        title: title,
        author: author,
        genre: '',
        description: '',
        status: ReadingStatus.wantToRead,
        progress: 0,
        pages: 0,
        addedAt: DateTime(2026),
        coverColors: const [],
        formats: const [BookFormat.audiobook],
        files: [
          BookFile(
            id: file.path,
            fileName: '$title.m4b',
            fileSize: await file.length(),
            format: BookFileFormat.m4b,
          ),
        ],
      );
    }

    final imports = [
      await legacy('Dissonance GGL', 'Adeline Humphries'),
      await legacy('The Hunter vlbs66', 'L.J. Shen'),
    ];
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    final uploaded = <String>[];
    final confirmed = <String>[];
    server.listen((request) async {
      final response = request.response;
      response.headers.contentType = ContentType.json;
      switch (request.uri.path) {
        case '/books':
          response.write(jsonEncode([
            {
              'id': 'dissonance-pdf',
              'title': 'DISSONANCE',
              'author': 'Adeline Humphries',
              'files': [
                {'id': 'pdf', 'format': 'pdf', 'fileName': 'Dissonance.pdf'},
              ],
            },
            for (final title in confirmed)
              {
                'id': title,
                'title': title,
                'author':
                    imports.firstWhere((book) => book.title == title).author,
                'files': [
                  {
                    'id': '$title-audio',
                    'format': 'm4b',
                    'fileName': '$title.m4b'
                  },
                ],
              },
          ]));
        case '/books/reconcile':
          response.write('{"status":"NOT_FOUND"}');
        case '/books/upload':
          uploaded.add(await utf8.decoder.bind(request).join());
          response.write('{"uploadId":"fixture-upload"}');
        case '/books/confirm':
          final body =
              jsonDecode(await utf8.decoder.bind(request).join()) as Map;
          final title = body['title'] as String;
          confirmed.add(title);
          response.write(jsonEncode({'id': title, 'title': title}));
        default:
          response.statusCode = 404;
          response.write('{}');
      }
      await response.close();
    });

    final api = ApiClient(
      baseUrl: 'http://127.0.0.1:${server.port}',
      tokenProvider: () => 'legacy-fixture-account',
    );
    final android = HttpBookRepository(
      apiClient: api,
      localOnly: true,
      syncLocalImports: true,
      legacyAudioBooks: () async => imports,
    );
    expect(await android.syncLocalLibrary(), 'Synced 2 file(s).');
    expect(uploaded, hasLength(2));
    expect(uploaded.first, contains('Dissonance GGL.m4b'));
    expect(uploaded.last, contains('The Hunter vlbs66.m4b'));

    final web = HttpBookRepository(apiClient: api);
    final books = await web.getBooks();
    expect(books, hasLength(2));
    final dissonance = books.firstWhere((book) => book.id == 'dissonance-pdf');
    expect(dissonance.files.map((file) => file.format),
        unorderedEquals([BookFileFormat.pdf, BookFileFormat.m4b]));
  });
}
