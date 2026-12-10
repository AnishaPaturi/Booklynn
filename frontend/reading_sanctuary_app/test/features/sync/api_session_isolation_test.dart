import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:reading_sanctuary_app/core/network/api_client.dart';
import 'package:reading_sanctuary_app/core/network/api_exception.dart';

void main() {
  test('a rejected request from an old account leaves the new session active',
      () async {
    var token = 'account-a';
    var expired = false;
    final response = Completer<http.Response>();
    final api = ApiClient(
      baseUrl: 'https://api.example.com/api/v1',
      client: MockClient((request) {
        expect(request.headers['Authorization'], 'Bearer account-a');
        return response.future;
      }),
      tokenProvider: () => token,
      onUnauthorized: () => expired = true,
    );

    final pending = api.get('/books');
    final rejection = expectLater(pending, throwsA(isA<UnauthorizedException>()));
    token = 'account-b';
    response.complete(http.Response('', 401));
    await rejection;
    expect(expired, isFalse);
  });

  test('a repository from an old session cannot use the new account token',
      () async {
    var token = 'account-a';
    final api = ApiClient(
      baseUrl: 'https://api.example.com/api/v1',
      client: MockClient((request) async {
        expect(request.headers['Authorization'], isNull);
        return http.Response('', 401);
      }),
      tokenProvider: () => token,
    ).boundToCurrentSession();

    token = 'account-b';
    await expectLater(api.get('/books'), throwsA(isA<UnauthorizedException>()));
  });
}
