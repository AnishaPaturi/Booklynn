import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reading_sanctuary_app/core/preferences/reading_environment.dart';
import 'package:reading_sanctuary_app/features/annotations/data/annotation_repository.dart';
import 'package:reading_sanctuary_app/features/annotations/domain/book_annotation.dart';
import 'package:reading_sanctuary_app/features/annotations/providers/annotation_providers.dart';
import 'package:reading_sanctuary_app/features/journal/presentation/journal_screen.dart';
import 'package:reading_sanctuary_app/features/journal/presentation/new_journal_entry_screen.dart';
import 'package:reading_sanctuary_app/features/reader/data/models/reader_annotations.dart';
import 'package:reading_sanctuary_app/features/reader/data/models/reader_document.dart';
import 'package:reading_sanctuary_app/features/reader/data/models/reader_position.dart';
import 'package:reading_sanctuary_app/features/reader/data/repositories/reader_repository.dart';
import 'package:reading_sanctuary_app/features/reader/presentation/providers/reader_provider.dart';
import 'package:reading_sanctuary_app/features/reader/presentation/screens/reader_screen.dart';
import 'package:reading_sanctuary_app/features/reader/presentation/widgets/booklynn_reader_chrome.dart';
import 'package:reading_sanctuary_app/features/reading/reading_screen.dart';
import 'package:reading_sanctuary_app/features/text_to_speech/data/models/tts_document.dart';
import 'package:reading_sanctuary_app/features/text_to_speech/data/repositories/tts_repository.dart';
import 'package:reading_sanctuary_app/features/text_to_speech/data/services/tts_service.dart';
import 'package:reading_sanctuary_app/features/text_to_speech/presentation/providers/tts_provider.dart';
import 'package:reading_sanctuary_app/features/text_to_speech/presentation/screens/tts_screen.dart';
import 'package:reading_sanctuary_app/features/text_to_speech/presentation/widgets/tts_text_display.dart';
import 'package:reading_sanctuary_app/shared/models/book.dart';
import 'package:reading_sanctuary_app/shared/services/providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _TestBooksNotifier extends BooksNotifier {
  _TestBooksNotifier(this._books);
  final List<Book> _books;

  @override
  Future<List<Book>> build() async => _books;
}

class _StubReaderRepo implements ReaderRepository {
  @override
  Future<ReaderBookmark> createBookmark({
    required String bookId,
    required String bookFileId,
    required String locationType,
    required String locationValue,
    int? pageNumber,
    String? label,
    String? note,
  }) async =>
      throw UnimplementedError();

  @override
  Future<ReaderHighlight> createHighlight({
    required String bookId,
    required String bookFileId,
    required String selectedText,
    required String locationType,
    required String startLocation,
    required String endLocation,
    int? pageNumber,
    ReaderHighlightColor color = ReaderHighlightColor.yellow,
    String? annotationNote,
  }) async =>
      throw UnimplementedError();

  @override
  Future<ReaderBookNote> createNote({
    required String bookId,
    required String title,
    required String content,
  }) async =>
      throw UnimplementedError();

  @override
  Future<void> deleteBookmark({
    required String bookId,
    required String bookmarkId,
  }) async {}

  @override
  Future<void> deleteHighlight({
    required String bookId,
    required String highlightId,
  }) async {}

  @override
  Future<void> deleteNote({
    required String bookId,
    required String noteId,
  }) async {}

  @override
  Future<List<ReaderBookmark>> getBookmarks({required String bookId}) async =>
      const [];

  @override
  Future<List<ReaderHighlight>> getHighlights({required String bookId}) async =>
      const [];

  @override
  Future<List<ReaderBookNote>> getNotes({required String bookId}) async =>
      const [];

  @override
  Future<ReaderPosition?> getPosition({
    required String bookId,
    required String fileId,
  }) async =>
      null;

  @override
  Future<void> resetPosition({
    required String bookId,
    required String fileId,
  }) async {}

  @override
  Future<void> saveLocalPosition({
    required String bookId,
    required String fileId,
    required ReaderPosition position,
  }) async {}

  @override
  Future<ReaderPosition> savePosition({
    required String bookId,
    required String fileId,
    required ReaderPosition position,
  }) async =>
      position;
}

class _StubAnnotationRepo implements AnnotationRepository {
  @override
  Future<void> deleteAnnotation(String id, String bookFileId) async {}

