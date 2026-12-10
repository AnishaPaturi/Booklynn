import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'api_config.dart';
import 'api_exception.dart';
import 'dns_retry.dart';

class ApiClient {
  final http.Client _client;
  final String? Function() tokenProvider;
  final VoidCallback? onUnauthorized;
  final String baseUrl;

  ApiClient({
    http.Client? client,
    required this.tokenProvider,
    this.onUnauthorized,
    String? baseUrl,
  })  : _client = client ?? http.Client(),
        baseUrl = baseUrl ?? ApiConfig.baseUrl;

  ApiClient boundToCurrentSession() {
    final token = tokenProvider();
    return ApiClient(
      client: _client,
      baseUrl: baseUrl,
      tokenProvider: () => tokenProvider() == token ? token : null,
      onUnauthorized: onUnauthorized,
    );
  }

  Map<String, String> _buildHeaders({Map<String, String>? extraHeaders}) {
    final token = tokenProvider();
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
    if (extraHeaders != null) {
      headers.addAll(extraHeaders);
    }
    return headers;
  }

  Uri _buildUri(String endpoint, [Map<String, dynamic>? queryParameters]) {
    final cleanEndpoint = endpoint.startsWith('/') ? endpoint : '/$endpoint';
    final fullUrl = '$baseUrl$cleanEndpoint';
    final uri = Uri.parse(fullUrl);
    if (queryParameters != null && queryParameters.isNotEmpty) {
      final stringParams = queryParameters.map((k, v) => MapEntry(k, v?.toString() ?? ''));
      return uri.replace(queryParameters: stringParams);
    }
    return uri;
  }

  Never _handleErrorResponse(http.Response response, Map<String, String> headers) {
    String message = 'Request failed with status ${response.statusCode}';
    String? errorCode;
    dynamic details;

    try {
      if (response.body.isNotEmpty) {
        final decoded = jsonDecode(response.body);
        if (decoded is Map<String, dynamic>) {
          message = decoded['detail']?.toString() ??
              decoded['message']?.toString() ??
              decoded['error']?.toString() ??
              message;
          errorCode = decoded['errorCode']?.toString() ?? decoded['title']?.toString();
          details = decoded['errors'] ?? decoded['details'];
        }
      }
    } catch (_) {
      message = response.body.isNotEmpty ? response.body : message;
    }

    switch (response.statusCode) {
      case 400:
        throw BadRequestException(message, errorCode: errorCode, details: details);
      case 401:
        final token = tokenProvider();
        if (token != null && headers['Authorization'] == 'Bearer $token') {
          onUnauthorized?.call();
        }
        throw UnauthorizedException(message);
      case 403:
        throw ForbiddenException(message);
      case 404:
        throw NotFoundException(message);
      case 409:
        throw ConflictException(message, errorCode: errorCode, details: details);
      case 413:
        throw PayloadTooLargeException(message);
      case 429:
        throw RateLimitedException(message);
      case 500:
      case 502:
      case 503:
      case 504:
        throw ServerException(message);
      default:
        throw ApiException(
          message: message,
          statusCode: response.statusCode,
          errorCode: errorCode,
          details: details,
        );
    }
  }

  /// Wait for the free Render service before sending credentials or a
  /// registration request. Only the read-only health check is retried.
  Future<void> waitForHostedAuth() async {
    final api = Uri.parse(baseUrl);
    if (api.scheme != 'https' || !api.host.endsWith('.onrender.com')) return;

    final health = api.resolve('/actuator/health');
    final timer = Stopwatch()..start();
    const limit = Duration(minutes: 5);
    while (timer.elapsed < limit) {
      final remaining = limit - timer.elapsed;
      const probeTimeout = Duration(seconds: 12);
      try {
        final response = await _client
            .get(health, headers: const {'Accept': 'application/json'})
            .timeout(remaining < probeTimeout ? remaining : probeTimeout);
        if (response.statusCode == 200) {
          final body = jsonDecode(response.body);
          if (body is Map && body['status'] == 'UP') return;
        }
      } on TimeoutException {
        // The next probe can succeed once Render has started.
      } on http.ClientException {
        // The platform may report the connection as temporarily unavailable.
      } on SocketException {
        // The platform may report the connection as temporarily unavailable.
      } on FormatException {
        // Render may return its HTML startup page.
      }

      final wait = limit - timer.elapsed;
      const interval = Duration(seconds: 4);
      if (wait > Duration.zero) {
        await Future<void>.delayed(wait < interval ? wait : interval);
      }
    }
    throw const NetworkException(
        'Booklynn’s server is still starting or unreachable. Please try again.');
  }

