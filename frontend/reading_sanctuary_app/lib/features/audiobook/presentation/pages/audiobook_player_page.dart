import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../data/models/audiobook.dart';
import '../providers/audiobook_providers.dart';
import '../providers/audiobook_library_provider.dart';
import '../widgets/chapter_list.dart';
import '../widgets/sleep_timer_sheet.dart';
import '../widgets/bookmark_dialog.dart';
import '../widgets/clay_audio_player_view.dart';
import '../../services/audiobook_playback_service.dart';

class AudiobookPlayerPage extends ConsumerStatefulWidget {
  final String audiobookId;

  const AudiobookPlayerPage({
    super.key,
    required this.audiobookId,
  });

  @override
  ConsumerState<AudiobookPlayerPage> createState() =>
      _AudiobookPlayerPageState();
}

class _AudiobookPlayerPageState extends ConsumerState<AudiobookPlayerPage> {
  (int, Duration)? _previousPosition;

  Future<void> _selectChapter(
      AudiobookPlaybackService playback, int index) async {
    final player = playback.player;
    if (player == null) return;
    final previous = (playback.currentTrackIndex, player.position);
    try {
      await playback.playChapter(index);
      if (mounted) setState(() => _previousPosition = previous);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not jump to that chapter.')),
        );
      }
    }
  }

  Future<void> _returnToPosition(AudiobookPlaybackService playback) async {
    final previous = _previousPosition;
    if (previous == null) return;
    await playback.seekToTrack(previous.$1, previous.$2);
    if (mounted) setState(() => _previousPosition = null);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _ensureBookLoaded();
    });
  }

  Future<void> _ensureBookLoaded() async {
    final playbackService = ref.read(audiobookPlaybackServiceProvider);
    if (playbackService.currentBook?.id != widget.audiobookId) {
      final localDb = ref.read(audiobookLocalDatasourceProvider);
      await localDb.init();
      final book = localDb.getAudiobook(widget.audiobookId);
      if (book != null) {
        await playbackService.loadAudiobook(book: book, autoPlay: false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final playbackService = ref.watch(audiobookPlaybackServiceProvider);
    final book = playbackService.currentBook;
    final handler = playbackService.handler;

    if (book == null || handler == null) {
      return const Scaffold(
        backgroundColor: Color(0xFFDDD7F7),
        body: Center(
          child: CircularProgressIndicator(
            color: Color(0xFF4C2DB8),
          ),
        ),
      );
    }

    return StreamBuilder<bool>(
      stream: handler.player.playingStream,
      initialData: handler.player.playing,
      builder: (context, playingSnap) {
        final isPlaying = playingSnap.data ?? false;

        return StreamBuilder<Duration>(
          stream: handler.player.positionStream,
          initialData: handler.player.position,
          builder: (context, posSnap) {
            final currentTrack = playbackService.currentTrack;
            final tracks = playbackService.tracks;
            final position = posSnap.data ?? Duration.zero;
            final duration = handler.player.duration ??
                Duration(milliseconds: currentTrack?.durationMs ?? 0);

            final chapter = playbackService.currentChapter;
            final chapterIndex = playbackService.currentChapterIndex;
            final chapterCount = playbackService.chapters.length;
            final chapterTitle =
                chapter?.title ?? currentTrack?.chapterTitle ?? book.title;
            final chapterStart = chapter?.start ?? Duration.zero;
            final chapterDuration =
                chapter == null || chapter.end <= chapterStart
                    ? duration
                    : chapter.end - chapterStart;
            final chapterPosition = position < chapterStart
                ? Duration.zero
                : position - chapterStart;
            final elapsedMs = tracks
                    .take(playbackService.currentTrackIndex)
                    .fold<int>(0, (sum, track) => sum + track.durationMs) +
                position.inMilliseconds;

            return Scaffold(
              body: ClayAudioPlayerView(
                title: book.title,
                author: book.author,
                coverPath: book.coverPath,
                chapterTitle: chapterTitle,
                position: chapterPosition,
                duration: chapterDuration,
                bookProgress: book.totalDurationMs > 0
                    ? (elapsedMs / book.totalDurationMs).clamp(0.0, 1.0)
                    : null,
                chapterNumberLabel: chapterIndex < 0
                    ? null
                    : 'Chapter ${chapterIndex + 1} of $chapterCount',
                onPreviousChapter: chapterIndex > 0
                    ? () => _selectChapter(playbackService, chapterIndex - 1)
                    : null,
                onNextChapter: chapterIndex >= 0 &&
                        chapterIndex + 1 < chapterCount
                    ? () => _selectChapter(playbackService, chapterIndex + 1)
                    : null,
                onReturnToPosition: _previousPosition == null
                    ? null
                    : () => _returnToPosition(playbackService),
                isPlaying: isPlaying,
                playbackSpeed: playbackService.settings.playbackSpeed,
                silenceSkipping: playbackService.settings.silenceSkipping,
                isSleepTimerActive: playbackService.sleepTimer.isActive,
                sleepTimerRemaining: playbackService.sleepTimer.remaining,
                onBack: () => Navigator.pop(context),
                onOptions: () => _showMoreOptions(context, book),
                onPlayPause: () {
                  if (isPlaying) {
                    playbackService.pause();
                  } else {
                    playbackService.play();
                  }
                },
                onRewind15: () => playbackService.skipBackward(),
                onForward30: () => playbackService.skipForward(),
                onSeek: (target) => playbackService.seek(chapterStart + target),
                onChapters: () => _showChaptersSheet(context, playbackService),
                onSleepTimer: () =>
                    _showSleepTimerSheet(context, playbackService),
                onBookmark: () =>
                    _showBookmarkDialog(context, book, currentTrack, position),
                onSpeed: () => _showSpeedSelector(context, playbackService),
                onToggleSilence: () {
                  final cur = playbackService.settings.silenceSkipping;
                  playbackService.setSilenceSkipping(!cur);
                },
              ),
            );
          },
        );
      },
    );
  }

  void _showSpeedSelector(
      BuildContext context, AudiobookPlaybackService playback) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (context) {
        final speeds = [0.75, 1.0, 1.25, 1.5, 1.75, 2.0];
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  'Playback Speed',
                  style: GoogleFonts.inter(
                      fontSize: 18, fontWeight: FontWeight.w700),
                ),
              ),
              ...speeds.map((s) => ListTile(
                    title: Text('${s}x', textAlign: TextAlign.center),
                    selected: playback.settings.playbackSpeed == s,
                    onTap: () {
                      playback.setSpeed(s);
                      Navigator.pop(context);
                    },
                  )),
            ],
          ),
        );
      },
    );
  }

  void _showChaptersSheet(
    BuildContext context,
    AudiobookPlaybackService playback,
  ) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => ChapterListSheet(
        chapters: playback.chapters,
        activeChapterIndex: playback.currentChapterIndex,
        stopAtChapterEnd: playback.settings.stopAtChapterEnd,
        onSelectChapter: (idx) => _selectChapter(playback, idx),
        onToggleStopAtChapterEnd: (val) => playback.setStopAtChapterEnd(val),
      ),
    );
  }

  void _showSleepTimerSheet(
      BuildContext context, AudiobookPlaybackService playback) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => SleepTimerSheet(
        sleepTimer: playback.sleepTimer,
        onTimerStarted: () => setState(() {}),
      ),
    );
  }

  void _showBookmarkDialog(
    BuildContext context,
    Audiobook book,
    dynamic currentTrack,
    Duration position,
  ) {
    showDialog(
      context: context,
      builder: (context) => BookmarkDialog(
        position: position,
        chapterTitle: currentTrack?.chapterTitle ?? currentTrack?.fileName,
        onSave: (title, note, category, isFav) {
          final bookmarkService = ref.read(audiobookBookmarkServiceProvider);
          bookmarkService.createBookmark(
            audiobookId: book.id,
            trackId: currentTrack?.id,
            trackIndex:
                ref.read(audiobookPlaybackServiceProvider).currentTrackIndex,
            positionMs: position.inMilliseconds,
            title: title,
            note: note,
            category: category,
            isFavorite: isFav,
          );
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Bookmark saved!')),
          );
        },
      ),
    );
  }

  Future<void> _saveBook(Audiobook book) async {
    await ref.read(audiobookLocalDatasourceProvider).updateAudiobook(book);
    if (!mounted) return;
    ref.read(audiobookPlaybackServiceProvider).updateBookMetadata(book);
    await ref.read(audiobookLibraryProvider.notifier).refresh();
    if (mounted) setState(() {});
  }

  Future<void> _editBook(Audiobook book) async {
    final title = TextEditingController(text: book.title);
    final author = TextEditingController(text: book.author);
    final series = TextEditingController(text: book.metadata['series']);
    final part = TextEditingController(text: book.metadata['part']);
    final updated = await showDialog<Audiobook>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Edit audiobook'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                  controller: title,
                  decoration: const InputDecoration(labelText: 'Title')),
              TextField(
                  controller: author,
                  decoration: const InputDecoration(labelText: 'Author')),
              TextField(
                  controller: series,
                  decoration: const InputDecoration(labelText: 'Series')),
              TextField(
                  controller: part,
                  decoration: const InputDecoration(labelText: 'Part')),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialog),
              child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              if (title.text.trim().isEmpty) return;
              Navigator.pop(
                  dialog,
                  book.copyWith(
                    title: title.text.trim(),
                    author: author.text.trim(),
                    metadata: {
                      ...book.metadata,
                      'series': series.text.trim(),
                      'part': part.text.trim(),
                    },
                  ));
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    title.dispose();
    author.dispose();
    series.dispose();
    part.dispose();
    if (updated != null && mounted) await _saveBook(updated);
  }

  void _showMoreOptions(BuildContext context, Audiobook book) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (context) {
        return SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              ListTile(
                title: Text(book.title),
                subtitle: Text(book.author),
              ),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 6,
                children: [
                  for (final (status, label) in [
                    (AudiobookStatus.notStarted, 'Not started'),
                    (AudiobookStatus.current, 'Current'),
                    (AudiobookStatus.completed, 'Completed'),
                  ])
                    ChoiceChip(
                      label: Text(label),
                      selected: book.status == status,
                      onSelected: (_) {
                        Navigator.pop(context);
                        _saveBook(book.copyWith(
                          status: status,
                          metadata: {...book.metadata, 'manualStatus': 'true'},
                        ));
                      },
                    ),
                ],
              ),
              ListTile(
                leading: const Icon(Icons.edit_outlined),
                title: const Text('Edit audiobook'),
                onTap: () {
                  Navigator.pop(context);
                  _editBook(book);
                },
              ),
              SwitchListTile(
                title: const Text('Volume boost'),
                value: ref
                    .read(audiobookPlaybackServiceProvider)
                    .settings
                    .volumeBoost,
                onChanged: (value) {
                  Navigator.pop(context);
                  ref
                      .read(audiobookPlaybackServiceProvider)
                      .setVolumeBoost(value);
                },
              ),
              ListTile(
                leading: const Icon(Icons.visibility_off_outlined),
                title: const Text('Hide from audiobook library'),
                onTap: () {
                  Navigator.pop(context);
                  _saveBook(book.copyWith(
                    metadata: {...book.metadata, 'hidden': 'true'},
                  ));
                },
              ),
              ListTile(
                leading: const Icon(Icons.info_outline_rounded),
                title: const Text('Audiobook details, cover & deletion'),
                onTap: () {
                  Navigator.pop(context);
                  context.push('/audiobooks/${book.id}');
                },
              ),
              ListTile(
                leading: const Icon(Icons.bookmark_border_rounded),
                title: const Text('Saved Bookmarks'),
                onTap: () {
                  Navigator.pop(context);
                  context.push('/audiobooks/bookmarks');
                },
              ),
              ListTile(
                leading: const Icon(Icons.history_rounded),
                title: const Text('Listening History'),
                onTap: () {
                  Navigator.pop(context);
                  context.push('/audiobooks/history');
                },
              ),
            ],
          ),
        );
      },
    );
  }
}
