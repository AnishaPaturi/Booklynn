import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:reading_sanctuary_app/core/account_preferences.dart';
import 'package:reading_sanctuary_app/core/network/api_client.dart';
import 'package:reading_sanctuary_app/features/reader/data/reading_progress_api.dart';
import 'package:reading_sanctuary_app/features/reader/data/reading_progress_repository.dart';
import 'package:reading_sanctuary_app/features/reader/domain/reading_progress.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('queues a local reader position and syncs it to the linked cloud file',
      () async {
    SharedPreferences.setMockInitialValues({});
    final store = await AccountPreferences.forAccount('test-owner');
    const localId = 'ios-folder://folder/book.pdf';
    const remoteId = '315566b4-2213-4664-83ce-9c7a88d99c64';
    final requests = <http.Request>[];
    final api = ApiClient(
      baseUrl: 'https://api.example.com/api/v1',
      client: MockClient((request) async {
        requests.add(request);
        expect(request.url.path, '/api/v1/reading-progress/$remoteId');
        if (request.method == 'GET') return http.Response('', 404);
        final payload = jsonDecode(request.body) as Map<String, dynamic>;
        expect(payload['currentPage'], 42);
        return http.Response(jsonEncode({...payload, 'bookFileId': remoteId}), 200);
      }),
      tokenProvider: () => 'token',
    );
    final repository = DefaultReadingProgressRepository(
      api: ReadingProgressApi(apiClient: api),
      preferences: () async => store,
    );

    await repository.saveProgress(
      localId,
      const ReadingProgress(
        bookFileId: localId,
        format: 'PDF',
        currentPage: 42,
        totalPages: 100,
        progressPercentage: 42,
      ),
    );
    expect(requests, isEmpty);
    expect(await repository.hasPendingSync(localId), isTrue);

    await store.setString(cloudProgressFileKey(localId), remoteId);
    await repository.syncPendingRecords();
    expect(requests.map((request) => request.method), ['GET', 'PUT']);
    expect(await repository.hasPendingSync(localId), isFalse);
    final saved = await repository.getLocalProgress(localId);
    expect(saved?.bookFileId, localId);
    expect(saved?.currentPage, 42);
  });
}
