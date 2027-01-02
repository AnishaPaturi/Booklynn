import 'dart:convert';
import 'package:reading_sanctuary_app/features/reader/data/models/reader_position.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:reading_sanctuary_app/app/locale_provider.dart';
import 'package:reading_sanctuary_app/features/authentication/presentation/providers/auth_provider.dart';
import 'package:reading_sanctuary_app/features/authentication/presentation/screens/login_screen.dart';
import 'package:reading_sanctuary_app/features/book_discovery/models/classified_book.dart';
import 'package:reading_sanctuary_app/features/book_discovery/models/discovered_file.dart';
import 'package:reading_sanctuary_app/features/book_discovery/models/duplicate_status.dart';
import 'package:reading_sanctuary_app/features/book_discovery/services/local_device_books_service.dart';
import 'package:reading_sanctuary_app/features/reader/data/models/reader_settings.dart';
import 'package:reading_sanctuary_app/features/reader/data/services/dictionary_service.dart';
import 'package:reading_sanctuary_app/features/reader/data/services/system_font_service.dart';
import 'package:reading_sanctuary_app/features/reader/presentation/providers/reader_settings_provider.dart';
import 'package:reading_sanctuary_app/features/reader/presentation/widgets/dictionary_lookup_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('the native widget EPUB position retains its passage and spine in Dart',
      () {
    final position = ReaderPosition.fromJson({
      'locationType': 'EPUB_WIDGET_ANCHOR',
      'locationValue': 'widget:13',
      'pageNumber': 14,
      'totalPages': 123,
      'spineIndex': 4,
      'textAnchor': 'A passage of the current chapter',
      'progressPercentage': 10.0,
    });
    final restored = ReaderPosition.fromJson(position.copyWith().toJson());
    expect(restored.textAnchor, position.textAnchor);
    expect(restored.spineIndex, 4);
    expect(restored.pageNumber, 14);
  });

  test('reader preferences persist independently for each book', () async {
    SharedPreferences.setMockInitialValues({});
    final first = ReaderSettingsNotifier(bookId: 'first');
    final second = ReaderSettingsNotifier(bookId: 'second');
    first.updateLineSpacing(2);
    second.updateFontSize(25);
    await Future<void>.delayed(Duration.zero);
    first.dispose();
    second.dispose();
    final reopenedFirst = ReaderSettingsNotifier(bookId: 'first');
    final reopenedSecond = ReaderSettingsNotifier(bookId: 'second');
    addTearDown(reopenedFirst.dispose);
    addTearDown(reopenedSecond.dispose);
    await Future<void>.delayed(Duration.zero);
    expect(reopenedFirst.state.themeMode, ReaderThemeMode.nightContrast);
    expect(reopenedFirst.state.lineSpacing, 2);
    expect(reopenedFirst.state.fontSize, 18);
    expect(reopenedSecond.state.themeMode, ReaderThemeMode.nightContrast);
    expect(reopenedSecond.state.fontSize, 25);
  });

  test('previous reader color preferences are replaced by black and white',
      () async {
    SharedPreferences.setMockInitialValues({
      'sanctuary_reader_settings_v1':
          jsonEncode({'themeMode': 'sepia', 'fontSize': 24}),
    });
    final notifier = ReaderSettingsNotifier();
    addTearDown(notifier.dispose);
    await Future<void>.delayed(Duration.zero);
    expect(notifier.state.themeMode.backgroundColor, Colors.black);
    expect(notifier.state.themeMode.textColor, Colors.white);
    expect(notifier.state.fontSize, 24);
    notifier.applyReadingPreset(largeContrast: false);
    expect(notifier.state.themeMode, ReaderThemeMode.nightContrast);
  });

  test('EPUB day and night choices persist independently of legacy colors',
      () async {
    SharedPreferences.setMockInitialValues({});
    final first = ReaderSettingsNotifier(bookId: 'epub');
    addTearDown(first.dispose);
    await Future<void>.delayed(Duration.zero);
    expect(first.state.themeMode, ReaderThemeMode.nightContrast);
    first.toggleEpubDayNight();
    expect(first.state.themeMode, ReaderThemeMode.light);
    await Future<void>.delayed(Duration.zero);
    final reopened = ReaderSettingsNotifier(bookId: 'epub');
    addTearDown(reopened.dispose);
    await Future<void>.delayed(Duration.zero);
    expect(reopened.state.themeMode, ReaderThemeMode.light);
    reopened.toggleEpubDayNight();
    expect(reopened.state.themeMode, ReaderThemeMode.nightContrast);
  });

  test('full-screen changes do not establish a day/night override', () async {
    final first = ReaderSettingsNotifier(bookId: 'epub-layout');
    addTearDown(first.dispose);
    await Future<void>.delayed(Duration.zero);
    first.updateFullScreenMode(true);
    await Future<void>.delayed(Duration.zero);
    final reopened = ReaderSettingsNotifier(bookId: 'epub-layout');
    addTearDown(reopened.dispose);
    await Future<void>.delayed(Duration.zero);
    expect(reopened.state.fullScreenMode, isTrue);
    expect(reopened.state.hasThemeOverride, isFalse);
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('LocalDeviceBooksService (no unnecessary file duplication)', () {
    test('links books in place and deduplicates by path and checksum',
        () async {
      final service = LocalDeviceBooksService();
      final item1 = ClassifiedBook(
        file: DiscoveredFile(
          id: 'file_1',
          name: 'Dune_Messiah.epub',
          pathOrUri: '/storage/1234-ABCD/Books/Dune_Messiah.epub',
          extension: 'epub',
          sizeBytes: 102400,
          lastModified: DateTime(2025, 3, 1),
          parentFolderIdentifier: '/storage/1234-ABCD/Books',
        ),
        checksum: 'abc123def456',
        classification: DuplicateClassification.newBook,
      );

      final linked = await service.linkDiscoveredBook(item1);
      expect(linked.id, 'local_file_1');
      expect(linked.title, 'Dune Messiah');
      expect(
        linked.files.first.storageKey,
        '/storage/1234-ABCD/Books/Dune_Messiah.epub',
      );
      expect(linked.files.first.fileSize, 102400);

      // Linking another path with identical checksum reuses the same book record.
      final duplicateByChecksum = ClassifiedBook(
        file: DiscoveredFile(
          id: 'file_2',
          name: 'Dune_Messiah_copy.epub',
          pathOrUri: '/storage/emulated/0/Download/Dune_Messiah_copy.epub',
          extension: 'epub',
          sizeBytes: 102400,
          lastModified: DateTime(2025, 3, 2),
          parentFolderIdentifier: '/storage/emulated/0/Download',
        ),
        checksum: 'abc123def456',
        classification: DuplicateClassification.newBook,
      );

      final reused = await service.linkDiscoveredBook(duplicateByChecksum);
      expect(reused.id, linked.id);

      final all = await service.getLocalBooks();
      expect(all.length, 1);

      await service.deleteLocalBook(linked.id);
      expect(await service.getLocalBooks(), isEmpty);
    });
  });

  group('ReaderSettings & Writing Systems', () {
    test('serializes writingSystem and customFontFamily round-trip', () {
      const settings = ReaderSettings(
        writingSystem: ReaderWritingSystem.rtl,
        customFontFamily: 'Noto Naskh Arabic',
        fontSize: 20,
      );

      expect(
          settings.effectiveCssFontFamily, "'Noto Naskh Arabic', sans-serif");
      final decoded = ReaderSettings.fromJson(settings.toJson());
      expect(decoded.writingSystem, ReaderWritingSystem.rtl);
      expect(decoded.customFontFamily, 'Noto Naskh Arabic');
      expect(decoded.fontSize, 20);
    });

    test('ReaderSettingsNotifier persists system font and writing system',
        () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      container
          .read(readerSettingsProvider.notifier)
          .updateWritingSystem(ReaderWritingSystem.verticalRl);
      container
          .read(readerSettingsProvider.notifier)
          .updateCustomFontFamily('Noto Serif JP');

      final updated = container.read(readerSettingsProvider);
      expect(updated.writingSystem, ReaderWritingSystem.verticalRl);
      expect(updated.customFontFamily, 'Noto Serif JP');
    });
  });

  group('DictionaryService & DictionaryLookupSheet', () {
    test('normalizes punctuation including non-Latin scripts', () {
      final service = DictionaryService();
      expect(service.normalizeWord('  "serendipity," '), 'serendipity');
      expect(service.normalizeWord('«مرحبا»!'), 'مرحبا');
      expect(service.normalizeWord('   '), '');
    });

    test('fetches definition from API payload and saves vocabulary', () async {
      final client = MockClient((request) async {
        expect(request.url.pathSegments.last, 'epiphany');
        return http.Response(
          jsonEncode([
            {
              'word': 'epiphany',
              'phonetic': '/ɪˈpɪfəni/',
              'meanings': [
                {
                  'partOfSpeech': 'noun',
                  'definitions': [
                    {
                      'definition': 'A moment of sudden revelation or insight.',
                      'example': 'She had an epiphany while reading.',
                    },
                  ],
                },
              ],
            },
          ]),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });

      final service = DictionaryService(httpClient: client);
      final result = await service.fetchDefinition('"Epiphany,"');
      expect(result, isNotNull);
      expect(result!.word, 'epiphany');
      expect(result.partOfSpeech, 'noun');
      expect(
        result.definitions.first,
        'A moment of sudden revelation or insight.',
      );

      await service.saveWord(
        word: result.word,
        definition: result.definitions.first,
        bookTitle: 'Ulysses',
      );

      final saved = await service.getSavedVocabulary();
      expect(saved.length, 1);
      expect(saved.first.word, 'epiphany');
      expect(saved.first.bookTitle, 'Ulysses');

      await service.removeWord('epiphany');
      expect(await service.getSavedVocabulary(), isEmpty);
    });

    testWidgets('DictionaryLookupSheet displays definition and saves word', (
      tester,
    ) async {
      final client = MockClient((_) async {
        return http.Response(
          jsonEncode([
            {
              'word': 'liminal',
              'meanings': [
                {
                  'partOfSpeech': 'adjective',
                  'definitions': [
                    {'definition': 'Relating to a transitional stage.'},
                  ],
                },
              ],
            },
          ]),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });
      final service = DictionaryService(httpClient: client);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DictionaryLookupSheet(
              selectedText: 'liminal',
              bookTitle: 'House of Leaves',
              dictionaryService: service,
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('liminal'), findsWidgets);
      expect(find.text('1. Relating to a transitional stage.'), findsOneWidget);

      await tester.tap(find.text('Save Word'));
      await tester.pumpAndSettle();

      expect(find.text('Saved Word'), findsOneWidget);
      final saved = await service.getSavedVocabulary();
      expect(saved.any((e) => e.word == 'liminal'), isTrue);
    });
  });

  group('LocaleController & Guest Mode & SystemFontService', () {
    test('LocaleController updates and clears persisted locale', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      expect(LocaleController.labelFor(null), 'System Default');
      expect(LocaleController.labelFor(const Locale('hi')), 'हिन्दी (Hindi)');

      await container
          .read(localeProvider.notifier)
          .setLocale(const Locale('ja'));
      expect(container.read(localeProvider)?.languageCode, 'ja');

      await container.read(localeProvider.notifier).setLocale(null);
      expect(container.read(localeProvider), isNull);
    });

    testWidgets('LoginScreen requires an account', (
      tester,
    ) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: LoginScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Continue without an account'), findsNothing);
    });

    test('a legacy guest session no longer restores access', () async {
      SharedPreferences.setMockInitialValues({'sanctuary_guest_mode': true});
      final container = ProviderContainer();
      addTearDown(container.dispose);

      expect(
          await container.read(authNotifierProvider.notifier).restoreSession(),
          isFalse);
      expect(container.read(authNotifierProvider).isAuthenticated, isFalse);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.containsKey('sanctuary_guest_mode'), isFalse);
    });

    test('SystemFontService returns available font families', () async {
      final fonts = await SystemFontService().getAvailableSystemFonts();
      expect(fonts, isNotEmpty);
    });
  });
}
