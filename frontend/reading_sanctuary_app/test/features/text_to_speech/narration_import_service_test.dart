import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:reading_sanctuary_app/features/text_to_speech/data/services/narration_import_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('text imports are persisted independently', () async {
    SharedPreferences.setMockInitialValues({});
    final service = NarrationImportService();
    final source = await service.importFile(
      'notes.txt',
      Uint8List.fromList(utf8.encode('A saved note.')),
    );
    expect((await service.get(source.id))?.text, 'A saved note.');
    expect((await service.list()).single.title, 'notes.txt');
    expect(
      NarrationImportService.plainText(Uint8List.fromList([255, 254, 65, 0])),
      'A',
    );
  });

  test('article extraction keeps article headings and drops navigation', () {
    final article = NarrationImportService.articleText(
      '<title>Test article</title><nav>Skip this</nav>'
      '<article><h1>Heading</h1><p>Read this aloud.</p></article>',
    );
    expect(article.$1, 'Test article');
    expect(article.$2, 'Heading\n\nRead this aloud.');
  });

  test('XLSX extraction reads shared strings, inline strings and cached cells',
      () {
    final files = {
      'xl/workbook.xml': '<workbook xmlns:r="relationships"><sheets>'
          '<sheet name="Budget" r:id="rId1"/></sheets></workbook>',
      'xl/_rels/workbook.xml.rels': '<Relationships>'
          '<Relationship Id="rId1" Target="worksheets/sheet1.xml"/>'
          '</Relationships>',
      'xl/sharedStrings.xml': '<sst><si><t>Books</t></si></sst>',
      'xl/worksheets/sheet1.xml': '<worksheet><sheetData><row>'
          '<c t="s"><v>0</v></c><c><v>25</v></c>'
          '<c t="inlineStr"><is><t>Paid</t></is></c>'
          '</row></sheetData></worksheet>',
    };
    final archive = Archive();
    for (final file in files.entries) {
      final bytes = utf8.encode(file.value);
      archive.addFile(ArchiveFile(file.key, bytes.length, bytes));
    }
    final bytes = Uint8List.fromList(ZipEncoder().encode(archive));
    expect(NarrationImportService.spreadsheetText(bytes),
        contains('Budget\nBooks, 25, Paid.'));
  });
}
