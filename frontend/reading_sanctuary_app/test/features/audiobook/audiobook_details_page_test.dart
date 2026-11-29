import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reading_sanctuary_app/features/audiobook/data/datasources/audiobook_local_datasource.dart';
import 'package:reading_sanctuary_app/features/audiobook/data/datasources/audiobook_storage.dart';
import 'package:reading_sanctuary_app/features/audiobook/data/models/audio_chapter.dart';
import 'package:reading_sanctuary_app/features/audiobook/data/models/audio_track.dart';
import 'package:reading_sanctuary_app/features/audiobook/data/models/audiobook.dart';
import 'package:reading_sanctuary_app/features/audiobook/data/models/playback_progress.dart';
import 'package:reading_sanctuary_app/features/audiobook/presentation/pages/audiobook_details_page.dart';
import 'package:reading_sanctuary_app/features/audiobook/presentation/providers/audiobook_providers.dart';

class _InMemoryStorageBackend implements AudiobookStorageBackend {
  final Map<String, String> _store = {};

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
  group('AudiobookDetailsPage Clay UI Tests', () {
    testWidgets(
      'renders 3D clay details layout, expandable pills, progress card, and tracks',
      (tester) async {
        tester.view.physicalSize = const Size(400, 850);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final ds = AudiobookLocalDatasource(
          storageBackend: _InMemoryStorageBackend(),
        );
        await ds.init();

        const bookId = 'hunter-1';
        final book = Audiobook(
          id: bookId,
          title: 'The Hunter: Boston Belles, Book 1',
          author: 'L.J. Shen',
          description: 'A gripping contemporary romance.',
          metadata: const {'Publisher': 'Sanctuary Audio'},
          totalDurationMs: 41389000, // 11:29:49
          totalTracks: 1,
          status: AudiobookStatus.current,
          dateAdded: DateTime(2026, 1, 1),
        );
        await ds.saveAudiobook(
          book,
          const [
            AudioTrack(
              id: 'track-1',
              audiobookId: bookId,
              fileName: 'The Hunter vlbs66',
              trackOrder: 1,
              durationMs: 41389000,
              format: 'm4b',
            ),
          ],
          chapters: const [
            AudioChapter(
              id: 'embedded:1',
              audiobookId: bookId,
              trackId: 'track-1',
              title: 'Prologue',
              start: Duration.zero,
              end: Duration(minutes: 10),
            ),
          ],
        );
        await ds.saveProgressRecord(
          PlaybackProgress(
            audiobookId: bookId,
            trackIndex: 0,
            positionMs: 17000, // 00:17
            totalDurationMs: 41389000,
            playbackSpeed: 1.0,
            lastListenedAt: DateTime(2026, 1, 2),
            completed: false,
          ),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              audiobookLocalDatasourceProvider.overrideWithValue(ds),
            ],
            child: const MaterialApp(
              home: AudiobookDetailsPage(audiobookId: bookId),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byIcon(Icons.arrow_back_rounded), findsOneWidget);
        expect(find.byIcon(Icons.image_outlined), findsOneWidget);
        expect(find.byIcon(Icons.delete_outline_rounded), findsOneWidget);

        expect(find.text('The Hunter: Boston Belles, Book 1'), findsWidgets);
        expect(find.text('L.J. Shen'), findsWidgets);
        expect(find.text('About this book'), findsOneWidget);
        expect(find.text('Audio metadata'), findsOneWidget);
        expect(find.text('0% completed'), findsOneWidget);
        expect(find.text('00:17 / 11:29:49'), findsOneWidget);
        expect(find.text('Resume Playback'), findsOneWidget);
        expect(find.text('Chapters (1)'), findsOneWidget);
        expect(find.text('Tracks (1)'), findsOneWidget);
        expect(find.text('The Hunter vlbs66'), findsOneWidget);

        // Expand "About this book" peach pill
        await tester.tap(find.text('About this book'));
        await tester.pumpAndSettle();
        expect(find.text('A gripping contemporary romance.'), findsOneWidget);

        // Expand "Audio metadata" peach pill
        await tester.tap(find.text('Audio metadata'));
        await tester.pumpAndSettle();
        expect(find.text('Sanctuary Audio'), findsOneWidget);
      },
    );
  });
}
