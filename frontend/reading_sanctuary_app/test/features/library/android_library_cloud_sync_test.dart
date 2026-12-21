import 'package:reading_sanctuary_app/core/account_preferences.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:reading_sanctuary_app/core/network/api_client.dart';
import 'package:reading_sanctuary_app/features/book_discovery/services/local_device_books_service.dart';
import 'package:reading_sanctuary_app/shared/models/book.dart';
import 'package:reading_sanctuary_app/shared/services/http_book_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _RealHttp extends HttpOverrides {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('mobile-only library and reviews stay on the device', () async {
    SharedPreferences.setMockInitialValues({});
    final api = ApiClient(
      baseUrl: 'https://booklynn.example',
      client:
          MockClient((_) async => fail('Local library must not call the API')),
      tokenProvider: () => 'signed-in-fixture',
    );
    final local = LocalDeviceBooksService();
    await local.saveLocalBook(Book(
      id: 'local_mobile_fixture',
      title: 'Offline Fixture',
      author: 'A Reader',
      genre: '',
      description: '',
      status: ReadingStatus.wantToRead,
      progress: 0,
      pages: 12,
      formats: const [BookFormat.ebook],
      addedAt: DateTime(2026),
      coverColors: const [],
    ));
    final repo = HttpBookRepository(
      apiClient: api,
      localOnly: true,
      localDeviceBooksService: local,
    );
    expect((await repo.getBooks()).single.id, 'local_mobile_fixture');
    await repo.saveBookReview('local_mobile_fixture', {'rating': 4});
    expect(await repo.getBookReview('local_mobile_fixture'), {'rating': 4});
  });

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
          if (request.uri.path.endsWith('/files')) {
            response.write('[]');
          } else {
            response.statusCode = 404;
            response.write('{}');
          }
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

  test('Pre-retired local books, local updates, and web edits sync two-way',
      () async {
    final previous = HttpOverrides.current;
    HttpOverrides.global = _RealHttp();
    addTearDown(() => HttpOverrides.global = previous);
    SharedPreferences.setMockInitialValues({});
    final folder =
        await Directory.systemTemp.createTemp('booklynn-two-way-sync-');
    addTearDown(() => folder.delete(recursive: true));
    final epub = await File('${folder.path}/active.epub').writeAsString('epub');
    final local = LocalDeviceBooksService();
    await local.saveLocalBook(Book(
      id: 'local_active',
      title: 'Initial Title',
      author: 'Author One',
      genre: 'Fantasy',
      description: 'Desc',
      status: ReadingStatus.wantToRead,
      progress: 0,
      pages: 200,
      addedAt: DateTime(2026),
      formats: const [BookFormat.ebook],
      coverColors: const [Colors.purple, Colors.white],
      files: [
        BookFile(
          id: epub.path,
          fileName: 'active.epub',
          fileSize: await epub.length(),
          format: BookFileFormat.epub,
          storageKey: 'sha256:active',
        ),
      ],
    ));
    await local.saveLocalBook(Book(
      id: 'local_done',
      title: 'Already Completed',
      author: 'Author Two',
      genre: 'Sci-Fi',
      description: 'Finished before sign-in',
      status: ReadingStatus.completed,
      progress: 1.0,
      pages: 320,
      addedAt: DateTime(2026),
      completionDate: DateTime(2026, 2, 1),
      formats: const [BookFormat.ebook],
      coverColors: const [Colors.blue, Colors.white],
      files: [
        BookFile(
          id: '${folder.path}/done.epub',
          fileName: 'done.epub',
          fileSize: 10,
          format: BookFileFormat.epub,
          storageKey: 'sha256:done',
        ),
      ],
    ));

    final serverBooks = <String, Map<String, dynamic>>{};
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((request) async {
      final res = request.response;
      res.headers.contentType = ContentType.json;
      final path = request.uri.path;
      if (path == '/books' && request.method == 'GET') {
        res.write(jsonEncode(serverBooks.values.toList()));
      } else if (path == '/books' && request.method == 'POST') {
        final body = jsonDecode(await utf8.decoder.bind(request).join()) as Map;
        final id = 'remote-meta-${serverBooks.length + 1}';
        serverBooks[id] = {
          'id': id,
          'title': body['title'],
          'author': body['publisher'],
          'language': body['language'],
          'description': body['description'],
          'readingStatus': body['readingStatus'] ?? 'TO_READ',
          'currentPage': body['currentPage'] ?? 0,
          'totalPages': body['totalPages'] ?? 0,
          'files': <Map<String, dynamic>>[],
        };
        res.write(jsonEncode(serverBooks[id]));
      } else if (path == '/books/reconcile') {
        res.write('{"status":"NOT_FOUND"}');
      } else if (path == '/books/upload') {
        await utf8.decoder.bind(request).drain<void>();
        res.write('{"uploadId":"up-1"}');
      } else if (path == '/books/confirm') {
        final body = jsonDecode(await utf8.decoder.bind(request).join()) as Map;
        const id = 'remote-active-1';
        serverBooks[id] = {
          'id': id,
          'title': body['title'],
          'author': body['author'],
          'language': body['genre'] ?? 'Fantasy',
          'description': body['description'] ?? '',
          'readingStatus': body['readingStatus'] ?? 'TO_READ',
          'currentPage': 0,
          'totalPages': body['pages'] ?? 200,
          'files': [
            {'id': 'rf-1', 'format': 'epub', 'fileName': 'active.epub'}
          ],
        };
        res.write(jsonEncode(serverBooks[id]));
      } else if (path.endsWith('/reading')) {
        final id = path.split('/')[2];
        final record = serverBooks[id];
        if (request.method == 'GET') {
          if (record == null) {
            res.statusCode = 404;
            res.write('{}');
          } else {
            final total = (record['totalPages'] as num?)?.toInt() ?? 0;
            final curr = (record['currentPage'] as num?)?.toInt() ?? 0;
            res.write(jsonEncode({
              'status': record['readingStatus'],
              'currentPage': curr,
              'totalPages': total,
              'progressPercentage': total > 0 ? (curr * 100.0 / total) : 0.0,
            }));
          }
        } else if (request.method == 'PATCH' && record != null) {
          final body =
              jsonDecode(await utf8.decoder.bind(request).join()) as Map;
          if (body['status'] != null) {
            record['readingStatus'] = body['status'];
          }
          if (body['currentPage'] != null) {
            record['currentPage'] = body['currentPage'];
          }
          if (body['totalPages'] != null) {
            record['totalPages'] = body['totalPages'];
          }
          res.write(jsonEncode({'status': record['readingStatus']}));
        } else {
          res.statusCode = 404;
          res.write('{}');
        }
      } else if (path.endsWith('/files')) {
        final id = path.split('/')[2];
        res.write(jsonEncode(serverBooks[id]?['files'] ?? []));
      } else if (path.endsWith('/deletion-state')) {
        final id = path.split('/')[2];
        res.write(jsonEncode(
            {'state': serverBooks.containsKey(id) ? 'active' : 'unknown'}));
      } else {
        res.statusCode = 404;
        res.write('{}');
      }
      await res.close();
    });

    final api = ApiClient(
      baseUrl: 'http://127.0.0.1:${server.port}',
      tokenProvider: () => 'two-way-token',
    );
    final android = HttpBookRepository(
      apiClient: api,
      localOnly: true,
      syncLocalImports: true,
      metadataOnlyImports:true,
      localDeviceBooksService: local,
    );
    // A second device has its own preferences and no local copies.
    final second=AccountPreferences(await SharedPreferences.getInstance(),'second-device');
    final web = HttpBookRepository(apiClient: api, preferences:()async=>second,
      localDeviceBooksService:LocalDeviceBooksService(preferences:()async=>second));

    await android.syncLocalLibrary();
    final webBooks = await web.getBooks();
    expect(webBooks.map((b) => b.title),
        unorderedEquals(['Initial Title', 'Already Completed']));
    expect(webBooks.firstWhere((b) => b.title == 'Already Completed').status,
        ReadingStatus.completed);

    final activeId=serverBooks.values.singleWhere((b)=>b['title']=='Initial Title')['id'] as String;
    expect(activeId,startsWith('remote-meta-'));
    // Android updates page/progress and status on local_active -> Web sees it.
    await android.setPage('local_active', 100);
    await android.updateStatus('local_active', ReadingStatus.onHold);
    final webAfterAndroidUpdate =
        (await web.getBooks()).firstWhere((b) => b.id == activeId);
    expect(webAfterAndroidUpdate.status, ReadingStatus.onHold);
    expect(webAfterAndroidUpdate.currentPage, 100);

    // Web edits title and status -> Android sees it despite same EPUB priority.
    serverBooks[activeId]!['title'] = 'Updated On Web';
    serverBooks[activeId]!['readingStatus'] = 'CURRENTLY_READING';
    final androidAfterWebUpdate =
        (await android.getBooks()).firstWhere((b) => b.id == 'local_active');
    expect(androidAfterWebUpdate.title, 'Updated On Web');
    expect(androidAfterWebUpdate.status, ReadingStatus.currentlyReading);
    await android.syncLocalLibrary();
  });

  test('Legacy completed and deleted audiobooks sync to web', () async {
    final previous = HttpOverrides.current;
    HttpOverrides.global = _RealHttp();
    addTearDown(() => HttpOverrides.global = previous);
    SharedPreferences.setMockInitialValues({});
    final serverBooks = <String, Map<String, dynamic>>{};
    final trashed = <String>{};
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((request) async {
      final res = request.response;
      res.headers.contentType = ContentType.json;
      final path = request.uri.path;
      if (path == '/books' && request.method == 'GET') {
        res.write(jsonEncode([
          for (final entry in serverBooks.entries)
            if (!trashed.contains(entry.key)) entry.value,
        ]));
      } else if (path == '/books' && request.method == 'POST') {
        final body = jsonDecode(await utf8.decoder.bind(request).join()) as Map;
        final id = 'audio-remote-${serverBooks.length + 1}';
        serverBooks[id] = {
          'id': id,
          'title': body['title'],
          'author': body['publisher'],
          'readingStatus': body['readingStatus'] ?? 'TO_READ',
          'files': <Map<String, dynamic>>[],
        };
        res.write(jsonEncode(serverBooks[id]));
      } else if (path.endsWith('/reading')) {
        final id = path.split('/')[2];
        if (request.method == 'PATCH') {
          final body =
              jsonDecode(await utf8.decoder.bind(request).join()) as Map;
          serverBooks[id]?['readingStatus'] = body['status'];
          res.write(jsonEncode({'status': body['status']}));
        } else {
          res.write(jsonEncode(
              {'status': serverBooks[id]?['readingStatus'] ?? 'TO_READ'}));
        }
      } else if (path.endsWith('/files')) {
        res.write('[]');
      } else if (request.method == 'DELETE' && path.startsWith('/books/')) {
        final id = path.split('/')[2];
        trashed.add(id);
        res.write('{}');
      } else {
        res.statusCode = 404;
        res.write('{}');
      }
      await res.close();
    });

    var deletedLegacy = <Book>[];
    var activeLegacy = [
      Book(
        id: 'local-audio:done-1',
        title: 'Finished Audio',
        author: 'Narrated Author',
        genre: 'Fiction',
        description: '',
        status: ReadingStatus.completed,
        progress: 1.0,
        pages: 0,
        addedAt: DateTime(2026),
        coverColors: const [],
        formats: const [BookFormat.audiobook],
      ),
    ];

    final api = ApiClient(
      baseUrl: 'http://127.0.0.1:${server.port}',
      tokenProvider: () => 'audio-sync-token',
    );
    final android = HttpBookRepository(
      apiClient: api,
      localOnly: true,
      syncLocalImports: true,
      legacyAudioBooks: () async => activeLegacy,
      deletedLegacyAudioBooks: () async => deletedLegacy,
    );
    final web = HttpBookRepository(apiClient: api);

    await android.syncLocalLibrary();
    final webFirst = await web.getBooks();
    expect(webFirst, hasLength(1));
    expect(webFirst.single.title, 'Finished Audio');
    expect(webFirst.single.status, ReadingStatus.completed);

    deletedLegacy = activeLegacy;
    activeLegacy = const [];
    await android.syncLocalLibrary();
    expect(await web.getBooks(), isEmpty);
  });
}
