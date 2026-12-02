import 'dart:convert';
import '../../../../core/account_preferences.dart';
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
