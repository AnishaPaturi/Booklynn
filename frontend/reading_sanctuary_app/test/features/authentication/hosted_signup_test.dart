import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:reading_sanctuary_app/core/network/api_client.dart';
import 'package:reading_sanctuary_app/features/authentication/data/services/auth_api_service.dart';

void main() {
  testWidgets('hosted sign-up checks readiness before submitting exactly once',
      (tester) async {
    final paths = <String>[];
    var ready = false;
    final client = MockClient((request) async {
      paths.add('${request.method} ${request.url.path}');
      if (request.url.path == '/actuator/health') {
        expectSync(request.headers['authorization'], isNull);
        return ready
            ? http.Response('{"status":"UP"}', 200)
            : http.Response('Starting', 503);
      }
      expectSync(jsonDecode(request.body)['email'], 'reader@example.invalid');
      return http.Response('{"id":"test-user","token":"test-token"}', 200);
    });
    final auth = AuthApiService(
      apiClient: ApiClient(
        client: client,
        tokenProvider: () => null,
        baseUrl: 'https://booklynn-api.onrender.com/api/v1',
      ),
    );

    final registration = auth.register(
        email: 'reader@example.invalid', password: 'test-password');

    await tester.pump();
    expect(paths, ['GET /actuator/health']);
    ready = true;
    await tester.pump(const Duration(seconds: 4));
    await registration;

    expect(paths, [
      'GET /actuator/health',
      'GET /actuator/health',
      'POST /api/v1/users/register',
      'POST /api/v1/auth/login',
    ]);
  });
}