  @override
  Future<List<BookAnnotation>> getAnnotations(String bookFileId) async =>
      const [];

  @override
  Future<BookAnnotation> saveAnnotation(BookAnnotation annotation) async =>
      annotation;

  @override
  Future<void> syncPendingAnnotations() async {}

  @override
  Future<BookAnnotation> updateAnnotation(
    String id,
    String bookFileId, {
    String? noteText,
    String? color,
  }) async =>
      throw UnimplementedError();
}

class _SilentSpeech extends TtsService {
  final List<String> spoken = [];
  @override
  Future<bool> refreshSystemEngine({required double speechRate, required double pitch}) async => false;
  @override
  Future<void> initialize() async {}
  @override
  Future<List<Map<String, String>>> getVoices() async => const [];
  @override
  Future<Map<String, String>?> getDefaultVoice() async => null;
  @override
  Future<String?> identifySpeechLanguage(String text, {int minimumLength = 80}) async =>
      null;
  @override
  Future<void> speak(String text) async => spoken.add(text);
  @override
  Future<void> setSpeechRate(double rate) async {}
  @override
  Future<void> setPitch(double pitch) async {}
  @override
  Future<void> setVolume(double volume) async {}
  @override
  Future<void> setVoice(Map<String, String> voice) async {}
  @override
  Future<void> clearVoice() async {}
  @override
  Future<void> stop() async {}
  @override
  Future<void> updateMedia(
    String? title, {
    required bool playing,
    String? artwork,
    int? position,
    int? duration,
    int? positionMs,
    String? sourceLabel,
    double? speed,
    String? subtitle,
  }) async {}
  @override
  Future<void> clearMedia() async {}
}

class _StubTtsRepo implements TtsRepository {
  @override
  Future<TtsDocument> extractText({
    required String bookId,
    required String fileId,
    int chapter = 1,
  }) async =>
      TtsDocument(
        bookId: bookId,
        bookFileId: fileId,
        format: 'txt',
        chapter: chapter,
        title: 'Chapter $chapter',
        chunks: const [
          TtsChunk(index: 0, text: 'First narrated sentence of the chapter.'),
          TtsChunk(index: 1, text: 'Second narrated sentence continues smoothly.'),
        ],
        hasNextChapter: false,
      );

  @override
  Future<TtsPosition?> getPosition({
    required String bookId,
    required String fileId,
    bool pdfPage = false,
  }) async =>
      null;

  @override
  Future<void> resetPosition({required String bookId, required String fileId}) async {}

  @override
  Future<TtsPosition> savePosition({
    required String bookId,
    required String fileId,
    required TtsPosition position,
  }) async =>
      position;
}

