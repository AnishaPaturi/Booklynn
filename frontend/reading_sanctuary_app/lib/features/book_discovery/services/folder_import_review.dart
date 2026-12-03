import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:reading_sanctuary_app/core/account_preferences.dart';

import '../../../shared/services/providers.dart';
import '../../../shared/models/book.dart';
import '../../library/data/services/local_book_import_service.dart';
import '../../library/presentation/providers/book_upload_provider.dart';
import '../models/discovered_file.dart';
import '../providers/book_discovery_providers.dart';
import 'local_device_books_service.dart';

const _reviewKey = 'booklynn_auto_imported_folder_revisions_v1';

String _revision(DiscoveredFile file) {
  final modified =
      file.hasReliableMetadata ? file.lastModified.millisecondsSinceEpoch : 0;
  return '${file.pathOrUri}|${file.sizeBytes}|$modified';
}

/// Imports new documents from folders the user registered for scanning.
Future<void> importFolderBooks(
  BuildContext context,
  WidgetRef ref, {
  required bool Function() canImport,
  bool useBackgroundSnapshot = false,
}) async {
  if (!usesAndroidLocalLibrary || !canImport()) return;
  final scanner = ref.read(bookScannerServiceProvider);
  if (scanner.isScanning) return;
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
  final files = await scanner.scanAllFolders(
    useBackgroundSnapshot: useBackgroundSnapshot,
  );

  for (final file in files) {
    if (!canImport() || !context.mounted) return;
    if (file.sizeBytes <= 0 ||
        !BookFileFormat.values.any(
            (format) => format.extensionName == file.extension.toLowerCase())) {
      continue;
    }
    final revision = _revision(file);
    if (reviewed.contains(revision)) continue;

    if (keys.contains(file.pathOrUri) ||
        (sizes.contains(file.sizeBytes) &&
            keys.contains('sha256:${await hasher.computeChecksum(file)}'))) {
      reviewed.add(revision);
      await prefs.setStringList(_reviewKey, reviewed.toList());
      continue;
    }
    if (!context.mounted || !canImport()) return;

    String? importId;
    try {
      final selected = await streamService.createSelectedBookFile(file);
      final metadata = await importer.uploadBook(selected);
      importId = metadata.uploadId!;
      if (!context.mounted || !canImport()) return;
      final book = await importer.confirmBook(
        uploadId: importId,
        metadata: metadata,
        readingStatus: 'wantToRead',
      );
      for (final attachment in book.files) {
        sizes.add(attachment.fileSize);
        keys.add(attachment.storageKey);
      }
      reviewed.add(revision);
      await prefs.setStringList(_reviewKey, reviewed.toList());
      if (context.mounted) ref.invalidate(booksProvider);
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text(
                  'Could not import ${file.name}. The next scan will retry.')),
        );
      }
    } finally {
      if (importId != null) await importer.discard(importId);
    }
  }
}
