import 'audiobook_artwork_uri.dart';
import '../../../core/services/ios_widget_service.dart';
import '../../../core/services/widget_data_builders.dart';
import '../../../core/services/widget_snapshot_service.dart';
import '../../authentication/presentation/providers/auth_provider.dart';
import '../../reader/presentation/providers/reader_provider.dart';
import '../../../shared/services/providers.dart';
import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/models/audio_settings.dart';
import '../data/models/audio_track.dart';
import '../presentation/providers/audiobook_provider.dart';
import '../presentation/providers/audiobook_providers.dart';

const launcherPlaybackChannel = MethodChannel('booklynn/widget_playback');

/// Default skip intervals used by the Booklynn audio engine.
const int widgetSkipBackwardMs = 15000;
const int widgetSkipForwardMs = 30000;

String libraryAudioRoute(AudioTrack track) => Uri(
      path: '/listen/${Uri.encodeComponent(track.bookId)}/'
          '${Uri.encodeComponent(track.fileId)}',
      queryParameters: {
        'title': track.fileName,
        'author': track.author ?? '',
        'format': track.format,
      },
    ).toString();

int _launcherStateRevision = 0;

String _speedLabel(double speed) {
  final rounded = (speed * 100).round() / 100;
  return '${rounded == rounded.roundToDouble() ? rounded.toInt() : rounded}×';
}

double _stepSpeed(double current, int direction) {
  final speeds = AudioSettings.availableSpeeds;
  var index = 0;
  for (var i = 0; i < speeds.length; i++) {
    if ((speeds[i] - current).abs() < 0.01) {
      index = i;
      break;
    }
  }
  final next = (index + direction).clamp(0, speeds.length - 1);
  return speeds[next];
}

Future<void> publishLauncherAudio({
  required String route,
  required String title,
  required String subtitle,
  String? author,
  String? narrator,
  String? audiobookId,
  String? cover,
  String? authToken,
  required bool playing,
  required int position,
  required int duration,
  required double speed,
  String? chapterTitle,
  int? chapterNumber,
  int? chapterCount,
  bool buffering = false,
  String? errorMessage,
  String? accountId,
  bool darkTheme = false,
}) async {
  if (kIsWeb ||
      (defaultTargetPlatform != TargetPlatform.android &&
          defaultTargetPlatform != TargetPlatform.iOS)) return;
  final revision = ++_launcherStateRevision;
  final art = await audiobookArtworkUri(cover);
  if (revision != _launcherStateRevision) return;
  final resolvedCover =
      art?.scheme == 'file' ? art!.toFilePath() : art?.toString() ?? cover ?? '';
  final speedLabel = _speedLabel(speed);
  final remaining = duration > position ? duration - position : 0;

  if (defaultTargetPlatform == TargetPlatform.iOS) {
    final segments = Uri.tryParse(route)?.pathSegments ?? const <String>[];
    final resolvedId = audiobookId ??
        (segments.length >= 2 ? segments[1] : '');
    await IOSWidgetService.updateNowPlaying(
      title: title,
      author: author ?? subtitle,
      subtitle: subtitle,
      narrator: narrator,
      coverPath: resolvedCover,
      authToken: authToken,
      isPlaying: playing,
      positionMs: position,
      durationMs: duration,
      audiobookId: resolvedId,
      route: route,
      speed: speed,
      chapterTitle: chapterTitle,
      chapterNumber: chapterNumber,
      chapterCount: chapterCount,
      buffering: buffering,
      errorMessage: errorMessage,
      skipBackwardMs: widgetSkipBackwardMs,
      skipForwardMs: widgetSkipForwardMs,
      accountId: accountId,
      darkTheme: darkTheme,
    );
    return;
  }

  final percent = duration > 0 ? (position * 100 ~/ duration).clamp(0, 100) : 0;
  final payload = {
    'route': route,
    'title': title,
    'subtitle': subtitle,
    'author': author ?? subtitle,
    'narrator': narrator ?? '',
    'cover': resolvedCover,
    'playing': playing,
    'buffering': buffering,
    'error': errorMessage ?? '',
    'percent': percent,
    'positionMs': position,
    'durationMs': duration,
    'remainingMs': remaining,
    'speed': speedLabel,
    'speedValue': speed,
    'chapterTitle': chapterTitle ?? '',
    'chapterNumber': chapterNumber ?? 0,
    'chapterCount': chapterCount ?? 0,
    'skipBackwardMs': widgetSkipBackwardMs,
    'skipForwardMs': widgetSkipForwardMs,
  };
  try {
    await launcherPlaybackChannel.invokeMethod<void>('state', {
      'json': jsonEncode(payload),
    });
  } on MissingPluginException {
    // The launcher bridge is only available in the Android activity/engine.
  } on PlatformException catch (error) {
    debugPrint('Launcher playback state: ${error.code}');
  }
  await WidgetSnapshotService.publish(
    kind: WidgetKinds.nowPlaying,
    accountId: accountId,
    darkTheme: darkTheme,
    data: {
      ...payload,
      'audiobookId': audiobookId ?? '',
      'availability': 'ok',
    },
  );
}

