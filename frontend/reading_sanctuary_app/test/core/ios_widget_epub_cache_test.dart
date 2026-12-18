import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reading_sanctuary_app/core/services/ios_widget_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('EPUB widget extraction covers the whole spine without a page cap', () {
    final dir = Directory.systemTemp.createTempSync('booklynn-epub-cache-');
    addTearDown(() => dir.deleteSync(recursive: true));

    final chapterOne = List.generate(50000, (i) => 'w$i ').join();
    final chapterTwo = 'SECOND_SPINE_MARKER ${'tail ' * 400}';
    final files = <String, String>{
      'mimetype': 'application/epub+zip',
      'META-INF/container.xml': '''
<?xml version="1.0" encoding="UTF-8"?>
<container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">
  <rootfiles>
    <rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/>
  </rootfiles>
</container>
''',
      'OEBPS/content.opf': '''
<?xml version="1.0" encoding="UTF-8"?>
<package xmlns="http://www.idpf.org/2007/opf" version="3.0" unique-identifier="book-id">
  <manifest>
    <item id="c1" href="chapter1.xhtml" media-type="application/xhtml+xml"/>
    <item id="c2" href="chapter2.xhtml" media-type="application/xhtml+xml"/>
  </manifest>
  <spine>
    <itemref idref="c1"/>
    <itemref idref="c2"/>
  </spine>
</package>
''',
      'OEBPS/chapter1.xhtml': '<html><body><p>$chapterOne</p></body></html>',
      'OEBPS/chapter2.xhtml': '<html><body><p>$chapterTwo</p></body></html>',
    };

    final archive = Archive();
    for (final entry in files.entries) {
      final bytes = utf8.encode(entry.value);
      archive.addFile(ArchiveFile(entry.key, bytes.length, bytes));
    }
    final epubPath = '${dir.path}${Platform.pathSeparator}sample.epub';
    File(epubPath).writeAsBytesSync(ZipEncoder().encode(archive)!);

    final bundle = extractEpubWidgetPages(epubPath);

    expect(bundle, isNotNull);
    final result = bundle!;
    expect(result.totalPages, greaterThan(160));
    expect(
      result.pages.values.every((text) => text.length <= 1500),
      isTrue,
    );
    expect(result.pages.values.join(), contains('w49999'));
    expect(result.pages.values.join(), contains('SECOND_SPINE_MARKER'));
    expect(result.spineIndices.values.toSet(), containsAll([0, 1]));
  });
}
