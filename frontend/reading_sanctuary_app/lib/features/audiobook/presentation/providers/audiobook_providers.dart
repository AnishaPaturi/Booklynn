import 'package:flutter/services.dart' show MethodChannel;
import 'dart:io';
import 'package:crypto/crypto.dart';
import '../../services/audio_journal_sync.dart';
import 'dart:async';
import '../../services/audio_outbox.dart';
import '../../services/local_audio_progress_sync.dart';
import 'package:flutter/foundation.dart';
import '../../../../core/network/network_providers.dart';
import '../../../../core/account_preferences.dart';
import '../../services/audiobook_metadata_sync_service.dart';
import 'audiobook_library_provider.dart';
import '../../../../shared/services/providers.dart';
import '../../../reader/application/canonical_sync_service.dart';
import '../../../reader/application/chapter_identity.dart';
import 'package:reading_sanctuary_app/features/authentication/presentation/providers/auth_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../data/datasources/audiobook_local_datasource.dart';
import '../../data/models/audiobook_bookmark.dart';
import '../../data/models/audio_track.dart';
import '../../data/models/playback_progress.dart';
import '../../data/models/listening_event.dart';
import '../../services/audiobook_metadata_service.dart';
import '../../services/audiobook_artwork_service.dart';
import '../../services/audiobook_scanner_service.dart';
import '../../services/audiobook_import_service.dart';
import '../../services/audiobook_chapter_service.dart';
import '../../services/audiobook_sleep_timer_service.dart';
import '../../services/audiobook_history_service.dart';
import '../../services/audiobook_playback_service.dart';
import '../../services/audiobook_bookmark_service.dart';
import '../../services/audiobook_duplicate_detection_service.dart';

final audiobookLocalDatasourceProvider =
    Provider<AudiobookLocalDatasource>((ref) {
  ref.watch(authNotifierProvider.select((state) => state.user?.id));
  final ds = AudiobookLocalDatasource();
  return ds;
});

final audiobookDuplicateDetectionServiceProvider =
    Provider<AudiobookDuplicateDetectionService>((ref) {
  return AudiobookDuplicateDetectionService(
    dataSource: ref.watch(audiobookLocalDatasourceProvider),
  );
});

final audiobookMetadataServiceProvider =
    Provider<AudiobookMetadataService>((ref) {
  return AudiobookMetadataService();
});

final audiobookArtworkServiceProvider =
    Provider<AudiobookArtworkService>((ref) {
  return AudiobookArtworkService();
});

final audiobookScannerServiceProvider =
    Provider<AudiobookScannerService>((ref) {
  return AudiobookScannerService(
    metadataService: ref.watch(audiobookMetadataServiceProvider),
    artworkService: ref.watch(audiobookArtworkServiceProvider),
  );
});

