import 'package:flutter/foundation.dart';

/// Native bridge availability is independent of local versus cloud file storage.
bool get nativeWidgetsEnabled =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.android);

/// Only native widget destinations. Validate decoded segments before routing.
bool isAllowedWidgetRoute(String route) {
  if (!route.startsWith('/') ||
      route.startsWith('//') ||
      route.contains('\\') ||
      route.length > 4096) {
    return false;
  }
  final uri = Uri.tryParse(route);
  if (uri == null || uri.hasAuthority || uri.hasScheme || uri.hasFragment) {
    return false;
  }
  if (RegExp(r'(^|/)(\.|%2e){1,2}(/|$)', caseSensitive: false)
      .hasMatch(route.split('?').first)) {
    return false;
  }
  final parts = uri.pathSegments;
  if (parts.any((s) =>
      s.isEmpty ||
      s.contains('/') ||
      s.contains('\\') ||
      s.contains(RegExp(r'[\x00-\x1f]')))) {
    return false;
  }
  if (const {
    '/home',
    '/dashboard',
    '/library',
    '/audiobooks',
    '/tracker/reading',
    '/voice-recorder',
    '/reading-activity',
    '/statistics',
    '/statistics/goals',
    '/calendar',
    '/bookshelves',
    '/reading-activity/daily',
    '/reading-activity/weekly',
    '/reading-activity/calendar',
  }.contains(uri.path)) {
    return true;
  }
  return switch (parts) {
    ['reader', _, _] ||
    ['listen', _, _] ||
    ['book', _] ||
    ['bookshelf', _] ||
    ['audiobooks', _] ||
    ['audiobooks', _, 'player'] ||
    ['audiobooks', 'read-aloud', _] =>
      true,
    _ => false,
  };
}
