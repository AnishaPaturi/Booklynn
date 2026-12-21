import 'dart:async';
import 'package:crypto/crypto.dart';
import 'audiobook_metadata_sync_service.dart';
import 'package:reading_sanctuary_app/core/account_preferences.dart';
import '../data/models/audio_chapter.dart';
import 'package:flutter/foundation.dart';
import '../data/models/audio_track.dart';
import '../utils/audiobook_grouping_utils.dart';
import 'embedded_audio_chapters.dart';
import 'audio_metadata_result.dart';
import 'browser_book_metadata.dart';
import 'browser_audiobook_files.dart';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:uuid/uuid.dart';
import '../data/datasources/audiobook_local_datasource.dart';
import '../data/models/audiobook.dart';
import '../data/models/playback_progress.dart';
import '../utils/audio_format_utils.dart';
import 'audiobook_scanner_service.dart';
import 'audiobook_duplicate_detection_service.dart';

class AudiobookImportResult {
  final List<Audiobook> importedBooks;
  final List<Audiobook> skippedBooks;
  final List<Audiobook> replacedBooks;
  final List<String> errors;

  const AudiobookImportResult({
    this.importedBooks = const [],
    this.skippedBooks = const [],
    this.replacedBooks = const [],
    this.errors = const [],
  });

  int get successfulCount => importedBooks.length + replacedBooks.length;

  bool get hasErrors => errors.isNotEmpty;
}

class AudioFilePickResult {
  final List<File> validFiles;
  final List<String> unsupportedFiles;
  final List<String> inaccessibleFiles;
  final bool wasCancelled;

  const AudioFilePickResult({
    this.validFiles = const [],
    this.unsupportedFiles = const [],
    this.inaccessibleFiles = const [],
    this.wasCancelled = false,
  });

  bool get hasIssues =>
      unsupportedFiles.isNotEmpty || inaccessibleFiles.isNotEmpty;
  bool get isEmpty => validFiles.isEmpty;
}

class AudiobookImportService {
  final AudiobookScannerService _scannerService;
  final AudiobookLocalDatasource _localDatasource;
  final AudiobookMetadataSyncService? metadataSync;

  AudiobookImportService({
    AudiobookScannerService? scannerService,
    AudiobookLocalDatasource? localDatasource,
    this.metadataSync,
  })  : _scannerService = scannerService ?? AudiobookScannerService(),
        _localDatasource = localDatasource ?? AudiobookLocalDatasource();

