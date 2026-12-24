import 'dart:io' hide BytesBuilder;
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import '../../../../core/network/api_config.dart';
import '../../../../core/storage/local_book_store.dart';
import '../../../../core/storage/local_book_store_factory.dart';
import '../../../../core/account_preferences.dart';
import '../../../offline/services/download_manager.dart';

class ReaderFileService {
  static const MethodChannel _safChannel =
      MethodChannel('reading_sanctuary/saf');

  final String baseUrl;
  final String? Function() tokenProvider;
  final DownloadManager? downloadManager;
  final bool localOnly;

  ReaderFileService({
    String? baseUrl,
    required this.tokenProvider,
    this.downloadManager,
    bool? localOnly,
  })  : localOnly = localOnly ?? false,
        baseUrl = baseUrl ?? ApiConfig.baseUrl;

  static final Map<String, Future<Uint8List>> _activeDownloads = {};

  /// Returns an existing local filesystem path if the document is already stored
  /// on disk (downloaded offline or linked in-place in an original device folder),
  /// allowing PDF/EPUB readers to stream pages directly without loading full bytes into RAM.
  Future<String?> resolveLocalFilePath({
    required String bookId,
    required String fileId,
  }) async {
    if (kIsWeb) return null;
    if (downloadManager != null) {
      final path = downloadManager!.getLocalFilePath(fileId);
      if (path != null && await File(path).exists()) {
        return path;
      }
    }
    if (!fileId.startsWith('content://')) {
      try {
        final directFile = File(AccountPreferences.isScoped
            ? await (await AccountPreferences.getInstance())
                .resolveMediaPath(fileId)
            : fileId);
        if (await directFile.exists()) {
          return directFile.path;
        }
      } catch (_) {}
    }
    return null;
  }

  Future<Uint8List> loadFileBytes({
    required String bookId,
    required String fileId,
  }) async {
    final owner = AccountPreferences.isScoped
        ? (await AccountPreferences.getInstance()).accountId
        : null;
    final key = '$owner:$bookId:$fileId';
    if (_activeDownloads.containsKey(key)) {
      debugPrint('ReaderFileService: Joining in-flight download for $key');
      return _activeDownloads[key]!;
    }

    final future = _loadFileBytesInternal(bookId: bookId, fileId: fileId);
    _activeDownloads[key] = future;
    try {
      return await future;
    } finally {
      _activeDownloads.remove(key);
    }
  }

  Future<Uint8List> _loadFileBytesInternal({
    required String bookId,
    required String fileId,
  }) async {
    if (bookId.trim().isEmpty || fileId.trim().isEmpty) {
      throw ArgumentError(
        'Both bookId and fileId are required to open a document.',
      );
    }

    // Browser-local editions use the canonical file ID, scoped to the account.
    if (kIsWeb && AccountPreferences.isScoped) {
      final account = (await AccountPreferences.getInstance()).accountId;
      if (account == null || account.isEmpty) throw StateError('Account unavailable.');
      final store = createBrowserBookStore();
      if (store != null) {
        final key = LocalBookKey(accountId: account, editionId: fileId);
        if (await store.availability(key) == LocalBookAvailability.available) {
          final bytes = BytesBuilder(copy: false);
          await for (final chunk in store.read(key)) {
            bytes.add(chunk);
          }
          return bytes.takeBytes();
        }
      }
    }

    // 1. Check offline storage first.
    if (downloadManager != null) {
      final localBytes = await downloadManager!.getLocalFileBytes(fileId);

      if (localBytes != null && localBytes.isNotEmpty) {
        debugPrint(
          'ReaderFileService: Loaded $fileId from offline storage.',
        );

        return localBytes;
      }
    }

    // 1b. Check direct physical file on disk (e.g. if fileId is a path or local file)
    if (!fileId.startsWith('content://')) {
      try {
        final directFile = File(AccountPreferences.isScoped
            ? await (await AccountPreferences.getInstance())
                .resolveMediaPath(fileId)
            : fileId);
        if (await directFile.exists()) {
          final bytes = await directFile.readAsBytes();
          if (bytes.isNotEmpty) {
            debugPrint(
                'ReaderFileService: Loaded direct file from disk ($fileId)');
            return bytes;
          }
        }
      } catch (_) {}
    } else {
      // 1c. Read Android SAF content:// URI directly without duplicating the file
      final safBytes = await _readSafUriBytes(fileId);
      if (safBytes != null && safBytes.isNotEmpty) {
        debugPrint('ReaderFileService: Streamed SAF URI directly ($fileId)');
        return safBytes;
      }
    }

    if (bookId.startsWith('local_') ||
        fileId.startsWith('/') ||
        fileId.startsWith('content://')) {
      throw const FileSystemException(
        'Booklynn could not open this local file. Check that it still exists and that storage access is allowed.',
      );
    }

    if (kIsWeb || localOnly) {
      throw const FileSystemException(
        'This book has no available file on this device. Import or relink your local copy from Library.',
      );
    }

    // 2. Retrieve authentication token.
    final token = tokenProvider();

    if (token == null || token.isEmpty) {
      throw Exception(
        'Your session has expired. Please sign in again.',
      );
    }

    final headers = <String, String>{
      'Accept': 'application/octet-stream',
      'Authorization': 'Bearer $token',
    };

    // 3. Request the exact file ID.
    final url = Uri.parse(
      '$baseUrl/books/$bookId/files/$fileId',
    );

    debugPrint('ReaderFileService: Downloading $url');

    final response = await http
        .get(
          url,
          headers: headers,
        )
        .timeout(const Duration(minutes: 3));

    // 4. Successful download.
    if (response.statusCode == 200) {
      if (response.bodyBytes.isEmpty) {
        throw Exception(
          'The requested document is empty.',
        );
      }

      debugPrint(
        'ReaderFileService: Download successful. '
        'Bytes: ${response.bodyBytes.length}',
      );

      return response.bodyBytes;
    }

    // 5. Report meaningful errors.
    if (response.statusCode == 401) {
      throw Exception(
        'Your session is unauthorized. Please sign in again.',
      );
    }

    if (response.statusCode == 403) {
      throw Exception(
        'You do not have permission to access this file.',
      );
    }

    if (response.statusCode == 404) {
      throw Exception(
        'The requested book file was not found. '
        'Please verify that the file is attached to this book '
        'and exists in backend storage.',
      );
    }

    throw Exception(
      'Failed to download document. '
      'HTTP ${response.statusCode}: ${response.body}',
    );
  }

  Future<Uint8List?> _readSafUriBytes(String uri) async {
    if (kIsWeb || !Platform.isAndroid) return null;
    String? sessionId;
    try {
      sessionId = await _safChannel.invokeMethod<String>(
        'openDocumentStream',
        {'uri': uri},
      );
      if (sessionId == null || sessionId.isEmpty) return null;
      final builder = BytesBuilder(copy: false);
      while (true) {
        final chunk = await _safChannel.invokeMethod<Uint8List>(
          'readDocumentStreamChunk',
          {'sessionId': sessionId, 'length': 65536},
        );
        if (chunk == null || chunk.isEmpty) break;
        builder.add(chunk);
      }
      return builder.takeBytes();
    } catch (_) {
      return null;
    } finally {
      if (sessionId != null && sessionId.isNotEmpty) {
        try {
          await _safChannel
              .invokeMethod('closeDocumentStream', {'sessionId': sessionId});
        } catch (_) {}
      }
    }
  }
}
