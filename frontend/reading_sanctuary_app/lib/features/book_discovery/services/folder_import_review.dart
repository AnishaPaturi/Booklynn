import '../../bookshelf/presentation/widgets/spine_artwork.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:reading_sanctuary_app/core/account_preferences.dart';

import '../../../shared/services/providers.dart';
import '../../library/data/services/local_book_import_service.dart';
import '../../library/presentation/providers/book_upload_provider.dart';
import '../models/discovered_file.dart';
import '../providers/book_discovery_providers.dart';
import 'local_device_books_service.dart';

const _reviewKey = 'booklynn_reviewed_folder_imports_v1';

String _revision(DiscoveredFile file) {
  final modified =
      file.hasReliableMetadata ? file.lastModified.millisecondsSinceEpoch : 0;
  return '${file.pathOrUri}|${file.sizeBytes}|$modified';
}

/// Shows one consent dialog at a time. Import uses the same offline storage
/// as the Library picker; a folder grant only gives scanning permission.
Future<void> reviewFolderImports(
  BuildContext context,
  WidgetRef ref, {
  required bool Function() canPrompt,
  bool useBackgroundSnapshot = false,
}) async {
  if (!usesAndroidLocalLibrary || !canPrompt()) return;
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
    if (!canPrompt() || !context.mounted) return;
    if (file.sizeBytes <= 0 ||
        !const {'pdf', 'epub', 'm4b'}.contains(file.extension.toLowerCase())) {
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
    if (!context.mounted || !canPrompt()) return;

    final approved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Add this book to Library?'),
        content: Text('${file.name}\n${file.formattedSize}'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Skip'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Add to Library'),
          ),
        ],
      ),
    );

    if (approved == null || !context.mounted) return;
    if (approved) {
      String? importId;
      try {
        final selected = await streamService.createSelectedBookFile(file);
        final metadata = await importer.uploadBook(selected);
        importId = metadata.uploadId!;
        final book = await importer.confirmBook(
          uploadId: importId,
          metadata: metadata,
          readingStatus: 'wantToRead',
        );
        if (!context.mounted) return;
        ref.invalidate(booksProvider);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Book added to your offline Library.'),
            action: SnackBarAction(
              label: 'Choose spine',
              onPressed: () => showSpineArtworkDialog(context, ref, book),
            ),
          ),
        );
      } catch (error) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Could not add ${file.name}: $error')),
          );
        }
        return;
      } finally {
        if (importId != null) await importer.discard(importId);
      }
    }

    reviewed.add(revision);
    await prefs.setStringList(_reviewKey, reviewed.toList());
  }
}
