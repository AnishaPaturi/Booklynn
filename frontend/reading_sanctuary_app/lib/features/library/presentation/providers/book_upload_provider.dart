import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:reading_sanctuary_app/features/authentication/presentation/providers/auth_provider.dart';

import '../../../../core/account_preferences.dart';
import '../../../../core/network/api_config.dart';
import '../../../../core/network/api_exception.dart';
import '../../../book_discovery/services/local_device_books_service.dart';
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
  final bool onDevice;

  const BookUploadState({
    this.status = BookUploadStatus.idle,
    this.selectedFile,
    this.uploadProgress = 0.0,
    this.uploadId,
    this.metadata,
    this.errorMessage,
    this.savedBook,
    this.onDevice = false,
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
    bool? onDevice,
  }) {
    return BookUploadState(
      status: status ?? this.status,
      selectedFile: selectedFile ?? this.selectedFile,
      uploadProgress: uploadProgress ?? this.uploadProgress,
      uploadId: uploadId ?? this.uploadId,
      metadata: metadata ?? this.metadata,
      errorMessage: clearError ? null : errorMessage ?? this.errorMessage,
      savedBook: savedBook ?? this.savedBook,
      onDevice: onDevice ?? this.onDevice,
    );
  }
}

final bookFilePickerServiceProvider = Provider<BookFilePickerService>((ref) {
  return BookFilePickerService();
});

