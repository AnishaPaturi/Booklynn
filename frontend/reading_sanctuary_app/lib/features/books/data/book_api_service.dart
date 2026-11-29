import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';

class BookUploadException implements Exception {
  final String message;
  final int? statusCode;

  const BookUploadException(this.message, {this.statusCode});

  @override
  String toString() => message;
}

class BookApiService {
  final Dio dio;

  BookApiService(this.dio);

  Future<Map<String, dynamic>> uploadBook({
    required PlatformFile file,
    required String accessToken,
    required String title,
    required String author,
    required String readingStatus,
    String? shelfId,
    void Function(int sent, int total)? onSendProgress,
  }) async {
    MultipartFile multipartFile;

    if (kIsWeb) {
      if (file.readStream != null) {
        multipartFile = MultipartFile.fromStream(
          () => file.readStream!,
          file.size,
          filename: file.name,
        );
      } else if (file.bytes != null) {
        multipartFile = MultipartFile.fromBytes(
          file.bytes!,
          filename: file.name,
        );
      } else {
        throw Exception('Unable to read selected file.');
      }
    } else {
      if (file.readStream != null) {
        multipartFile = MultipartFile.fromStream(
          () => file.readStream!,
          file.size,
          filename: file.name,
        );
      } else if (file.path != null && file.path!.isNotEmpty) {
        multipartFile = await MultipartFile.fromFile(
          file.path!,
          filename: file.name,
        );
      } else if (file.bytes != null) {
        multipartFile = MultipartFile.fromBytes(
          file.bytes!,
          filename: file.name,
        );
      } else {
        throw Exception('Unable to read selected file.');
      }
    }

    final formData = FormData.fromMap({
      'file': multipartFile,
      'title': title,
      'author': author,
      'readingStatus': readingStatus,
      if (shelfId != null && shelfId.isNotEmpty) 'shelfId': shelfId,
    });

    final rawBase = dio.options.baseUrl.replaceAll(RegExp(r'/+$'), '');
    final fullUrl = rawBase.endsWith('/api/v1')
        ? '$rawBase/books/upload'
        : '$rawBase/api/v1/books/upload';

    debugPrint('UPLOAD URL: $fullUrl');
    debugPrint('UPLOAD METHOD: POST');

    try {
      final response = await dio.post(
        fullUrl,
        data: formData,
        options: Options(
          headers: {
            if (accessToken.isNotEmpty) 'Authorization': 'Bearer $accessToken',
          },
        ),
        onSendProgress: onSendProgress,
      );

      return Map<String, dynamic>.from(response.data);
    } on DioException catch (e) {
      debugPrint('UPLOAD ERROR: ${e.message}');
      debugPrint('STATUS CODE: ${e.response?.statusCode}');
      debugPrint('RESPONSE: ${e.response?.data}');
      debugPrint('REQUEST URL: ${e.requestOptions.uri}');

      final data = e.response?.data;
      final serverMessage = data is Map
          ? [data['detail'], data['message'], data['error']]
              .whereType<String>()
              .map((message) => message.trim())
              .where((message) =>
                  message.isNotEmpty && message.toLowerCase() != 'conflict')
              .firstOrNull
          : null;
      final statusCode = e.response?.statusCode;
      if (statusCode == 409) {
        final message = serverMessage ??
            'This file is already in your library, in Deleted Books, or pending import.';
        throw BookUploadException(
          '$message If you deleted the book, restore it from Deleted Books.',
          statusCode: statusCode,
        );
      }
      String friendlyError = e.message ?? 'Book upload failed';
      if (friendlyError.contains('XMLHttpRequest onError')) {
        friendlyError =
            'Unable to connect to backend server ($fullUrl). Please ensure the backend server is running and accessible.';
      }

      throw Exception(
        serverMessage ??
            (e.response?.statusCode != null
                ? 'Upload failed (${e.response!.statusCode}): ${e.message}'
                : friendlyError),
      );
    }
  }
}
