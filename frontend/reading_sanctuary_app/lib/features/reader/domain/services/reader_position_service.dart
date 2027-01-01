import 'dart:async';
import 'package:flutter/foundation.dart';
import '../../data/models/reader_position.dart';
import '../../data/repositories/reader_repository.dart';

class ReaderPositionService {
  final ReaderRepository repository;
  final Duration debounceDuration;

  Timer? _debounceTimer;
  ReaderPosition? _pendingPosition;
  String? _currentBookId;
  String? _currentFileId;

  ReaderPositionService({
    required this.repository,
    this.debounceDuration = const Duration(seconds: 2),
  });

  void onPositionChanged({
    required String bookId,
    required String fileId,
    required ReaderPosition position,
    VoidCallback? onSaved,
  }) {
    _currentBookId = bookId;
    _currentFileId = fileId;
    _pendingPosition = position;

    // Save locally immediately so ungraceful shutdowns / browser refreshes never lose progress
    repository.saveLocalPosition(
      bookId: bookId,
      fileId: fileId,
      position: position,
    );

    _debounceTimer?.cancel();
    _debounceTimer = Timer(debounceDuration, () async {
      await flushPending();
      onSaved?.call();
    });
  }

  Future<void> _remoteWrites = Future<void>.value();

  Future<void> flushPending() {
    _debounceTimer?.cancel();
    final position = _pendingPosition;
    final bookId = _currentBookId;
    final fileId = _currentFileId;
    if (position == null || bookId == null || fileId == null) {
      return _remoteWrites;
    }
    // Clear before awaiting; a relocation during the network request remains
    // pending, and queued snapshots reach the server in reading order.
    _pendingPosition = null;
    _remoteWrites = _remoteWrites.then((_) async {
      try {
        await repository.savePosition(
          bookId: bookId, fileId: fileId, position: position);
      } catch (e) {
        debugPrint('Failed to save debounced position: $e');
      }
    });
    return _remoteWrites;
  }

  void dispose() {
    flushPending();
  }
}
