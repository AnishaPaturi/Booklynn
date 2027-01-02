import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reading_sanctuary_app/features/annotations/data/annotation_repository.dart';
import 'package:reading_sanctuary_app/features/annotations/domain/book_annotation.dart';
import 'package:reading_sanctuary_app/features/annotations/providers/annotation_providers.dart';
import 'package:reading_sanctuary_app/features/reader/data/models/reader_annotations.dart';
import 'package:reading_sanctuary_app/features/reader/data/models/reader_document.dart';
import 'package:reading_sanctuary_app/features/reader/data/models/reader_position.dart';
import 'package:reading_sanctuary_app/features/reader/data/models/reader_settings.dart';
import 'package:reading_sanctuary_app/features/reader/data/repositories/reader_repository.dart';
import 'package:reading_sanctuary_app/features/reader/presentation/providers/reader_provider.dart';
import 'package:reading_sanctuary_app/features/reader/presentation/screens/reader_screen.dart';
import 'package:reading_sanctuary_app/features/reader/presentation/widgets/booklynn_reader_chrome.dart';
import 'package:reading_sanctuary_app/shared/services/book_repository.dart';
import 'package:reading_sanctuary_app/shared/services/providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _StubReaderRepository implements ReaderRepository {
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

class _StubAnnotationRepository implements AnnotationRepository {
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

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Booklynn Reader Chrome', () {

