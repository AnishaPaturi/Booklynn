import 'package:flutter_riverpod/flutter_riverpod.dart';

class OpenReaderDocument {
  final String bookId;
  final String fileId;
  final String bookTitle;
  final String fileFormat;
  final double progressPercentage;
  final DateTime openedAt;

  const OpenReaderDocument({
    required this.bookId,
    required this.fileId,
    required this.bookTitle,
    required this.fileFormat,
    this.progressPercentage = 0.0,
    required this.openedAt,
  });

  OpenReaderDocument copyWith({
    double? progressPercentage,
    DateTime? openedAt,
  }) {
    return OpenReaderDocument(
      bookId: bookId,
      fileId: fileId,
      bookTitle: bookTitle,
      fileFormat: fileFormat,
      progressPercentage: progressPercentage ?? this.progressPercentage,
      openedAt: openedAt ?? this.openedAt,
    );
  }
}

class OpenDocumentsNotifier extends StateNotifier<List<OpenReaderDocument>> {
  OpenDocumentsNotifier() : super(const []);

  void registerOpen({
    required String bookId,
    required String fileId,
    required String bookTitle,
    required String fileFormat,
    double progressPercentage = 0.0,
  }) {
    final now = DateTime.now();
    final updated = [
      OpenReaderDocument(
        bookId: bookId,
        fileId: fileId,
        bookTitle: bookTitle,
        fileFormat: fileFormat,
        progressPercentage: progressPercentage,
        openedAt: now,
      ),
      for (final doc in state)
        if (!(doc.bookId == bookId && doc.fileId == fileId)) doc,
    ];
    state = updated.take(12).toList();
  }

  void updateProgress({
    required String bookId,
    required String fileId,
    required double progressPercentage,
  }) {
    state = [
      for (final doc in state)
        if (doc.bookId == bookId && doc.fileId == fileId)
          doc.copyWith(progressPercentage: progressPercentage)
        else
          doc,
    ];
  }

  void closeDocument({required String bookId, required String fileId}) {
    state = state
        .where((doc) => !(doc.bookId == bookId && doc.fileId == fileId))
        .toList();
  }
}

final openDocumentsProvider =
    StateNotifierProvider<OpenDocumentsNotifier, List<OpenReaderDocument>>(
        (ref) {
  return OpenDocumentsNotifier();
});
