@TestOn('browser')
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:reading_sanctuary_app/features/authentication/data/models/auth_user.dart';
import 'package:reading_sanctuary_app/features/authentication/data/services/session_storage.dart';
import 'package:reading_sanctuary_app/features/audiobook/data/datasources/audiobook_local_datasource.dart';
import 'package:reading_sanctuary_app/features/audiobook/data/models/audio_settings.dart';
import 'package:reading_sanctuary_app/features/audiobook/data/models/audio_track.dart';
import 'package:reading_sanctuary_app/features/audiobook/data/models/audiobook.dart';
import 'package:reading_sanctuary_app/features/audiobook/data/models/audiobook_bookmark.dart';
import 'package:reading_sanctuary_app/features/audiobook/data/models/listening_event.dart';
import 'package:reading_sanctuary_app/features/audiobook/data/models/playback_progress.dart';

void main() {
  group('Flutter Web IndexedDB AudiobookLocalDatasource', () {
    test('a second account cannot read the first account audiobook', () async {
      final session = getAuthSessionStorage();
      addTearDown(session.clearSession);
      const first = AuthUser(id: 'web-test-owner-a', email: 'a@example.com');
      const second = AuthUser(id: 'web-test-owner-b', email: 'b@example.com');

      await session.saveSession(token: 'token-a', user: first);
      final firstLibrary = AudiobookLocalDatasource();
      await firstLibrary.init();
      const id = 'account-isolation-book';
      await firstLibrary.saveAudiobook(
        Audiobook(
          id: id,
          title: 'Private audiobook',
          author: 'Author',
          totalDurationMs: 1000,
          totalTracks: 1,
          status: AudiobookStatus.notStarted,
          dateAdded: DateTime.utc(2026, 12, 10),
        ),
        const [],
      );
      addTearDown(() => firstLibrary.deleteAudiobook(id));

      await session.clearSession();
      await session.saveSession(token: 'token-b', user: second);
      final secondLibrary = AudiobookLocalDatasource();
      await secondLibrary.init();
      expect(secondLibrary.getAudiobook(id), isNull);

      await session.saveSession(token: 'token-a', user: first);
      final reopened = AudiobookLocalDatasource();
      await reopened.init();
      expect(reopened.getAudiobook(id)?.title, 'Private audiobook');
    });

    test('persists audiobooks, tracks, progress, bookmarks, sessions, and settings in IndexedDB', () async {
      final ds1 = AudiobookLocalDatasource();
      await ds1.init();
      expect(ds1.isInitialized, isTrue);

      final book = Audiobook(
        id: 'web-idb-book-1',
        title: 'Web IndexedDB Book',
        author: 'Browser Author',
        totalDurationMs: 120000,
        totalTracks: 1,
        status: AudiobookStatus.current,
        dateAdded: DateTime(2026, 6, 1),
      );
      const track = AudioTrack(
        id: 'web-idb-track-1',
        audiobookId: 'web-idb-book-1',
        filePath: 'https://example.com/audio.mp3',
        fileName: 'audio.mp3',
        trackOrder: 1,
        durationMs: 120000,
        format: 'MP3',
      );
      await ds1.saveAudiobook(book, [track]);
      await ds1.saveProgressRecord(
        PlaybackProgress(
          audiobookId: 'web-idb-book-1',
          currentTrackId: 'web-idb-track-1',
          trackIndex: 0,
          positionMs: 15000,
          totalDurationMs: 120000,
          playbackSpeed: 1.25,
          lastListenedAt: DateTime(2026, 6, 2),
          completed: false,
        ),
      );
      await ds1.saveBookmark(
        AudiobookBookmark(
          id: 'web-bm-1',
          audiobookId: 'web-idb-book-1',
          trackIndex: 0,
          positionMs: 15000,
          title: 'Key Quote',
          createdAt: DateTime(2026, 6, 2),
        ),
      );
      await ds1.recordSession(
        ListeningSession(
          id: 'web-sess-1',
          audiobookId: 'web-idb-book-1',
          startedAt: DateTime(2026, 6, 2),
          actualListeningMs: 15000,
        ),
      );
      await ds1.saveSettings(const AudioSettings(playbackSpeed: 1.25));

      // Fresh instance simulating a browser reload
      final ds2 = AudiobookLocalDatasource();
      await ds2.init();

      expect(ds2.getAudiobook('web-idb-book-1')?.title, 'Web IndexedDB Book');
      expect(ds2.getTracksForBook('web-idb-book-1').length, 1);
      expect(ds2.getProgress('web-idb-book-1')?.positionMs, 15000);
      expect(ds2.getBookmarks('web-idb-book-1').length, 1);
      expect(ds2.getAllSessions().any((s) => s.id == 'web-sess-1'), isTrue);
      expect(ds2.getSettings().playbackSpeed, 1.25);

      // Clean up test record from browser IndexedDB
      await ds2.deleteAudiobook('web-idb-book-1');
    });
  });
}