  /// Pick multiple audio files with detailed validation reporting
  Future<AudioFilePickResult> pickAudioFilesDetailed() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: AudioFormatUtils.supportedExtensions.toList(),
      allowMultiple: true,
      withData: false,
    );

    if (result == null || result.files.isEmpty) {
      return const AudioFilePickResult(wasCancelled: true);
    }

    final valid = <File>[];
    final unsupported = <String>[];
    final inaccessible = <String>[];

    for (final pf in result.files) {
      final path = pf.path;
      if (path == null) {
        inaccessible.add(pf.name);
        continue;
      }

      final file = File(path);
      if (!file.existsSync()) {
        inaccessible.add(pf.name);
        continue;
      }

      if (!AudioFormatUtils.isSupported(path)) {
        unsupported.add(pf.name);
        continue;
      }

      valid.add(file);
    }

    return AudioFilePickResult(
      validFiles: valid,
      unsupportedFiles: unsupported,
      inaccessibleFiles: inaccessible,
      wasCancelled: false,
    );
  }

  /// Backwards-compatible file picker returning only valid files
  Future<List<File>> pickAudioFiles() async {
    final detailed = await pickAudioFilesDetailed();
    return detailed.validFiles;
  }

  /// Pick an audiobook folder with validation that the directory exists
  Future<String?> pickAudiobookFolder() async {
    final folderPath = await FilePicker.platform.getDirectoryPath();
    if (folderPath == null || folderPath.trim().isEmpty) {
      return null;
    }

    final dir = Directory(folderPath);
    if (!await dir.exists()) {
      return null;
    }

    return folderPath;
  }

  /// Scan a folder and return proposed books and rejected files before importing
  Future<AudiobookScanResult> previewFolderScan(String folderPath) async {
    return _scannerService.scanFolder(folderPath);
  }

  /// Process picked files into proposed books and rejected files before importing
  Future<AudiobookScanResult> previewPickedFiles(List<File> files) async {
    return _scannerService.processPickedFiles(files);
  }

  Future<AudiobookScanResult?> previewBrowserSelection({
    required bool folder,
    Future<void>? cancel,
    VoidCallback? onSelection,
  }) async {
    final files = await pickBrowserAudio(
      directory: folder,
      accept: folder
          ? ''
          : AudioFormatUtils.supportedExtensions
              .map((ext) => '.$ext')
              .join(','),
      cancel: cancel,
    );
    if (files == null) return null;
    onSelection?.call();
    return AudiobookScanResult(books: await _previewBrowserFiles(files));
  }

  Future<void> _persistBrowserFiles(DiscoveredBook book) async {
    if (book.browserFiles.isEmpty) return;
    await saveBrowserAudio(book.browserFiles);
    final cover = book.coverBytes;
    final coverPath = book.coverPath;
    if (cover != null && coverPath != null)
      await saveBrowserCover(coverPath, cover);
  }

  Future<List<DiscoveredBook>> _previewBrowserFiles(
      List<BrowserAudioFile> files) async {
    final groups = <String, List<BrowserAudioFile>>{};
    final metadata = <BrowserAudioFile, AudioMetadataResult>{};
    final localCovers = <String, BrowserAudioFile>{};
    const coverNames = [
      'cover.jpg',
      'cover.jpeg',
      'cover.png',
      'folder.jpg',
      'folder.png',
      'front.jpg',
      'front.png',
      'artwork.jpg',
      'artwork.png'
    ];
    for (final file in files) {
      if (file.size == 0) continue;
      final path = file.relativePath;
      final separator = path.lastIndexOf('/');
      final folder = separator < 0 ? '' : path.substring(0, separator);
      if (!AudioFormatUtils.isSupported(file.name)) {
        final rank = coverNames.indexOf(file.name.toLowerCase());
        if (folder.isNotEmpty && rank >= 0 && file.size <= 16 * 1024 * 1024) {
          final previous = localCovers[folder];
          if (previous == null ||
              rank < coverNames.indexOf(previous.name.toLowerCase())) {
            localCovers[folder] = file;
          }
        }
        continue;
      }
      final tags = await file.readTags();
      metadata[file] = tags;
      final key = folder.isNotEmpty ? folder : tags.album ?? '';
      groups.putIfAbsent(key, () => []).add(file);
    }

    const uuid = Uuid();
    final books = <DiscoveredBook>[];
    for (final entry in groups.entries) {
      final files = entry.value
        ..sort((a, b) => AudiobookGroupingUtils.naturalCompare(a.name, b.name));
      final bookId = uuid.v4();
      final tracks = <AudioTrack>[];
      final markers = <String, List<EmbeddedAudioChapter>>{};
      final bookMetadata = BrowserBookMetadata();
      final browserFiles = <String, BrowserAudioFile>{};
      var totalDuration = 0;
      for (final file in files) {
        final id = uuid.v4();
        final path = '$browserAudioPrefix$id';
        final tags = metadata[file]!;
        bookMetadata.add(tags);
        if (tags.chapters.isNotEmpty) markers[id] = tags.chapters;
        final duration = tags.durationMs ?? await file.readDurationMs();
        totalDuration += duration;
        browserFiles[path] = file;
        tracks.add(AudioTrack(
          id: id,
          audiobookId: bookId,
          filePath: path,
          fileName: file.name,
          chapterTitle:
              tags.title ?? AudiobookGroupingUtils.cleanTrackTitle(file.name),
          author: tags.artist,
          format: AudioFormatUtils.getExtension(file.name).toUpperCase(),
          trackOrder: tags.trackNumber ?? tracks.length + 1,
          fileSizeBytes: file.size,
          durationMs: duration,
        ));
      }
      tracks.sort((a, b) {
        final order = a.trackOrder.compareTo(b.trackOrder);
        return order == 0
            ? AudiobookGroupingUtils.naturalCompare(a.fileName, b.fileName)
            : order;
      });
      for (var i = 0; i < tracks.length; i++) {
        tracks[i] = tracks[i].copyWith(trackOrder: i + 1);
      }
      final folder = entry.key;
      final cover =
          bookMetadata.cover ?? await localCovers[folder]?.readBytes();
      books.add(DiscoveredBook(
        id: bookId,
        title: bookMetadata.album ??
            (tracks.length == 1 ? bookMetadata.title : null) ??
            (folder.isEmpty ? tracks.first.title : folder.split('/').last),
        author: bookMetadata.author ?? 'Unknown Author',
        narrator: bookMetadata.narrator,
        description: bookMetadata.description,
        metadata: bookMetadata.tags,
        coverPath: cover == null ? null : '$browserCoverPrefix$bookId',
        coverBytes: cover,
        tracks: tracks,
        chapters: markers.isEmpty
            ? null
            : buildEmbeddedChapters(bookId, tracks, markers),
        totalDurationMs: totalDuration,
        browserFiles: browserFiles,
      ));
    }
    return books;
  }

  /// Commit discovered books with duplicate decisions to the local database
  Future<List<AudioTrack>> _persistNativeTracks(List<AudioTrack> tracks) async {
    if (kIsWeb || !(Platform.isAndroid || Platform.isIOS)) return tracks;
    final root = await AccountPreferences.documentsDirectory();
    final folder = Directory('${root.path}/audiobook-media/${const Uuid().v4()}');
    await folder.create(recursive: true);
    try {
      final saved = <AudioTrack>[];
      for (final track in tracks) {
        final source = File(track.filePath);
        final extension = source.path.split('.').last.toLowerCase();
        if (!RegExp(r'^[a-z0-9]{1,10}$').hasMatch(extension)) {
          throw const FormatException('Invalid audio file extension');
        }
        final target = await source.copy('${folder.path}/${const Uuid().v4()}.$extension');
        final digest = await sha256.bind(target.openRead()).first;
        saved.add(track.copyWith(
          filePath: target.path,
          fileSizeBytes: await target.length(),
          sha256Fingerprint: digest.toString(),
        ));
      }
      return saved;
    } catch (_) {
      await folder.delete(recursive: true);
      rethrow;
    }
  }

  static const _pendingMetadataKey = 'standalone_audio_pending_metadata_v1';
  bool _syncingMetadata = false;

  Future<void> _registerImportedMetadata(
      Audiobook book, List<AudioTrack> tracks, AccountPreferences owner) async {
    if (metadataSync == null || kIsWeb || !(Platform.isAndroid || Platform.isIOS) ||
        owner.accountId == null) return;
    final pending = {...?owner.getStringList(_pendingMetadataKey), book.id};
    if (await owner.setStringList(_pendingMetadataKey, pending.toList())) {
      unawaited(retryPendingMetadata(owner));
    }
  }

  Future<void> retryPendingMetadata(AccountPreferences owner) async {
    final service = metadataSync;
    if (_syncingMetadata || service == null || owner.accountId == null) return;
    _syncingMetadata = true;
    try {
      await _localDatasource.init();
      if (kIsWeb || !(Platform.isAndroid || Platform.isIOS)) return;
      for (final book in _localDatasource.getAllAudiobooks()) {
        if ((await AccountPreferences.getInstance()).accountId != owner.accountId) return;
        if (book.deletedAt != null) continue;
        final tracks = _localDatasource.getTracksForBook(book.id);
        if (tracks.isEmpty) continue;
        try {
          final updated = <AudioTrack>[];
          for (final track in tracks) {
            if (track.sha256Fingerprint != null) {
              updated.add(track);
              continue;
            }
            final file = File(track.filePath);
            if (!await file.exists()) throw StateError('Local audio unavailable.');
            final digest = await sha256.bind(file.openRead()).first;
            updated.add(track.copyWith(sha256Fingerprint: digest.toString(),
                fileSizeBytes: await file.length()));
          }
          if ((await AccountPreferences.getInstance()).accountId != owner.accountId) return;
          final latest = _localDatasource.getAudiobook(book.id);
          if (latest == null || latest.deletedAt != null) continue;
          final currentTracks = _localDatasource.getTracksForBook(book.id);
          if (currentTracks.length != tracks.length ||
              !List.generate(tracks.length, (i) =>
                currentTracks[i].id == tracks[i].id &&
                currentTracks[i].filePath == tracks[i].filePath).every((v) => v)) continue;
          if (tracks.any((t) => t.sha256Fingerprint == null)) {
            await _localDatasource.saveAudiobook(latest, updated);
          }
          if (owner.getString('standalone_audio_cloud_id.' + book.id) == null) {
            final pending = {...?owner.getStringList(_pendingMetadataKey), book.id};
            await owner.setStringList(_pendingMetadataKey, pending.toList());
          }
        } catch (_) {
          // Missing or inaccessible legacy files remain unchanged for relinking.
        }
      }
      for (final localId in [...?owner.getStringList(_pendingMetadataKey)]) {
        final current = await AccountPreferences.getInstance();
        if (current.accountId != owner.accountId) break;
        final book = _localDatasource.getAudiobook(localId);
        if (book == null || book.deletedAt != null) continue;
        final key = 'standalone_audio_cloud_id.' + localId;
        try {
          final id = await service.register(book, _localDatasource.getTracksForBook(localId),
              existingBookId: owner.getString(key));
          if (await owner.setString(key, id)) {
            final pending = [...?owner.getStringList(_pendingMetadataKey)]..remove(localId);
            await owner.setStringList(_pendingMetadataKey, pending);
          }
        } catch (_) {
          // Retain pending IDs for the next synchronization attempt.
        }
      }
    } finally {
      _syncingMetadata = false;
    }
  }

  Future<AudiobookImportResult> commitImportedBooks({
    required List<AudiobookDuplicateEntry> entries,
  }) async {
    final imported = <Audiobook>[];
    final skipped = <Audiobook>[];
    final replaced = <Audiobook>[];
    final errors = <String>[];

    // Reject unresolved duplicate decisions rather than silently choosing
    for (final entry in entries) {
      if (entry.result.isDuplicate && entry.action == null) {
        errors.add(
            'Missing duplicate decision for "${entry.book.title}". Please choose to Skip, Import Anyway, or Replace.');
      }
    }

    if (errors.isNotEmpty) {
      return AudiobookImportResult(
        importedBooks: imported,
        skippedBooks: skipped,
        replacedBooks: replaced,
        errors: errors,
      );
    }

    const uuid = Uuid();
    final owner = await AccountPreferences.getInstance();

    for (final entry in entries) {
      final disc = entry.book;
      final action = entry.action;

      if (entry.result.isDuplicate && action == DuplicateAction.skip) {
        skipped.add(disc.toAudiobook());
        continue;
      }

      if (entry.result.isDuplicate && action == DuplicateAction.replace) {
        final existingId = entry.result.existingBookId;
        if (existingId == null) {
          errors.add(
              'Cannot replace "${disc.title}": no unambiguous existing audiobook match.');
          continue;
        }

        try {
          final bookToSave = disc.toAudiobook().copyWith(id: existingId);
          final tracksToSave = (await _persistNativeTracks(disc.tracks))
              .map((t) => t.copyWith(audiobookId: existingId))
              .toList();

          await _persistBrowserFiles(disc);
          await _localDatasource.replaceAudiobook(
            book: bookToSave,
            tracks: tracksToSave,
            chapters: disc.chapters
                ?.map((chapter) => AudioChapter(
                    id: chapter.id,
                    audiobookId: existingId,
                    trackId: chapter.trackId,
                    title: chapter.title,
                    start: chapter.start,
                    end: chapter.end))
                .toList(),
            resetProgress: true,
          );
          replaced.add(bookToSave);
          await _registerImportedMetadata(bookToSave, tracksToSave, owner);
        } catch (e) {
          errors.add('Failed to replace "${disc.title}": $e');
        }
        continue;
      }

      // Import Anyway or Non-duplicate: generate new audiobook ID and track IDs
      try {
        final preserveChapterIds =
            disc.browserFiles.isNotEmpty || disc.chapters != null;
        final newBookId = preserveChapterIds ? disc.id : uuid.v4();
        final bookToSave = disc.toAudiobook().copyWith(id: newBookId);
        final tracksToSave = (await _persistNativeTracks(disc.tracks))
            .map((t) => t.copyWith(
                  id: preserveChapterIds ? t.id : uuid.v4(),
                  audiobookId: newBookId,
                ))
            .toList();

        await _persistBrowserFiles(disc);
        await _localDatasource.saveAudiobook(bookToSave, tracksToSave,
            chapters: disc.chapters);

        final initialProgress = PlaybackProgress(
          audiobookId: newBookId,
          currentTrackId:
              tracksToSave.isNotEmpty ? tracksToSave.first.id : null,
          trackIndex: 0,
          positionMs: 0,
          totalDurationMs: disc.totalDurationMs,
          playbackSpeed: 1.0,
          lastListenedAt: DateTime.now(),
          completed: false,
        );
        await _localDatasource.saveProgressRecord(initialProgress);
        imported.add(bookToSave);
        await _registerImportedMetadata(bookToSave, tracksToSave, owner);
      } catch (e) {
        errors.add('Failed to save "${disc.title}": $e');
      }
    }

    return AudiobookImportResult(
      importedBooks: imported,
      skippedBooks: skipped,
      replacedBooks: replaced,
      errors: errors,
    );
  }
}
