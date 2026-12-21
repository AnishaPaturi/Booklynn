import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:reading_sanctuary_app/features/discover/services/ai_discover_service.dart';

void main() {
  test(
      'ISBN searches reject bad checksums and group equivalent 10 and 13 digit editions',
      () async {
    var calls = 0;
    final service = AiDiscoverService(httpClient: MockClient((req) async {
      calls++;
      expect(req.url.queryParameters['q'], 'isbn:0306406152');
      return http.Response(
          jsonEncode({
            'items': [
              for (final isbn in [
                '9780306406157',
                '0306406152',
                '9780140328721'
              ])
                {
                  'volumeInfo': {
                    'title': 'Sample',
                    'authors': ['A Writer'],
                    'industryIdentifiers': [
                      {'identifier': isbn}
                    ]
                  }
                }
            ]
          }),
          200);
    }));
    await expectLater(
        service.searchCatalogue(query: '0306406153', mode: 'ISBN'),
        throwsFormatException);
    final found = await service.searchCatalogue(
        query: 'ISBN-10: 0-306-40615-2', mode: 'ISBN');
    expect(found.single.isbn, '9780306406157');
    expect(calls, 1);
  });
}
