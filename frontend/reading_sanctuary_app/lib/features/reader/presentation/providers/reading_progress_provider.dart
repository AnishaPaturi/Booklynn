import 'dart:async';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/account_preferences.dart';
import '../../../../core/network/network_providers.dart';
import '../../../authentication/presentation/providers/auth_provider.dart';
import 'reader_provider.dart' show authTokenProvider;
import '../../data/reading_progress_api.dart';
import '../../data/reading_progress_repository.dart';
import '../../domain/reading_progress.dart';
import '../../application/canonical_sync_service.dart';

final readingProgressApiProvider = Provider<ReadingProgressApi>((ref) {
  final apiClient = ref.watch(apiClientProvider);
  ref.watch(authTokenProvider);
  return ReadingProgressApi(apiClient: apiClient.boundToCurrentSession());
});

final readingProgressRepositoryProvider =
    Provider<ReadingProgressRepository>((ref) {
  final owner =
      ref.watch(authNotifierProvider.select((state) => state.user?.id));
  final api = ref.watch(readingProgressApiProvider);
  return DefaultReadingProgressRepository(
    api: api,
    preferences: () => AccountPreferences.forAccount(owner),
  );
});

class ReadingProgressState {
  final String? bookFileId;
  final String format;

  final int currentPage;
  final int totalPages;

  final String? chapterHref;
  final String? epubCfi;

  final int? audioPositionMs;
  final int? audioDurationMs;

  final double progressPercentage;

  final bool isLoading;
  final bool isRestoring;
  final bool isSaving;
  final bool hasPendingSync;

  final DateTime? lastSavedAt;

  const ReadingProgressState({
    this.bookFileId,
    this.format = 'PDF',
    this.currentPage = 1,
    this.totalPages = 1,
    this.chapterHref,
    this.epubCfi,
    this.audioPositionMs,
    this.audioDurationMs,
    this.progressPercentage = 0,
    this.isLoading = false,
    this.isRestoring = false,
    this.isSaving = false,
    this.hasPendingSync = false,
    this.lastSavedAt,
  });

  ReadingProgressState copyWith({
    String? bookFileId,
    String? format,
    int? currentPage,
    int? totalPages,
    String? chapterHref,
    String? epubCfi,
    int? audioPositionMs,
    int? audioDurationMs,
    double? progressPercentage,
    bool? isLoading,
    bool? isRestoring,
    bool? isSaving,
    bool? hasPendingSync,
    DateTime? lastSavedAt,
  }) {
    return ReadingProgressState(
      bookFileId: bookFileId ?? this.bookFileId,
      format: format ?? this.format,
      currentPage: currentPage ?? this.currentPage,
      totalPages: totalPages ?? this.totalPages,
      chapterHref: chapterHref ?? this.chapterHref,
      epubCfi: epubCfi ?? this.epubCfi,
      audioPositionMs: audioPositionMs ?? this.audioPositionMs,
      audioDurationMs: audioDurationMs ?? this.audioDurationMs,
      progressPercentage: progressPercentage ?? this.progressPercentage,
      isLoading: isLoading ?? this.isLoading,
      isRestoring: isRestoring ?? this.isRestoring,
      isSaving: isSaving ?? this.isSaving,
      hasPendingSync: hasPendingSync ?? this.hasPendingSync,
      lastSavedAt: lastSavedAt ?? this.lastSavedAt,
    );
  }

  ReadingProgress toReadingProgress() {
    return ReadingProgress(
      bookFileId: bookFileId ?? '',
      format: format,
      currentPage: currentPage,
      totalPages: totalPages,
      chapterHref: chapterHref,
      epubCfi: epubCfi,
      audioPositionMs: audioPositionMs,
      audioDurationMs: audioDurationMs,
      progressPercentage: progressPercentage,
      lastOpenedAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );
  }
}

class ReadingProgressNotifier extends StateNotifier<ReadingProgressState> {
  final ReadingProgressRepository _repository;
  final CanonicalSyncService? canonical;
  final String bookFileId;
  final String? bookId;
  final String format;

  Timer? _saveDebounce;
  bool _disposed = false;
  int? _chapterIndex;
  String? _chapterAnchor;
  double? _chapterFraction;

  ReadingProgressNotifier({
    required ReadingProgressRepository repository,
    this.canonical,
    required this.bookFileId,
    this.bookId,
    required this.format,
  })  : _repository = repository,
        super(
          ReadingProgressState(
            bookFileId: bookFileId,
            format: format,
            isRestoring: true,
            isLoading: true,
          ),
        ) {
    restoreProgress();
  }

