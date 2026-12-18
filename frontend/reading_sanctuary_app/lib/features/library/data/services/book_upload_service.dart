import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:uuid/uuid.dart';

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
  http.Client _httpClient;
  final bool _ownsTransport;
  int _transferGeneration = 0;
  static const _requestTimeout = Duration(minutes: 2);

  /// Stop the active upload rather than only dismissing the progress UI.
  /// The service creates a fresh transport for the next upload.
  void cancelUpload() {
    _transferGeneration++;
    if (_ownsTransport) {
      _httpClient.close();
      _httpClient = http.Client();
    }
  }

  void _checkTransfer(int generation, String token) {
    if (generation != _transferGeneration) {
      throw const NetworkException('Book upload cancelled.');
    }
    if (_apiClient.tokenProvider() != token) {
      throw const UnauthorizedException(
          'Upload stopped because the account changed.');
    }
  }

  static bool _transient(Object error) =>
      error is TimeoutException ||
      error is SocketException ||
      error is HttpException ||
      error is http.ClientException ||
      error is NetworkException ||
      error is ApiException &&
          const [408, 502, 503, 504].contains(error.statusCode);

  /// Replay only requests which have a repeatable source and an idempotent
  /// server operation. Reset the owned connection after an interrupted send.
  Future<T> _retryTransfer<T>(
      Future<T> Function() request, int generation, String token) async {
    for (var attempt = 0;; attempt++) {
      _checkTransfer(generation, token);
      try {
        return await request();
      } catch (error) {
        _checkTransfer(generation, token);
        if (attempt >= 2 || !_transient(error)) rethrow;
        if (_ownsTransport) {
          _httpClient.close();
          _httpClient = http.Client();
        }
        await Future<void>.delayed(Duration(milliseconds: 350 * (attempt + 1)));
      }
    }
  }

  BookUploadService({required ApiClient apiClient, http.Client? httpClient})
      : _apiClient = apiClient,
        _httpClient = httpClient ?? http.Client(),
        _ownsTransport = httpClient == null;

  /// Stage 1: Upload a book file (PDF, EPUB, MP3, M4B) and scan metadata.
  Future<BookMetadata> uploadBook(
    SelectedBookFile file, {
    void Function(int sent, int total)? onProgress,
  }) async {
    checkBookUploadSize(file.name, file.size);
    if (file.size <= 0) {
      throw const BadRequestException('The selected book file is empty.');
    }
    final token = _apiClient.tokenProvider();
    if (token == null || token.isEmpty) {
      throw const UnauthorizedException('Sign in before uploading a book.');
    }

    final generation = _transferGeneration;
    try {
      // Native pickers normally return a cached local file (including iCloud
      // documents). If that path is no longer readable, use the picker data
      // instead of trying the same nonexistent path again.
      Stream<List<int>> Function()? openSource;
      var canRetry = false;
      if (!kIsWeb && file.hasPath) {
        final localFile = File(file.path!);
        if (await localFile.exists()) {
          final actualSize = await localFile.length();
          if (actualSize != file.size) {
            throw const BadRequestException(
              'The selected book file changed. Select it again.',
            );
          }
          openSource = localFile.openRead;
          canRetry = true;
        }
      }
      if (openSource == null && file.hasBytes) {
        if (file.bytes!.length != file.size) {
          throw const BadRequestException(
            'The selected book file could not be read completely.',
          );
        }
        openSource = () => Stream.value(file.bytes!);
        canRetry = true;
      }
      if (openSource == null && file.hasStream) {
        openSource = () => file.readStream!;
      }
      final source = openSource;
      if (source == null) {
        throw const BadRequestException(
          'Cannot read the selected book file. Download it to your device and select it again.',
        );
      }

      _checkTransfer(generation, token);
      if (file.size > _chunkedThreshold) {
        return await _uploadInChunks(
            file, source(), onProgress, generation, token);
      }

      Future<BookMetadata> send() async {
        _checkTransfer(generation, token);
        final request = _ProgressMultipartRequest(
          'POST',
          Uri.parse('${_apiClient.baseUrl}/books/upload'),
          onProgress,
        );
        request.headers['Authorization'] = 'Bearer $token';
        request.headers['Accept'] = 'application/json';
        if (ApiConfig.iosCloudLibrary) {
          request.headers[ApiConfig.iosClientHeader] = 'ios';
        }
        request.files.add(
          http.MultipartFile(
            'file',
            _checkedStream(source(), file.size),
            file.size,
            filename: file.name,
          ),
        );
        final streamedResponse =
            await _httpClient.send(request).timeout(_requestTimeout);
        final responseBody = await streamedResponse.stream
            .bytesToString()
            .timeout(_requestTimeout);

        _checkTransfer(generation, token);

        if (streamedResponse.statusCode >= 200 &&
            streamedResponse.statusCode < 300) {
          if (responseBody.isEmpty) {
            throw Exception('Empty server response during book upload scan.');
          }
          final Map<String, dynamic> json =
              jsonDecode(responseBody) as Map<String, dynamic>;
          return _preparedMetadata(json);
        } else {
          String errorMessage =
              'Upload failed with status ${streamedResponse.statusCode}';
          try {
            final decoded = jsonDecode(responseBody);
            if (decoded is Map<String, dynamic>) {
              errorMessage = decoded['detail']?.toString() ??
                  decoded['message']?.toString() ??
                  decoded['error']?.toString() ??
                  errorMessage;
            }
          } catch (_) {
            if (responseBody.isNotEmpty) errorMessage = responseBody;
          }

          if (streamedResponse.statusCode == 401) {
            if (_apiClient.tokenProvider() == token) {
              _apiClient.onUnauthorized?.call();
            }
            throw UnauthorizedException(errorMessage);
          } else if (streamedResponse.statusCode == 400) {
            throw BadRequestException(errorMessage);
          } else if (streamedResponse.statusCode == 403) {
            throw ForbiddenException(errorMessage);
          } else if (streamedResponse.statusCode == 409) {
            throw ConflictException(errorMessage);
          } else if (streamedResponse.statusCode == 413) {
            throw PayloadTooLargeException(errorMessage);
          } else if (streamedResponse.statusCode == 500) {
            throw ServerException(errorMessage);
          } else {
            throw ApiException(
                message: errorMessage, statusCode: streamedResponse.statusCode);
          }
        }
      }

      // Stage 1 is checksum-idempotent on the backend. Retry interrupted
      // sends/responses when we can reopen the source. A single-use stream
      // still cannot be replayed.
      return canRetry
          ? await _retryTransfer(send, generation, token)
          : await send();
    } on FileSystemException {
      throw const BadRequestException(
        'Cannot read the selected book file. Download it to your device and select it again.',
      );
    } on TimeoutException {
      throw const NetworkException(
        'Book upload timed out. Please check your connection and retry.',
      );
    } catch (e) {
      if (e is ApiException) rethrow;
      throw NetworkException('Upload connection failed: ${e.toString()}');
    }
  }

  static Stream<List<int>> _checkedStream(
    Stream<List<int>> stream,
    int expectedSize,
  ) async* {
    var read = 0;
    await for (final block in stream) {
      read += block.length;
      if (read > expectedSize) {
        throw const BadRequestException(
          'The selected book file changed. Select it again.',
        );
      }
      yield block;
    }
    if (read != expectedSize) {
      throw const BadRequestException(
        'The selected book file could not be read completely.',
      );
    }
  }

  static BookMetadata _preparedMetadata(Map<String, dynamic> json) {
    final metadata = BookMetadata.fromJson(json);
    if (metadata.uploadId == null || metadata.uploadId!.isEmpty) {
      throw const ServerException(
        'The server did not provide an upload session. Please retry.',
      );
    }
    return metadata;
  }

  Future<BookMetadata> _uploadInChunks(
    SelectedBookFile file,
    Stream<List<int>> stream,
    void Function(int, int)? onProgress,
    int generation,
    String token,
  ) async {
    final requestId = const Uuid().v4();
    final session = await _retryTransfer(
      () => _apiClient.post('/books/upload-chunks', body: {
        'fileName': file.name,
        'size': file.size,
        'requestId': requestId,
      }),
      generation,
      token,
    ).catchError((Object error) {
      // The start reply may have been lost. On new servers the request ID is
      // also the session ID, so clean up only this request, never another
      // active upload from the same account.
      if (_apiClient.tokenProvider() == token) {
        unawaited(_apiClient
            .delete('/books/upload-chunks/$requestId')
            .then<void>((_) {}, onError: (Object _) {}));
      }
      throw error;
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
    // Keep acknowledged byte counts, not a guess based on a socket write.
    Future<bool> alreadyReceived(int length) async {
      _checkTransfer(generation, token);
      final status = await _apiClient.get(endpoint);
      _checkTransfer(generation, token);
      final offset = status is Map ? status['receivedBytes'] : null;
      if (offset == sent + length) return true;
      if (offset == sent) return false;
      throw const ConflictException(
          'The server upload offset changed. Choose the file again.');
    }

    Future<void> send(Uint8List bytes) async {
      if (sent + bytes.length > file.size) {
        throw const BadRequestException(
            'The book file changed while uploading.');
      }
      await _retryTransfer(() async {
        _checkTransfer(generation, token);
        try {
          final request = http.MultipartRequest(
            'POST',
            Uri.parse('${_apiClient.baseUrl}$endpoint'),
          );
          request.headers['Authorization'] = 'Bearer $token';
          if (ApiConfig.iosCloudLibrary) {
            request.headers[ApiConfig.iosClientHeader] = 'ios';
          }
          request.fields['offset'] = sent.toString();
          request.files.add(
              http.MultipartFile.fromBytes('file', bytes, filename: 'chunk'));
          final response =
              await _httpClient.send(request).timeout(_requestTimeout);
          final body =
              await response.stream.bytesToString().timeout(_requestTimeout);
          _checkTransfer(generation, token);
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
        } catch (error) {
          _checkTransfer(generation, token);
          // A chunk may have been stored even if the reply was lost.
          // Reconcile before retransmitting to avoid duplicate bytes.
          if (_transient(error) ||
              error is ApiException && error.statusCode == 409) {
            if (await alreadyReceived(bytes.length)) return;
            if (error is ApiException && error.statusCode == 409) {
              throw const NetworkException(
                  'Chunk acknowledgement was interrupted.');
            }
          }
          rethrow;
        }
      }, generation, token);
      sent += bytes.length;
      onProgress?.call(sent, file.size);
    }

    try {
      _checkTransfer(generation, token);
      final buffer = Uint8List(chunkSize);
      var used = 0;
      await for (final block in stream) {
        _checkTransfer(generation, token);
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
        throw const BadRequestException('Could not read the entire book file.');
      }
      _checkTransfer(generation, token);
      final response = await _apiClient.post('$endpoint/finish',
          timeout: ApiConfig.uploadTimeout);
      _checkTransfer(generation, token);
      if (response is! Map<String, dynamic>) {
        throw const ServerException(
            'The server could not prepare the uploaded book.');
      }
      return _preparedMetadata(response);
    } catch (error) {
      if (_apiClient.tokenProvider() == token) {
        unawaited(_apiClient
            .delete(endpoint)
            .then<void>((_) {}, onError: (Object _) {}));
      }
      if (error is ApiException || error is FileSystemException) rethrow;
      if (_transient(error)) {
        throw NetworkException(
            'Connection interrupted after uploading ${sent ~/ (1024 * 1024)} MB. Retry or import directly on this device.');
      }
      throw NetworkException(
          'Large book upload failed: ${error.runtimeType}. Please retry.');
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
