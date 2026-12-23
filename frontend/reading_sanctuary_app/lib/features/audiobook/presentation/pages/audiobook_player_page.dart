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
  final bool autoPlay;

  const AudiobookPlayerPage({
    super.key,
    required this.audiobookId,
    this.autoPlay = false,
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
    if (!mounted) return;
    final playbackService = ref.read(audiobookPlaybackServiceProvider);

    if (playbackService.currentBook?.id != widget.audiobookId) {
      final localDb = ref.read(audiobookLocalDatasourceProvider);
      await localDb.init();
      if (!mounted) return;

      final book = localDb.getAudiobook(widget.audiobookId);
      if (book != null) {
        await playbackService.loadAudiobook(
          book: book,
          autoPlay: widget.autoPlay,
        );
      }
    } else if (widget.autoPlay && playbackService.player?.playing == false) {
      await playbackService.play();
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
                bookRemaining: book.totalDurationMs > 0
                    ? Duration(
                        milliseconds: (book.totalDurationMs - elapsedMs)
                            .clamp(0, book.totalDurationMs))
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
    final playbackService = ref.read(audiobookPlaybackServiceProvider);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => AudiobookOptionsSheet(
        book: book,
        initialVolumeBoost: playbackService.settings.volumeBoost,
        onSelectStatus: (status) {
          Navigator.pop(sheetContext);
          _saveBook(book.copyWith(
            status: status,
            metadata: {...book.metadata, 'manualStatus': 'true'},
          ));
        },
        onEdit: () {
          Navigator.pop(sheetContext);
          _editBook(book);
        },
        onVolumeBoostChanged: (value) {
          playbackService.setVolumeBoost(value);
        },
        onHide: () {
          Navigator.pop(sheetContext);
          _saveBook(book.copyWith(
            metadata: {...book.metadata, 'hidden': 'true'},
          ));
        },
        onDetails: () {
          Navigator.pop(sheetContext);
          context.push('/audiobooks/${book.id}');
        },
        onBookmarks: () {
          Navigator.pop(sheetContext);
          context.push('/audiobooks/bookmarks');
        },
        onHistory: () {
          Navigator.pop(sheetContext);
          context.push('/audiobooks/history');
        },
      ),
    );
  }
}

class AudiobookOptionsSheet extends StatefulWidget {
  final Audiobook book;
  final bool initialVolumeBoost;
  final ValueChanged<AudiobookStatus> onSelectStatus;
  final VoidCallback onEdit;
  final ValueChanged<bool> onVolumeBoostChanged;
  final VoidCallback onHide;
  final VoidCallback onDetails;
  final VoidCallback onBookmarks;
  final VoidCallback onHistory;

  const AudiobookOptionsSheet({
    super.key,
    required this.book,
    required this.initialVolumeBoost,
    required this.onSelectStatus,
    required this.onEdit,
    required this.onVolumeBoostChanged,
    required this.onHide,
    required this.onDetails,
    required this.onBookmarks,
    required this.onHistory,
  });

  @override
  State<AudiobookOptionsSheet> createState() => _AudiobookOptionsSheetState();
}

class _AudiobookOptionsSheetState extends State<AudiobookOptionsSheet> {
  static const Color _inkDark = Color(0xFF1E1533);
  static const Color _inkMuted = Color(0xFF7D7496);

  late bool _volumeBoost;

  @override
  void initState() {
    super.initState();
    _volumeBoost = widget.initialVolumeBoost;
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFFFAF9FE),
            Color(0xFFF0EBF9),
          ],
        ),
        border: Border(
          top: BorderSide(
            color: Colors.white.withValues(alpha: 0.95),
            width: 1.4,
          ),
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF4C3978).withValues(alpha: 0.22),
            blurRadius: 24,
            offset: const Offset(0, -6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
        child: Stack(
          children: [
            SafeArea(
              top: false,
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(22, 12, 22, 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // 3D Clay Drag Handle
                    Center(
                      child: Container(
                        width: 48,
                        height: 8,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(999),
                          gradient: const LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Color(0xFFFFFFFF),
                              Color(0xFFE1DAEF),
                            ],
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF7B67AB)
                                  .withValues(alpha: 0.22),
                              blurRadius: 5,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Book Title & Author
                    Text(
                      widget.book.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.inter(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.3,
                        color: _inkDark,
                      ),
                    ),
                    if (widget.book.author.trim().isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        widget.book.author,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: _inkMuted,
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),

                    // 3 Status Clay Pills
                    Row(
                      children: [
                        for (final (index, item) in [
                          (AudiobookStatus.notStarted, 'Not started'),
                          (AudiobookStatus.current, 'Current'),
                          (AudiobookStatus.completed, 'Completed'),
                        ].indexed) ...[
                          if (index > 0) const SizedBox(width: 10),
                          Expanded(
                            child: _ClayStatusPill(
                              label: item.$2,
                              selected: widget.book.status == item.$1,
                              onTap: () => widget.onSelectStatus(item.$1),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 18),

                    // Action Rows
                    _OptionsActionRow(
                      icon: Icons.edit_outlined,
                      label: 'Edit audiobook',
                      onTap: widget.onEdit,
                    ),
                    _VolumeBoostRow(
                      value: _volumeBoost,
                      onChanged: (val) {
                        setState(() => _volumeBoost = val);
                        widget.onVolumeBoostChanged(val);
                      },
                    ),
                    _OptionsActionRow(
                      icon: Icons.visibility_off_outlined,
                      label: 'Hide from audiobook library',
                      onTap: widget.onHide,
                    ),
                    _OptionsActionRow(
                      icon: Icons.info_outline_rounded,
                      label: 'Audiobook details, cover & deletion',
                      onTap: widget.onDetails,
                    ),
                    _OptionsActionRow(
                      icon: Icons.bookmark_border_rounded,
                      label: 'Saved Bookmarks',
                      onTap: widget.onBookmarks,
                    ),
                    _OptionsActionRow(
                      icon: Icons.history_rounded,
                      label: 'Listening History',
                      onTap: widget.onHistory,
                    ),
                  ],
                ),
              ),
            ),
            const _OptionsSparklesOverlay(),
          ],
        ),
      ),
    );
  }
}

