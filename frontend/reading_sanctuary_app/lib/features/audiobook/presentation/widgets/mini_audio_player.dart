import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../providers/audiobook_provider.dart';
import '../providers/audiobook_providers.dart';
import '../widgets/audiobook_cover.dart';
import '../../../text_to_speech/presentation/providers/tts_provider.dart';
import '../../../narration/application/narration_controller.dart';
import '../../../narration/presentation/widgets/narration_sheet.dart';

class MiniAudioPlayer extends ConsumerWidget {
  const MiniAudioPlayer({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final newPlayback = ref.watch(audiobookPlaybackServiceProvider);
    final audioState = ref.watch(audiobookProvider);
    final ttsState = ref.watch(ttsProvider);
    final theme = Theme.of(context);

    ref.watch(standalonePlaybackStatusProvider);
    final bool isNewAudioActive = newPlayback.currentBook != null &&
        (!audioState.isPlaying || newPlayback.player?.playing == true);
    final bool isAudioActive =
        isNewAudioActive || audioState.currentTrack != null;
    final bool isTtsActive = ttsState.document != null;

    final narrationScope = ref.watch(activeNarrationScopeProvider);
    if (narrationScope != null) {
      final narration = ref.watch(narrationControllerProvider(narrationScope));
      if (narration.hasSession &&
          (narration.playing || narration.paused || narration.isBusy)) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(8, 6, 8, 4),
          child: NarrationCompactBar(
            scope: narrationScope,
            onExpand: () {
              final s = ref.read(narrationControllerProvider(narrationScope));
              context.push(
                '/reader/${Uri.encodeComponent(s.bookId)}/${Uri.encodeComponent(s.fileId)}'
                '?title=${Uri.encodeComponent(s.title)}&format=${Uri.encodeComponent(s.format)}',
              );
            },
          ),
        );
      }
    }

    if (!isAudioActive && !isTtsActive) {
      return const SizedBox.shrink();
    }

    if (isNewAudioActive) {
      final currentBook = newPlayback.currentBook!;
      final currentTrack = newPlayback.currentTrack;
      final player = newPlayback.handler?.player;
      final isPlaying = player?.playing ?? false;
      final pos = player?.position ?? Duration.zero;
      final dur = player?.duration ?? Duration.zero;
      final progress = dur.inMilliseconds > 0
          ? (pos.inMilliseconds / dur.inMilliseconds).clamp(0.0, 1.0)
          : 0.0;

      return Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
        child: Material(
        elevation: 8,
        color: theme.colorScheme.surfaceContainer,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () {
            context.push('/audiobooks/${currentBook.id}/player');
          },
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              LinearProgressIndicator(
                value: progress,
                minHeight: 2.5,
                backgroundColor: theme.colorScheme.surfaceContainerHighest,
                valueColor:
                    AlwaysStoppedAnimation<Color>(theme.colorScheme.primary),
              ),
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Row(
                  children: [
                    AudiobookCover(
                      coverPath: currentBook.coverPath,
                      title: currentBook.title,
                      author: currentBook.author,
                      width: 42,
                      height: 42,
                      borderRadius: 8,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            currentBook.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            currentTrack?.chapterTitle ?? currentBook.author,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.replay_10_rounded, size: 22),
                      tooltip: 'Rewind 15s',
                      onPressed: () => newPlayback.skipBackward(),
                    ),
                    IconButton(
                      icon: Icon(
                        isPlaying
                            ? Icons.pause_circle_filled_rounded
                            : Icons.play_circle_filled_rounded,
                        size: 32,
                        color: theme.colorScheme.primary,
                      ),
                      onPressed: () {
                        if (isPlaying) {
                          newPlayback.pause();
                        } else {
                          newPlayback.play();
                        }
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        ),
      );
    }

    final bool isAudio = audioState.currentTrack != null;
    final String title = isAudio
        ? (audioState.currentTrack?.fileName ?? 'Audiobook')
        : (ttsState.bookTitle ?? 'Text-to-Speech');
    final String subtitle =
        isAudio ? 'Audiobook' : 'TTS Chapter ${ttsState.currentChapter}';
    final bool isPlaying = isAudio ? audioState.isPlaying : ttsState.isSpeaking;

    final double progress = isAudio
        ? (audioState.duration.inMilliseconds > 0
            ? (audioState.position.inMilliseconds /
                    audioState.duration.inMilliseconds)
                .clamp(0.0, 1.0)
            : 0.0)
        : (ttsState.progressPercentage / 100.0).clamp(0.0, 1.0);

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
      child: Material(
      elevation: 8,
      color: theme.colorScheme.surfaceContainer,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () {
          if (isAudio && audioState.currentTrack != null) {
            final track = audioState.currentTrack!;
            context.pushNamed('listen', pathParameters: {
              'bookId': track.bookId,
              'fileId': track.fileId
            }, queryParameters: {
              'format': track.format,
              'title': track.fileName,
              if (track.author case final author?) 'author': author
            });
          } else if (!isAudio &&
              ref.read(ttsProvider.notifier).savedSourceId != null) {
            context.push(
                '/audiobooks/read-aloud/${ref.read(ttsProvider.notifier).savedSourceId}');
          } else if (!isAudio &&
              ttsState.bookId != null &&
              ttsState.fileId != null) {
            context.pushNamed('readAloud', pathParameters: {
              'bookId': ttsState.bookId!
            }, queryParameters: {
              'file': ttsState.fileId!,
              if (ttsState.bookTitle case final title?) 'title': title,
              if (ttsState.document case final document?)
                'format': document.format,
            });
          }
        },
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            LinearProgressIndicator(
              value: progress,
              minHeight: 2.5,
              backgroundColor: theme.colorScheme.surfaceContainerHighest,
              valueColor:
                  AlwaysStoppedAnimation<Color>(theme.colorScheme.primary),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                children: [
                  if (isAudio)
                    AudiobookCover(
                      coverPath: audioState.currentTrack?.coverUrl,
                      title: title,
                      width: 42,
                      height: 42,
                      showShadow: false,
                    )
                  else
                    const Icon(Icons.record_voice_over_rounded, size: 32),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          subtitle,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: Icon(
                      isPlaying
                          ? Icons.pause_circle_filled
                          : Icons.play_circle_filled,
                      size: 32,
                      color: theme.colorScheme.primary,
                    ),
                    onPressed: () {
                      if (isAudio) {
                        ref.read(audiobookProvider.notifier).togglePlayPause();
                      } else {
                        if (isPlaying) {
                          ref.read(ttsProvider.notifier).pause();
                        } else {
                          ref.read(ttsProvider.notifier).play();
                        }
                      }
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      ),
    );
  }
}
