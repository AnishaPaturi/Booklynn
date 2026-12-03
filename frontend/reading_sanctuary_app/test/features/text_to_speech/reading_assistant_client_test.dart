import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:reading_sanctuary_app/features/text_to_speech/data/services/reading_assistant_client.dart';

void main() {
  test('unconfigured AI does not send the reader content to a default host',
      () async {
    final assistant = ReadingAssistantClient(client: MockClient((_) async {
      fail('No network request should be made');
    }));
    addTearDown(assistant.close);
    await expectLater(
      assistant.answer(
          title: 'Book',
          excerpt: 'Private text',
          history: const [],
          question: 'Explain'),
      throwsStateError,
    );
  });

  test('image description uses the vision model and sends image bytes',
      () async {
    final assistant = ReadingAssistantClient(
        endpoint: Uri.parse('https://ai.example.test/api/chat'),
        client: MockClient((request) async {
          final payload = jsonDecode(request.body) as Map;
          final messages = payload['messages'] as List;
          expect(payload['model'], ReadingAssistantClient.visionModel);
          expect(messages.first['content'], contains('attached image'));
          expect(messages.last['images'], [
            base64Encode([1, 2, 3])
          ]);
          return http.Response(
              '{"message":{"content":"Three books on a desk."}}', 200);
        }));
    addTearDown(assistant.close);
    expect(
        await assistant.answer(
          title: 'Image',
          excerpt: '',
          history: const [],
          question: 'Describe the image.',
          image: Uint8List.fromList([1, 2, 3]),
        ),
        'Three books on a desk.');
  });

  test('grounds follow-up questions in the source and previous turns',
      () async {
    final assistant = ReadingAssistantClient(
      endpoint: Uri.parse('http://localhost:11434/api/chat'),
      client: MockClient((request) async {
        final payload = jsonDecode(request.body) as Map;
        final messages = payload['messages'] as List;
        expect(messages[0]['role'], 'system');
        expect(messages[1]['content'], contains('The moon reflects sunlight.'));
        expect(messages[2]['content'], 'What causes moonlight?');
        expect(messages[3]['role'], 'assistant');
        expect(messages.last['content'], 'Explain that more simply.');
        return http.Response(
            '{"message":{"content":" The moon reflects the sun. "}}', 200);
      }),
    );
    addTearDown(assistant.close);
    expect(
      await assistant.answer(
        title: 'Astronomy',
        excerpt: 'The moon reflects sunlight.',
        history: [
          (isAnswer: false, text: 'What causes moonlight?'),
          (isAnswer: true, text: 'Reflected sunlight.'),
        ],
        question: 'Explain that more simply.',
      ),
      'The moon reflects the sun.',
    );
  });
  test('quiz requests JSON and discards invalid choices', () async {
    final assistant = ReadingAssistantClient(
        endpoint: Uri.parse('https://ai.example.test/api/chat'),
        client: MockClient((request) async {
          expect((jsonDecode(request.body) as Map)['format'], 'json');
          return http.Response(
              jsonEncode({
                'message': {
                  'content': jsonEncode({
                    'questions': [
                      {
                        'question': 'What causes moonlight?',
                        'choices': ['Sun', 'Mars', 'Venus', 'Earth'],
                        'correctIndex': 0,
                        'explanation': 'The Moon reflects sunlight.'
                      },
                      {
                        'question': 'Invalid',
                        'choices': ['One', 'One', 'Two', 'Three'],
                        'correctIndex': 9,
                        'explanation': 'Invalid response'
                      },
                    ],
                  })
                },
              }),
              200);
        }));
    addTearDown(assistant.close);
    final result = await assistant.quiz(
        title: 'Moon', excerpt: 'The Moon reflects sunlight.');
    expect(result.single.correctIndex, 0);
    expect(result.single.choices.first, 'Sun');
  });

  test('long summaries combine more than one passage', () async {
    final requests = <List>[];
    final assistant = ReadingAssistantClient(
        endpoint: Uri.parse('https://ai.example.test/api/chat'),
        client: MockClient((request) async {
          requests.add((jsonDecode(request.body) as Map)['messages'] as List);
          return http.Response(
              '{"message":{"content":"Important result."}}', 200);
        }));
    addTearDown(assistant.close);
    final result = await assistant.summarize(
      title: 'Paper',
      text: List.filled(1300, 'A study of light.').join(' '),
      truncated: true,
    );
    expect(requests.length, 3);
    expect(
        requests.last.last['content'], contains('Combine these section notes'));
    expect(result, contains('Partial summary'));
  });
}
