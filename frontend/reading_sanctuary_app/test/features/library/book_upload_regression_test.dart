import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:reading_sanctuary_app/features/library/data/services/local_book_import_service.dart';
import 'package:reading_sanctuary_app/features/reader/data/services/reader_file_service.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reading_sanctuary_app/core/network/api_client.dart';
import 'package:reading_sanctuary_app/features/library/data/models/book_metadata.dart';
import 'package:reading_sanctuary_app/features/library/data/models/selected_book_file.dart';
import 'package:reading_sanctuary_app/features/library/data/services/book_file_picker_service.dart';
import 'package:reading_sanctuary_app/features/library/data/services/book_upload_service.dart';
import 'package:reading_sanctuary_app/features/library/presentation/providers/book_upload_provider.dart';
import 'package:reading_sanctuary_app/shared/models/book.dart';
import 'package:reading_sanctuary_app/shared/services/providers.dart';

class FakePickerService extends BookFilePickerService {
  SelectedBookFile? fileToReturn;

  @override
  Future<SelectedBookFile?> pickBookFile() async => fileToReturn;
}

class FakeUploadService extends BookUploadService {
  FakeUploadService()
      : super(apiClient: ApiClient(tokenProvider: () => 'token'));

  Completer<BookMetadata>? pendingUpload;
  void Function(int, int)? reportProgress;
  bool failConfirmation = false;

  @override
  Future<BookMetadata> uploadBook(SelectedBookFile file,
      {void Function(int sent, int total)? onProgress}) async {
    reportProgress = onProgress;
    if (pendingUpload != null) return pendingUpload!.future;
    onProgress?.call(100, 100);
    return const BookMetadata(
      uploadId: 'upload-uuid-manual-1',
      title: 'Manual Upload Title',
      author: 'Manual Author',
      format: 'EPUB',
      pages: 350,
    );
  }

  @override
  Future<Book> confirmBook({
    required String uploadId,
    required BookMetadata metadata,
    required String readingStatus,
    String? existingBookId,
  }) async {
    if (failConfirmation) throw Exception('Temporary save error');
    return Book(
      id: 'book-uuid-1',
      title: metadata.title ?? 'Manual Upload Title',
      author: metadata.author ?? 'Manual Author',
      genre: 'General',
      description: '',
      status: ReadingStatus.toRead,
      progress: 0.0,
      pages: 350,
      formats: const [BookFormat.ebook],
      addedAt: DateTime.now(),
      coverColors: const [],
    );
  }
}

class MockBooksNotifier extends BooksNotifier {
  @override
  Future<List<Book>> build() async => [];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('cancelling upload ignores late progress and metadata', () async {
    final picker = FakePickerService()
      ..fileToReturn = const SelectedBookFile(
        name: 'fixture.epub',
        extension: 'epub',
        size: 20,
      );
    final upload = FakeUploadService()
      ..pendingUpload = Completer<BookMetadata>();
    final container = ProviderContainer(overrides: [
      bookFilePickerServiceProvider.overrideWithValue(picker),
      bookUploadServiceProvider.overrideWithValue(upload),
    ]);
    addTearDown(container.dispose);
    final notifier = container.read(bookUploadProvider.notifier);
    final operation = notifier.pickAndScanBook();
    await Future<void>.delayed(Duration.zero);
    expect(notifier.state.status, BookUploadStatus.uploading);
    notifier.reset();
    upload.reportProgress?.call(20, 20);
    upload.pendingUpload!.complete(const BookMetadata(uploadId: 'late'));
    await operation;
    expect(notifier.state.status, BookUploadStatus.idle);
    expect(notifier.state.uploadId, isNull);
  });