  Future<dynamic> get(
    String endpoint, {
    Map<String, dynamic>? queryParameters,
    Map<String, String>? headers,
    Duration? timeout,
  }) async {
    try {
      final uri = _buildUri(endpoint, queryParameters);
      final requestHeaders = _buildHeaders(extraHeaders: headers);
      final response = await retryDnsLookup(() => _client
          .get(uri, headers: requestHeaders)
          .timeout(timeout ?? ApiConfig.timeout));

      if (response.statusCode >= 200 && response.statusCode < 300) {
        if (response.body.isEmpty) return null;
        return jsonDecode(response.body);
      }
      _handleErrorResponse(response, requestHeaders);
    } on SocketException catch (e) {
      throw NetworkException('Network connection error: ${e.message}');
    } on TimeoutException {
      throw const NetworkException('Request timed out. Please try again.');
    } on http.ClientException catch (e) {
      throw NetworkException('Connection error: ${e.message}');
    }
  }

  Future<dynamic> post(
    String endpoint, {
    dynamic body,
    Map<String, dynamic>? queryParameters,
    Map<String, String>? headers,
    Duration? timeout,
  }) async {
    try {
      final uri = _buildUri(endpoint, queryParameters);
      final payload = body != null ? (body is String ? body : jsonEncode(body)) : null;
      final requestHeaders = _buildHeaders(extraHeaders: headers);
      final response = await _client
          .post(uri, headers: requestHeaders, body: payload)
          .timeout(timeout ?? ApiConfig.timeout);

      if (response.statusCode >= 200 && response.statusCode < 300) {
        if (response.body.isEmpty) return null;
        return jsonDecode(response.body);
      }
      _handleErrorResponse(response, requestHeaders);
    } on SocketException catch (e) {
      throw NetworkException('Network connection error: ${e.message}');
    } on TimeoutException {
      throw const NetworkException('Request timed out. Please try again.');
    } on http.ClientException catch (e) {
      throw NetworkException('Connection error: ${e.message}');
    }
  }

  Future<dynamic> put(
    String endpoint, {
    dynamic body,
    Map<String, dynamic>? queryParameters,
    Map<String, String>? headers,
    Duration? timeout,
  }) async {
    try {
      final uri = _buildUri(endpoint, queryParameters);
      final payload = body != null ? (body is String ? body : jsonEncode(body)) : null;
      final requestHeaders = _buildHeaders(extraHeaders: headers);
      final response = await _client
          .put(uri, headers: requestHeaders, body: payload)
          .timeout(timeout ?? ApiConfig.timeout);

      if (response.statusCode >= 200 && response.statusCode < 300) {
        if (response.body.isEmpty) return null;
        return jsonDecode(response.body);
      }
      _handleErrorResponse(response, requestHeaders);
    } on SocketException catch (e) {
      throw NetworkException('Network connection error: ${e.message}');
    } on TimeoutException {
      throw const NetworkException('Request timed out. Please try again.');
    } on http.ClientException catch (e) {
      throw NetworkException('Connection error: ${e.message}');
    }
  }

  Future<dynamic> patch(
    String endpoint, {
    dynamic body,
    Map<String, dynamic>? queryParameters,
    Map<String, String>? headers,
    Duration? timeout,
  }) async {
    try {
      final uri = _buildUri(endpoint, queryParameters);
      final payload = body != null ? (body is String ? body : jsonEncode(body)) : null;
      final requestHeaders = _buildHeaders(extraHeaders: headers);
      final response = await _client
          .patch(uri, headers: requestHeaders, body: payload)
          .timeout(timeout ?? ApiConfig.timeout);

      if (response.statusCode >= 200 && response.statusCode < 300) {
        if (response.body.isEmpty) return null;
        return jsonDecode(response.body);
      }
      _handleErrorResponse(response, requestHeaders);
    } on SocketException catch (e) {
      throw NetworkException('Network connection error: ${e.message}');
    } on TimeoutException {
      throw const NetworkException('Request timed out. Please try again.');
    } on http.ClientException catch (e) {
      throw NetworkException('Connection error: ${e.message}');
    }
  }

  Future<dynamic> delete(
    String endpoint, {
    Map<String, dynamic>? queryParameters,
    Map<String, String>? headers,
    Duration? timeout,
  }) async {
    try {
      final uri = _buildUri(endpoint, queryParameters);
      final requestHeaders = _buildHeaders(extraHeaders: headers);
      final response = await _client
          .delete(uri, headers: requestHeaders)
          .timeout(timeout ?? ApiConfig.timeout);

      if (response.statusCode >= 200 && response.statusCode < 300) {
        if (response.body.isEmpty) return null;
        return jsonDecode(response.body);
      }
      _handleErrorResponse(response, requestHeaders);
    } on SocketException catch (e) {
      throw NetworkException('Network connection error: ${e.message}');
    } on TimeoutException {
      throw const NetworkException('Request timed out. Please try again.');
    } on http.ClientException catch (e) {
      throw NetworkException('Connection error: ${e.message}');
    }
  }
}
