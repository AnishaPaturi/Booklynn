import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:reading_sanctuary_app/features/text_to_speech/data/repositories/local_tts_repository.dart';

import 'package:reading_sanctuary_app/features/text_to_speech/data/services/tts_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Android media notification failure does not block read aloud',
      () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    const channel = MethodChannel('reading_sanctuary/reader_speech');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final calls = <String>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      if (calls.length == 1) throw PlatformException(code: 'BACKGROUND_START');
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final service = TtsService();
    await service.updateMedia('Book', playing: true);
    await service.updateMedia('Book', playing: true);
    await service.clearMedia();
    expect(calls, ['update', 'update', 'stop']);
  });

  testWidgets('listen route preserves local and content URI identifiers',
      (tester) async {
    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (_, __) => const SizedBox()),
      GoRoute(
        name: 'listen',
        path: '/listen/:bookId/:fileId',
        builder: (_, state) => Text(state.pathParameters['fileId']!),
      ),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    for (final fileId in [
      '/data/user/0/com.booklynn/files/My Book #1.pdf',
      'content://provider/tree/files/document/primary%3ABooks%2FMy%20Book.epub',
    ]) {
      router.goNamed('listen',
          pathParameters: {'bookId': 'local_book', 'fileId': fileId});
      await tester.pumpAndSettle();
      expect(find.text(fileId), findsOneWidget);
    }
  });

  test('reads the requested local EPUB chapter and skips image-only pages', () {
    final zip = Archive();
    void add(String path, String text) {
      final bytes = utf8.encode(text);
      zip.addFile(ArchiveFile(path, bytes.length, bytes));
    }

    add('META-INF/container.xml',
        '<container><rootfile full-path="EPUB/book.opf"/></container>');
    add(
        'EPUB/book.opf',
        '<package><manifest><item id="cover" href="cover.xhtml"/>'
            '<item id="two" href="text/chapter%202.xhtml"/><item id="three" href="last.xhtml"/>'
            '</manifest><spine><itemref idref="cover"/><itemref idref="two"/>'
            '<itemref idref="three"/></spine></package>');
    add('EPUB/cover.xhtml',
        '<html><body><svg><text>Hidden artwork text</text></svg></body></html>');
    add(
        'EPUB/text/chapter 2.xhtml',
        '<html><body><h1>Chapter Two</h1>'
            '<p>First spoken paragraph.</p><script>never say this</script></body></html>');
    add('EPUB/last.xhtml',
        '<html><body><p>Last chapter text.</p></body></html>');
    final bytes = Uint8List.fromList(ZipEncoder().encode(zip));
    final chapter =
        extractLocalNarration(('local_book', '/books/example.epub', bytes, 1));
    expect(chapter.chapter, 2);
    expect(chapter.title, 'Chapter Two');
    expect(chapter.hasNextChapter, isTrue);
    expect(chapter.chunks.single.text, contains('First spoken paragraph.'));
    expect(chapter.chunks.single.text, isNot(contains('never say this')));
    final last =
        extractLocalNarration(('local_book', '/books/example.epub', bytes, 3));
    expect(last.chunks.single.text, 'Last chapter text.');
    expect(last.hasNextChapter, isFalse);
  });

  test('detects and reads TXT text attached through Android storage', () {
    final doc = extractLocalNarration((
      'local_book',
      'content://provider/document/primary%3ABooks%2FMy%20Notes.txt',
      Uint8List.fromList(utf8.encode('Local notes.')),
      1,
    ));
    expect(doc.chunks.single.text, 'Local notes.');
  });
}
