import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:reading_sanctuary_app/core/network/api_client.dart';
import 'package:reading_sanctuary_app/core/network/api_exception.dart';
import 'package:reading_sanctuary_app/features/library/data/models/selected_book_file.dart';
import 'package:reading_sanctuary_app/features/library/data/models/book_metadata.dart';
import 'package:reading_sanctuary_app/features/library/data/services/book_upload_service.dart';

void main() {
  BookUploadService service(http.Client client, {String? token = 'fixture'}) =>
      BookUploadService(
        apiClient: ApiClient(
          client: client,
          baseUrl: 'https://booklynn.example/api/v1',
          tokenProvider: () => token,
        ),
        httpClient: client,
      );

  final bytes = Uint8List.fromList('%PDF-1.4'.codeUnits);
  SelectedBookFile file({String? path, Stream<List<int>>? stream}) =>
      SelectedBookFile(
        name: 'fixture.pdf',
        extension: 'pdf',
        size: bytes.length,
        path: path,
        bytes: stream == null ? bytes : null,
        readStream: stream,
      );

  test('unavailable picker path falls back to readable picker bytes', () async {
    final dir = await Directory.systemTemp.createTemp('booklynn-upload-test');
    addTearDown(() => dir.delete(recursive: true));
    final progress = <(int, int)>[];
    final client = MockClient((request) async {
      expect(request.url.path, '/api/v1/books/upload');
      expect(request.headers['authorization'], 'Bearer fixture');
      expect(request.body, contains('%PDF-1.4'));
      expect(request.body, contains('filename="fixture.pdf"'));
      return http.Response('{"uploadId":"pending","title":"Fixture"}', 200);
    });
    final metadata = await service(client).uploadBook(
      file(path: '${dir.path}/unavailable.pdf'),
      onProgress: (sent, total) => progress.add((sent, total)),
    );
    expect(metadata.uploadId, 'pending');
    expect(progress, isNotEmpty);
    expect(progress.last.$1, progress.last.$2);
  });

  test('native picker path uploads without buffering file contents', () async {
    final dir = await Directory.systemTemp.createTemp('booklynn-upload-test');
    addTearDown(() => dir.delete(recursive: true));
    final local = File('${dir.path}/fixture.pdf');
    await local.writeAsBytes(bytes);
    final client = MockClient((request) async {
      expect(request.body, contains('%PDF-1.4'));
      return http.Response('{"uploadId":"prepared"}', 200);
    });
    final selected = SelectedBookFile(
      name: 'fixture.pdf',
      extension: 'pdf',
      size: bytes.length,
      path: local.path,
    );
    expect((await service(client).uploadBook(selected)).uploadId, 'prepared');
  });

  test('reopens a readable source after a transient DNS failure', () async {
    var attempts = 0;
    final client = MockClient((request) async {
      expect(request.body, contains('%PDF-1.4'));
      if (attempts++ == 0) {
        throw http.ClientException('Failed host lookup');
      }
      return http.Response('{"uploadId":"prepared"}', 200);
    });
    expect((await service(client).uploadBook(file())).uploadId, 'prepared');
    expect(attempts, 2);
  });

  test('replays a small book when the connection closes before its reply',
      () async {
    var attempts = 0;
    final client = MockClient((request) async {
      expect(request.body, contains('%PDF-1.4'));
      if (attempts++ == 0) {
        throw http.ClientException('Connection closed before full header');
      }
      return http.Response('{"uploadId":"prepared"}', 200);
    });
    expect((await service(client).uploadBook(file())).uploadId, 'prepared');
    expect(attempts, 2);
  });

  test(
    'does not send a truncated stream as a complete multipart upload',
    () async {
      final client = MockClient((request) async {
        fail('A truncated file must not produce a complete request.');
      });
      await expectLater(
        service(client).uploadBook(file(stream: Stream.value([1, 2]))),
        throwsA(isA<BadRequestException>()),
      );
    },
  );

  test(
    'a successful response without an upload ID must not enter review',
    () async {
      final client = MockClient(
        (_) async => http.Response('{"title":"Fixture"}', 200),
      );
      await expectLater(
        service(client).uploadBook(file()),
        throwsA(isA<ServerException>()),
      );
    },
  );

  test(
    'a previously confirmed file surfaces the server conflict detail',
    () async {
      final client = MockClient(
        (_) async => http.Response(
          '{"title":"Conflict","message":"Conflict","detail":"This file is already in your library."}',
          409,
        ),
      );
      await expectLater(
        service(client).uploadBook(file()),
        throwsA(
          isA<ConflictException>().having(
            (e) => e.message,
            'message',
            'This file is already in your library.',
          ),
        ),
      );
    },
  );

  test(
    'cloud uploads require a signed-in session before sending the file',
    () async {
      final client = MockClient(
        (_) async => fail('Unauthenticated upload made a request'),
      );
      await expectLater(
        service(client, token: null).uploadBook(file()),
        throwsA(isA<UnauthorizedException>()),
      );
    },
  );

  test('lost confirmation response recovers the already-saved cloud book',
      () async {
    final client = MockClient((request) async {
      expect(request.headers['authorization'], 'Bearer fixture');
      switch (request.url.path) {
        case '/api/v1/books/confirm':
          throw http.ClientException('Connection closed after saving');
        case '/api/v1/books/reconcile':
          expect(request.url.queryParameters['checksum'], 'file-checksum');
          return http.Response(
              '{"status":"ALREADY_CONFIRMED","book":{"id":"saved-book","title":"Saved book"}}',
              200);
        default:
          fail('Unexpected route ${request.url.path}');
      }
    });
    final saved = await service(client).confirmBook(
      uploadId: 'pending',
      metadata:
          const BookMetadata(title: 'Saved book', checksum: 'file-checksum'),
      readingStatus: 'WANT_TO_READ',
    );
    expect(saved.id, 'saved-book');
    expect(saved.title, 'Saved book');
  });
}
