import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reading_sanctuary_app/features/narration/data/narration_audio_store.dart';
import 'package:reading_sanctuary_app/features/narration/data/narration_document_extractor.dart';
import 'package:reading_sanctuary_app/features/narration/domain/narration_models.dart';
import 'package:reading_sanctuary_app/features/narration/domain/narration_segmenter.dart';
import 'package:reading_sanctuary_app/features/narration/domain/scientific_pronunciation.dart';
import 'package:reading_sanctuary_app/features/reader/data/models/reader_document.dart';

Uint8List _epubBytes() {
  final archive = Archive();
  void add(String path, String content) {
    final data = utf8.encode(content);
    archive.addFile(ArchiveFile(path, data.length, data));
  }

  add('mimetype', 'application/epub+zip');
  add(
      'META-INF/container.xml',
      '<?xml version="1.0"?><container version="1.0" '
      'xmlns="urn:oasis:names:tc:opendocument:xmlns:container">'
      '<rootfiles><rootfile full-path="OEBPS/content.opf" '
      'media-type="application/oebps-package+xml"/></rootfiles></container>');
  add(
      'OEBPS/content.opf',
      '<?xml version="1.0" encoding="UTF-8"?>'
      '<package xmlns="http://www.idpf.org/2007/opf" version="3.0">'
      '<metadata/><manifest>'
      '<item id="nav" href="nav.xhtml" media-type="application/xhtml+xml" properties="nav"/>'
      '<item id="c1" href="ch1.xhtml" media-type="application/xhtml+xml"/>'
      '<item id="c2" href="ch2.xhtml" media-type="application/xhtml+xml"/>'
      '</manifest><spine>'
      '<itemref idref="c1"/><itemref idref="c2"/></spine></package>');
  add(
      'OEBPS/nav.xhtml',
      '<html xmlns="http://www.w3.org/1999/xhtml"><body><nav>'
      '<ol><li><a href="ch1.xhtml">Chapter 1 — Tara</a></li>'
      '<li><a href="ch2.xhtml">Chapter 2 — John</a></li></ol>'
      '</nav></body></html>');
  add(
      'OEBPS/ch1.xhtml',
      '<html xmlns="http://www.w3.org/1999/xhtml"><body>'
      '<h1>Chapter 1 — Tara</h1>'
      '<p>I woke up early and looked outside the window.</p>'
      '<p>"I need to leave soon," Tara said.</p>'
      '</body></html>');
  add(
      'OEBPS/ch2.xhtml',
      '<html xmlns="http://www.w3.org/1999/xhtml"><body>'
      '<h1>Chapter 2 — John</h1>'
      '<p>I had barely slept the previous night.</p>'
      '</body></html>');
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

void main() {
  group('Scientific pronunciation', () {
    test('reads formulas, temperature, powers and Greek symbols', () {
      expect(ScientificPronunciation.normalize('H₂O'), contains('H two O'));
      expect(ScientificPronunciation.normalize('CO₂'), contains('C O two'));
      expect(ScientificPronunciation.normalize('H₂SO₄'),
          contains('H two S O four'));
      expect(ScientificPronunciation.normalize('ΔH'), contains('delta H'));
      expect(ScientificPronunciation.normalize('25°C'),
          contains('twenty-five degrees Celsius'));
      expect(ScientificPronunciation.normalize('10⁻³'),
          contains('ten to the power of minus three'));
      expect(ScientificPronunciation.normalize('NaCl'),
          contains('sodium chloride'));
    });

    test('applies custom rules and keeps original text untouched', () {
      const original = 'H₂O and NaCl at 25°C';
      final normalized = ScientificPronunciation.normalize(
        original,
        custom: const [
          PronunciationRule(pattern: 'NaCl', replacement: 'salt'),
        ],
      );
      expect(normalized, contains('salt'));
      expect(normalized, isNot(contains('₂')));
      // Original string is immutable and unchanged for on-screen display.
      expect(original, 'H₂O and NaCl at 25°C');
    });
  });

  group('Narration segmenter', () {
    test('chemistry conversation assigns teacher and student consistently', () {
      const text =
          'Teacher: Why do atoms form chemical bonds?\n'
          'Student: To achieve a more stable electronic configuration.\n'
          'Teacher: Correct. Now let us discuss ionic bonding.';
      final result = NarrationSegmenter.segment(
        documentId: 'doc-chem',
        chapterIndex: 0,
        chapterId: 'page-1',
        sourceText: text,
        documentType: 'ACADEMIC',
      );
      expect(result.segments.length, 3);
      expect(NarrationSegmenter.validateAlignment(text, result.segments),
          isTrue);
      final speakers = result.segments.map((s) => s.speakerId).toList();
      expect(speakers[0], speakers[2]);
      expect(speakers[0], isNot(speakers[1]));
      final castIds = result.characters.map((c) => c.speakerId).toList();
      expect(castIds, containsAll(['teacher', 'student']));
      expect(result.segments.first.text, startsWith('Teacher:'));
      expect(result.segments[1].text, startsWith('Student:'));
    });

    test('prose chemistry notes stay narration, no invented conversation', () {
      const text =
          'Atoms form chemical bonds to reach a stable electron configuration. '
          'Ionic bonds transfer electrons between atoms.';
      final result = NarrationSegmenter.segment(
        documentId: 'doc-prose',
        chapterIndex: 0,
        chapterId: 'page-1',
        sourceText: text,
        documentType: 'ACADEMIC',
      );
      expect(result.segments, isNotEmpty);
      expect(result.segments.every((s) => s.speakerId == 'narrator'), isTrue);
      expect(NarrationSegmenter.validateAlignment(text, result.segments),
          isTrue);
    });

    test('third-person novel separates narrator from character dialogue', () {
      const text =
          'Tara woke up early in the morning.\n\n'
          '"I need to leave soon," Tara said.\n\n'
          'John looked at her.\n\n'
          '"Wait for me," John replied.';
      final result = NarrationSegmenter.segment(
        documentId: 'doc-novel',
        chapterIndex: 0,
        chapterId: 'ch-1',
        sourceText: text,
        documentType: 'FICTION',
      );
      expect(NarrationSegmenter.validateAlignment(text, result.segments),
          isTrue);
      final dialogue =
          result.segments.where((s) => s.type == NarrationSegmentType.dialogue);
      expect(dialogue.length, 2);
      final tara = dialogue.firstWhere((s) => s.text.contains('leave soon'));
      final john = dialogue.firstWhere((s) => s.text.contains('Wait for me'));
      expect(tara.speakerName.toLowerCase(), contains('tara'));
      expect(john.speakerName.toLowerCase(), contains('john'));
      final narration = result.segments.where(
          (s) => s.type == NarrationSegmentType.narration);
      expect(narration.any((s) => s.text.contains('Tara woke up')), isTrue);
      expect(narration.any((s) => s.text.contains('John looked at her')),
          isTrue);
      // Third-person narration keeps the narrator voice.
      final woke = result.segments
          .firstWhere((s) => s.text.contains('Tara woke up early'));
      expect(woke.speakerId, 'narrator');
      final names =
          result.characters.map((c) => c.displayName.toLowerCase()).toList();
      expect(names, contains('narrator'));
      expect(names, contains('tara'));
      expect(names, contains('john'));
    });

    test('dual POV first-person chapters switch the primary voice', () {
      const taraText = 'Chapter 1 — Tara\n\n'
          'I woke up early and looked outside the window.';
      const johnText = 'Chapter 2 — John\n\n'
          'I had barely slept the previous night.';
      final tara = NarrationSegmenter.segment(
        documentId: 'doc-pov',
        chapterIndex: 0,
        chapterId: 'ch-1',
        chapterTitle: 'Chapter 1 — Tara',
        sourceText: taraText,
        documentType: 'FICTION',
      );
      final john = NarrationSegmenter.segment(
        documentId: 'doc-pov',
        chapterIndex: 1,
        chapterId: 'ch-2',
        chapterTitle: 'Chapter 2 — John',
        sourceText: johnText,
        documentType: 'FICTION',
      );
      expect(tara.narrativePerspective, 'FIRST_PERSON');
      expect(john.narrativePerspective, 'FIRST_PERSON');
      expect(tara.segments.last.speakerId, 'tara');
      expect(john.segments.last.speakerId, 'john');
      final taraGender =
          tara.characters.firstWhere((c) => c.speakerId == 'tara').gender;
      final johnGender =
          john.characters.firstWhere((c) => c.speakerId == 'john').gender;
      expect(taraGender, 'FEMALE');
      expect(johnGender, 'MALE');
    });

    test('server validation rejects missing or rewritten segments', () {
      const source = 'One sentence here. Another sentence there.';
      final valid = [
        const NarrationSegment(
          segmentId: 's1',
          documentId: 'd',
          chapterId: 'c',
          chapterIndex: 0,
          startOffset: 0,
          endOffset: 18,
          text: 'One sentence here.',
          speechText: 'One sentence here.',
          type: NarrationSegmentType.narration,
          speakerId: 'narrator',
          speakerName: 'Narrator',
          speakerGender: 'NEUTRAL',
          narrativePerspective: 'THIRD_PERSON',
          deliveryStyle: 'NEUTRAL',
          attributionConfidence: 1.0,
          sequenceNumber: 0,
        ),
        const NarrationSegment(
          segmentId: 's2',
          documentId: 'd',
          chapterId: 'c',
          chapterIndex: 0,
          startOffset: 19,
          endOffset: 42,
          text: 'Another sentence there.',
          speechText: 'Another sentence there.',
          type: NarrationSegmentType.narration,
          speakerId: 'narrator',
          speakerName: 'Narrator',
          speakerGender: 'NEUTRAL',
          narrativePerspective: 'THIRD_PERSON',
          deliveryStyle: 'NEUTRAL',
          attributionConfidence: 1.0,
          sequenceNumber: 1,
        ),
      ];
      expect(NarrationSegmenter.validateServerSegments(source, valid),
          isNotNull);
      // Missing the last sentence is rejected.
      expect(
          NarrationSegmenter.validateServerSegments(source, [valid.first]),
          isNull);
      // Rewritten text is rejected.
      final rewritten = valid[1].copyWith();
      final rewrittenSegment = NarrationSegment(
        segmentId: rewritten.segmentId,
        documentId: rewritten.documentId,
        chapterId: rewritten.chapterId,
        chapterIndex: rewritten.chapterIndex,
        startOffset: rewritten.startOffset,
        endOffset: rewritten.endOffset,
        text: 'Summarized sentence.',
        speechText: 'Summarized sentence.',
        type: rewritten.type,
        speakerId: rewritten.speakerId,
        speakerName: rewritten.speakerName,
        speakerGender: rewritten.speakerGender,
        narrativePerspective: rewritten.narrativePerspective,
        deliveryStyle: rewritten.deliveryStyle,
        attributionConfidence: rewritten.attributionConfidence,
        sequenceNumber: rewritten.sequenceNumber,
      );
      expect(
          NarrationSegmenter.validateServerSegments(
              source, [valid.first, rewrittenSegment]),
          isNull);
    });

    test('chunking keeps every character and offsets stay aligned', () {
      final text = List.generate(
              80,
              (i) =>
                  'Sentence number $i contains enough words to fill a line.')
          .join('\n\n');
      final chunks = NarrationSegmenter.splitIntoChunks(text, 300);
      expect(chunks.length, greaterThan(1));
      final rebuilt = StringBuffer();
      var cursor = 0;
      for (final chunk in chunks) {
        expect(text.substring(chunk.offset, chunk.offset + chunk.text.length),
            chunk.text);
        rebuilt.write(text.substring(cursor, chunk.offset));
        rebuilt.write(chunk.text);
        cursor = chunk.offset + chunk.text.length;
      }
      rebuilt.write(text.substring(cursor));
      expect(rebuilt.toString(), text);
    });
  });

  group('Document extraction', () {
    test('EPUB uses spine order, TOC titles and stable CFI anchors', () async {
      final doc = ReaderDocument(
        bookId: 'local-book',
        fileId: 'file-epub',
        bookTitle: 'Dual POV',
        fileFormat: 'EPUB',
        fileBytes: _epubBytes(),
      );
      final extracted = await NarrationDocumentExtractor().extract(
        document: doc,
      );
      expect(extracted.chapters.length, 2);
      expect(extracted.chapters[0].chapterId, 'epub-spine-1');
      expect(extracted.chapters[1].chapterId, 'epub-spine-2');
      expect(extracted.chapters[0].title, 'Chapter 1 — Tara');
      expect(extracted.chapters[0].epubAnchor, startsWith('epubcfi(/6/'));
      expect(extracted.chapters[0].text,
          contains('I woke up early and looked outside the window.'));
      expect(extracted.chapters[1].text,
          contains('I had barely slept the previous night.'));
      // Navigation content is not narrated.
      expect(extracted.chapters[0].text, isNot(contains('Chapter 2 — John')));
      expect(extracted.chapters[1].text, isNot(contains('Chapter 1 — Tara')));
    });

    test('TXT extraction reads text and reports empty documents', () async {
      final doc = ReaderDocument(
        bookId: 'local-txt',
        fileId: 'f',
        bookTitle: 'Notes',
        fileFormat: 'TXT',
        fileBytes: Uint8List.fromList(utf8.encode('Hello world. Second line.')),
      );
      final extracted = await NarrationDocumentExtractor().extract(document: doc);
      expect(extracted.chapters.single.text, contains('Hello world.'));
      final empty = ReaderDocument(
        bookId: 'local-empty',
        fileId: 'f',
        bookTitle: 'Empty',
        fileFormat: 'TXT',
        fileBytes: Uint8List(0),
      );
      expect(
        () => NarrationDocumentExtractor().extract(document: empty),
        throwsA(isA<NarrationExtractionException>()),
      );
    });
  });

  group('Narration models and offline status', () {
    test('segment and cast JSON round-trip', () {
      const segment = NarrationSegment(
        segmentId: 'ch0-c0-s1',
        documentId: 'doc',
        chapterId: 'page-1',
        chapterIndex: 0,
        pageNumber: 1,
        startOffset: 0,
        endOffset: 11,
        text: 'Hello world',
        speechText: 'Hello world',
        type: NarrationSegmentType.dialogue,
        speakerId: 'teacher',
        speakerName: 'Teacher',
        speakerGender: 'NEUTRAL',
        voiceId: 'device:A|en-US',
        narrativePerspective: 'MIXED',
        deliveryStyle: 'QUESTION',
        attributionConfidence: 0.92,
        sequenceNumber: 0,
        provisional: true,
      );
      final decoded = NarrationSegment.fromJson(segment.toJson());
      expect(decoded.segmentId, segment.segmentId);
      expect(decoded.text, segment.text);
      expect(decoded.startOffset, 0);
      expect(decoded.endOffset, 11);
      expect(decoded.type, NarrationSegmentType.dialogue);
      expect(decoded.speakerId, 'teacher');
      expect(decoded.deliveryStyle, 'QUESTION');
      const cast = NarrationCastMember(
        speakerId: 'tara',
        displayName: 'Tara',
        gender: 'FEMALE',
        voiceProvider: 'DEVICE',
        voiceId: 'device:A|en-US',
        voiceName: 'A',
        isUserOverride: true,
        aliases: ['T'],
      );
      final parsedCast = NarrationCastMember.fromJson(cast.toJson());
      expect(parsedCast.displayName, 'Tara');
      expect(parsedCast.gender, 'FEMALE');
      expect(parsedCast.isUserOverride, isTrue);
      expect(parsedCast.aliases, ['T']);
    });

    test('preferences round-trip keeps speed and pitch bounds', () {
      const prefs = NarrationPreferences(
        mode: NarrationMode.aiMultiVoice,
        speed: 2.0,
        pitch: 1.5,
        deviceVoiceName: 'Voice A',
        deviceVoiceLocale: 'en-US',
        synthChoice: NarrationSynthChoice.lowCostDevice,
        consentAiAnalysis: true,
      );
      final decoded =
          NarrationPreferences.fromJson(jsonDecode(prefs.encode()) as Map<String, dynamic>);
      expect(decoded.speed, 2.0);
      expect(decoded.pitch, 1.5);
      expect(decoded.mode, NarrationMode.aiMultiVoice);
      expect(decoded.deviceVoiceName, 'Voice A');
      expect(decoded.consentAiAnalysis, isTrue);
    });

    test('offline status reflects prepared and complete states', () {
      const none = NarrationOfflineStatus(totalSegments: 10);
      expect(none.hasPrepared, isFalse);
      expect(none.complete, isFalse);
      const partial =
          NarrationOfflineStatus(preparedSegments: 4, totalSegments: 10);
      expect(partial.hasPrepared, isTrue);
      expect(partial.complete, isFalse);
      const done = NarrationOfflineStatus(
          preparedSegments: 10, totalSegments: 10, estimatedBytes: 1024);
      expect(done.complete, isTrue);
    });
  });
}
