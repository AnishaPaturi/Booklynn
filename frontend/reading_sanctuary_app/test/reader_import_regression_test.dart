import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reading_sanctuary_app/features/bookshelf/presentation/widgets/spine_crop_dialog.dart';
import 'package:reading_sanctuary_app/features/library/data/services/local_book_import_service.dart';
import 'package:reading_sanctuary_app/shared/models/metadata_text.dart';

void main() {
  test('cleans encoded markup and preserves paragraph breaks', () {
    expect(
      readableMetadata(
          '&lt;p&gt;Celaena &amp;#8212; a survivor.&lt;/p&gt;<p>Second paragraph.</p>'),
      'Celaena \u2014 a survivor.\nSecond paragraph.',
    );
  });

  test('extracts publisher page-list entries without counting chapters',
      () async {
    final directory =
        await Directory.systemTemp.createTemp('booklynn-epub-test');
    addTearDown(() => directory.delete(recursive: true));
    final archive = Archive();
    void add(String name, String content) {
      final bytes = utf8.encode(content);
      archive.addFile(ArchiveFile(name, bytes.length, bytes));
    }

    add('META-INF/container.xml',
        '<container><rootfiles><rootfile full-path="OPS/content.opf"/></rootfiles></container>');
    add(
        'OPS/content.opf',
        '<package><metadata><title>Example</title><description>&lt;p&gt;A book&lt;/p&gt;</description></metadata>'
            '<manifest><item properties="nav" href="navigation.xhtml"/></manifest></package>');
    final file = File('${directory.path}/sample.epub');
    await file.writeAsBytes(ZipEncoder().encode(archive));
    expect(readLocalEpubMetadata(file.path)?.pages, isNull);

    add(
        'OPS/navigation.xhtml',
        '<html xmlns:epub="http://www.idpf.org/2007/ops"><body>'
            '<nav epub:type="toc"><a href="chapter.xhtml">Chapter</a></nav>'
            '<nav epub:type="page-list"><a href="chapter.xhtml#first">i</a>'
            '<a href="chapter.xhtml#second">1</a><a href="chapter.xhtml#second">1</a>'
            '</nav></body></html>');
    await file.writeAsBytes(ZipEncoder().encode(archive));
    final metadata = readLocalEpubMetadata(file.path);
    expect(metadata?.pages, 2);
    expect(metadata?.description, 'A book');
  });

  testWidgets('opens crop controls and rotates a spine photo', (tester) async {
    final image = await tester.runAsync(() async {
      final recorder = ui.PictureRecorder();
      Canvas(recorder).drawColor(Colors.purple, BlendMode.src);
      final picture = recorder.endRecording();
      try {
        return await picture.toImage(360, 720);
      } finally {
        picture.dispose();
      }
    });
    addTearDown(image!.dispose);
    await tester.pumpWidget(MaterialApp(
      home: Builder(
          builder: (context) => TextButton(
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (_) => SpineCropDialog(image: image),
                ),
                child: const Text('Open crop'),
              )),
    ));
    await tester.tap(find.text('Open crop'));
    await tester.pumpAndSettle();
    expect(find.text('Crop spine photo'), findsOneWidget);
    final rotate = find.byWidgetPredicate(
        (widget) => widget is IconButton && widget.tooltip == 'Rotate photo');
    expect(tester.widget<IconButton>(rotate).onPressed, isNotNull,
        reason: 'Rotation must be enabled');
    await tester.tap(rotate);
    await tester.pumpAndSettle();
    expect(tester.widget<RotatedBox>(find.byType(RotatedBox)).quarterTurns, 1);
    expect(tester.takeException(), isNull);
  });
}
