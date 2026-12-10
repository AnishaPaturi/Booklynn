import 'dart:convert';
import 'package:flutter/foundation.dart';
import '../../../../core/account_preferences.dart';
import '../../../../core/services/ios_widget_service.dart';
import '../../../../shared/models/book.dart';
import '../../../../shared/services/providers.dart';
import '../../../audiobook/data/models/audio_position.dart';
import '../../../audiobook/data/repositories/audiobook_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../reader/domain/reading_progress.dart';
import '../../../reader/presentation/providers/reading_progress_provider.dart';

/// Fetches all persisted reading-progress records (remote and offline local cache).
final homeReadingProgressProvider =
    FutureProvider<List<ReadingProgress>>((ref) async {
  final repo = ref.watch(readingProgressRepositoryProvider);
  final localBooks = ref.watch(booksProvider).valueOrNull ?? [];
  final prefs = await AccountPreferences.getInstance();
  final progress = <String, ReadingProgress>{
    for (final item in await repo.getAllProgress()) item.bookFileId: item,
  };
  for (final book in localBooks) {
    if (!book.id.startsWith('local_')) continue;
    for (final file in book.files.where((file) => file.format.isAudio)) {
      final value = prefs.getString(localAudioPositionKey(file.id));
      if (value == null) continue;
      try {
        final audio =
            AudioPosition.fromJson(jsonDecode(value) as Map<String, dynamic>);
        progress[file.id] = ReadingProgress(
          bookFileId: file.id,
          format: file.format.label,
          audioPositionMs: audio.positionMs,
          audioDurationMs: audio.durationMs,
          progressPercentage: audio.isCompleted
              ? 100
              : audio.durationMs > 0
                  ? (audio.positionMs * 100 / audio.durationMs)
                      .clamp(0, 100)
                      .toDouble()
                  : 0,
          updatedAt: audio.updatedAt,
        );
      } catch (_) {
        // Ignore old or damaged records for this attachment.
      }
    }
  }
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
    final widgetPositions =
        await IOSWidgetService.getAllWidgetReaderPositions();
    for (final entry in widgetPositions.entries) {
      final fileId = entry.key;
      final widgetPos = entry.value;
      final page = (widgetPos['page'] as num?)?.toInt();
      if (page == null || page < 1) continue;
      final widgetUpdatedMs = (widgetPos['updatedAtMs'] as num?)?.toInt() ?? 0;
      final existing = progress[fileId];
      final existingUpdatedMs = existing?.updatedAt?.millisecondsSinceEpoch ?? 0;
      if (existing != null && existingUpdatedMs > widgetUpdatedMs) continue;
      final totalPages =
          (widgetPos['totalPages'] as num?)?.toInt() ?? existing?.totalPages;
      final percentage = (widgetPos['progress'] as num?)?.toDouble() ??
          (totalPages != null && totalPages > 0
              ? (page * 100.0 / totalPages).clamp(0.0, 100.0).toDouble()
              : existing?.progressPercentage ?? 0.0);
      final format =
          (widgetPos['format'] as String? ?? existing?.format ?? 'PDF')
              .toUpperCase();
      progress[fileId] = ReadingProgress(
        bookFileId: fileId,
        format: format,
        currentPage: page,
        totalPages: totalPages,
        chapterHref: existing?.chapterHref,
        epubCfi: existing?.epubCfi,
        progressPercentage: percentage,
        lastOpenedAt: widgetUpdatedMs > 0
            ? DateTime.fromMillisecondsSinceEpoch(widgetUpdatedMs)
            : DateTime.now(),
        updatedAt: widgetUpdatedMs > 0
            ? DateTime.fromMillisecondsSinceEpoch(widgetUpdatedMs)
            : DateTime.now(),
      );
    }
  }
  return progress.values.toList();
});

/// Provides a map of bookFileId -> ReadingProgress for O(1) card lookups.
final homeProgressByFileIdProvider =
    Provider<Map<String, ReadingProgress>>((ref) {
  final asyncProgress = ref.watch(homeReadingProgressProvider);
  final list = asyncProgress.valueOrNull ?? [];
  return {
    for (final p in list)
      if (p.bookFileId.isNotEmpty) p.bookFileId: p,
  };
});