final bookUploadServiceProvider = Provider<BookUploadService>((ref) {
  final owner = ref.watch(authNotifierProvider.select((state) => state.user?.id));
  if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
    return LocalBookImportService(
      books: LocalDeviceBooksService(
        preferences: () => AccountPreferences.forAccount(owner),
      ),
      directory: () async {
        final root = await getApplicationSupportDirectory();
        final scope = owner ?? 'signed-out';
        if (!RegExp(r'^[a-zA-Z0-9_-]+
  }
  final apiClient = ref.watch(apiClientProvider);
  return BookUploadService(apiClient: apiClient);
});

/// Only cloud-enabled iOS exposes this opt-in local import path. Bind the
/// fallback's records to the account that started the import.
final deviceBookImportServiceProvider =
    Provider<LocalBookImportService?>((ref) {
  if (ref.watch(bookUploadServiceProvider) is LocalBookImportService) return null;
  if (!ApiConfig.iosCloudLibrary) return null;
  final owner =
      ref.watch(authNotifierProvider.select((state) => state.user?.id));
  if (owner == null) return null;
  return LocalBookImportService(
    books: LocalDeviceBooksService(
      preferences: () => AccountPreferences.forAccount(owner),
    ),
  );
});

final bookUploadProvider =
    StateNotifierProvider<BookUploadNotifier, BookUploadState>((ref) {
  final pickerService = ref.watch(bookFilePickerServiceProvider);
  final uploadService = ref.watch(bookUploadServiceProvider);
  return BookUploadNotifier(
    pickerService: pickerService,
    uploadService: uploadService,
    deviceService: ref.watch(deviceBookImportServiceProvider),
    ref: ref,
  );
});

class BookUploadNotifier extends StateNotifier<BookUploadState> {
  final BookFilePickerService _pickerService;
  final BookUploadService _uploadService;
  final LocalBookImportService? _deviceService;
  BookUploadService get _activeService =>
      state.onDevice && _uploadService is! LocalBookImportService
          ? _deviceService ?? _uploadService : _uploadService;
  final Ref _ref;
  int _operation = 0;

  bool _isCurrent(int operation) => mounted && _operation == operation;

  BookUploadNotifier({
    required BookFilePickerService pickerService,
    required BookUploadService uploadService,
    LocalBookImportService? deviceService,
    required Ref ref,
  })  : _pickerService = pickerService,
        _uploadService = uploadService,
        _deviceService = deviceService,
        _ref = ref,
        super(const BookUploadState());

  Future<void> pickAndScanBook({bool onDevice = false}) async {
    await _pickAndScanBook(onDevice: onDevice);
  }

  /// A stalled request must never prevent a local import. Prefer a replayable
  /// picker path or bytes; if only a consumed stream remains, pick again.
  Future<void> importOnDevice() async {
    if (_deviceService == null ||
        (state.onDevice && state.status == BookUploadStatus.saving) ||
        state.status == BookUploadStatus.selecting) return;
    final selected = state.onDevice ? null : state.selectedFile;
    // Invalidate any late cloud progress/result before switching services.
    reset();
    final operation = _operation;
    final reusable = selected != null &&
        (selected.hasBytes ||
            (selected.hasPath && await File(selected.path!).exists()));
    if (!_isCurrent(operation)) return;
    await _pickAndScanBook(
        onDevice: true, selected: reusable ? selected : null);
  }

  Future<void> _pickAndScanBook({
    required bool onDevice,
    SelectedBookFile? selected,
  }) async {
    if (state.status == BookUploadStatus.selecting ||
        state.status == BookUploadStatus.uploading ||
        state.status == BookUploadStatus.extracting ||
        state.status == BookUploadStatus.saving) {
      return;
    }
    final previous = state;
    final previousService = _activeService;
    final service = onDevice && _uploadService is! LocalBookImportService
        ? _deviceService ?? _uploadService : _uploadService;
    if (service == null) return;
    final operation = ++_operation;
    try {
      state = state.copyWith(
        status: BookUploadStatus.selecting,
        clearError: true,
      );

      final file = selected ?? await _pickerService.pickBookFile();
      if (!_isCurrent(operation)) return;
      if (file == null) {
        state = previous.status == BookUploadStatus.readyForReview
            ? previous
            : const BookUploadState();
        return;
      }

      final previousUploadId = previous.uploadId;
      if (previousService is LocalBookImportService &&
          previousUploadId != null) {
        unawaited(
          previousService.discard(previousUploadId),
        );
      }
      state = BookUploadState(
        status: BookUploadStatus.uploading,
        selectedFile: file,
        uploadProgress: 0,
        onDevice: onDevice,
      );

      final metadata = await service.uploadBook(
        file,
        onProgress: (sent, total) {
          if (_isCurrent(operation) && total > 0) {
            final progress = (sent / total).clamp(0.0, 0.95);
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

      final confirmedBook = await _activeService.confirmBook(
        uploadId: uploadId,
        metadata: metadata,
        readingStatus: readingStatus,
        existingBookId: existingBookId,
      );

      if (!_isCurrent(operation)) return null;

      // The backend has already saved the book.
      // Refresh the server-backed Library state.
      // Do not create another book using addBook().
      if (_activeService is LocalBookImportService) {
        _ref.read(booksProvider.notifier).publishLocalImport(confirmedBook);
      }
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

  @override
  void dispose() {
    if (state.status == BookUploadStatus.uploading ||
        state.status == BookUploadStatus.extracting) {
      _activeService.cancelUpload();
    }
    super.dispose();
  }

  void reset() {
    ++_operation;
    final service = _activeService;
    if (state.status == BookUploadStatus.uploading ||
        state.status == BookUploadStatus.extracting) {
      service.cancelUpload();
    }
    final id = state.uploadId;
    if (service is LocalBookImportService && id != null) {
      unawaited(service.discard(id));
    }
    state = const BookUploadState();
  }
}
).hasMatch(scope)) {
          throw StateError('Invalid account storage scope');
        }
        return Directory('${root.path}/accounts/$scope');
      },
    );
  }
  final apiClient = ref.watch(apiClientProvider);
  return BookUploadService(apiClient: apiClient);
});

/// Only cloud-enabled iOS exposes this opt-in local import path. Bind the
/// fallback's records to the account that started the import.
final deviceBookImportServiceProvider =
    Provider<LocalBookImportService?>((ref) {
  if (ref.watch(bookUploadServiceProvider) is LocalBookImportService) return null;
  if (!ApiConfig.iosCloudLibrary) return null;
  final owner =
      ref.watch(authNotifierProvider.select((state) => state.user?.id));
  if (owner == null) return null;
  return LocalBookImportService(
    books: LocalDeviceBooksService(
      preferences: () => AccountPreferences.forAccount(owner),
    ),
  );
});

final bookUploadProvider =
    StateNotifierProvider<BookUploadNotifier, BookUploadState>((ref) {
  final pickerService = ref.watch(bookFilePickerServiceProvider);
  final uploadService = ref.watch(bookUploadServiceProvider);
  return BookUploadNotifier(
    pickerService: pickerService,
    uploadService: uploadService,
    deviceService: ref.watch(deviceBookImportServiceProvider),
    ref: ref,
  );
});

class BookUploadNotifier extends StateNotifier<BookUploadState> {
  final BookFilePickerService _pickerService;
  final BookUploadService _uploadService;
  final LocalBookImportService? _deviceService;
  BookUploadService get _activeService =>
      state.onDevice && _uploadService is! LocalBookImportService
          ? _deviceService ?? _uploadService : _uploadService;
  final Ref _ref;
  int _operation = 0;

  bool _isCurrent(int operation) => mounted && _operation == operation;

  BookUploadNotifier({
    required BookFilePickerService pickerService,
    required BookUploadService uploadService,
    LocalBookImportService? deviceService,
    required Ref ref,
  })  : _pickerService = pickerService,
        _uploadService = uploadService,
        _deviceService = deviceService,
        _ref = ref,
        super(const BookUploadState());

  Future<void> pickAndScanBook({bool onDevice = false}) async {
    await _pickAndScanBook(onDevice: onDevice);
  }

  /// A stalled request must never prevent a local import. Prefer a replayable
  /// picker path or bytes; if only a consumed stream remains, pick again.
  Future<void> importOnDevice() async {
    if (_deviceService == null ||
        (state.onDevice && state.status == BookUploadStatus.saving) ||
        state.status == BookUploadStatus.selecting) return;
    final selected = state.onDevice ? null : state.selectedFile;
    // Invalidate any late cloud progress/result before switching services.
    reset();
    final operation = _operation;
    final reusable = selected != null &&
        (selected.hasBytes ||
            (selected.hasPath && await File(selected.path!).exists()));
    if (!_isCurrent(operation)) return;
    await _pickAndScanBook(
        onDevice: true, selected: reusable ? selected : null);
  }

  Future<void> _pickAndScanBook({
    required bool onDevice,
    SelectedBookFile? selected,
  }) async {
    if (state.status == BookUploadStatus.selecting ||
        state.status == BookUploadStatus.uploading ||
        state.status == BookUploadStatus.extracting ||
        state.status == BookUploadStatus.saving) {
      return;
    }
    final previous = state;
    final previousService = _activeService;
    final service = onDevice && _uploadService is! LocalBookImportService
        ? _deviceService ?? _uploadService : _uploadService;
    if (service == null) return;
    final operation = ++_operation;
    try {
      state = state.copyWith(
        status: BookUploadStatus.selecting,
        clearError: true,
      );

      final file = selected ?? await _pickerService.pickBookFile();
      if (!_isCurrent(operation)) return;
      if (file == null) {
        state = previous.status == BookUploadStatus.readyForReview
            ? previous
            : const BookUploadState();
        return;
      }

      final previousUploadId = previous.uploadId;
      if (previousService is LocalBookImportService &&
          previousUploadId != null) {
        unawaited(
          previousService.discard(previousUploadId),
        );
      }
      state = BookUploadState(
        status: BookUploadStatus.uploading,
        selectedFile: file,
        uploadProgress: 0,
        onDevice: onDevice,
      );

      final metadata = await service.uploadBook(
        file,
        onProgress: (sent, total) {
          if (_isCurrent(operation) && total > 0) {
            final progress = (sent / total).clamp(0.0, 0.95);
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

      final confirmedBook = await _activeService.confirmBook(
        uploadId: uploadId,
        metadata: metadata,
        readingStatus: readingStatus,
        existingBookId: existingBookId,
      );

      if (!_isCurrent(operation)) return null;

      // The backend has already saved the book.
      // Refresh the server-backed Library state.
      // Do not create another book using addBook().
      if (state.onDevice) {
        _ref.read(booksProvider.notifier).publishLocalImport(confirmedBook);
      }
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

  @override
  void dispose() {
    if (state.status == BookUploadStatus.uploading ||
        state.status == BookUploadStatus.extracting) {
      _activeService.cancelUpload();
    }
    super.dispose();
  }

  void reset() {
    ++_operation;
    final service = _activeService;
    if (state.status == BookUploadStatus.uploading ||
        state.status == BookUploadStatus.extracting) {
      service.cancelUpload();
    }
    final id = state.uploadId;
    if (service is LocalBookImportService && id != null) {
      unawaited(service.discard(id));
    }
    state = const BookUploadState();
  }
}