  bool get _canUpdateState => !_disposed && mounted;

  Future<void> restoreProgress() async {
    if (!_canUpdateState) return;

    state = state.copyWith(
      isLoading: true,
      isRestoring: true,
    );

    try {
      final saved = await _repository.getProgress(bookFileId);

      // The reader might have been closed while the request was running.
      if (!_canUpdateState) return;

      if (!state.isRestoring) return;
      if (saved != null) {
        state = state.copyWith(
          currentPage: saved.currentPage ?? 1,
          totalPages: saved.totalPages ?? 1,
          chapterHref: saved.chapterHref,
          epubCfi: saved.epubCfi,
          audioPositionMs: saved.audioPositionMs,
          audioDurationMs: saved.audioDurationMs,
          progressPercentage: saved.progressPercentage,
          lastSavedAt: saved.updatedAt,
          isLoading: false,
          isRestoring: false,
        );
        return;
      }
    } catch (e) {
      if (!_canUpdateState) return;
      debugPrint('Reading progress restoration failed: $e');
    }

    if (!_canUpdateState) return;

    state = state.copyWith(
      isLoading: false,
      isRestoring: false,
    );
  }

  void updatePdfPage({
    bool intentionalBackward = false,
    required int page,
    required int totalPages,
    double scrollOffset = 0.0,
    double? chapterFraction,
    int? chapterIndex,
    String? chapterAnchor,
  }) {
    if (!_canUpdateState) return;

    if (totalPages < 1 || page < 1 || page > totalPages) return;
    _chapterIndex = chapterIndex;
    _chapterAnchor = chapterAnchor;
    _chapterFraction = chapterFraction;
    final safeTotal = totalPages;
    final safePage = page.clamp(1, safeTotal);

    final percentage = safeTotal == 1
        ? 100.0
        : ((safePage / safeTotal) * 100).clamp(0.0, 100.0);

    state = state.copyWith(
      isRestoring: false,
      isLoading: false,
      currentPage: safePage,
      totalPages: safeTotal,
      progressPercentage: percentage,
      format: 'PDF',
    );

    _saveLocally(intentionalBackward: intentionalBackward);
    scheduleSave();
  }

  void updateEpubPosition({
    bool intentionalBackward = false,
    double? chapterFraction,
    required String? chapterHref,
    required String? cfi,
    double? progressPercentage,
    int? pageNumber,
    int? totalPages,
    int? chapterIndex,
    String? chapterAnchor,
  }) {
    if (!_canUpdateState || cfi == null || !cfi.startsWith('epubcfi(')) return;
    _chapterIndex = chapterIndex;
    _chapterAnchor = chapterAnchor;
    _chapterFraction = chapterFraction;
    state = state.copyWith(
      isRestoring: false,
      isLoading: false,
      chapterHref: chapterHref ?? state.chapterHref,
      epubCfi: cfi,
      progressPercentage: progressPercentage ?? state.progressPercentage,
      currentPage: pageNumber ?? state.currentPage,
      totalPages: totalPages ?? state.totalPages,
      format: 'EPUB',
    );

    _saveLocally(intentionalBackward: intentionalBackward);
    scheduleSave();
  }

  void updateAudioPosition({
    required int positionMs,
    required int durationMs,
  }) {
    if (!_canUpdateState || state.isRestoring) return;

    final percentage = durationMs > 0
        ? ((positionMs / durationMs) * 100).clamp(0.0, 100.0)
        : 0.0;

    state = state.copyWith(
      audioPositionMs: positionMs,
      audioDurationMs: durationMs,
      progressPercentage: percentage,
      format: format.isNotEmpty ? format : 'MP3',
    );

    _saveLocally();
    scheduleSave();
  }

