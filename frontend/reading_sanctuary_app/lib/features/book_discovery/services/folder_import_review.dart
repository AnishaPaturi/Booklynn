import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:reading_sanctuary_app/core/account_preferences.dart';

import '../../../core/network/api_exception.dart';
import '../../../shared/services/providers.dart';
import '../../library/data/services/book_upload_service.dart';
import '../../../shared/models/book.dart';
import '../../library/data/services/local_book_import_service.dart';
import '../../library/presentation/providers/book_upload_provider.dart';
import '../models/discovered_file.dart';
import '../providers/book_discovery_providers.dart';
import 'local_device_books_service.dart';
import 'file_signature_validator.dart';

const _reviewKey = 'booklynn_auto_imported_folder_revisions_v1';

String _revision(DiscoveredFile file) {
  final modified =
      file.hasReliableMetadata ? file.lastModified.millisecondsSinceEpoch : 0;
  return '${file.pathOrUri}|${file.sizeBytes}|$modified';
}

/// Imports new documents from folders the user registered for scanning.
Future<void> importFolderBooks(
  Ref ref, {
  required bool Function() canImport,
  bool useBackgroundSnapshot = false,
  required void Function(String? message) onProgress,
}) async {
  if (!usesMobileLocalLibrary || !canImport()) return;
  final scanner = ref.read(bookScannerServiceProvider);
  if (scanner.isScanning) return;
  final platformScanner = ref.read(folderManagerServiceProvider).scanner;
  final importer = ref.read(bookUploadServiceProvider);
  if (importer is! LocalBookImportService) return;
  final streamService = ref.read(platformFileStreamServiceProvider);
  final hasher = ref.read(fileChecksumServiceProvider);
  final existing = (await LocalDeviceBooksService().getAllStoredLocalBooks())
      .expand((book) => book.files)
      .toList();
  final sizes = existing.map((file) => file.fileSize).toSet();
  final keys = existing.map((file) => file.storageKey).toSet();
  final prefs = await AccountPreferences.getInstance();
  final reviewed = (prefs.getStringList(_reviewKey) ?? []).toSet();
  hasher.startNewSession();
  onProgress('Scanning folders…');
  final files = List.of(await scanner.scanAllFolders(
    useBackgroundSnapshot: useBackgroundSnapshot,
  ))
    ..sort((a, b) => a.sizeBytes.compareTo(b.sizeBytes));

  final scanError = scanner.lastError;
  final failures = <String>[];
  var imported = 0;
  var failed = 0;
  final oversized = <String>[];
  for (final file in files) {
    if (!canImport()) return;
    if (file.sizeBytes <= 0 ||
        !BookFileFormat.values.any(
            (format) => format.extensionName == file.extension.toLowerCase())) {
      continue;
    }
    final revision = _revision(file);
    if (file.hasReliableMetadata && reviewed.contains(revision)) continue;

    if (keys.contains(file.pathOrUri) ||
        (sizes.contains(file.sizeBytes) &&
            keys.contains('sha256:${await hasher.computeChecksum(file)}'))) {
      reviewed.add(revision);
      await prefs.setStringList(_reviewKey, reviewed.toList());
      continue;
    }
    if (!canImport()) return;

    String? importId;
    try {
      checkBookUploadSize(file.name, file.sizeBytes);
      onProgress('Importing ${file.name}… You can leave this page.');
      final header = file.headerBytes ??
          await platformScanner.readFileHeader(file.pathOrUri, maxBytes: 12);
      if (file.pathOrUri.startsWith('ios-folder://') &&
          (header == null || header.isEmpty)) {
        throw StateError('File is unreadable. Check access or download it in Files.');
      }
      final invalid = FileSignatureValidator.validateSignature(
          file.extension, header, file.sizeBytes);
      if (invalid != null) throw FormatException(invalid);
      if (!canImport()) return;
      final selected = await streamService.createSelectedBookFile(file);
      final metadata = await importer.uploadBook(selected);
      importId = metadata.uploadId!;
      if (!canImport()) return;
      final book = await importer.confirmBook(
        uploadId: importId,
        metadata: metadata,
        readingStatus: 'wantToRead',
        notifyImported: false,
      );
      for (final attachment in book.files) {
        sizes.add(attachment.fileSize);
        keys.add(attachment.storageKey);
      }
      reviewed.add(revision);
      await prefs.setStringList(_reviewKey, reviewed.toList());
      imported++;
    } on PayloadTooLargeException {
      oversized.add(file.name);
    } catch (error) {
      failed++;
      failures.add('${file.name}: $error');
      debugPrint('Folder import failed for ${file.name}: $error');
    } finally {
      if (importId != null) {
        try {
          await importer.discard(importId);
        } catch (error) {
          debugPrint('Folder import cleanup failed: $error');
        }
      }
    }
  }
  if (!canImport()) return;
  if (imported > 0) ref.invalidate(booksProvider);
  onProgress([
    '$imported new files imported.',
    if (scanError != null) 'Scan issue: $scanError',
    if (failed > 0) '$failed failed. Scan again to retry.',
    if (failures.isNotEmpty) failures.take(3).join('\n'),
    if (oversized.isNotEmpty)
      'Files exceeding the 1 GiB per-file limit: ${oversized.join(", ")}. '
          'Compress each file to 1 GiB or less, then scan again.',
  ].join(' '));
}
