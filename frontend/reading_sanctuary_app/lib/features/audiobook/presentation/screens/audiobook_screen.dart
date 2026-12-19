import '../../../../shared/services/providers.dart';
import '../../../../shared/models/book.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../../core/widgets/clay_components.dart';
import '../../data/models/audio_track.dart';
import '../providers/audiobook_provider.dart';
import '../widgets/audiobook_chapter_list.dart';
import '../widgets/audiobook_sleep_timer.dart';
import '../widgets/audiobook_speed_selector.dart';
import '../widgets/clay_audio_player_view.dart';
import '../../../text_to_speech/presentation/screens/tts_screen.dart';

class AudiobookScreen extends ConsumerStatefulWidget {
  final String bookId;
  final String fileId;
  final String? bookTitle;
  final String? author;
  final String? format;
  final bool isTtsMode;
  final int? ttsStartPage;
  final int? ttsStartChapter;

  const AudiobookScreen({
    super.key,
    required this.bookId,
    required this.fileId,
    this.bookTitle,
    this.author,
    this.format,
    this.isTtsMode = false,
    this.ttsStartPage,
    this.ttsStartChapter,
  });

  @override
  ConsumerState<AudiobookScreen> createState() => _AudiobookScreenState();
}

class _AudiobookScreenState extends ConsumerState<AudiobookScreen> {
  @override
  void initState() {
    super.initState();
    if (!widget.isTtsMode) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _loadAudioTrack();
      });
    }
  }

  void _loadAudioTrack({String? selectedFileId, bool autoPlay = false}) {
    if (!mounted) return;
    final fileId = selectedFileId ?? widget.fileId;
    final book = ref
        .read(booksProvider)
        .valueOrNull
        ?.where((item) => item.id == widget.bookId)
        .firstOrNull;
    final attachment =
        book?.files.where((item) => item.id == fileId).firstOrNull;
    final track = AudioTrack(
      id: fileId,
      bookId: widget.bookId,
      fileId: fileId,
      fileName: attachment?.fileName ?? widget.bookTitle ?? 'Audiobook',
      format: attachment?.format.label ?? widget.format ?? 'MP3',
      fileSizeBytes: attachment?.fileSize ?? 0,
      author: widget.author ?? book?.author,
      coverUrl: book?.effectiveCoverUrl,
      durationMs: (attachment?.durationSeconds ?? 0) * 1000,
    );

    ref.read(audiobookProvider.notifier).loadAudio(
          track: track,
          autoPlay: autoPlay,
        );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.isTtsMode) {
      return TtsScreen(
        bookId: widget.bookId,
        fileId: widget.fileId,
        bookTitle: widget.bookTitle,
        fileFormat: widget.format,
        initialPage: widget.ttsStartPage,
        initialChapter: widget.ttsStartChapter,
      );
    }

    final audioState = ref.watch(audiobookProvider);

    if (audioState.errorMessage != null) {
      return Scaffold(
        backgroundColor: const Color(0xFFDDD7F7),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.error_outline_rounded,
                  size: 48,
                  color: ClayColors.coral,
                ),
                const SizedBox(height: 16),
                Text(
                  audioState.errorMessage!,
                  textAlign: TextAlign.center,
                  style: GoogleFonts.inter(
                    color: ClayColors.textDark,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: _loadAudioTrack,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: ClayColors.deepPurple,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  child: const Text('Retry'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final currentTitle = audioState.currentTrack?.fileName.isNotEmpty == true
        ? audioState.currentTrack!.fileName
        : widget.bookTitle ?? 'Audiobook';
    final currentAuthor =
        audioState.currentTrack?.author ?? widget.author ?? '';
    final chapterTitle = audioState.currentChapter?.title ??
        (audioState.chapters.isNotEmpty
            ? 'Chapter ${(audioState.currentChapterIndex + 1).toString().padLeft(2, '0')}'
            : currentTitle);

    final chapters = audioState.chapters;
    final index = audioState.currentChapterIndex;
    final total = audioState.duration;
    final elapsed = audioState.position;
    final chapter = audioState.currentChapter;
    final start = chapter?.start ?? Duration.zero;
    final end = chapter != null &&
            chapter.end > start &&
            (total == Duration.zero || chapter.end <= total)
        ? chapter.end
        : total;
    final span = end > start ? end - start : Duration.zero;
    final chapterElapsed = elapsed > start ? elapsed - start : Duration.zero;
    // Other owned audio attachments represent parts of the same audiobook.
    // Keep embedded chapter navigation within the currently loaded file.
    final allAudioFiles = ref.watch(booksProvider).valueOrNull
        ?.where((book) => book.id == widget.bookId)
        .firstOrNull?.files
        .where((file) => file.format.isAudio && file.id.isNotEmpty)
        .toList() ?? [];
    final activeFileId = audioState.currentTrack?.fileId ?? widget.fileId;
    final activeFileIndex =
        allAudioFiles.indexWhere((file) => file.id == activeFileId);
    final usingFileParts = allAudioFiles.length > 1 && chapters.length <= 1;
    final notifier = ref.read(audiobookProvider.notifier);

    return Scaffold(
      body: ClayAudioPlayerView(
        title: currentTitle,
        author: currentAuthor,
        chapterTitle: chapterTitle,
        coverPath: audioState.currentTrack?.coverUrl,
        position: chapterElapsed,
        duration: span,
        bookProgress: total > Duration.zero
            ? (elapsed.inMilliseconds / total.inMilliseconds).clamp(0.0, 1.0)
            : null,
        bookRemaining: total > elapsed ? total - elapsed : Duration.zero,
        chapterNumberLabel: usingFileParts && activeFileIndex >= 0
            ? 'Part ${activeFileIndex + 1} of ${allAudioFiles.length}'
            : chapters.isEmpty
                ? 'Chapter 1 of 1'
                : 'Chapter ${index + 1} of ${chapters.length}',
        onPreviousChapter: index > 0
            ? () => notifier.playChapter(index - 1)
            : usingFileParts && activeFileIndex > 0
                ? () => _loadAudioTrack(
                    selectedFileId: allAudioFiles[activeFileIndex - 1].id,
                    autoPlay: audioState.isPlaying)
                : null,
        onNextChapter: index + 1 < chapters.length
            ? () => notifier.playChapter(index + 1)
            : usingFileParts && activeFileIndex >= 0 &&
                    activeFileIndex + 1 < allAudioFiles.length
                ? () => _loadAudioTrack(
                    selectedFileId: allAudioFiles[activeFileIndex + 1].id,
                    autoPlay: audioState.isPlaying)
                : null,
        isPlaying: audioState.isPlaying,
        isLoading: audioState.isLoading,
        playbackSpeed: audioState.playbackSpeed,
        silenceSkipping: false,
        isSleepTimerActive: audioState.sleepTimerRemaining != null ||
            audioState.sleepTimerEndOfChapter,
        sleepTimerRemaining: audioState.sleepTimerRemaining,
        onBack: () => Navigator.of(context).maybePop(),
        onOptions: () => _showMoreOptionsSheet(context),
        onPlayPause: () {
          ref.read(audiobookProvider.notifier).togglePlayPause();
        },
        onRewind15: () {
          ref.read(audiobookProvider.notifier).skipBackward();
        },
        onForward30: () {
          ref.read(audiobookProvider.notifier).skipForward();
        },
        onSeek: (pos) {
          notifier.seek(start + pos);
        },
        onChapters: () {
          if (usingFileParts) {
            showModalBottomSheet<void>(
              context: context,
              isScrollControlled: true,
              builder: (sheetContext) => SafeArea(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: allAudioFiles.length,
                  itemBuilder: (ctx, partIndex) {
                    final part = allAudioFiles[partIndex];
                    return ListTile(
                      selected: partIndex == activeFileIndex,
                      leading: const Icon(Icons.library_music_outlined),
                      title: Text(part.fileName.isNotEmpty
                          ? part.fileName
                          : 'Part ${partIndex + 1}'),
                      subtitle: Text('Part ${partIndex + 1} of ${allAudioFiles.length}'),
                      onTap: () {
                        Navigator.pop(sheetContext);
                        _loadAudioTrack(
                          selectedFileId: part.id,
                          autoPlay: audioState.isPlaying,
                        );
                      },
                    );
                  },
                ),
              ),
            );
          } else {
            AudiobookChapterListSheet.show(
              context,
              chapters: audioState.chapters,
              currentChapterIndex: audioState.currentChapterIndex,
              onChapterSelected: (idx) {
                ref.read(audiobookProvider.notifier).playChapter(idx);
              },
            );
          }
        },
        onSleepTimer: () {
          AudiobookSleepTimerSheet.show(
            context,
            remainingTime: audioState.sleepTimerRemaining,
            endOfChapter: audioState.sleepTimerEndOfChapter,
            onTimerSelected: (duration, {endOfChapter = false}) {
              ref.read(audiobookProvider.notifier).setSleepTimer(
                    duration,
                    endOfChapter: endOfChapter,
                  );
            },
          );
        },
        onBookmark: () {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Position bookmarked')),
          );
        },
        onSpeed: () {
          AudiobookSpeedSelector.show(
            context,
            currentSpeed: audioState.playbackSpeed,
            onSpeedSelected: (spd) {
              ref.read(audiobookProvider.notifier).setSpeed(spd);
            },
          );
        },
        onToggleSilence: () {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Silence skipping: ON')),
          );
        },
      ),
    );
  }

  void _showMoreOptionsSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.info_outline_rounded),
              title: const Text('Track Details'),
              subtitle: Text(widget.bookTitle ?? 'Audiobook'),
              onTap: () => Navigator.pop(ctx),
            ),
            ListTile(
              leading: const Icon(Icons.bookmark_border_rounded),
              title: const Text('Bookmark current position'),
              onTap: () {
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Position bookmarked')),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
