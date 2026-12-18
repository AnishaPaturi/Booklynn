import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import '../../../../core/network/dns_retry.dart';
import 'package:http/http.dart' as http;
import '../../../../core/network/api_client.dart';
import '../../../../core/network/api_config.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../shared/models/book.dart';
import '../models/book_metadata.dart';
import '../models/reconcile_response.dart';
import '../models/selected_book_file.dart';

const bookUploadLimitBytes = 1024 * 1024 * 1024;

void checkBookUploadSize(String fileName, int size) {
  if (size > bookUploadLimitBytes) {
    throw PayloadTooLargeException(
      '"$fileName" exceeds the 1 GiB per-file limit. Compress it to 1 GiB or less, then upload it again.',
    );
  }
}

class BookUploadService {
  static const _chunkedThreshold = 32 * 1024 * 1024;
  final ApiClient _apiClient;
  final http.Client _httpClient;

  BookUploadService({
    required ApiClient apiClient,
    http.Client? httpClient,
  })  : _apiClient = apiClient,
        _httpClient = httpClient ?? http.Client();

  /// Stage 1: Upload a book file (PDF, EPUB, MP3, M4B) and scan metadata.
  Future<BookMetadata> uploadBook(
    SelectedBookFile file, {
    void Function(int sent, int total)? onProgress,
  }) async {
    checkBookUploadSize(file.name, file.size);
    final uri = Uri.parse('${_apiClient.baseUrl}/books/upload');
    final request = _ProgressMultipartRequest('POST', uri, onProgress);

    final token = _apiClient.tokenProvider();
    if (token != null && token.isNotEmpty) {
      request.headers['Authorization'] = 'Bearer $token';
    }
    request.headers['Accept'] = 'application/json';
    if (ApiConfig.iosCloudLibrary) {
      request.headers[ApiConfig.iosClientHeader] = 'ios';
    }

    late final http.MultipartFile multipartFile;
    if (!kIsWeb && file.hasPath && File(file.path!).existsSync()) {
      final localFile = File(file.path!);
      if (file.size > _chunkedThreshold) {
        return _uploadInChunks(file, localFile.openRead(), onProgress);
      }
      multipartFile = await http.MultipartFile.fromPath(
        'file',
        file.path!,
        filename: file.name,
      );
    } else {
      if (file.hasStream) {
        // Use stream for large files to avoid loading hundreds of megabytes into memory
        multipartFile = http.MultipartFile(
          'file',
          file.readStream!,
          file.size,
          filename: file.name,
        );
      } else if (file.hasBytes) {
        multipartFile = http.MultipartFile.fromBytes(
          'file',
          file.bytes!,
          filename: file.name,
        );
      } else if (file.hasPath) {
        multipartFile = await http.MultipartFile.fromPath(
          'file',
          file.path!,
          filename: file.name,
        );
      } else {
        throw Exception('Selected file has no readable data, path, or stream.');
      }

      if (file.size > _chunkedThreshold) {
        return _uploadInChunks(file, multipartFile.finalize(), onProgress);
      }
    }
    request.files.add(multipartFile);


    try {
      final streamedResponse =
          await _httpClient.send(request).timeout(ApiConfig.uploadTimeout);
      final responseBody = await streamedResponse.stream
          .bytesToString()
          .timeout(ApiConfig.uploadTimeout);

      if (streamedResponse.statusCode >= 200 &&
          streamedResponse.statusCode < 300) {
        if (responseBody.isEmpty) {
          throw Exception('Empty server response during book upload scan.');
        }
        final Map<String, dynamic> json =
            jsonDecode(responseBody) as Map<String, dynamic>;
        return BookMetadata.fromJson(json);
      } else {
        String errorMessage =
            'Upload failed with status ${streamedResponse.statusCode}';
        try {
          final decoded = jsonDecode(responseBody);
          if (decoded is Map<String, dynamic>) {
            errorMessage = decoded['message']?.toString() ??
                decoded['detail']?.toString() ??
                decoded['error']?.toString() ??
                errorMessage;
          }
        } catch (_) {
          if (responseBody.isNotEmpty) errorMessage = responseBody;
        }

        if (streamedResponse.statusCode == 401) {
          _apiClient.onUnauthorized?.call();
          throw UnauthorizedException(errorMessage);
        } else if (streamedResponse.statusCode == 413) {
          throw PayloadTooLargeException(errorMessage);
        } else if (streamedResponse.statusCode >= 400 &&
            streamedResponse.statusCode < 500) {
          throw BadRequestException(errorMessage);
        } else {
          throw ServerException(errorMessage);
        }
      }
    } on TimeoutException {
      throw const NetworkException(
          'Book upload timed out. Please check your connection and retry.');
    } catch (e) {
      if (e is ApiException) rethrow;
      throw NetworkException('Upload connection failed: ${e.toString()}');
    }
  }