final audioOutboxProvider = FutureProvider<AudioOutbox?>((ref) async {
  if (kIsWeb || !AccountPreferences.isScoped) return null;
  final id = ref.watch(authNotifierProvider.select((state) => state.user?.id));
  if (id == null) return null;
  final db = ref.watch(audiobookLocalDatasourceProvider);
  final client = ref.watch(apiClientProvider);
  var disposed = false;
  AudioOutbox? queue;
  ref.onDispose(() {
    disposed = true;
    queue?.close();
  });
  final owner = await AccountPreferences.getInstance();
  if (disposed || owner.accountId != id) return null;
  await db.init();
  if (disposed) return null;
  bool active() => !disposed && client.tokenProvider()?.isNotEmpty == true;
  final outbox = AudioOutbox(owner, (bookId, kind) async {
    final token = client.tokenProvider();
    if ((await AccountPreferences.getInstance()).accountId != id ||
        !active() ||
        token != client.tokenProvider()) throw StateError('Session changed');
    final book = db.getAudiobook(bookId);
    if (book == null || book.deletedAt != null) return;
    var tracks = db.getTracksForBook(bookId);
    for (final track in tracks) {
      if (track.sha256Fingerprint != null) continue;
      if (track.filePath.startsWith('content://') ||
          track.filePath.startsWith('ios-folder://')) {
        const channel = MethodChannel('reading_sanctuary/saf');
        final hash = await channel.invokeMethod<String>(
            'computeDocumentSha256', {'uri': track.filePath});
        if (hash == null ||
            hash == sha256.convert(const <int>[]).toString() ||
            !active() ||
            client.tokenProvider() != token ||
            !await db.attachFingerprint(bookId, track, hash.toLowerCase())) {
          throw StateError('Relink this audio file first');
        }
        continue;
      }
      final source = File(track.filePath);
      final before = await source.stat();
      final hash = await sha256.bind(source.openRead()).first;
      final after = await source.stat();
      if (!active() ||
          before.size != after.size ||
          before.modified != after.modified ||
          !await db.attachFingerprint(bookId, track, hash.toString()))
        throw StateError('Audio source changed');
    }
    if (!active() ||
        client.tokenProvider() != token ||
        (await AccountPreferences.getInstance()).accountId != id ||
        !active() ||
        client.tokenProvider() != token) {
      throw StateError('Session changed during fingerprinting');
    }
    tracks = db.getTracksForBook(bookId);
    final key = 'standalone_audio_cloud_id.' + bookId;
    if (kind == 'metadata' || owner.getString(key) == null) {
      final remote =
          await AudiobookMetadataSyncService(client.boundToCurrentSession())
              .register(book, tracks, existingBookId: owner.getString(key));
      if (!active() ||
          client.tokenProvider() != token ||
          !await owner.setString(key, remote)) {
        throw StateError('Registration interrupted');
      }
      if (kind == 'metadata') return;
    }
    if (kind == 'records') {
      final journal = AudioJournalSync(
          owner, db, () => active() && client.tokenProvider() == token);
      await journal.exchange(
          client.boundToCurrentSession(), bookId, owner.getString(key)!);
      if (!disposed) {
        ref.invalidate(audiobookBookmarksListProvider(bookId));
        ref.invalidate(audiobookAllBookmarksProvider);
        ref.invalidate(audiobookHistoryListProvider);
      }
    }
    if (kind == 'progress') {
      final local = db.getProgress(bookId);
      if (local == null) return;
      var accepted = false;
      final newer = await LocalAudioProgressSync(client).synchronize(
          owner, local, tracks,
          upload: true, acknowledged: () => accepted = true);
      if (!accepted || !active() || token != client.tokenProvider())
        throw StateError('Pending progress');
      if (newer != null && identical(db.getProgress(bookId), local)) {
        await db.saveProgressRecord(newer);
      }
    }
  }, active);
  queue = outbox;
  final journal = AudioJournalSync(owner, db, active);
  db.journalChanged = (book, entry, deleted) async {
    if (disposed) return;
    await journal.changed(book, entry, deleted);
    await outbox.mark(book, 'records');
  };
  ref.onDispose(() => db.journalChanged = null);
  for (final book in db.getAllAudiobooks()) {
    if (disposed) return null;
    if (book.deletedAt != null) continue;
    final tracks = db.getTracksForBook(book.id);
    if (tracks.isEmpty) continue;
    await outbox.mark(book.id, 'records');
    if (owner.getString('standalone_audio_cloud_id.' + book.id) != null)
      continue;
    await outbox.mark(book.id, 'metadata');
    final saved = db.getProgress(book.id);
    if (saved != null &&
        (saved.positionMs > 0 || saved.trackIndex > 0 || saved.completed))
      await outbox.mark(book.id, 'progress');
  }
  unawaited(outbox.flush());
  return outbox;
});

final audiobookImportServiceProvider = Provider<AudiobookImportService>((ref) {
  return AudiobookImportService(
    scannerService: ref.watch(audiobookScannerServiceProvider),
    onLocalImport: (book, tracks, owner) async {
      if (kIsWeb ||
          (defaultTargetPlatform != TargetPlatform.iOS &&
              defaultTargetPlatform != TargetPlatform.android)) return;
      if (owner.accountId == null ||
          (await AccountPreferences.getInstance()).accountId != owner.accountId)
        return;
      final queue = await ref.read(audioOutboxProvider.future);
      if (queue?.owner.accountId == owner.accountId) {
        await queue?.mark(book.id, 'metadata');
        await queue?.mark(book.id, 'records');
      }
    },
    localDatasource: ref.watch(audiobookLocalDatasourceProvider),
  );
});

final audiobookChapterServiceProvider =
    Provider<AudiobookChapterService>((ref) {
  return AudiobookChapterService(
    localDatasource: ref.watch(audiobookLocalDatasourceProvider),
  );
});

final audiobookSleepTimerServiceProvider =
    Provider<AudiobookSleepTimerService>((ref) {
  final service = AudiobookSleepTimerService();
  ref.onDispose(service.dispose);
  return service;
});

final audiobookHistoryServiceProvider =
    Provider<AudiobookHistoryService>((ref) {
  return AudiobookHistoryService(
    localDatasource: ref.watch(audiobookLocalDatasourceProvider),
  );
});

final audiobookBookmarkServiceProvider =
    Provider<AudiobookBookmarkService>((ref) {
  return AudiobookBookmarkService(
    localDatasource: ref.watch(audiobookLocalDatasourceProvider),
  );
});

