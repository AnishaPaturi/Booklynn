import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart';

import 'audiobook_player_handler.dart';

/// Android and iOS expose one app-wide AudioService registration.
class AudiobookMediaService {
  static Future<SwitchAudioHandler>? _registration;

  static Future<void> activate(AudiobookPlayerHandler handler) async {
    if (kIsWeb) return;
    final media = await (_registration ??= AudioService.init(
      builder: SwitchAudioHandler.new,
      config: const AudioServiceConfig(
        androidNotificationChannelId: 'com.readingsanctuary.audiobooks',
        androidNotificationChannelName: 'Booklynn Audiobook Playback',
        androidStopForegroundOnPause: false,
      ),
    ));
    if (identical(media.inner, handler)) return;
    final previous = media.inner;
    if (previous is AudiobookPlayerHandler) await previous.pause();
    media.inner = handler;
  }

  static Future<void> detach(AudiobookPlayerHandler handler) async {
    final registration = _registration;
    if (registration == null) return;
    try {
      final media = await registration;
      if (identical(media.inner, handler)) media.inner = BaseAudioHandler();
    } catch (_) {
      // A failed platform registration has no session to detach.
    }
  }
}
