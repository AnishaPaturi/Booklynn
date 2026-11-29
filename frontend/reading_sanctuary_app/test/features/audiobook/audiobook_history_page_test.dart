import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:reading_sanctuary_app/core/widgets/clay_components.dart';
import 'package:reading_sanctuary_app/features/audiobook/data/datasources/audiobook_local_datasource.dart';
import 'package:reading_sanctuary_app/features/audiobook/data/datasources/audiobook_storage.dart';
import 'package:reading_sanctuary_app/features/audiobook/data/models/audio_track.dart';
import 'package:reading_sanctuary_app/features/audiobook/data/models/audiobook.dart';
import 'package:reading_sanctuary_app/features/audiobook/data/models/listening_event.dart';
import 'package:reading_sanctuary_app/features/audiobook/presentation/pages/audiobook_history_page.dart';
import 'package:reading_sanctuary_app/features/audiobook/presentation/providers/audiobook_providers.dart';
import 'package:reading_sanctuary_app/features/audiobook/services/audiobook_history_service.dart';
import 'package:reading_sanctuary_app/features/home/presentation/widgets/reader_sidebar.dart';

class _InMemoryStorageBackend implements AudiobookStorageBackend {
  final Map<String, String> _store = <String, String>{};

  @override
  Future<void> init() async {}

  @override
  Future<String?> readStore(String key) async => _store[key];

  @override
  Future<void> writeStore(String key, String value) async {
    _store[key] = value;
  }
}

void main() {
  Future<AudiobookLocalDatasource> createDatasource({
    List<Audiobook> books = const [],
    List<ListeningSession> sessions = const [],
  }) async {
    final ds = AudiobookLocalDatasource(
      storageBackend: _InMemoryStorageBackend(),
    );
    await ds.init();

    for (final book in books) {
      await ds.saveAudiobook(
        book,
        [
          AudioTrack(
            id: 'track-${book.id}',
            audiobookId: book.id,
            filePath: 'https://example.com/${book.id}.mp3',
            fileName: '${book.id}.mp3',
            trackOrder: 1,
            durationMs: book.totalDurationMs,
            format: 'MP3',
          ),
        ],
      );
    }

    for (final session in sessions) {
      await ds.recordSession(session);
    }
    return ds;
  }

  Widget wrapPage({
    required AudiobookLocalDatasource localDb,
    Size size = const Size(412, 892),
  }) {
    final historyService = AudiobookHistoryService(localDatasource: localDb);
    return ProviderScope(
      overrides: [
        audiobookLocalDatasourceProvider.overrideWithValue(localDb),
        audiobookHistoryServiceProvider.overrideWithValue(historyService),
      ],
      child: MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(size: size),
          child: const AudiobookHistoryPage(),
        ),
      ),
    );
  }

  group('AudiobookHistoryPage', () {
    testWidgets('renders empty state and clay bottom nav on narrow screen',
        (tester) async {
      tester.view.physicalSize = const Size(412, 892);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final ds = await createDatasource();

      await tester.pumpWidget(wrapPage(localDb: ds));
      await tester.pumpAndSettle();

      expect(find.text('Listening History'), findsOneWidget);
      expect(find.text('No listening sessions recorded yet'), findsOneWidget);
      expect(find.byIcon(Icons.arrow_back_rounded), findsOneWidget);
      expect(find.byType(ClayBottomNav), findsOneWidget);
      expect(find.byType(ReaderSidebar), findsNothing);
    });

    testWidgets('renders summary card and recent session cards',
        (tester) async {
      tester.view.physicalSize = const Size(412, 892);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final book = Audiobook(
        id: 'book-hunter',
        title: 'The Hunter: Boston Belles, Book 1',
        author: 'L.J. Shen',
        totalDurationMs: 36000000,
        totalTracks: 1,
        status: AudiobookStatus.current,
        dateAdded: DateTime(2026, 11, 27),
      );
      final session = ListeningSession(
        id: 'session-1',
        audiobookId: 'book-hunter',
        startedAt: DateTime(2026, 11, 27, 18, 40),
        actualListeningMs: 0,
      );

      final ds = await createDatasource(books: [book], sessions: [session]);

      await tester.pumpWidget(wrapPage(localDb: ds));
      await tester.pumpAndSettle();

      expect(find.text('Listening History'), findsOneWidget);
      expect(find.text('0.0 Hours'), findsOneWidget);
      expect(
        find.text('Total active listening time across 1 session'),
        findsOneWidget,
      );
      expect(find.text('Recent Sessions'), findsOneWidget);
      expect(find.text('The Hunter: Boston Belles, Book 1'), findsWidgets);
      final expectedTime = DateFormat.yMMMd().add_jm().format(session.startedAt);
      expect(find.text('$expectedTime · Listened for 0m'), findsOneWidget);
      expect(find.byIcon(Icons.chevron_right_rounded), findsOneWidget);
    });

    testWidgets('pluralizes sessions and uses sidebar on wide screen',
        (tester) async {
      tester.view.physicalSize = const Size(1100, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final book = Audiobook(
        id: 'book-1',
        title: 'Test Audiobook',
        author: 'Author',
        totalDurationMs: 7200000,
        totalTracks: 1,
        status: AudiobookStatus.current,
        dateAdded: DateTime(2026, 11, 27),
      );
      final sessions = [
        ListeningSession(
          id: 's1',
          audiobookId: 'book-1',
          startedAt: DateTime(2026, 11, 27, 10, 0),
          actualListeningMs: 3600000,
        ),
        ListeningSession(
          id: 's2',
          audiobookId: 'book-1',
          startedAt: DateTime(2026, 11, 27, 14, 0),
          actualListeningMs: 1800000,
        ),
      ];

      final ds = await createDatasource(books: [book], sessions: sessions);

      await tester.pumpWidget(wrapPage(localDb: ds, size: const Size(1100, 800)));
      await tester.pumpAndSettle();

      expect(find.text('1.5 Hours'), findsOneWidget);
      expect(
        find.text('Total active listening time across 2 sessions'),
        findsOneWidget,
      );
      expect(find.byType(ReaderSidebar), findsOneWidget);
      expect(find.byType(ClayBottomNav), findsNothing);
    });
  });
}
