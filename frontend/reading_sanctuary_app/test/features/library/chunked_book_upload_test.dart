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
    const stress = bool.fromEnvironment('STRESS_AUDIO_UPLOAD');
    const blocks = stress ? 964 : 33;
    const fileSize = blocks * blockSize;
    const expectedChunks = (blocks + 7) ~/ 8;
    var chunks = 0;
    var startAttempts = 0;
    var polls = 0;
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
          if (request.method == 'GET') {
            polls++;
            expect(chunks, expectedChunks);
            return http.Response(
                '{"state":"READY","result":{"uploadId":"prepared","title":"Fixture"}}',
                200);
          }
          final payload =
              (fileSize - chunks * 8 * blockSize).clamp(0, 8 * blockSize);
          expect(request.bodyBytes.length,
              inInclusiveRange(payload, payload + 2048));
          chunks++;
          return http.Response('', 204);
        case '/books/upload-chunks/staged/finish':
          expect(chunks, expectedChunks);
          expect(request.url.queryParameters['async'], 'true');
          return http.Response('{"state":"PROCESSING"}', 202);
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
      readStream:
          Stream.fromIterable(List.filled(blocks, Uint8List(blockSize))),
    ));
    expect(result.uploadId, 'prepared');
    expect(startAttempts, 2);
    expect(polls, 1);
    expect(result.checksum, hasLength(64));
    if (stress) {
      // Independently calculated SHA-256 of 964 MiB of zeroes.
      expect(result.checksum,
          '3a76e9b981f91c7448e002ed546859026083d17189530efa18658c1396390c25');
    }
  }, timeout: const Timeout(Duration(minutes: 6)));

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

  test('recovers preparation metadata by checksum after the session disappears',
      () async {
    const blockSize = 1024 * 1024;
    const fileSize = 33 * blockSize;
    var chunks = 0;
    String? reconciledChecksum;
    final client = MockClient((request) async {
      switch (request.url.path) {
        case '/books/upload-chunks':
          return http.Response(
              '{"uploadId":"staged","chunkBytes":8388608}', 200);
        case '/books/upload-chunks/staged':
          chunks++;
          return http.Response('', 204);
        case '/books/upload-chunks/staged/finish':
          expect(chunks, 5);
          return http.Response('{"detail":"Upload session not found"}', 404);
        case '/books/reconcile':
          reconciledChecksum = request.url.queryParameters['checksum'];
          expect(reconciledChecksum, hasLength(64));
          return http.Response(
              '{"status":"PENDING_CONFIRMATION","uploadId":"prepared"}', 200);
        case '/books/uploads/prepared/metadata':
          return http.Response(
              '{"uploadId":"prepared","title":"Recovered book"}', 200);
        default:
          fail('Unexpected route ${request.url.path}');
      }
    });
    final result = await BookUploadService(
            apiClient: ApiClient(
              client: client,
              baseUrl: 'https://booklynn.example',
              tokenProvider: () => 'fixture',
            ),
            httpClient: client)
        .uploadBook(SelectedBookFile(
      name: 'fixture.m4b',
      extension: 'm4b',
      size: fileSize,
      readStream: Stream.fromIterable(List.filled(33, Uint8List(blockSize))),
    ));
    expect(result.uploadId, 'prepared');
    expect(result.title, 'Recovered book');
    expect(result.checksum, reconciledChecksum);
  });
}
