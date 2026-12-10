import 'audiobook_artwork_uri.dart';
import '../../../core/services/ios_widget_service.dart';
import '../../reader/presentation/providers/reader_provider.dart';
import '../../../shared/services/providers.dart';
import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/models/audio_track.dart';
import '../presentation/providers/audiobook_provider.dart';
import '../presentation/providers/audiobook_providers.dart';

const launcherPlaybackChannel = MethodChannel('booklynn/widget_playback');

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

Future<void> publishLauncherAudio({
  required String route,
  required String title,
  required String subtitle,
  String? author,
  String? audiobookId,
  String? cover,
  String? authToken,
  required bool playing,
  required int position,
  required int duration,
  required double speed,
}) async {
  if (kIsWeb ||
      (defaultTargetPlatform != TargetPlatform.android &&
          defaultTargetPlatform != TargetPlatform.iOS)) return;
  final revision = ++_launcherStateRevision;
  final art = await audiobookArtworkUri(cover);
  if (revision != _launcherStateRevision) return;
  final resolvedCover =
      art?.scheme == 'file' ? art!.toFilePath() : art?.toString() ?? cover ?? '';

  if (defaultTargetPlatform == TargetPlatform.iOS) {
    final segments = Uri.tryParse(route)?.pathSegments ?? const <String>[];
    final resolvedId = audiobookId ??
        (segments.length >= 2 ? segments[1] : '');
    await IOSWidgetService.updateNowPlaying(
      title: title,
      author: author ?? subtitle,
      subtitle: subtitle,
      coverPath: resolvedCover,
      authToken: authToken,
      isPlaying: playing,
      positionMs: position,
      durationMs: duration,
      audiobookId: resolvedId,
      route: route,
      speed: speed,
    );
    return;
  }

  try {
    await launcherPlaybackChannel.invokeMethod<void>('state', {
      'json': jsonEncode({
        'route': route,
        'title': title,
        'subtitle': subtitle,
        'cover':
            art?.scheme == 'file' ? art!.toFilePath() : art?.toString() ?? '',
        'playing': playing,
        'percent':
            duration > 0 ? (position * 100 ~/ duration).clamp(0, 100) : 0,
        'speed': '${speed}×',
      }),
    });
  } on MissingPluginException {
    // The launcher bridge is only available in the Android activity/engine.
  } on PlatformException catch (error) {
    debugPrint('Launcher playback state: ${error.code}');
  }
}

void installLauncherPlayback(ProviderContainer container) {
  if (kIsWeb ||
      (defaultTargetPlatform != TargetPlatform.android &&
          defaultTargetPlatform != TargetPlatform.iOS)) return;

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
          await playback.skipBackward();
        case 'forward':
          await playback.skipForward();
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
        unawaited(publishLauncherAudio(
          route: libraryAudioRoute(track),
          title: track.fileName,
          subtitle: updated.chapters
                  .elementAtOrNull(updated.currentChapterIndex)
                  ?.title ??
              track.author ??
              '',
          author: track.author,
          audiobookId: track.bookId,
          cover: track.coverUrl,
          authToken: container.read(authTokenProvider),
          playing: updated.isPlaying,
          position: updated.position.inMilliseconds,
          duration: updated.duration.inMilliseconds,
          speed: updated.playbackSpeed,
        ));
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
        (previous?.position.inSeconds ?? 0) ~/ 15 ==
            state.position.inSeconds ~/ 15) {
      return;
    }
    if (!state.isPlaying &&
        container.read(audiobookPlaybackServiceProvider).player?.playing ==
            true) {
      return;
    }
    unawaited(publishLauncherAudio(
      route: libraryAudioRoute(track),
      title: track.fileName,
      subtitle:
          state.chapters.elementAtOrNull(state.currentChapterIndex)?.title ??
              track.author ??
              '',
      author: track.author,
      audiobookId: track.bookId,
      cover: track.coverUrl,
      authToken: container.read(authTokenProvider),
      playing: state.isPlaying,
      position: state.position.inMilliseconds,
      duration: state.duration.inMilliseconds,
      speed: state.playbackSpeed,
    ));
  });
}
