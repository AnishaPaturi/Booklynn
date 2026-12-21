import 'dart:io';

import 'package:reading_sanctuary_app/core/network/api_client.dart';
import 'package:reading_sanctuary_app/shared/services/http_book_repository.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:reading_sanctuary_app/shared/models/book.dart';
import 'package:reading_sanctuary_app/features/book_discovery/services/local_device_books_service.dart';
import 'package:reading_sanctuary_app/features/library/data/models/selected_book_file.dart';
import 'package:reading_sanctuary_app/features/library/data/services/local_book_import_service.dart';
import 'package:reading_sanctuary_app/features/reader/data/services/reader_file_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
      'an imported document opens from app storage after the source is removed',
      () async {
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
    final route =
        Uri(path: '/reader/${stored.id}/${Uri.encodeComponent(fileId)}');
    expect(route.pathSegments.last, fileId);
    final bytes = await ReaderFileService(
      tokenProvider: () =>
          throw StateError('Local reads must not request authentication'),
    ).loadFileBytes(bookId: imported.id, fileId: fileId);
    expect(String.fromCharCodes(bytes), 'Read this without a connection.');
  });
  test('completed log keeps its metadata when attaching and removing files',
      () async {
    SharedPreferences.setMockInitialValues({});
    final directory = await Directory.systemTemp.createTemp('booklynn-log');
    addTearDown(() => directory.delete(recursive: true));
    const paths = MethodChannel('plugins.flutter.io/path_provider');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(paths, (_) async => directory.path);
    addTearDown(() => messenger.setMockMethodCallHandler(paths, null));
    final books = LocalDeviceBooksService();
    final started = DateTime(2026, 11, 1);
    final finished = DateTime(2026, 11, 3);
    await books.saveLocalBook(Book(
      id: 'local_log',
      title: 'God of Fury',
      author: 'Rina Kent',
      genre: 'Fiction',
      description: '',
      status: ReadingStatus.completed,
      progress: 1,
      pages: 0,
      formats: const [BookFormat.ebook],
      addedAt: finished,
      coverColors: const [Colors.purple, Colors.white],
      startDate: started,
      completionDate: finished,
      coverImageUrl: 'https://example.invalid/cover.jpg',
    ));
    final original =
        await File('${directory.path}/story.txt').writeAsString('Story');
    final importer =
        LocalBookImportService(books: books, directory: () async => directory);
    final extracted = await importer.uploadBook(SelectedBookFile(
      name: 'story.txt',
      extension: 'txt',
      size: await original.length(),
      path: original.path,
    ));
    final attached = await importer.confirmBook(
      uploadId: extracted.uploadId!,
      metadata: extracted.copyWith(title: 'God of Fury', author: 'Rina Kent'),
      readingStatus: 'wantToRead',
    );
    expect(attached.id, 'local_log');
    expect(attached.status, ReadingStatus.completed);
    expect(attached.completionDate, finished);
    expect(attached.rereadSessions, isEmpty);
    await books.recordReadingSession(attached.id);
    expect((await books.getLocalBooks()).single.status,
        ReadingStatus.currentlyReading);
    await books.recordReadingSession(attached.id);
    final repo = HttpBookRepository(
      apiClient: ApiClient(tokenProvider: () => null),
      localOnly: true,
      metadataOnlyImports: true,
      localDeviceBooksService: books,
    );
    await repo.updateStatus(attached.id, ReadingStatus.completed);
    final stored = (await books.getLocalBooks()).single;
    expect(stored.files.single.id, attached.files.single.id);
    expect(await File(attached.files.single.id).exists(), isTrue);
    expect(stored.status, ReadingStatus.completed);
    expect(stored.rereadCompletions, hasLength(1));
    expect(stored.startDate, started);
    expect(stored.completionDate, finished);
    expect(stored.rereadSessions, hasLength(1));
    expect(stored.effectiveCoverUrl, 'https://example.invalid/cover.jpg');
    await books.removeManagedFiles(stored.id);
    expect((await books.getLocalBooks()).single.files, isEmpty);
    expect(await File(attached.files.single.id).exists(), isFalse);
    expect(await original.exists(), isTrue);
  });
}
