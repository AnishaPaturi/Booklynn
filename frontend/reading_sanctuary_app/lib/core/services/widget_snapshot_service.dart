import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'ios_widget_service.dart';
import 'widget_data_builders.dart';

/// Publishes versioned widget snapshots for the iOS and Android native widgets.
/// Every snapshot carries the account, schema/data version, timestamp, theme
/// and availability state so widgets can reject stale or foreign data.
class WidgetSnapshotService {
  static const MethodChannel _bridge =
      MethodChannel('booklynn/launcher_widgets');

  static int _dataVersion = 0;
  static final Map<String, String> _lastPublished = {};

  static bool get _supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  static Future<String> diagnostics() async {
    if (!_supported)
      return 'Home-screen widgets require the installed iOS or Android app.';
    if (defaultTargetPlatform == TargetPlatform.android) {
      return 'Open the home-screen widget picker and search for Booklynn. Sign in and open your library to refresh.';
    }
    try {
      final state =
          await _bridge.invokeMapMethod<String, dynamic>('widgetDiagnostics');
      if (state?['sharedContainer'] != true) {
        return 'Shared storage is unavailable. Check whether signing preserved the Booklynn App Group and widget extension.';
      }
      final count = state?['installed'];
      final installed = count is int && count >= 0
          ? 'Installed widget instances: $count.'
          : 'Widget count unavailable.';
      final session = state?['accountMatches'] == true
          ? 'The shared snapshot account matches this session.'
          : 'Open your library after signing in to refresh the shared account.';
      return '$installed $session';
    } on PlatformException {
      return 'Widget diagnostics are unavailable on this device.';
    } on MissingPluginException {
      return 'This build has no native widget diagnostics.';
    }
  }

  static String buildEnvelopeJson({
    required String kind,
    required Map<String, dynamic> data,
    String? accountId,
    bool darkTheme = false,
    String availability = 'ok',
    DateTime? now,
  }) {
    final clock = now ?? DateTime.now();
    final version = clock.millisecondsSinceEpoch + (++_dataVersion);
    return jsonEncode(buildWidgetEnvelope(
      kind: kind,
      data: data,
      accountId: accountId,
      dataVersion: version,
      updatedAt: clock,
      darkTheme: darkTheme,
      availability: availability,
    ));
  }

  static Future<void> publish({
    required String kind,
    required Map<String, dynamic> data,
    String? accountId,
    bool signedIn = true,
    bool darkTheme = false,
    String availability = 'ok',
  }) async {
    if (!WidgetKinds.all.contains(kind)) return;
    if (!signedIn || accountId == null || accountId.trim().isEmpty) {
      _lastPublished.clear();
      return;
    }
    if (!_supported) return;
    final envelopeJson = buildEnvelopeJson(
      kind: kind,
      data: data,
      accountId: accountId,
      darkTheme: darkTheme,
      availability: availability,
    );
    _lastPublished[kind] = envelopeJson;
    try {
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        await IOSWidgetService.initialize();
      }
      await _bridge.invokeMethod<void>('saveWidgetSnapshot', {
        'kind': kind,
        'json': envelopeJson,
      });
    } on MissingPluginException {
      // Native host unavailable (tests or desktop).
    } on PlatformException catch (error) {
      debugPrint('WidgetSnapshotService($kind): ${error.code}');
    } catch (error) {
      debugPrint('WidgetSnapshotService($kind): $error');
    }
  }

  /// Saves a rendered bookshelf image into the platform shared container and
  /// returns the relative path stored in the widget snapshot.
  static Future<String> saveBookshelfImage({
    required String fileName,
    String? accountId,
    required Uint8List bytes,
  }) async {
    if (!_supported || bytes.isEmpty) return '';
    try {
      final result = await _bridge.invokeMethod<String>(
        'saveBookshelfImage',
        {
          'fileName': fileName,
          'accountId': accountId,
          'base64': base64Encode(bytes),
        },
      );
      return result ?? '';
    } on MissingPluginException {
      return '';
    } on PlatformException catch (error) {
      debugPrint('WidgetSnapshotService bookshelf image: ${error.code}');
      return '';
    }
  }

  /// Returns the last envelope written in this isolate. Used by tests.
  static String? lastPublished(String kind) => _lastPublished[kind];

  static void resetForTests() {
    _lastPublished.clear();
    _dataVersion = 0;
  }
}
