import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:reading_sanctuary_app/features/authentication/presentation/providers/auth_provider.dart';

import '../../../../core/network/api_exception.dart';
import '../../../../core/network/network_providers.dart';
import '../../../../shared/models/book.dart';
import '../../../../shared/services/providers.dart';
import '../../data/models/book_metadata.dart';
import '../../data/models/selected_book_file.dart';
import '../../data/services/book_file_picker_service.dart';
import '../../data/services/book_upload_service.dart';
import '../../data/services/local_book_import_service.dart';

enum BookUploadStatus {
  idle,
  selecting,
  uploading,
  extracting,
  readyForReview,
  saving,
  success,
  error,
}

class BookUploadState {
  final BookUploadStatus status;
  final SelectedBookFile? selectedFile;
  final double uploadProgress;
  final String? uploadId;
  final BookMetadata? metadata;
  final String? errorMessage;
  final Book? savedBook;

  const BookUploadState({
    this.status = BookUploadStatus.idle,
    this.selectedFile,
    this.uploadProgress = 0.0,
    this.uploadId,
    this.metadata,
    this.errorMessage,
    this.savedBook,
  });

  BookUploadState copyWith({
    BookUploadStatus? status,
    SelectedBookFile? selectedFile,
    double? uploadProgress,
    String? uploadId,
    BookMetadata? metadata,
    String? errorMessage,
    bool clearError = false,
    Book? savedBook,
  }) {
    return BookUploadState(
      status: status ?? this.status,
      selectedFile: selectedFile ?? this.selectedFile,
      uploadProgress: uploadProgress ?? this.uploadProgress,
      uploadId: uploadId ?? this.uploadId,
      metadata: metadata ?? this.metadata,
      errorMessage: clearError ? null : errorMessage ?? this.errorMessage,
      savedBook: savedBook ?? this.savedBook,
    );
  }
}

final bookFilePickerServiceProvider = Provider<BookFilePickerService>((ref) {
  return BookFilePickerService();
});

final bookUploadServiceProvider = Provider<BookUploadService>((ref) {
  final isAuthenticated = ref.watch(
    authNotifierProvider.select((state) => state.isAuthenticated),
  );
  if (!isAuthenticated && usesMobileLocalLibrary) {
    return LocalBookImportService();
  }
  final apiClient = ref.watch(apiClientProvider);
  return BookUploadService(apiClient: apiClient);
});

final bookUploadProvider =
    StateNotifierProvider<BookUploadNotifier, BookUploadState>((ref) {
  final pickerService = ref.watch(bookFilePickerServiceProvider);
  final uploadService = ref.watch(bookUploadServiceProvider);
  return BookUploadNotifier(
    pickerService: pickerService,
    uploadService: uploadService,
    ref: ref,
  );
});

class BookUploadNotifier extends StateNotifier<BookUploadState> {
  final BookFilePickerService _pickerService;
  final BookUploadService _uploadService;
  final Ref _ref;
  int _operation = 0;

  bool _isCurrent(int operation) => mounted && _operation == operation;

  BookUploadNotifier({
    required BookFilePickerService pickerService,
    required BookUploadService uploadService,
    required Ref ref,
  })  : _pickerService = pickerService,
        _uploadService = uploadService,
        _ref = ref,
        super(const BookUploadState());

  Future<void> pickAndScanBook() async {
    if (state.status == BookUploadStatus.selecting ||
        state.status == BookUploadStatus.uploading ||
        state.status == BookUploadStatus.extracting ||
        state.status == BookUploadStatus.saving) {
      return;
    }
    final previous = state;
    final operation = ++_operation;
    try {
      state = state.copyWith(
        status: BookUploadStatus.selecting,
        clearError: true,
      );

      final file = await _pickerService.pickBookFile();
      if (!_isCurrent(operation)) return;
      if (file == null) {
        state = previous.status == BookUploadStatus.readyForReview
            ? previous
            : const BookUploadState();
        return;
      }

      final previousUploadId = previous.uploadId;
      if (_uploadService is LocalBookImportService &&
          previousUploadId != null) {
        unawaited(
          _uploadService.discard(previousUploadId),
        );
      }
      state = BookUploadState(
        status: BookUploadStatus.uploading,
        selectedFile: file,
        uploadProgress: 0.1,
      );

      final metadata = await _uploadService.uploadBook(
        file,
        onProgress: (sent, total) {
          if (_isCurrent(operation) && total > 0) {
            final progress = (sent / total).clamp(0.1, 0.95);
            state = state.copyWith(
              uploadProgress: progress,
              status: sent >= total
                  ? BookUploadStatus.extracting
                  : BookUploadStatus.uploading,
            );
          }
        },
      );

      if (!_isCurrent(operation)) {
        final service = _uploadService;
        if (service is LocalBookImportService && metadata.uploadId != null) {
          await service.discard(metadata.uploadId!);
        }
        return;
      }
      state = state.copyWith(
        status: BookUploadStatus.readyForReview,
        uploadProgress: 1.0,
        uploadId: metadata.uploadId,
        metadata: metadata,
      );
    } catch (e) {
      if (!_isCurrent(operation)) return;
      state = state.copyWith(
        status: BookUploadStatus.error,
        errorMessage: e is ApiException
            ? e.message
            : e.toString().replaceFirst(RegExp(r'^Exception:\s*'), ''),
      );
    }
  }

  void updateMetadata(BookMetadata updated) {
    state = state.copyWith(metadata: updated);
  }

  Future<Book?> confirmAndSaveBook({
    required String readingStatus,
    String? existingBookId,
  }) async {
    if (state.status == BookUploadStatus.saving) return null;
    final uploadId = state.uploadId;
    final metadata = state.metadata;

    if (uploadId == null || metadata == null) {
      state = state.copyWith(
        status: BookUploadStatus.error,
        errorMessage: 'Missing upload session information to confirm.',
      );
      return null;
    }

    final operation = ++_operation;
    try {
      state = state.copyWith(status: BookUploadStatus.saving, clearError: true);

      final confirmedBook = await _uploadService.confirmBook(
        uploadId: uploadId,
        metadata: metadata,
        readingStatus: readingStatus,
        existingBookId: existingBookId,
      );

      if (!_isCurrent(operation)) return null;

      // The backend has already saved the book.
      // Refresh the server-backed Library state.
      // Do not create another book using addBook().
      _ref.invalidate(booksProvider);

      state = state.copyWith(
        status: BookUploadStatus.success,
        savedBook: confirmedBook,
      );

      return confirmedBook;
    } catch (e) {
      if (!_isCurrent(operation)) return null;
      state = state.copyWith(
        status: BookUploadStatus.readyForReview,
        errorMessage: e is ApiException
            ? e.message
            : e.toString().replaceFirst(RegExp(r'^Exception:\s*'), ''),
      );
      return null;
    }
  }

  void reset() {
    ++_operation;
    final service = _uploadService;
    final id = state.uploadId;
    if (service is LocalBookImportService && id != null) {
      unawaited(service.discard(id));
    }
    state = const BookUploadState();
  }
}