void installLauncherPlayback(ProviderContainer container) {
  if (kIsWeb ||
      (defaultTargetPlatform != TargetPlatform.android &&
          defaultTargetPlatform != TargetPlatform.iOS)) return;

  String? widgetAccount() {
    try {
      return container.read(authNotifierProvider).user?.id;
    } catch (_) {
      return null;
    }
  }

  Future<void> handle(Map command) async {
    final uri = Uri.parse(command['route'] as String);
    final parts = uri.pathSegments;
    final action = command['command'];
    if (parts.length != 3) return;
    if (parts.first == 'audiobooks') {
      final db = container.read(audiobookLocalDatasourceProvider);
      await db.init();
      final book = db.getAudiobook(parts[1]);
      if (book == null) return;
      final playback = container.read(audiobookPlaybackServiceProvider);
      if (playback.currentBook?.id != book.id) {
        await container.read(audiobookProvider.notifier).pause();
        await playback.loadAudiobook(book: book);
      }
      switch (action) {
        case 'rewind':
          await playback.skipBackward(
              amount: const Duration(milliseconds: widgetSkipBackwardMs));
        case 'forward':
          await playback.skipForward(
              amount: const Duration(milliseconds: widgetSkipForwardMs));
        case 'previousChapter':
          await playback.skipToPreviousTrack();
        case 'nextChapter':
          await playback.skipToNextTrack();
        case 'speedUp':
          await playback.setSpeed(
              _stepSpeed(playback.settings.playbackSpeed, 1));
        case 'speedDown':
          await playback.setSpeed(
              _stepSpeed(playback.settings.playbackSpeed, -1));
        case 'toggle':
          if (playback.player?.playing == true) {
            await playback.pause();
          } else {
            unawaited(playback.play().onError((error, stack) {
              debugPrint('Launcher audiobook: $error');
            }));
          }
      }
    } else if (parts.first == 'listen') {
      final playback = container.read(audiobookProvider.notifier);
      if (container.read(audiobookProvider).currentTrack?.fileId != parts[2]) {
        final standalone = container.read(audiobookPlaybackServiceProvider);
        await standalone.pause();
        final params = uri.queryParameters;
        final book = container
            .read(booksProvider)
            .valueOrNull
            ?.where((item) => item.id == parts[1])
            .firstOrNull;
        await playback.loadAudio(
          track: AudioTrack(
            id: parts[2],
            bookId: parts[1],
            fileName: params['title'],
            author: params['author'] ?? book?.author,
            coverUrl: book?.effectiveCoverUrl,
            format: params['format'] ?? 'M4B',
          ),
        );
      }
      final state = container.read(audiobookProvider);
      if (state.errorMessage != null) return;
      switch (action) {
        case 'rewind':
          await playback.skipBackward();
        case 'forward':
          await playback.skipForward();
        case 'previousChapter':
          await playback.playPreviousChapter();
        case 'nextChapter':
          await playback.playNextChapter();
        case 'speedUp':
          await playback.setSpeed(_stepSpeed(state.playbackSpeed, 1));
        case 'speedDown':
          await playback.setSpeed(_stepSpeed(state.playbackSpeed, -1));
        case 'toggle':
          if (state.isPlaying) {
            await playback.pause();
          } else {
            unawaited(playback.play().onError((error, stack) {
              debugPrint('Launcher library audiobook: $error');
            }));
          }
      }
      final updated = container.read(audiobookProvider);
      final track = updated.currentTrack;
      if (track != null && updated.errorMessage == null) {
        final chapter = updated.chapters
            .where((c) => c.id == updated.currentChapter?.id)
            .firstOrNull;
        await publishLauncherAudio(
          route: libraryAudioRoute(track),
          title: track.fileName,
          subtitle: updated.currentChapter?.title ?? track.author ?? '',
          author: track.author,
          audiobookId: track.bookId,
          cover: track.coverUrl,
          authToken: container.read(authTokenProvider),
          playing: updated.isPlaying,
          position: updated.position.inMilliseconds,
          duration: updated.duration.inMilliseconds,
          speed: updated.playbackSpeed,
          chapterTitle: chapter?.title,
          chapterNumber: updated.currentChapter != null
              ? updated.currentChapterIndex + 1
              : 0,
          chapterCount: updated.chapters.length,
          buffering: updated.isLoading,
          errorMessage: updated.errorMessage,
          accountId: widgetAccount(),
        );
      }
    }
  }

  var draining = false;
  var requested = false;
  Future<void> drain() async {
    requested = true;
    if (draining) return;
    draining = true;
    try {
      while (requested) {
        requested = false;
        final commands =
            await launcherPlaybackChannel.invokeListMethod<Map>('take');
        for (final command in commands ?? const <Map>[]) {
          try {
            await handle(command);
          } catch (error) {
            debugPrint('Launcher audio command failed: $error');
          }
        }
      }
    } on MissingPluginException {
      // The activity can attach the native channel after Dart starts.
    } finally {
      draining = false;
    }
  }

  launcherPlaybackChannel.setMethodCallHandler((call) async {
    if (call.method == 'available') unawaited(drain());
  });
  unawaited(drain());

  container.listen(audiobookProvider, (previous, state) {
    final track = state.currentTrack;
    if (track == null || state.isLoading || state.errorMessage != null) return;
    if (previous?.currentTrack == track &&
        previous?.isPlaying == state.isPlaying &&
        previous?.playbackSpeed == state.playbackSpeed &&
        previous?.currentChapterIndex == state.currentChapterIndex &&
        (previous?.position.inSeconds ?? 0) ~/ 15 ==
            state.position.inSeconds ~/ 15) {
      return;
    }
    if (!state.isPlaying &&
        container.read(audiobookPlaybackServiceProvider).player?.playing ==
            true) {
      return;
    }
    final chapter = state.currentChapter;
    unawaited(publishLauncherAudio(
      route: libraryAudioRoute(track),
      title: track.fileName,
      subtitle: chapter?.title ?? track.author ?? '',
      author: track.author,
      audiobookId: track.bookId,
      cover: track.coverUrl,
      authToken: container.read(authTokenProvider),
      playing: state.isPlaying,
      position: state.position.inMilliseconds,
      duration: state.duration.inMilliseconds,
      speed: state.playbackSpeed,
      chapterTitle: chapter?.title,
      chapterNumber: chapter != null ? state.currentChapterIndex + 1 : 0,
      chapterCount: state.chapters.length,
      buffering: state.isLoading,
      errorMessage: state.errorMessage,
      accountId: widgetAccount(),
    ));
  });
}
