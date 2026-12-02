import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reading_sanctuary_app/features/annotations/presentation/widgets/annotation_context_menu.dart';
import 'package:reading_sanctuary_app/features/annotations/presentation/widgets/highlight_color_picker.dart';
import 'package:reading_sanctuary_app/features/book_discovery/models/scan_folder.dart';
import 'package:reading_sanctuary_app/features/book_discovery/services/platform/desktop_book_scanner_io.dart';
import 'package:reading_sanctuary_app/features/reader/data/models/reader_annotations.dart';
import 'package:reading_sanctuary_app/features/reader/data/models/reader_chapter.dart';
import 'package:reading_sanctuary_app/features/reader/data/models/reader_settings.dart';
import 'package:reading_sanctuary_app/features/reader/data/services/system_font_service.dart';
import 'package:reading_sanctuary_app/features/reader/presentation/providers/open_books_provider.dart';
import 'package:reading_sanctuary_app/features/reader/presentation/widgets/reader_bottom_bar.dart';
import 'package:reading_sanctuary_app/features/reader/presentation/widgets/reader_settings_panel.dart';
import 'package:reading_sanctuary_app/features/reader/presentation/widgets/reader_sidebar.dart';
import 'package:reading_sanctuary_app/features/reader/presentation/widgets/reader_toolbar.dart';
import 'package:reading_sanctuary_app/features/settings/presentation/screens/settings_screen.dart';
import 'package:reading_sanctuary_app/shared/services/book_repository.dart';
import 'package:reading_sanctuary_app/shared/services/providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('ReaderSettings ReadEra-style models', () {
    test(
        'roundtrips all 7 color modes, fonts, alignment, flipping & indicators',
        () {
      const original = ReaderSettings(
        themeMode: ReaderThemeMode.sepiaContrast,
        fontSize: 22,
        lineSpacing: 1.8,
        margin: ReaderMargin.wide,
        pageMarginsEnabled: false,
        textAlign: TextAlign.justify,
        originalAlignment: true,
        pageLayout: Axis.horizontal,
        font: ReaderFont.notoSerif,
        fontWeight: 600,
        paragraphSpacing: 12,
        paragraphIndent: 20,
        hyphenation: true,
        twoPageLandscape: true,
        flipAnimation: false,
        volumeButtonsFlip: true,
        horizontalIndicator: ReaderPageIndicator.line,
        horizontalTouchScheme: ReaderTouchFlipScheme.scheme2,
        verticalIndicator: ReaderPageIndicator.disabled,
        verticalTouchScheme: ReaderTouchFlipScheme.scheme1,
        fullScreenMode: true,
        keepScreenOn: true,
        writingSystem: ReaderWritingSystem.ltr,
      );

      final decoded = ReaderSettings.fromJson(original.toJson());
      expect(decoded.themeMode, ReaderThemeMode.sepiaContrast);
      expect(decoded.pageMarginsEnabled, isFalse);
      expect(decoded.effectiveHorizontalPadding, 0.0);
      expect(decoded.originalAlignment, isTrue);
      expect(decoded.activeTextAlignment, ReaderTextAlignment.original);
      expect(decoded.font, ReaderFont.notoSerif);
      expect(decoded.fontWeight, 600);
      expect(decoded.twoPageLandscape, isTrue);
      expect(decoded.flipAnimation, isFalse);
      expect(decoded.volumeButtonsFlip, isTrue);
      expect(decoded.horizontalIndicator, ReaderPageIndicator.line);
      expect(decoded.horizontalTouchScheme, ReaderTouchFlipScheme.scheme2);
      expect(decoded.verticalIndicator, ReaderPageIndicator.disabled);
      expect(decoded.verticalTouchScheme, ReaderTouchFlipScheme.scheme1);
      expect(decoded.fullScreenMode, isTrue);
      expect(decoded.keepScreenOn, isTrue);
    });

    test('toggledContrastMode switches light and dark themes symmetrically',
        () {
      expect(ReaderThemeMode.light.toggledContrastMode, ReaderThemeMode.dark);
      expect(ReaderThemeMode.dark.toggledContrastMode, ReaderThemeMode.light);
      expect(ReaderThemeMode.nightContrast.toggledContrastMode,
          ReaderThemeMode.sepiaContrast);
      expect(ReaderThemeMode.sepiaContrast.toggledContrastMode,
          ReaderThemeMode.nightContrast);
    });

    test('SystemFontService detects document language heuristics', () {
      expect(
        SystemFontService.detectDocumentLanguage(sampleText: 'नमस्ते दुनिया'),
        'Hindi / Devanagari',
      );
      expect(
        SystemFontService.detectDocumentLanguage(
            metadataLanguage: 'French', sampleText: 'Bonjour'),
        'French',
      );
      expect(
        SystemFontService.detectDocumentLanguage(
            metadataLanguage: 'Fiction', sampleText: 'Hello world'),
        'English (Latin)',
      );
    });
  });

  group('Reader UI Widgets', () {
    testWidgets('ReaderBottomBar honors line, page, percentage, and disabled',
        (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            bottomNavigationBar: ReaderBottomBar(
              currentPage: 5,
              totalPages: 20,
              progressPercentage: 25.0,
              indicator: ReaderPageIndicator.line,
            ),
          ),
        ),
      );
      expect(find.byType(LinearProgressIndicator), findsOneWidget);

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            bottomNavigationBar: ReaderBottomBar(
              currentPage: 5,
              totalPages: 20,
              progressPercentage: 25.0,
              indicator: ReaderPageIndicator.disabled,
            ),
          ),
        ),
      );
      expect(find.byType(Slider), findsNothing);
      expect(find.byType(LinearProgressIndicator), findsNothing);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            appBar: ReaderToolbar(
              title: 'Archery',
              format: 'EPUB',
              isBookmarked: true,
              onBack: () {},
              onOpenTableOfContents: () {},
              onListenTts: () {},
              onToggleBookmark: () {},
              onSearch: () {},
              onOpenSettings: () {},
              onOpenAnnotations: () {},
              onOverflowSelected: (_) {},
            ),
            bottomNavigationBar: ReaderBottomBar(
              progressPercentage: 28.3,
              indicator: ReaderPageIndicator.percentage,
              onSeek: (_) {},
              onPrevious: () {},
              onNext: () {},
            ),
          ),
        ),
      );

      expect(find.byTooltip('Exit Reader'), findsOneWidget);
      expect(find.byTooltip('Table of Contents'), findsOneWidget);
      expect(find.byTooltip('Listen with Text-to-Speech'), findsOneWidget);
      expect(find.byTooltip('Remove Bookmark'), findsOneWidget);
      expect(find.byTooltip('Search Document'), findsOneWidget);
      expect(find.byTooltip('Reader Preferences'), findsOneWidget);
      expect(find.byTooltip('Annotations & Notes'), findsOneWidget);
      expect(find.byTooltip('More options'), findsOneWidget);
      expect(find.text('28.3%'), findsOneWidget);
      expect(find.byType(Slider), findsOneWidget);
    });

    testWidgets(
        'ReaderSidebar renders clay Contents and Bookmarks tabs and cards',
        (tester) async {
      ReaderChapter? selectedChapter;
      ReaderBookmark? deletedBookmark;
      final bookmark = ReaderBookmark(
        id: 'bm-1',
        bookId: 'book-1',
        bookFileId: 'file-1',
        label: 'Mirror Ceremony',
        locationType: 'PDF_PAGE',
        locationValue: 'page=30',
        pageNumber: 30,
        createdAt: DateTime(2026, 11, 30),
      );

      final scaffoldKey = GlobalKey<ScaffoldState>();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            key: scaffoldKey,
            drawer: ReaderSidebar(
              currentPage: 11,
              chapters: const [
                ReaderChapter(title: 'Full Page Image', pageNumber: 2),
                ReaderChapter(
                  title:
                      'Chapter 1 - Excerpt from The Ashwell Academy Founding Chronicle',
                  pageNumber: 11,
                ),
              ],
              bookmarks: [bookmark],
              onSelectChapter: (c) => selectedChapter = c,
              onSelectBookmark: (_) {},
              onDeleteBookmark: (b) => deletedBookmark = b,
            ),
            body: const SizedBox.shrink(),
          ),
        ),
      );
      scaffoldKey.currentState!.openDrawer();
      await tester.pumpAndSettle();

      expect(find.text('Contents (2)'), findsOneWidget);
      expect(find.text('Bookmarks (1)'), findsOneWidget);
      expect(find.text('Full Page Image'), findsOneWidget);
      expect(find.text('p. 2'), findsOneWidget);
      expect(find.text('p. 11'), findsOneWidget);

      await tester.tap(find.text('Bookmarks (1)'));
      await tester.pumpAndSettle();
      expect(find.text('Mirror Ceremony'), findsOneWidget);
      expect(find.text('p. 30'), findsOneWidget);

      await tester.tap(find.byTooltip('Delete bookmark'));
      await tester.pumpAndSettle();
      expect(deletedBookmark?.id, 'bm-1');

      await tester.tap(find.text('Contents (2)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Full Page Image'));
      await tester.pumpAndSettle();
      expect(selectedChapter?.pageNumber, 2);
      expect(scaffoldKey.currentState!.isDrawerOpen, isFalse);
    });

    testWidgets(
        'ReaderSettingsPanel offers font presets and no color mode picker',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ReaderSettingsPanel(
              settings: const ReaderSettings(),
              detectedLanguage: 'English (Latin)',
              onFontSizeChanged: (_) {},
              onLineSpacingChanged: (_) {},
              onMarginChanged: (_) {},
              onPageLayoutChanged: (_) {},
              onFontChanged: (_) {},
              onCustomFontChanged: (_) {},
              onFontWeightChanged: (_) {},
              onTextAlignmentChanged: (_) {},
              onParagraphSpacingChanged: (_) {},
              onParagraphIndentChanged: (_) {},
              onHyphenationChanged: (_) {},
              onPageMarginsEnabledChanged: (_) {},
              onTwoPageLandscapeChanged: (_) {},
              onFlipAnimationChanged: (_) {},
              onVolumeButtonsFlipChanged: (_) {},
              onHorizontalIndicatorChanged: (_) {},
              onHorizontalTouchSchemeChanged: (_) {},
              onVerticalIndicatorChanged: (_) {},
              onVerticalTouchSchemeChanged: (_) {},
              onFullScreenChanged: (_) {},
              onKeepScreenOnChanged: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Night Contrast'), findsNothing);
      expect(find.text('Sepia Contrast'), findsNothing);
      expect(find.text('Twilight'), findsNothing);
      expect(find.text('Console'), findsNothing);
      expect(find.text('Alice'), findsOneWidget);
      expect(find.text('Comfortaa'), findsOneWidget);
      expect(find.text('Merriweather'), findsOneWidget);
      expect(find.text('Noto Serif'), findsOneWidget);
      expect(find.text('Roboto Slab'), findsOneWidget);
      expect(find.text('Detected language: English (Latin)'), findsOneWidget);
    });

    testWidgets(
        'AnnotationContextMenu opens Quote Colour picker when onSaveQuoteWithColor is set',
        (tester) async {
      HighlightColorOption? savedQuoteColor;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AnnotationContextMenu(
              selectedText: 'He nodded, jawed.',
              pageNumber: 12,
              onHighlight: (_) {},
              onAddNote: () {},
              onSaveQuoteWithColor: (c) => savedQuoteColor = c,
              onDefine: () {},
              onTranslate: () {},
            ),
          ),
        ),
      );

      expect(find.text('Dictionary'), findsOneWidget);
      expect(find.text('Translate'), findsOneWidget);

      await tester.tap(find.text('Quote'));
      await tester.pumpAndSettle();
      expect(find.text('Select Quote Colour'), findsOneWidget);

      await tester.tap(find.byTooltip('Rose'));
      await tester.pumpAndSettle();
      expect(savedQuoteColor?.name, 'Rose');
    });
  });

  group('Multi-Document & General Settings / File Scan', () {
    test('OpenDocumentsNotifier tracks and switches open books', () {
      final notifier = OpenDocumentsNotifier();
      notifier.registerOpen(
        bookId: 'b1',
        fileId: 'f1',
        bookTitle: 'Book One',
        fileFormat: 'PDF',
      );
      notifier.registerOpen(
        bookId: 'b2',
        fileId: 'f2',
        bookTitle: 'Book Two',
        fileFormat: 'EPUB',
      );
      expect(notifier.state.length, 2);
      expect(notifier.state.first.bookId, 'b2');

      notifier.updateProgress(
        bookId: 'b1',
        fileId: 'f1',
        progressPercentage: 45.0,
      );
      expect(
        notifier.state.firstWhere((d) => d.bookId == 'b1').progressPercentage,
        45.0,
      );
    });

    test(
        'DesktopBookScanner includes dot-files and dot-folders when includeHidden is true',
        () async {
      final tempDir = await Directory.systemTemp.createTemp('dot_scan_test_');
      addTearDown(() async {
        if (await tempDir.exists()) await tempDir.delete(recursive: true);
      });

      final hiddenDir =
          Directory('${tempDir.path}${Platform.pathSeparator}.secret');
      await hiddenDir.create();
      final visibleBook =
          File('${tempDir.path}${Platform.pathSeparator}visible.epub');
      final hiddenBook =
          File('${hiddenDir.path}${Platform.pathSeparator}.hidden.pdf');
      await visibleBook.writeAsBytes([1, 2, 3]);
      await hiddenBook.writeAsBytes([1, 2, 3]);

      final folder = ScanFolder(
        id: 'test-folder',
        name: 'Test',
        pathOrUri: tempDir.path,
        isDefault: false,
        folderType: FolderType.custom,
        status: FolderAccessStatus.active,
      );

      final scanner = DesktopBookScanner();
      scanner.includeHidden = false;
      final withoutHidden = await scanner.scanFolder(folder);
      expect(withoutHidden.map((f) => f.name), ['visible.epub']);

      scanner.includeHidden = true;
      final withHidden = await scanner.scanFolder(folder);
      expect(
        withHidden.map((f) => f.name).toSet(),
        {'visible.epub', '.hidden.pdf'},
      );
    });

    testWidgets('SettingsScreen renders General & File Scan controls',
        (tester) async {
      tester.view.physicalSize = const Size(400, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final sampleRepo = MockBookRepository(MockBookRepository.sample());
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            bookRepositoryProvider.overrideWithValue(sampleRepo),
          ],
          child: const MaterialApp(home: SettingsScreen()),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();

      expect(find.text('Read book when start'), findsOneWidget);
      expect(find.text('File Scan'), findsOneWidget);
      expect(find.text('Auto start'), findsOneWidget);
      expect(find.text('Hidden files'), findsOneWidget);
      expect(find.text('Start scan'), findsOneWidget);
    });
  });
}
