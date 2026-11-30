import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:archive/archive.dart';
import 'package:reading_sanctuary_app/features/reader/data/models/reader_chapter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reading_sanctuary_app/features/reader/data/models/reader_settings.dart';
import 'package:reading_sanctuary_app/features/reader/domain/enums/reader_file_type.dart';
import 'package:reading_sanctuary_app/features/reader/presentation/widgets/docx_reader_view.dart';
import 'package:reading_sanctuary_app/shared/models/book.dart';

void main() {
  testWidgets('Word heading styles produce chapter links that scroll',
      (tester) async {
    final contents = utf8.encode('''
<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
<w:body>
<w:p><w:pPr><w:pStyle w:val="Heading1"/></w:pPr><w:r><w:t>First chapter</w:t></w:r></w:p>
${List.filled(45, '<w:p><w:r><w:t>Text from the first chapter.</w:t></w:r></w:p>').join()}
<w:p><w:pPr><w:outlineLvl w:val="1"/></w:pPr><w:r><w:t>Second chapter</w:t></w:r></w:p>
<w:p><w:r><w:t>Text from the second chapter.</w:t></w:r></w:p>
</w:body>
</w:document>
''');
    final archive = Archive()
      ..addFile(ArchiveFile('word/document.xml', contents.length, contents));
    final bytes = Uint8List.fromList(ZipEncoder().encode(archive));
    final key = GlobalKey<DocxReaderViewState>();
    var chapters = <ReaderChapter>[];
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: DocxReaderView(
      key: key,
      fileBytes: bytes,
      settings: const ReaderSettings(),
      onPositionChanged: (_) {},
      onChaptersLoaded: (value) => chapters = value,
    ))));
    expect(chapters.map((chapter) => chapter.title),
        ['First chapter', 'Second chapter']);
    key.currentState!.goToChapter(chapters.last.href!);
    await tester.pumpAndSettle();
    expect(find.text('Second chapter').hitTestable(), findsOneWidget);
  });

  testWidgets('TXT attachments resolve to a selectable ebook reader',
      (tester) async {
    final file = BookFile.fromJson(
        {'id': 'sample', 'format': 'TXT', 'fileName': 'sample.txt'});
    expect(file.format, BookFileFormat.txt);
    expect(ReaderFileType.fromFormat(file.format.label), ReaderFileType.txt);
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: DocxReaderView(
      fileBytes:
          Uint8List.fromList(utf8.encode('Plain text with café and 日本語.')),
      plainText: true,
      settings: const ReaderSettings(),
      onPositionChanged: (_) {},
    ))));
    expect(find.byType(SelectableText), findsOneWidget);
    expect(find.text('Plain text with café and 日本語.'), findsOneWidget);
  });
}