final audiobookPlaybackServiceProvider =
    Provider<AudiobookPlaybackService>((ref) {
  final accountId =
      ref.watch(authNotifierProvider.select((state) => state.user?.id));
  final client = ref.watch(apiClientProvider);
  var disposed = false;
  ref.onDispose(() => disposed = true);
  final db = ref.watch(audiobookLocalDatasourceProvider);
  final chapterService = ref.watch(audiobookChapterServiceProvider);
  Future<void> publishCanonical(PlaybackProgress progress, List<AudioTrack> tracks,
      {bool intentionalBackward = false}) async {
        final owner = await AccountPreferences.getInstance();
        if (disposed || owner.accountId != accountId) return;
        final audio = db.getAudiobook(progress.audiobookId);
        final library = ref.read(booksProvider).valueOrNull;
        final book = audio == null || library == null
            ? null : resolveAudiobookLibraryBook(library, audio);
        if (book != null && tracks.isNotEmpty &&
            tracks.every((track) => track.durationMs > 0) &&
            progress.trackIndex >= 0 && progress.trackIndex < tracks.length) {
          final total = tracks.fold<int>(0, (sum, track) => sum + track.durationMs);
          final track = tracks[progress.trackIndex];
          final elapsed = tracks.take(progress.trackIndex)
              .fold<int>(0, (sum, track) => sum + track.durationMs) +
              progress.positionMs.clamp(0, track.durationMs).toInt();
          final chapters = await chapterService.getChaptersForBook(progress.audiobookId, tracks);
          final chapter = chapterService.findCurrentChapter(
            chapters: chapters, currentTrackId: track.id,
            position: Duration(milliseconds: progress.positionMs));
          if (!disposed && (await AccountPreferences.getInstance()).accountId == accountId) {
            try {
              await CanonicalSyncService(apiClient: client.boundToCurrentSession())
                  .updatePosition(CanonicalReadingPosition(
                    bookId: book.id,
                    chapterIndex: chapter == null ? 0 : chapters.indexOf(chapter),
                    chapterId: chapter == null ? null : ChapterIdentity.key(chapter.title),
                    chapterFraction: chapter == null || chapter.trackId != track.id ||
                            ChapterIdentity.uniqueMatch(chapter.title,
                                chapters.map((item) => item.title)) == null ||
                            chapters.any((other) => other != chapter &&
                                other.trackId == chapter.trackId &&
                                other.start < chapter.end && other.end > chapter.start) ||
                            chapter.end.inMilliseconds > track.durationMs
                        ? null
                        : ChapterIdentity.fraction(progress.positionMs,
                            chapter.start.inMilliseconds, chapter.end.inMilliseconds),
                    textAnchor: chapter?.title,
                    audioTimestampMs: elapsed,
                    overallPercentage: progress.completed ? 100.0 : elapsed * 100.0 / total,
                    lastActiveMode: SyncReadingMode.audiobook,
                    alignmentConfidence: 0.0,
                    compatibilityStatus: 'UNALIGNED',
                  ), intentionalBackward: intentionalBackward,
                     immediateCloudSync: intentionalBackward);
            } catch (_) {
              // Keep standalone progress synchronization available.
            }
          }
        }
  }
  final service = AudiobookPlaybackService(
    localDatasource: ref.watch(audiobookLocalDatasourceProvider),
    chapterService: ref.watch(audiobookChapterServiceProvider),
    sleepTimerService: ref.watch(audiobookSleepTimerServiceProvider),
    historyService: ref.watch(audiobookHistoryServiceProvider),
    onProgressSaved: () =>
        ref.read(audiobookLibraryProvider.notifier).refresh(),
    onBackwardSeek: (progress, tracks) =>
        publishCanonical(progress, tracks, intentionalBackward: true),
    syncProgress: (progress, tracks, upload) async {
      if (kIsWeb ||
          (defaultTargetPlatform != TargetPlatform.iOS &&
              defaultTargetPlatform != TargetPlatform.android)) return null;
      if (disposed || accountId == null) return null;
      if (upload) {
        await publishCanonical(progress, tracks);
        if (disposed) return null;
        final queue = await ref.read(audioOutboxProvider.future);
        if (!disposed && queue?.owner.accountId == accountId)
          await queue?.mark(progress.audiobookId, 'progress');
        return null;
      }
      final token = client.tokenProvider();
      final owner = await AccountPreferences.getInstance();
      if (disposed ||
          owner.accountId != accountId ||
          token == null ||
          client.tokenProvider() != token) return null;
      final result = await LocalAudioProgressSync(client).synchronize(
        owner,
        progress,
        tracks,
        upload: upload,
      );
      if (disposed || client.tokenProvider() != token) return null;
      final audio = db.getAudiobook(progress.audiobookId);
      final library = ref.read(booksProvider).valueOrNull;
      final book = audio == null || library == null
          ? null : resolveAudiobookLibraryBook(library, audio);
      if (book == null || tracks.isEmpty ||
          tracks.any((track) => track.durationMs <= 0)) return result;
      final canonical = await CanonicalSyncService(
          apiClient: client.boundToCurrentSession()).load(book.id, localFirst: true);
      if (disposed || client.tokenProvider() != token ||
          (await AccountPreferences.getInstance()).accountId != accountId) return null;
      final baseline = result ?? progress;
      if (canonical.lastActiveMode != SyncReadingMode.audiobook) {
        final anchor = ChapterIdentity.key(canonical.chapterId ?? '') ?? canonical.textAnchor;
        if (anchor == null) return result;
        final chapters = await chapterService.getChaptersForBook(
            progress.audiobookId, tracks);
        if (disposed || client.tokenProvider() != token ||
            (await AccountPreferences.getInstance()).accountId != accountId) return null;
        final index = ChapterIdentity.uniqueMatch(
            anchor, chapters.map((chapter) => chapter.title));
        if (index == null) return result;
        final chapter = chapters[index];
        final trackIndex = tracks.indexWhere((track) => track.id == chapter.trackId);
        if (trackIndex < 0 || chapter.start.inMilliseconds < 0 ||
            chapter.start.inMilliseconds >= tracks[trackIndex].durationMs) return result;
        final start = chapter.start.inMilliseconds;
        final end = chapter.end.inMilliseconds;
        if (end <= start || end > tracks[trackIndex].durationMs ||
            chapters.any((other) => other != chapter &&
                other.trackId == chapter.trackId &&
                other.start < chapter.end && other.end > chapter.start)) return result;
        final fraction = canonical.chapterFraction;
        final target = fraction != null && end <= tracks[trackIndex].durationMs
            ? ChapterIdentity.project(fraction, start, end) ?? start
            : start;
        // A proportional target is approximate; never rewind existing progress.
        if (trackIndex < baseline.trackIndex ||
            (trackIndex == baseline.trackIndex &&
                target <= baseline.positionMs)) return result;
        return baseline.copyWith(
          trackIndex: trackIndex, currentTrackId: tracks[trackIndex].id,
          positionMs: target,
        );
      }
      if (canonical.audioTimestampMs <= 0) return result;
      if (baseline.trackIndex < 0 || baseline.trackIndex >= tracks.length) return result;
      final elapsed = tracks.take(baseline.trackIndex)
          .fold<int>(0, (sum, track) => sum + track.durationMs) + baseline.positionMs;
      if (canonical.audioTimestampMs <= elapsed) return result;
      var remaining = canonical.audioTimestampMs;
      for (var i = 0; i < tracks.length; i++) {
        if (remaining < tracks[i].durationMs || i == tracks.length - 1) {
          return baseline.copyWith(
            trackIndex: i, currentTrackId: tracks[i].id,
            positionMs: remaining.clamp(0, tracks[i].durationMs).toInt(),
          );
        }
        remaining -= tracks[i].durationMs;
      }
      return result;
    },
  );
  ref.onDispose(service.dispose);
  return service;
});