class _ClayStatusPill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _ClayStatusPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: selected
                    ? const [Color(0xFF7E68F0), Color(0xFF5942CC)]
                    : const [Color(0xFFFFFEFB), Color(0xFFF2EDF9)],
              ),
              border: Border.all(
                color: selected
                    ? Colors.white.withValues(alpha: 0.30)
                    : Colors.white.withValues(alpha: 0.94),
                width: 1.1,
              ),
              boxShadow: [
                BoxShadow(
                  color: (selected
                          ? const Color(0xFF5B43D0)
                          : const Color(0xFF7B67AB))
                      .withValues(alpha: selected ? 0.36 : 0.22),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
                if (!selected)
                  BoxShadow(
                    color: Colors.white.withValues(alpha: 0.90),
                    blurRadius: 3,
                    offset: const Offset(0, -1.5),
                  ),
              ],
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (selected) ...[
                    const Icon(Icons.check_rounded,
                        size: 16, color: Colors.white),
                    const SizedBox(width: 5),
                  ],
                  Text(
                    label,
                    style: GoogleFonts.inter(
                      fontSize: 13.5,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                      color: selected ? Colors.white : const Color(0xFF1E1533),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _OptionsActionRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _OptionsActionRow({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 13),
          child: Row(
            children: [
              Icon(icon, size: 22, color: const Color(0xFF2D2148)),
              const SizedBox(width: 16),
              Expanded(
                child: Text(
                  label,
                  style: GoogleFonts.inter(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w500,
                    color: const Color(0xFF1E1533),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _VolumeBoostRow extends StatelessWidget {
  final bool value;
  final ValueChanged<bool> onChanged;

  const _VolumeBoostRow({
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () => onChanged(!value),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 11),
        child: Row(
          children: [
            Expanded(
              child: Text(
                'Volume boost',
                style: GoogleFonts.inter(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w500,
                  color: const Color(0xFF1E1533),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Semantics(
              toggled: value,
              child: GestureDetector(
                onTap: () => onChanged(!value),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  width: 52,
                  height: 30,
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(999),
                    color: value
                        ? const Color(0xFF6B52DE)
                        : Colors.white.withValues(alpha: 0.75),
                    border: Border.all(
                      color: value
                          ? const Color(0xFF5942CC)
                          : const Color(0xFF392B58),
                      width: 1.6,
                    ),
                  ),
                  child: AnimatedAlign(
                    duration: const Duration(milliseconds: 180),
                    alignment:
                        value ? Alignment.centerRight : Alignment.centerLeft,
                    child: Container(
                      width: 21,
                      height: 21,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: value ? Colors.white : const Color(0xFF352654),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OptionsSparklesOverlay extends StatelessWidget {
  const _OptionsSparklesOverlay();

  @override
  Widget build(BuildContext context) {
    return const IgnorePointer(
      child: Stack(
        children: [
          Positioned(
            right: 40,
            top: 30,
            child: _OptionsSparkle(size: 18, color: Color(0xFFEDD077)),
          ),
          Positioned(
            right: 26,
            top: 66,
            child: _OptionsSparkle(size: 10, color: Color(0xFFEDD077)),
          ),
          Positioned(
            right: 68,
            top: 84,
            child: _OptionsSparkle(size: 13, color: Color(0xFFF1A682)),
          ),
          Positioned(
            right: 36,
            top: 196,
            child: _OptionsSparkle(size: 14, color: Color(0xFFF1A682)),
          ),
          Positioned(
            left: 16,
            bottom: 154,
            child: _OptionsSparkle(size: 14, color: Color(0xFFF1A682)),
          ),
          Positioned(
            right: 112,
            bottom: 98,
            child: _OptionsSparkle(size: 10, color: Color(0xFFEDD077)),
          ),
          Positioned(
            right: 88,
            bottom: 62,
            child: _OptionsSparkle(size: 12, color: Color(0xFFEDD077)),
          ),
        ],
      ),
    );
  }
}

class _OptionsSparkle extends StatelessWidget {
  final double size;
  final Color color;

  const _OptionsSparkle({
    required this.size,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _OptionsSparklePainter(color),
    );
  }
}

class _OptionsSparklePainter extends CustomPainter {
  final Color color;

  const _OptionsSparklePainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final inner = (size.width / 2) * 0.24;

    final path = Path()
      ..moveTo(cx, 0)
      ..quadraticBezierTo(cx + inner * 0.6, cy - inner * 0.6, size.width, cy)
      ..quadraticBezierTo(cx + inner * 0.6, cy + inner * 0.6, cx, size.height)
      ..quadraticBezierTo(cx - inner * 0.6, cy + inner * 0.6, 0, cy)
      ..quadraticBezierTo(cx - inner * 0.6, cy - inner * 0.6, cx, 0)
      ..close();

    canvas.drawPath(
      path,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.lerp(color, Colors.white, 0.35)!,
            color,
            Color.lerp(color, const Color(0xFF9C5E45), 0.25)!,
          ],
        ).createShader(Offset.zero & size),
    );
  }

  @override
  bool shouldRepaint(_OptionsSparklePainter oldDelegate) =>
      oldDelegate.color != color;
}
