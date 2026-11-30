import 'package:reading_sanctuary_app/features/text_to_speech/presentation/widgets/tts_settings_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reading_sanctuary_app/features/text_to_speech/data/models/tts_document.dart';
import 'package:reading_sanctuary_app/features/text_to_speech/presentation/widgets/tts_controls.dart';
import 'package:reading_sanctuary_app/features/text_to_speech/presentation/widgets/tts_text_display.dart';

void main() {
  group('TTS Models Tests', () {
    test('detects readable Unicode text and rejects punctuation-only scans',
        () {
      expect(TtsDocument.containsReadableText('... ( )'), isFalse);
      expect(
          TtsDocument.containsReadableText(
              '\u0939\u093F\u0928\u094D\u0926\u0940'),
          isTrue);
      expect(TtsDocument.containsReadableText('123'), isTrue);
    });

    test('TtsDocument parses from JSON correctly', () {
      final json = {
        'bookId': 'book-1',
        'bookFileId': 'file-1',
        'format': 'EPUB',
        'chapter': 2,
        'title': 'Chapter Two',
        'chunks': [
          {'index': 0, 'text': 'Hello world paragraph.'},
          {'index': 1, 'text': 'Next paragraph.'},
        ],
        'hasNextChapter': true,
      };

      final doc = TtsDocument.fromJson(json);
      expect(doc.bookId, 'book-1');
      expect(doc.format, 'EPUB');
      expect(doc.chapter, 2);
      expect(doc.chunks.length, 2);
      expect(doc.chunks.first.text, 'Hello world paragraph.');
      expect(doc.hasNextChapter, isTrue);
    });

    test('TtsPosition roundtrip from/to JSON', () {
      final json = {
        'chapterIndex': 3,
        'chunkIndex': 1,
        'characterOffset': 45,
        'progressPercentage': 35.5,
        'updatedAt': '2026-11-09T07:15:00.000Z',
      };

      final pos = TtsPosition.fromJson(json);
      expect(pos.chapterIndex, 3);
      expect(pos.chunkIndex, 1);
      expect(pos.characterOffset, 45);
      expect(pos.progressPercentage, 35.5);

      final out = pos.toJson();
      expect(out['chapterIndex'], 3);
      expect(out['chunkIndex'], 1);
      expect(out['characterOffset'], 45);
    });
  });

  group('TTS UI Widget Tests', () {
    testWidgets('TtsControls triggers play, stop and chunk callbacks',
        (tester) async {
      bool playToggled = false;
      bool stopped = false;
      bool nextTapped = false;
      bool prevTapped = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TtsControls(
              isSpeaking: false,
              isPaused: false,
              isLoading: false,
              onPlayPause: () => playToggled = true,
              onStop: () => stopped = true,
              onNextChunk: () => nextTapped = true,
              onPreviousChunk: () => prevTapped = true,
            ),
          ),
        ),
      );

      expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);

      await tester.tap(find.byIcon(Icons.play_arrow_rounded));
      expect(playToggled, isTrue);

      await tester.tap(find.byIcon(Icons.stop_rounded));
      expect(stopped, isTrue);

      await tester.tap(find.byIcon(Icons.skip_next_rounded));
      expect(nextTapped, isTrue);

      await tester.tap(find.byIcon(Icons.skip_previous_rounded));
      expect(prevTapped, isTrue);
    });

    testWidgets('TtsTextDisplay renders text and chapter information',
        (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: TtsTextDisplay(
              text: 'Read once. Read again.',
              spokenStart: 11,
              spokenEnd: 15,
              currentChunk: 0,
              totalChunks: 5,
              currentChapter: 1,
            ),
          ),
        ),
      );

      expect(find.text('Chapter 1'), findsOneWidget);
      expect(find.text('Paragraph 1 of 5'), findsOneWidget);
      final marked = tester
          .widget<Text>(find.byWidgetPredicate(
            (widget) =>
                widget is Text &&
                widget.textSpan?.toPlainText() == 'Read once. Read again.',
          ))
          .textSpan! as TextSpan;
      final spans = marked.children!.cast<TextSpan>();
      expect(spans[0].text, 'Read once.');
      expect(spans[2].text, 'Read');
      expect(spans[2].style?.decoration, TextDecoration.underline);
      expect(spans[3].text, ' again.');
    });
    testWidgets('read along scrolls to an offscreen spoken word',
        (tester) async {
      final controller = ScrollController();
      addTearDown(controller.dispose);
      final text =
          List.filled(45, 'A line of test narration.').join('\n') + '\nFinal';
      Widget reader(int? offset, {bool follow = true}) => MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                controller: controller,
                child: TtsTextDisplay(
                  text: text,
                  spokenStart: offset,
                  followSpeech: follow,
                  preset: ReadAlongPreset.largeContrast,
                  spokenEnd: offset == null ? null : text.length,
                  currentChunk: 0,
                  totalChunks: 1,
                  currentChapter: 1,
                ),
              ),
            ),
          );
      await tester.pumpWidget(reader(null));
      expect(controller.offset, 0);
      await tester.pumpWidget(reader(text.length - 5, follow: false));
      await tester.pumpAndSettle();
      expect(controller.offset, 0);
      final narration = tester.widget<Text>(find.byWidgetPredicate((widget) =>
          widget is Text && widget.textSpan?.toPlainText() == text));
      expect(narration.textSpan?.style?.fontSize, 26);
      expect(narration.textSpan?.style?.color, Colors.black);
      await tester.pumpWidget(reader(text.length - 5));
      await tester.pumpAndSettle();
      expect(controller.offset, greaterThan(0));
    });
    testWidgets(
        'settings opens the voice picker and displays the accepted voice',
        (tester) async {
      Map<String, String>? chosen;
      const voice = {'name': 'Test narrator', 'locale': 'en-GB'};
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => TtsSettingsPanel.show(
                context,
                speechRate: 1,
                pitch: 1,
                selectedVoice: null,
                availableVoices: const [voice],
                onSpeechRateChanged: (_) {},
                onPitchChanged: (_) {},
                onVoiceChanged: (voice) async => chosen = voice,
              ),
              child: const Text('Open settings'),
            ),
          ),
        ),
      ));

      await tester.tap(find.text('Open settings'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Select Device Voice (1 available)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Test narrator'));
      await tester.pumpAndSettle();
      expect(chosen, voice);
      expect(find.text('Test narrator (en-GB)'), findsOneWidget);
      expect(find.text('Text-to-Speech Settings'), findsOneWidget);
    });
  });
}