final standalonePlaybackStatusProvider = StreamProvider(
    (ref) => ref.watch(audiobookPlaybackServiceProvider).playbackStatusStream);

final audiobookNightAppearanceProvider = StreamProvider<bool>((ref) {
  final timer = ref.watch(audiobookSleepTimerServiceProvider);
  return timer.nightModeStream;
});

final audiobookPaletteProvider =
    FutureProvider.family<ArtworkPalette, String?>((ref, coverPath) async {
  final artworkService = ref.watch(audiobookArtworkServiceProvider);
  return artworkService.extractPalette(coverPath);
});

final audiobookResumeSuggestionProvider = Provider<ResumeSuggestion?>((ref) {
  final historyService = ref.watch(audiobookHistoryServiceProvider);
  return historyService.getLatestResumeSuggestion();
});

final audiobookBookmarksListProvider =
    FutureProvider.family<List<AudiobookBookmark>, String>((ref, bookId) async {
  final service = ref.watch(audiobookBookmarkServiceProvider);
  return service.getBookmarksForBook(bookId);
});

final audiobookAllBookmarksProvider = Provider<List<AudiobookBookmark>>((ref) {
  final service = ref.watch(audiobookBookmarkServiceProvider);
  return service.getAllBookmarks();
});

final audiobookHistoryListProvider = Provider<List<ListeningSession>>((ref) {
  final service = ref.watch(audiobookHistoryServiceProvider);
  return service.getAllHistory();
});