  void _saveLocally({bool intentionalBackward = false}) {
    if (!_canUpdateState || state.isRestoring) return;

    final snapshot = state.toReadingProgress();

    // Local persistence is independent of the widget lifecycle.
    unawaited(
      _repository
          .saveProgress(
        bookFileId,
        snapshot,
        syncRemote: false,
      )
          .catchError((Object error) {
        debugPrint('Local reading progress save failed: $error');
        return snapshot;
      }),
    );

    if (snapshot.bookFileId.isNotEmpty) {
      final mode = switch (state.format.toUpperCase()) {
        'PDF' => SyncReadingMode.pdf,
        'MP3' || 'M4A' || 'M4B' => SyncReadingMode.audiobook,
        'TTS' => SyncReadingMode.tts,
        _ => SyncReadingMode.epub,
      };
      unawaited(
        (canonical ?? CanonicalSyncService()).updatePosition(
          CanonicalReadingPosition(
            bookId: bookId ?? snapshot.bookFileId,
            chapterIndex: _chapterIndex ?? 0,
            chapterFraction: _chapterFraction,
            textAnchor: _chapterAnchor,
            alignmentConfidence: 0.0,
            compatibilityStatus: 'UNALIGNED',
            pdfPage: mode == SyncReadingMode.pdf ? state.currentPage : null,
            epubCfi: state.epubCfi,
            audioTimestampMs: state.audioPositionMs ?? 0,
            overallPercentage: state.progressPercentage,
            lastActiveMode: mode,
          ),
          intentionalBackward: intentionalBackward,
          immediateCloudSync: intentionalBackward,
        ),
      );
    }
  }

  void scheduleSave() {
    if (!_canUpdateState || state.isRestoring) return;

    _saveDebounce?.cancel();

    _saveDebounce = Timer(
      const Duration(seconds: 2),
      () {
        if (_canUpdateState) {
          unawaited(saveImmediately());
        }
      },
    );
  }

  Future<void> saveImmediately() async {
    if (!_canUpdateState || state.isRestoring) return;

    _saveDebounce?.cancel();

    // Capture the progress before awaiting the network.
    final snapshot = state.toReadingProgress();

    state = state.copyWith(isSaving: true);

    try {
      final saved = await _repository.saveProgress(
        bookFileId,
        snapshot,
        syncRemote: true,
      );

      if (!_canUpdateState) return;

      state = state.copyWith(
        isSaving: false,
        lastSavedAt: saved.updatedAt ?? DateTime.now(),
        hasPendingSync: false,
      );
    } catch (e) {
      if (!_canUpdateState) return;

      debugPrint('Remote reading progress save failed: $e');

      state = state.copyWith(
        isSaving: false,
        hasPendingSync: true,
      );
    }
  }

  Future<void> resetProgress() async {
    if (!_canUpdateState) return;

    _saveDebounce?.cancel();

    state = state.copyWith(
      currentPage: 1,
      chapterHref: null,
      epubCfi: null,
      audioPositionMs: 0,
      progressPercentage: 0.0,
      isSaving: true,
    );

    try {
      await _repository.resetProgress(bookFileId);

      if (!_canUpdateState) return;

      state = state.copyWith(
        isSaving: false,
        hasPendingSync: false,
        lastSavedAt: DateTime.now(),
      );
    } catch (e) {
      if (!_canUpdateState) return;

      state = state.copyWith(
        isSaving: false,
        hasPendingSync: true,
      );

      rethrow;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _saveDebounce?.cancel();

    // Capture the final state before StateNotifier is disposed.
    // Do not try to update state after this point.
    if (!state.isRestoring) {
      final snapshot = state.toReadingProgress();

      unawaited(
        _repository
            .saveProgress(
          bookFileId,
          snapshot,
          syncRemote: true,
        )
            .then<void>((_) {
          // No state updates here.
        }).catchError((Object error) {
          debugPrint('Final reading progress save failed: $error');
        }),
      );
    }

    super.dispose();
  }
}

class ReadingProgressParams {
  final String bookFileId;
  final String? bookId;
  final String format;

  const ReadingProgressParams({
    required this.bookFileId,
    this.bookId,
    required this.format,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ReadingProgressParams &&
          runtimeType == other.runtimeType &&
          bookId == other.bookId &&
          bookFileId == other.bookFileId &&
          format == other.format;

  @override
  int get hashCode => Object.hash(bookId, bookFileId, format);
}

final readingProgressNotifierProvider = StateNotifierProvider.autoDispose
    .family<ReadingProgressNotifier, ReadingProgressState,
        ReadingProgressParams>((ref, params) {
  final repo = ref.watch(readingProgressRepositoryProvider);
  return ReadingProgressNotifier(
    repository: repo,
    bookFileId: params.bookFileId,
    bookId: params.bookId,
    canonical: CanonicalSyncService(
        apiClient: ref.watch(apiClientProvider).boundToCurrentSession()),
    format: params.format,
  );
});
