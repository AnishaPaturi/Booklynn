import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class ReaderPlatformService {
  static const MethodChannel _channel =
      MethodChannel('reading_sanctuary/reader_platform');

  static bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static bool get _isMobile =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  static void listenVolumeKeys(ValueChanged<bool> onPageFlip) {
    if (!_isAndroid) return;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onVolumeKey') {
        final forward = call.arguments?.toString() == 'next';
        onPageFlip(forward);
      }
    });
  }

  static void clearVolumeKeyListener() {
    if (!_isAndroid) return;
    _channel.setMethodCallHandler(null);
  }

  static Future<void> setVolumeFlipEnabled(bool enabled) async {
    if (!_isAndroid) return;
    try {
      await _channel.invokeMethod('setVolumeFlipEnabled', {'enabled': enabled});
    } catch (_) {}
  }

  static Future<void> setImmersiveReader(bool enabled) async {
    if (kIsWeb) return;
    if (_isAndroid) {
      try {
        await _channel.invokeMethod('setImmersiveReader', {'enabled': enabled});
        return;
      } catch (_) {
        // Older Android hosts can use Flutter's system UI controls.
      }
    }
    await SystemChrome.setEnabledSystemUIMode(
      enabled ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge,
    );
  }

  static Future<void> setKeepScreenOn(bool enabled) async {
    if (!_isMobile) return;
    try {
      await _channel.invokeMethod('setKeepScreenOn', {'enabled': enabled});
    } catch (_) {}
  }

  static Future<void> setScreenBrightness(double brightness) async {
    if (!_isMobile) return;
    try {
      await _channel
          .invokeMethod('setScreenBrightness', {'brightness': brightness});
    } catch (_) {}
  }

  static Future<bool> shareBookFile({
    String? filePath,
    Uint8List? bytes,
    required String fileName,
    required String title,
  }) async {
    if (!_isMobile) return false;
    try {
      final result = await _channel.invokeMethod('shareBookFile', {
        'filePath': filePath,
        'bytes': bytes,
        'fileName': fileName,
        'title': title,
      });
      return result == true;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> openBookInNewWindow({
    required String bookId,
    required String fileId,
    required String bookTitle,
    required String fileFormat,
  }) async {
    if (!_isAndroid) return false;
    try {
      final result = await _channel.invokeMethod('openBookInNewWindow', {
        'bookId': bookId,
        'fileId': fileId,
        'bookTitle': bookTitle,
        'fileFormat': fileFormat,
      });
      return result == true;
    } catch (_) {
      return false;
    }
  }
}
