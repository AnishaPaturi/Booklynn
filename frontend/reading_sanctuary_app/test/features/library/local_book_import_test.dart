import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:reading_sanctuary_app/features/book_discovery/services/local_device_books_service.dart';
import 'package:reading_sanctuary_app/features/library/data/models/selected_book_file.dart';
import 'package:reading_sanctuary_app/features/library/data/services/local_book_import_service.dart';
import 'package:reading_sanctuary_app/features/reader/data/services/reader_file_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('an imported document opens from app storage after the source is removed', () async {
    SharedPreferences.setMockInitialValues({});
    final directory = await Directory.systemTemp.createTemp('booklynn-import');
    addTearDown(() => directory.delete(recursive: true));
    final original = await File('${directory.path}/my book.txt')
        .writeAsString('Read this without a connection.');
    final service = LocalBookImportService(directory: () async => directory);
    final metadata = await service.uploadBook(SelectedBookFile(
      name: 'my book.txt',
      extension: 'txt',
      size: await original.length(),
      path: original.path,
    ));
    final imported = await service.confirmBook(
      uploadId: metadata.uploadId!,
      metadata: metadata.copyWith(title: 'Local title', author: 'Local author'),
      readingStatus: 'wantToRead',
    );

    await original.delete();
    final stored = (await LocalDeviceBooksService().getLocalBooks()).single;
    expect(stored.id, imported.id);
    expect(stored.title, 'Local title');
    final fileId = stored.files.single.id;
    final route = Uri(path: '/reader/${stored.id}/${Uri.encodeComponent(fileId)}');
    expect(route.pathSegments.last, fileId);
    final bytes = await ReaderFileService(
      tokenProvider: () => throw StateError('Local reads must not request authentication'),
    ).loadFileBytes(bookId: imported.id, fileId: fileId);
    expect(String.fromCharCodes(bytes), 'Read this without a connection.');
  });
}

