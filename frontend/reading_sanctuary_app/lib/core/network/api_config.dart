import 'package:flutter/foundation.dart';

abstract final class ApiConfig {
  static bool get iosCloudLibrary =>
      !kIsWeb &&
      defaultTargetPlatform == TargetPlatform.iOS &&
      const bool.fromEnvironment('BOOKLYNN_IOS_CLOUD_LIBRARY');

  static const iosClientHeader = 'X-Booklynn-Client';

  static const String _envBaseUrl =
      String.fromEnvironment('API_BASE_URL', defaultValue: '');

  static String get baseUrl {
    if (_envBaseUrl.isNotEmpty) {
      final sanitized = _envBaseUrl.replaceAll(RegExp(r'/+$'), '');
      if (sanitized.endsWith('/api/v1')) return sanitized;
      return '$sanitized/api/v1';
    }

    if (kIsWeb) return 'http://localhost:8080/api/v1';
    if (kReleaseMode &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS)) {
      return 'https://accomplished-clarity-production-b8bf7f4b.up.railway.app/api/v1';
    }
    if (defaultTargetPlatform == TargetPlatform.android)
      return 'http://10.0.2.2:8080/api/v1';
    return 'http://localhost:8080/api/v1';
  }

  static const Duration timeout = Duration(seconds: 30);
  static const Duration uploadTimeout = Duration(minutes: 20);
}