  test('a stalled cloud upload can be replaced with a readable local import',
      () async {
    SharedPreferences.setMockInitialValues({});
    final directory =
        await Directory.systemTemp.createTemp('booklynn-fallback');
    addTearDown(() => directory.delete(recursive: true));
    final epub = Archive();
    void add(String name, String contents) {
      final data = utf8.encode(contents);
      epub.addFile(ArchiveFile(name, data.length, data));
    }

    add('mimetype', 'application/epub+zip');
    add('META-INF/container.xml',
        '<container><rootfiles><rootfile full-path="OPS/book.opf"/></rootfiles></container>');
    add(
        'OPS/book.opf',
        '<package><metadata><title>Offline book</title><creator>Example Author</creator></metadata>'
            '<manifest><item id="chapter" href="chapter.xhtml" media-type="application/xhtml+xml"/></manifest>'
            '<spine><itemref idref="chapter"/></spine></package>');
    add('OPS/chapter.xhtml',
        '<html><body><p>Readable offline.</p></body></html>');
    final originalBytes = ZipEncoder().encode(epub);
    final original =
        await File('${directory.path}/book.epub').writeAsBytes(originalBytes);
    final picker = FakePickerService()
      ..fileToReturn = SelectedBookFile(
        name: 'book.epub',
        extension: 'epub',
        size: await original.length(),
        path: original.path,
      );
    final cloud = FakeUploadService()
      ..pendingUpload = Completer<BookMetadata>();
    final local = LocalBookImportService(directory: () async => directory);
    final container = ProviderContainer(overrides: [
      bookFilePickerServiceProvider.overrideWithValue(picker),
      bookUploadServiceProvider.overrideWithValue(cloud),
      deviceBookImportServiceProvider.overrideWithValue(local),
      booksProvider.overrideWith(() => MockBooksNotifier()),
    ]);
    addTearDown(container.dispose);
    final notifier = container.read(bookUploadProvider.notifier);
    final cloudOperation = notifier.pickAndScanBook();
    await Future<void>.delayed(Duration.zero);
    expect(notifier.state.status, BookUploadStatus.uploading);
    await notifier.importOnDevice();
    expect(notifier.state.onDevice, isTrue);
    expect(notifier.state.status, BookUploadStatus.readyForReview);
    expect(notifier.state.metadata?.title, 'Offline book');
    expect(notifier.state.metadata?.author, 'Example Author');
    // A cloud response can arrive late, but must not replace the local review.
    cloud.pendingUpload!
        .complete(const BookMetadata(uploadId: 'cloud-session'));
    await cloudOperation;
    expect(notifier.state.uploadId, isNot('cloud-session'));
    final book =
        (await notifier.confirmAndSaveBook(readingStatus: 'WANT_TO_READ'))!;
    expect(book.id, startsWith('local_'));
    await original.delete();
    final bytes = await ReaderFileService(
      tokenProvider: () => throw StateError('No cloud request is needed'),
    ).loadFileBytes(bookId: book.id, fileId: book.files.single.id);
    expect(bytes, originalBytes);
    expect(book.files.single.format, BookFileFormat.epub);
  });

  test('failed confirmation preserves the selected upload for retry', () async {
    final picker = FakePickerService()
      ..fileToReturn = const SelectedBookFile(
        name: 'fixture.epub',
        extension: 'epub',
        size: 20,
      );
    final upload = FakeUploadService()..failConfirmation = true;
    final container = ProviderContainer(overrides: [
      bookFilePickerServiceProvider.overrideWithValue(picker),
      bookUploadServiceProvider.overrideWithValue(upload),
      booksProvider.overrideWith(() => MockBooksNotifier()),
    ]);
    addTearDown(container.dispose);
    final notifier = container.read(bookUploadProvider.notifier);
    await notifier.pickAndScanBook();
    expect(await notifier.confirmAndSaveBook(readingStatus: 'UNREAD'), isNull);
    expect(notifier.state.status, BookUploadStatus.readyForReview);
    expect(notifier.state.errorMessage, 'Temporary save error');
    expect(notifier.state.uploadId, 'upload-uuid-manual-1');
    upload.failConfirmation = false;
    expect(
        await notifier.confirmAndSaveBook(readingStatus: 'UNREAD'), isNotNull);
    expect(notifier.state.status, BookUploadStatus.success);
    expect(notifier.state.errorMessage, isNull);
  });

  test(
      'Existing Add Book flow regression: pickAndScanBook and confirmAndSaveBook succeed without error',
      () async {
    final pickerService = FakePickerService();
    pickerService.fileToReturn = const SelectedBookFile(
      name: 'manual_book.epub',
      extension: 'epub',
      size: 50000,
      path: '/path/manual_book.epub',
    );

    final uploadService = FakeUploadService();

    final testUploadNotifierProvider =
        StateNotifierProvider<BookUploadNotifier, BookUploadState>((ref) {
      return BookUploadNotifier(
        pickerService: pickerService,
        uploadService: uploadService,
        ref: ref,
      );
    });

    final container = ProviderContainer(
      overrides: [
        booksProvider.overrideWith(() => MockBooksNotifier()),
      ],
    );
    addTearDown(container.dispose);

    final notifier = container.read(testUploadNotifierProvider.notifier);

    expect(notifier.state.status, BookUploadStatus.idle);

    // 1. Pick and scan file
    await notifier.pickAndScanBook();

    expect(notifier.state.status, BookUploadStatus.readyForReview);
    expect(notifier.state.uploadId, 'upload-uuid-manual-1');
    expect(notifier.state.metadata?.title, 'Manual Upload Title');

    // 2. Modify metadata in review screen
    notifier.updateMetadata(
      notifier.state.metadata!.copyWith(title: 'Edited Manual Title'),
    );
    expect(notifier.state.metadata?.title, 'Edited Manual Title');

    // 3. Confirm and save
    final savedBook =
        await notifier.confirmAndSaveBook(readingStatus: 'UNREAD');

    expect(savedBook, isNotNull);
    expect(notifier.state.status, BookUploadStatus.success);
    expect(notifier.state.savedBook?.title, 'Edited Manual Title');
  });
}