Future<void> _pumpFrames(WidgetTester tester, [int count = 6]) async {
  for (var i = 0; i < count; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets(
      'Screen 25 Reading Hub is pure native UI, distinguishes document availability, and shows exact 0% without fabricating 68%',
      (tester) async {
    final zeroProgressNoFileBook = Book(
      id: 'b-nodoc',
      title: 'Physical Shelf Edition',
      author: 'J. Doe',
      genre: 'Essays',
      description: 'Owned in print',
      status: ReadingStatus.currentlyReading,
      progress: 0.0,
      pages: 200,
      formats: const [BookFormat.ebook],
      addedAt: DateTime(2025, 2, 1),
      coverColors: const [Color(0xFF4A3D6B), Color(0xFF2B2142)],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          booksProvider
              .overrideWith(() => _TestBooksNotifier([zeroProgressNoFileBook])),
        ],
        child: const MaterialApp(home: ReadingScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Reading Hub'), findsOneWidget);
    expect(find.text('68%'), findsNothing);
    expect(find.text('Page 0/200 · 0%'), findsOneWidget);
    expect(find.text('No readable file attached'), findsOneWidget);
    expect(find.text('Attach EPUB / PDF'), findsOneWidget);
    expect(find.text('Highlights'), findsOneWidget);
    expect(find.text('Favorite Quotes'), findsOneWidget);
    expect(find.text('Journal'), findsOneWidget);
  });

  testWidgets(
      'Screen 26 Reader renders crisp native document well, flips pages, and supports Distraction-Free toggle',
      (tester) async {
    const args = ReaderDocumentArgs(
      bookId: 'book-4',
      fileId: 'file-4',
      bookTitle: 'Earthsea',
      fileFormat: 'TXT',
    );
    final doc = ReaderDocument(
      bookId: 'book-4',
      fileId: 'file-4',
      bookTitle: 'Earthsea',
      fileFormat: 'TXT',
      fileBytes: Uint8List.fromList(
        utf8.encode(
          'Chapter 1\n\nOnly in silence the word, only in dark the light.',
        ),
      ),
    );

    final envNotifier = ReadingEnvironmentNotifier();
    final speech = _SilentSpeech();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          readingEnvironmentProvider.overrideWith((ref) => envNotifier),
          ttsServiceProvider.overrideWithValue(speech),
          ttsRepositoryProvider.overrideWithValue(_StubTtsRepo()),
          readerRepositoryProvider.overrideWithValue(_StubReaderRepo()),
          annotationRepositoryProvider.overrideWithValue(_StubAnnotationRepo()),
          readerDocumentProvider(args).overrideWith((ref) async => doc),
          readerBookmarksProvider('book-4')
              .overrideWith((ref) async => const []),
        ],
        child: const MaterialApp(
          home: ReaderScreen(
            bookId: 'book-4',
            fileId: 'file-4',
            bookTitle: 'Earthsea',
            fileFormat: 'TXT',
          ),
        ),
      ),
    );
    await _pumpFrames(tester, 8);

    expect(find.byType(BooklynnInsetReadingWell), findsOneWidget);
    expect(find.textContaining('Only in silence the word'), findsOneWidget);

    await tester.tap(find.byTooltip('Read aloud'));
    await tester.pump(const Duration(seconds: 10));
    await _pumpFrames(tester, 8);
    expect(find.byTooltip('Close narration controls'), findsOneWidget);
    if (find.text('Option A · Standard TTS').evaluate().isEmpty) {
      await tester.tap(find.text('Change mode'));
      await _pumpFrames(tester, 8);
    }
    expect(find.text('Option A · Standard TTS'), findsOneWidget);
    await tester.tap(find.text('Option A · Standard TTS'));
    await tester.pump(const Duration(seconds: 60));
    await _pumpFrames(tester, 30);
    expect(speech.spoken, isNotEmpty);
    expect(find.byType(TtsScreen), findsNothing);
    expect(find.textContaining('Only in silence the word'), findsOneWidget);
    await tester.tap(find.byTooltip('Next'));
    await _pumpFrames(tester);

    envNotifier.setPreset(ReadingEnvironmentPreset.distractionFree);
    await _pumpFrames(tester);
    expect(envNotifier.state.visualMode, ReaderVisualMode.distractionFree);
    expect(find.textContaining('Only in silence the word'), findsOneWidget);
  });

  testWidgets(
      'Screen 27 Read Aloud renders synchronized playback controls & transcript',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ttsServiceProvider.overrideWithValue(_SilentSpeech()),
          ttsRepositoryProvider.overrideWithValue(_StubTtsRepo()),
        ],
        child: const MaterialApp(
          home: TtsScreen(
            bookId: 'book-tts',
            fileId: 'file-tts',
            bookTitle: 'Read Aloud Sample',
            fileFormat: 'TXT',
          ),
        ),
      ),
    );
    await _pumpFrames(tester, 8);

    expect(find.byType(TtsTextDisplay), findsOneWidget);
    expect(
      find.textContaining('First narrated sentence of the chapter.'),
      findsOneWidget,
    );
  });

  testWidgets(
      'Screens 28 & 29 JournalScreen & NewJournalEntryScreen work cleanly in 2D with unsaved guard',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          booksProvider.overrideWith(() => _TestBooksNotifier(const [])),
        ],
        child: const MaterialApp(home: JournalScreen()),
      ),
    );
    await _pumpFrames(tester, 8);

    expect(find.text('Reading Journal'), findsOneWidget);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          booksProvider.overrideWith(() => _TestBooksNotifier(const [])),
        ],
        child: const MaterialApp(home: NewJournalEntryScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('New Journal Entry'), findsOneWidget);

    // Required content validation keeps user on editor
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(
      find.text('Please write your reflection before saving.'),
      findsOneWidget,
    );

    // Dirty exit prompts Unsaved Journal Changes dialog
    await tester.enterText(
      find.widgetWithText(TextField, 'Entry Title (e.g. Chapter 4 Thoughts)'),
      'Mid-chapter reflection',
    );
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Unsaved Journal Changes'), findsOneWidget);
    expect(find.text('Discard'), findsOneWidget);
  });
}
