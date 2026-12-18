import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:reading_sanctuary_app/core/network/api_client.dart';
import 'package:reading_sanctuary_app/core/network/api_exception.dart';
import 'package:reading_sanctuary_app/features/library/data/models/selected_book_file.dart';
import 'package:reading_sanctuary_app/features/library/data/services/book_upload_service.dart';

void main() {
  test('oversized uploads are rejected before sending bytes', () async {
    final client =
        MockClient((_) async => fail('Upload must stop before a request.'));
    final api = ApiClient(
      client: client,
      baseUrl: 'https://booklynn.example',
      tokenProvider: () => 'fixture',
    );
    const file = SelectedBookFile(
      name: 'Large audiobook.m4b',
      extension: 'm4b',
      size: bookUploadLimitBytes + 1,
    );
    expect(() => checkBookUploadSize(file.name, bookUploadLimitBytes),
        returnsNormally);
    await expectLater(
      BookUploadService(apiClient: api, httpClient: client).uploadBook(file),
      throwsA(isA<PayloadTooLargeException>().having(
          (error) => error.message,
          'message',
          allOf(contains(file.name), contains('1 GiB'), contains('Compress')))),
    );
  });

  test('large audiobooks never use the oversized multipart route', () async {
    const blockSize = 1024 * 1024;
    const fileSize = 33 * blockSize;
    var chunks = 0;
    var startAttempts = 0;
    String? requestId;
    final client = MockClient((request) async {
      expect(request.headers['authorization'], 'Bearer fixture');
      switch (request.url.path) {
        case '/books/upload-chunks':
          final body = jsonDecode(request.body) as Map;
          expect(body['size'], fileSize);
          expect(body['requestId'], isA<String>());
          requestId ??= body['requestId'] as String;
          expect(body['requestId'], requestId);
          if (startAttempts++ == 0) {
            throw http.ClientException('Lost start reply');
          }
          return http.Response(
              '{"uploadId":"staged","chunkBytes":8388608}', 200);
        case '/books/upload-chunks/staged':
          expect(request.bodyBytes.length, lessThan(9 * blockSize));
          chunks++;
          return http.Response('', 204);
        case '/books/upload-chunks/staged/finish':
          expect(chunks, 5);
          return http.Response(
              '{"uploadId":"prepared","title":"Fixture"}', 200);
        default:
          fail('Unexpected route ${request.url.path}');
      }
    });
    final api = ApiClient(
      client: client,
      baseUrl: 'https://booklynn.example',
      tokenProvider: () => 'fixture',
    );
    final result = await BookUploadService(apiClient: api, httpClient: client)
        .uploadBook(SelectedBookFile(
      name: 'fixture.m4b',
      extension: 'm4b',
      size: fileSize,
      readStream: Stream.fromIterable(List.filled(33, Uint8List(blockSize))),
    ));
    expect(result.uploadId, 'prepared');
    expect(startAttempts, 2);
  });

  for (final committed in [false, true]) {
    test('recovers an interrupted chunk (already committed: $committed)',
        () async {
      const chunkSize = 4 * 1024 * 1024;
      const fileSize = 33 * 1024 * 1024;
      int received = 0;
      int posts = 0;
      int inspections = 0;
      final progress = <int>[];
      final client = MockClient((request) async {
        expect(request.headers['authorization'], 'Bearer fixture');
        switch (request.url.path) {
          case '/books/upload-chunks':
            return http.Response(
                '{"uploadId":"staged","chunkBytes":$chunkSize}', 200);
          case '/books/upload-chunks/staged':
            if (request.method == 'GET') {
              inspections++;
              return http.Response(
                  jsonEncode({'receivedBytes': received}), 200);
            }
            expect(request.method, 'POST');
            final size = (fileSize - received).clamp(0, chunkSize);
            // All bytes in each file chunk are zero; the multipart framing is
            // ASCII and the offset's text reflects the acknowledged bytes.
            expect(
                request.body, contains('name="offset"\r\n\r\n$received\r\n'));
            expect(request.bodyBytes.where((byte) => byte == 0).length, size);
            if (posts++ == 0) {
              if (committed) received += size;
              throw http.ClientException('Connection reset');
            }
            received += size;
            return http.Response('', 204);
          case '/books/upload-chunks/staged/finish':
            expect(received, fileSize);
            return http.Response(
                '{"uploadId":"prepared","title":"Fixture"}', 200);
          default:
            fail('Unexpected request: ${request.method} ${request.url.path}');
        }
      });
      final api = ApiClient(
        client: client,
        baseUrl: 'https://booklynn.example',
        tokenProvider: () => 'fixture',
      );
      final metadata =
          await BookUploadService(apiClient: api, httpClient: client)
              .uploadBook(
                  SelectedBookFile(
                    name: 'fixture.m4b',
                    extension: 'm4b',
                    size: fileSize,
                    readStream: Stream.fromIterable(
                        List.filled(33, Uint8List(1024 * 1024))),
                  ), onProgress: (sent, total) {
        expect(total, fileSize);
        progress.add(sent);
      });
      expect(metadata.uploadId, 'prepared');
      expect(inspections, 1);
      expect(posts, committed ? 9 : 10);
      expect(progress, hasLength(9));
      expect(progress.last, fileSize);
    });
  }
}
