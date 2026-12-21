import 'package:flutter/services.dart';
import 'package:reading_sanctuary_app/features/authentication/presentation/providers/auth_provider.dart';
import '../../library/data/services/local_book_import_service.dart';
import '../services/local_device_books_service.dart';
import '../services/folder_import_review.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/network/network_providers.dart';
import '../../../../shared/services/providers.dart';
import '../../library/presentation/providers/book_upload_provider.dart';
import '../../settings/presentation/providers/general_settings_provider.dart';
import '../models/batch_import_state.dart';
import '../services/batch_import_service.dart';
import '../services/book_scanner_service.dart';
import '../services/discovery_engine.dart';
import '../services/duplicate_detection_service.dart';
import '../services/file_checksum_service.dart';
import '../services/folder_manager_service.dart';
import '../services/platform/ios_book_scanner.dart';
import '../services/platform_file_stream_service.dart';
import 'batch_import_provider.dart';
import 'book_selection_provider.dart';

final fileChecksumServiceProvider = Provider<FileChecksumService>((ref) {
  return FileChecksumService();
});

final folderManagerServiceProvider =
    ChangeNotifierProvider<FolderManagerService>((ref) {
  ref.watch(authNotifierProvider.select((state) => state.user?.id));
  final scanner = BookScannerService.createDefaultPlatformScanner();
  return FolderManagerService(scanner: scanner);
});

final bookScannerServiceProvider =
    ChangeNotifierProvider<BookScannerService>((ref) {
  final folderManager = ref.watch(folderManagerServiceProvider.notifier);
  final general = ref.watch(generalSettingsProvider);
  return BookScannerService(
    scanner: folderManager.scanner,
    folderManager: folderManager,
  )
    ..includeHiddenDotFiles = general.showHiddenDotFiles
    ..scanArea = general.scanArea;
});

final duplicateDetectionServiceProvider =
    Provider<DuplicateDetectionService>((ref) {
  final apiClient = ref.watch(apiClientProvider);
  final checksumService = ref.watch(fileChecksumServiceProvider);
  final scanner = ref.watch(folderManagerServiceProvider.notifier).scanner;
  final isAuthenticated =
      ref.watch(authNotifierProvider.select((state) => state.isAuthenticated));
  return DuplicateDetectionService(
    apiClient: !isAuthenticated && usesMobileLocalLibrary ? null : apiClient,
    localLibrary: !isAuthenticated && usesMobileLocalLibrary
        ? () async => {
              for (final book
                  in await LocalDeviceBooksService().getAllStoredLocalBooks())
                for (final file in book.files)
                  if (file.storageKey case final key?
                      when key.startsWith('sha256:'))
                    key.substring('sha256:'.length): {
                      'existingBookId': book.id,
                      'existingBookTitle': book.title,
                    },
            }
        : null,
    checksumService: checksumService,
    platformScanner: scanner,
  );
});

final discoveryEngineProvider = ChangeNotifierProvider<DiscoveryEngine>((ref) {
  final scannerService = ref.watch(bookScannerServiceProvider.notifier);
  final duplicateService = ref.watch(duplicateDetectionServiceProvider);
  return DiscoveryEngine(
    scannerService: scannerService,
    duplicateDetectionService: duplicateService,
  );
});

final platformFileStreamServiceProvider =
    Provider<PlatformFileStreamService>((ref) {
  return PlatformFileStreamService();
});

final batchImportServiceProvider = Provider<BatchImportService>((ref) {
  final uploadService = ref.watch(bookUploadServiceProvider);
  final streamService = ref.watch(platformFileStreamServiceProvider);
  return BatchImportService(
    uploadService: uploadService,
    streamService: streamService,
    onLibraryUpdated: () {
      ref.invalidate(booksProvider);
    },
  );
});

final bookSelectionProvider =
    StateNotifierProvider<BookSelectionNotifier, Set<String>>((ref) {
  return BookSelectionNotifier();
});

final batchImportProvider =
    StateNotifierProvider<BatchImportNotifier, BatchImportState>((ref) {
  final service = ref.watch(batchImportServiceProvider);
  return BatchImportNotifier(service: service);
});

final folderImportMessageProvider = StateProvider<String?>((ref) {
  ref.watch(authNotifierProvider.select((state) => state.user?.id));
  return null;
});

/// A single folder job per signed-in account, independent of its caller's page.
final folderImportJobProvider = Provider<
    Future<void> Function({
      bool useBackgroundSnapshot,
    })>((ref) {
  final owner =
      ref.watch(authNotifierProvider.select((state) => state.user?.id));
  var active = true;
  Future<void>? running;
  var rescanRequested = false;
  ref.onDispose(() => active = false);

  Future<void> run(bool useBackgroundSnapshot) async {
    final folders = ref.read(folderManagerServiceProvider);
    final batch = ref.read(batchImportProvider.notifier);
    if (!folders.isInitialized) await folders.initialize();
    if (folders.scanner is IosBookScanner && active) {
      await folders.verifyAllPermissions();
    }
    if (!active || ref.read(batchImportProvider).isImporting) return;
    if (!folders.folders.any((folder) => folder.isAccessible)) {
      if (folders.folders.isNotEmpty) {
        ref.read(folderImportMessageProvider.notifier).state =
            'Folder access unavailable. Reconnect your folder in Files.';
      }
      return;
    }
    final engine = ref.read(discoveryEngineProvider);
    if (ref.read(bookUploadServiceProvider) is LocalBookImportService) {
      await importFolderBooks(ref,
          canImport: () => active,
          onProgress: (message) {
            if (active) {
              ref.read(folderImportMessageProvider.notifier).state = message;
            }
          },
          useBackgroundSnapshot: useBackgroundSnapshot);
      if (active) await engine.runDiscovery(useBackgroundSnapshot: false);
      return;
    }
    ref.read(bookSelectionProvider.notifier).deselectAll();
    final found =
        await engine.runDiscovery(useBackgroundSnapshot: useBackgroundSnapshot);
    if (active && found.any((item) => item.isImportable)) {
      await batch.startImport(found);
    }
  }

  const channel = MethodChannel('reading_sanctuary/saf');
  Future<void> drain(bool useBackgroundSnapshot) async {
    var foregroundStarted = false;
    try {
      do {
        if (usesAndroidLocalLibrary &&
            !useBackgroundSnapshot &&
            !foregroundStarted) {
          foregroundStarted =
              await channel.invokeMethod<bool>('startFolderImportService') ??
                  false;
        }
        rescanRequested = false;
        if (active) await run(useBackgroundSnapshot);
        useBackgroundSnapshot = false;
      } while (active && rescanRequested);
    } finally {
      if (foregroundStarted)
        await channel.invokeMethod<void>('stopFolderImportService');
    }
  }

  return ({bool useBackgroundSnapshot = false}) {
    if (!active || (usesMobileLocalLibrary && owner == null)) {
      return Future.value();
    }
    if (running != null && !useBackgroundSnapshot) rescanRequested = true;
    return running ??= drain(useBackgroundSnapshot).whenComplete(() {
      running = null;
    });
  };
});
