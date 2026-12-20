import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:home_widget/home_widget.dart';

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

  static Future<void> _ensureInitialized() async {
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      await IOSWidgetService.initialize();
    } else {
      try {
        await HomeWidget.setAppGroupId(IOSWidgetService.appGroupId);
      } catch (_) {
        // HomeWidget is only needed when the native plugin is available.
      }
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
    List<String>? reloadIosKinds,
  }) async {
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
        await _ensureInitialized();
        await HomeWidget.saveWidgetData<String>(
          'widget_snapshot_$kind',
          envelopeJson,
        );
        await HomeWidget.saveWidgetData<bool>('signed_in', signedIn);
        await HomeWidget.saveWidgetData<String>('widget_snapshot_theme', darkTheme ? 'dark' : 'light');
        await HomeWidget.saveWidgetData<String>('widget_account_id', signedIn ? accountId : null);
        final kinds = reloadIosKinds ?? WidgetKinds.iosReloadKinds[kind] ?? const [];
        for (final iosKind in kinds) {
          try {
            await HomeWidget.updateWidget(iOSName: iosKind);
          } catch (error) {
            debugPrint('WidgetSnapshotService reload $iosKind: $error');
          }
        }
        return;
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
    required Uint8List bytes,
  }) async {
    if (!_supported || bytes.isEmpty) return '';
    try {
      final result = await _bridge.invokeMethod<String>(
        'saveBookshelfImage',
        {
          'fileName': fileName,
          'base64': base64Encode(bytes),
        },
      );
      if (result == null || result.isEmpty) {
        debugPrint('Bookshelf widget image was not saved to shared storage');
        return '';
      }
      return result;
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