    testWidgets('EPUB layout toggles keep the same document element mounted',
        (tester) async {
      const probe = ValueKey('epub-document-probe');
      Widget reader(bool fullScreen, ReaderThemeMode theme) => MaterialApp(
            home: Scaffold(
              body: BooklynnClayCanvas(
                showOrnaments: !fullScreen,
                child: BooklynnReaderShell(
                  fullScreen: fullScreen,
                  preserveChildOnModeChange: true,
                  child: Column(
                    children: [
                      if (!fullScreen) const SizedBox(height: 48),
                      Expanded(
                        key: const ValueKey('reader-document-surface'),
                        child: BooklynnInsetReadingWell(
                          fullScreen: fullScreen,
                          preserveChildOnModeChange: true,
                          themeMode: theme,
                          child: const ColoredBox(
                            key: probe,
                            color: Colors.transparent,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );

      await tester.pumpWidget(reader(false, ReaderThemeMode.light));
      final finder = find.byKey(probe);
      final element = tester.element(finder);
      final compactSize = tester.getSize(finder);

      await tester.pumpWidget(reader(true, ReaderThemeMode.light));
      expect(tester.element(finder), same(element));
      expect(tester.getSize(finder).width, greaterThan(compactSize.width));
      expect(tester.getSize(finder).height, greaterThan(compactSize.height));

      await tester.pumpWidget(reader(true, ReaderThemeMode.nightContrast));
      expect(tester.element(finder), same(element));
      await tester.pumpWidget(reader(false, ReaderThemeMode.nightContrast));
      expect(tester.element(finder), same(element));
      expect(tester.getSize(finder), compactSize);
    });

    test('EPUB chapter reference and position survive serialization and copy', () {
      const position = ReaderPosition(
        locationType: 'EPUB_CFI',
        locationValue: 'epubcfi(/6/8!/4/2:0)',
        sectionHref: 'chapter3.xhtml',
        spineIndex: 3,
        progressPercentage: 37.5,
      );
      final restored = ReaderPosition.fromJson(position.toJson());
      expect(restored.sectionHref, position.sectionHref);
      expect(restored.locationValue, position.locationValue);
      expect(restored.progressPercentage, 37.5);
      expect(restored.copyWith(textAnchor: 'sample').sectionHref, position.sectionHref);
    });
    testWidgets(
        'renders brand header, purple title pill, inset well, and footer',
        (tester) async {
      var backTapped = false;
      var prevTapped = false;
      var nextTapped = false;
      var progressTapped = false;
      String? overflowAction;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BooklynnClayCanvas(
              child: BooklynnReaderShell(
                fullScreen: false,
                child: Column(
                  children: [
                    BooklynnReaderHeader(
                      isBookmarked: false,
                      onToggleBookmark: () {},
                      onOpenSettings: () {},
                      onOpenTableOfContents: () {},
                      onOpenAnnotations: () {},
                      onSearch: () {},
                      onListenTts: () {},
                      onOverflowSelected: (a) => overflowAction = a,
                    ),
                    const SizedBox(height: 12),
                    BooklynnBookTitlePill(
                      title: 'Heir of Fire',
                      onBack: () => backTapped = true,
                    ),
                    const SizedBox(height: 14),
                    const Expanded(
                      child: BooklynnInsetReadingWell(
                        themeMode: ReaderThemeMode.light,
                        fullScreen: false,
                        child: Padding(
                          padding: EdgeInsets.all(16),
                          child: Text('Chapter 1'),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    BooklynnReaderFooter(
                      format: 'epub',
                      currentPage: 10,
                      totalPages: 2121,
                      progressPercentage: 0.5,
                      onPrevious: () => prevTapped = true,
                      onNext: () => nextTapped = true,
                      onTapProgress: () => progressTapped = true,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );

      expect(find.text('Booklynn reader'), findsOneWidget);
      expect(find.text('Heir of Fire'), findsOneWidget);
      expect(find.text('Chapter 1'), findsOneWidget);
      expect(find.text('EPUB · 10 / 2121'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);

      await tester.tap(find.byTooltip('Exit Reader'));
      await tester.tap(find.byTooltip('Previous'));
      await tester.tap(find.byTooltip('Next'));
      await tester.tap(find.text('EPUB · 10 / 2121'));
      expect(backTapped, isTrue);
      expect(prevTapped, isTrue);
      expect(nextTapped, isTrue);
      expect(progressTapped, isTrue);

      await tester.tap(find.byTooltip('More options'));
      await tester.pumpAndSettle();
      expect(find.text('Table of Contents'), findsOneWidget);
      expect(find.text('Search Document'), findsOneWidget);
      expect(find.text('Switch day/night'), findsOneWidget);
      await tester.tap(find.text('Full screen'));
      await tester.pumpAndSettle();
      expect(overflowAction, 'fullscreen');
    });

    testWidgets('ReaderScreen mounts with Booklynn clay design and cream page',
        (tester) async {
      const args = ReaderDocumentArgs(
        bookId: 'book-heir',
        fileId: 'file-heir',
        bookTitle: 'Heir of Fire',
        fileFormat: 'TXT',
      );
      final doc = ReaderDocument(
        bookId: 'book-heir',
        fileId: 'file-heir',
        bookTitle: 'Heir of Fire',
        fileFormat: 'TXT',
        fileBytes: Uint8List.fromList(
          utf8.encode(
            'Heir of Fire\n\nChapter 1\n\nGods, it was boiling in this useless excuse for a kingdom.',
          ),
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            bookRepositoryProvider.overrideWithValue(
              MockBookRepository(MockBookRepository.sample()),
            ),
            readerRepositoryProvider.overrideWithValue(_StubReaderRepository()),
            annotationRepositoryProvider
                .overrideWithValue(_StubAnnotationRepository()),
            readerDocumentProvider(args).overrideWith((ref) async => doc),
            readerBookmarksProvider('book-heir')
                .overrideWith((ref) async => const []),
          ],
          child: const MaterialApp(
            home: ReaderScreen(
              bookId: 'book-heir',
              fileId: 'file-heir',
              bookTitle: 'Heir of Fire',
              fileFormat: 'TXT',
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('Booklynn reader'), findsOneWidget);
      expect(find.text('Heir of Fire'), findsOneWidget);
      expect(find.byType(BooklynnInsetReadingWell), findsOneWidget);
      expect(
        find.textContaining('Gods, it was boiling in this useless excuse'),
        findsOneWidget,
      );
      expect(find.byType(BooklynnReaderFooter), findsOneWidget);
      expect(find.textContaining('TXT ·'), findsOneWidget);

      final well = tester.widget<BooklynnInsetReadingWell>(
        find.byType(BooklynnInsetReadingWell),
      );
      expect(well.themeMode, ReaderThemeMode.light);
      expect(well.themeMode.backgroundColor, const Color(0xFFF9F6E8));
    });
  });
}