  Future<BookMetadata> _uploadInChunks(
    SelectedBookFile file,
    Stream<List<int>> stream,
    void Function(int, int)? onProgress,
  ) async {
    final token = _apiClient.tokenProvider();
    final session = await _apiClient.post('/books/upload-chunks', body: {
      'fileName': file.name,
      'size': file.size,
    });
    if (session is! Map ||
        session['uploadId'] is! String ||
        session['chunkBytes'] is! int) {
      throw const ServerException(
          'The server could not start the large upload.');
    }

    final uploadId = session['uploadId'] as String;
    final chunkSize = session['chunkBytes'] as int;
    if (chunkSize <= 0 || chunkSize > 8 * 1024 * 1024) {
      throw const ServerException('Invalid large upload chunk size.');
    }
    final endpoint = '/books/upload-chunks/$uploadId';
    var sent = 0;
    Future<void> send(Uint8List bytes) async {
      if (sent + bytes.length > file.size) {
        throw const BadRequestException(
            'The book file changed while uploading.');
      }
      await retryDnsLookup(() async {
        if (_apiClient.tokenProvider() != token) {
          throw const UnauthorizedException(
              'Sync stopped because the account changed.');
        }
        final request = http.MultipartRequest(
          'POST',
          Uri.parse('${_apiClient.baseUrl}$endpoint'),
        );
        if (token != null) request.headers['Authorization'] = 'Bearer $token';
        if (ApiConfig.iosCloudLibrary) {
          request.headers[ApiConfig.iosClientHeader] = 'ios';
        }
        request.fields['offset'] = sent.toString();
        request.files.add(
            http.MultipartFile.fromBytes('file', bytes, filename: 'chunk'));
        final response =
            await _httpClient.send(request).timeout(ApiConfig.uploadTimeout);
        final body =
            await response.stream.bytesToString().timeout(ApiConfig.uploadTimeout);
        if (response.statusCode != 204) {
          String? detail;
          try {
            final json = jsonDecode(body);
            if (json is Map) detail = json['detail']?.toString();
          } on FormatException {
            // An intermediary may return HTML for a rejected request.
          }
          throw ApiException(
            message: detail ??
                'Large book upload failed (HTTP ${response.statusCode}).',
            statusCode: response.statusCode,
          );
        }
      });
      sent += bytes.length;
      onProgress?.call(sent, file.size);
    }

    try {
      final buffer = Uint8List(chunkSize);
      var used = 0;
      await for (final block in stream) {
        var cursor = 0;
        while (cursor < block.length) {
          final count = (block.length - cursor).clamp(0, chunkSize - used);
          buffer.setRange(used, used + count, block, cursor);
          cursor += count;
          used += count;
          if (used == chunkSize) {
            await send(buffer);
            used = 0;
          }
        }
      }
      if (used > 0) await send(Uint8List.sublistView(buffer, 0, used));
      if (sent != file.size) {
        throw const BadRequestException(
            'Could not read the entire book file.');
      }
      if (_apiClient.tokenProvider() != token) {
        throw const UnauthorizedException(
            'Sync stopped because the account changed.');
      }
      final response = await _apiClient.post('$endpoint/finish',
          timeout: ApiConfig.uploadTimeout);
      if (response is! Map<String, dynamic>) {
        throw const ServerException(
            'The server could not prepare the uploaded book.');
      }
      return BookMetadata.fromJson(response);
    } catch (error) {
      if (_apiClient.tokenProvider() == token) {
        unawaited(_apiClient
            .delete(endpoint)
            .then<void>((_) {}, onError: (Object _) {}));
      }
      if (error is ApiException) rethrow;
      throw const NetworkException(
          'The large book upload was interrupted. Please retry sync.');
    }
  }

  /// Stage 2: Confirm edited details and persist to bookshelves.
  Future<Book> confirmBook({
    required String uploadId,
    required BookMetadata metadata,
    required String readingStatus,
    String? existingBookId,
  }) async {
    final payload = {
      'uploadId': uploadId,
      'title': (metadata.title ?? '').trim().isNotEmpty
          ? metadata.title!.trim()
          : 'Untitled Book',
      'author': metadata.author?.trim(),
      'genre': metadata.genre?.trim(),
      'description': metadata.description?.trim(),
      'pages': metadata.pages,
      'readingStatus': readingStatus,
      if (existingBookId != null) 'existingBookId': existingBookId,
    };

    final response = await _apiClient.post(
      '/books/confirm',
      body: payload,
      timeout: ApiConfig.uploadTimeout,
    );

    if (response is Map<String, dynamic>) {
      return Book.fromJson(response);
    }

    throw Exception('Invalid server response when confirming book');
  }

  /// Reconciles client import state with the server after network interruptions or lost responses.
  Future<ReconcileResponse> reconcileUpload({
    String? uploadId,
    required String checksum,
  }) async {
    final queryParams = <String, dynamic>{
      'checksum': checksum,
      if (uploadId != null && uploadId.isNotEmpty) 'uploadId': uploadId,
    };

    final response = await _apiClient.get(
      '/books/reconcile',
      queryParameters: queryParams,
    );

    if (response is Map<String, dynamic>) {
      return ReconcileResponse.fromJson(response);
    }

    return const ReconcileResponse(status: ReconcileStatus.notFound);
  }
}

/// Reports bytes consumed by the HTTP transport, not server persistence.
class _ProgressMultipartRequest extends http.MultipartRequest {
  _ProgressMultipartRequest(super.method, super.url, this.onProgress);
  final void Function(int, int)? onProgress;

  @override
  http.ByteStream finalize() {
    final total = contentLength;
    final source = super.finalize();
    var sent = 0;
    return http.ByteStream(source.map((chunk) {
      sent += chunk.length;
      onProgress?.call(sent, total);
      return chunk;
    }));
  }
}
