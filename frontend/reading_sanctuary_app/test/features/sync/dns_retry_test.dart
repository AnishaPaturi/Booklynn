import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:reading_sanctuary_app/core/network/dns_retry.dart';

void main() {
  test('retries a request after a temporary DNS resolution failure', () async {
    var attempts = 0;
    final result = await retryDnsLookup(() async {
      if (++attempts == 1) {
        throw http.ClientException('SocketException: Failed host lookup');
      }
      return 'ready';
    });

    expect(result, 'ready');
    expect(attempts, 2);
  });

  test('does not retry errors after a server response', () async {
    var attempts = 0;
    await expectLater(
      retryDnsLookup<void>(() async {
        attempts++;
        throw http.ClientException('HTTP 503');
      }),
      throwsA(isA<http.ClientException>()),
    );
    expect(attempts, 1);
  });
}
