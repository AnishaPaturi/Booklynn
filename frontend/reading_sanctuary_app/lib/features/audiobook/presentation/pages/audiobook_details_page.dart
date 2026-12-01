import 'dart:math' as math;
import 'package:html/parser.dart' as html;
import 'package:flutter/foundation.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../../app/theme/app_colors.dart';
import '../../data/models/audiobook.dart';
import '../providers/audiobook_library_provider.dart';
import '../providers/audiobook_providers.dart';
import '../widgets/audiobook_cover.dart';
import '../widgets/clay_audio_player_view.dart';
import '../../utils/audiobook_duration_utils.dart';

class AudiobookDetailsPage extends ConsumerStatefulWidget {
  final String audiobookId;

  const AudiobookDetailsPage({
    super.key,
    required this.audiobookId,
  });

  @override
  ConsumerState<AudiobookDetailsPage> createState() =>
      _AudiobookDetailsPageState();
}

class _AudiobookDetailsPageState extends ConsumerState<AudiobookDetailsPage> {
  bool _aboutExpanded = false;
  bool _metadataExpanded = false;

  void _handleBack() {
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
      return;
    }
    GoRouter.maybeOf(context)?.go('/audiobooks');
  }

  @override
  Widget build(BuildContext context) {
    final localDb = ref.watch(audiobookLocalDatasourceProvider);
    final book = localDb.getAudiobook(widget.audiobookId);

    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = isDark ? const Color(0xFFD8C6FF) : const Color(0xFF5D46AC);

    if (book == null || book.deletedAt != null) {
      return Scaffold(
        backgroundColor:
            isDark ? const Color(0xFF1D172B) : const Color(0xFFECE7FA),
        appBar: AppBar(backgroundColor: Colors.transparent, elevation: 0),
        body: const Center(child: Text('Audiobook not found')),
      );
    }

    final tracks = localDb.getTracksForBook(book.id);
    final chapters = localDb.getChaptersForBook(book.id);
    final progress = localDb.getProgress(book.id);
    final bookmarks = localDb.getBookmarks(book.id);

    final posMs = progress?.positionMs ?? 0;
    final totalMs = book.totalDurationMs;
    final ratio = totalMs > 0 ? (posMs / totalMs).clamp(0.0, 1.0) : 0.0;
    final statusLabel = book.status == AudiobookStatus.completed
        ? 'Completed'
        : (posMs > 0 || ratio > 0
            ? '${(ratio * 100).toInt()}% completed'
            : 'Not started');
    final hasEmbeddedChapters =
        chapters.any((chapter) => chapter.id.startsWith('embedded:'));

    return Scaffold(
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: isDark
                ? const [
                    Color(0xFF231B33),
                    Color(0xFF1A1427),
                    Color(0xFF241C35),
                  ]
                : const [
                    Color(0xFFEEE9FC),
                    Color(0xFFF3F0FD),
                    Color(0xFFE7E1F9),
                  ],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              // Top Action Bar: Peach Back Button | Change Cover | Delete
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 680),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        _ClaySquareActionButton(
                          icon: Icons.arrow_back_rounded,
                          tooltip: 'Back',
                          colors: isDark
                              ? const [Color(0xFF5D4638), Color(0xFF473429)]
                              : const [Color(0xFFF9DFC2), Color(0xFFF0C79E)],
                          iconColor: isDark
                              ? const Color(0xFFFFE4C4)
                              : const Color(0xFF3E296F),
                          shadowColor: const Color(0x337A4B24),
                          onTap: _handleBack,
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _ClaySquareActionButton(
                              icon: Icons.image_outlined,
                              tooltip: 'Change Cover',
                              colors: isDark
                                  ? const [Color(0xFF473768), Color(0xFF35284E)]
                                  : const [
                                      Color(0xFFE5DCFA),
                                      Color(0xFFCBBCEE)
                                    ],
                              iconColor: isDark
                                  ? const Color(0xFFD6C4FF)
                                  : const Color(0xFF4B328A),
                              shadowColor: const Color(0x33533B94),
                              onTap: () => _showCoverOptions(context, book),
                            ),
                            const SizedBox(width: 10),
                            _ClaySquareActionButton(
                              icon: Icons.delete_outline_rounded,
                              tooltip: 'Delete',
                              colors: isDark
                                  ? const [Color(0xFF7D342C), Color(0xFF60241E)]
                                  : const [
                                      Color(0xFFF18B76),
                                      Color(0xFFDE624B)
                                    ],
                              iconColor: isDark
                                  ? const Color(0xFFFFDAD3)
                                  : const Color(0xFF711F17),
                              shadowColor: const Color(0x40A13222),
                              onTap: () => _confirmDelete(context, book),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
                  physics: const BouncingScrollPhysics(),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 680),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // Hero 3D Clay Book Cover with Sparkles
                          Center(
                            child: _ClayDetailsHeroCover(
                              coverPath: book.coverPath,
                              title: book.title,
                              author: book.author,
                              isDark: isDark,
                            ),
                          ),
                          const SizedBox(height: 18),

                          // Book Title
                          Text(
                            book.title,
                            textAlign: TextAlign.center,
                            style: GoogleFonts.nunito(
                              fontSize: 25,
                              fontWeight: FontWeight.w900,
                              height: 1.18,
                              color: isDark
                                  ? Colors.white
                                  : const Color(0xFF2A1E48),
                            ),
                          ),
                          const SizedBox(height: 6),

                          // Author
                          Text(
                            book.author,
                            textAlign: TextAlign.center,
                            style: GoogleFonts.inter(
                              fontSize: 15,
                              fontWeight: FontWeight.w500,
                              color: isDark
                                  ? Colors.white70
                                  : const Color(0xFF695B88),
                            ),
                          ),
                          if (book.narrator != null) ...[
                            const SizedBox(height: 3),
                            Text(
                              'Narrated by ${book.narrator}',
                              textAlign: TextAlign.center,
                              style: GoogleFonts.inter(
                                fontSize: 12,
                                color: isDark
                                    ? Colors.white54
                                    : const Color(0xFF8376A1),
                              ),
                            ),
                          ],
                          const SizedBox(height: 18),

                          // Expandable Peach Clay Pill: About this book
                          if (book.description case final description?) ...[
                            _ClayExpandablePeachPill(
                              title: 'About this book',
                              expanded: _aboutExpanded,
                              isDark: isDark,
                              onToggle: () => setState(
                                  () => _aboutExpanded = !_aboutExpanded),
                              child: Text(
                                _descriptionText(description),
                                style: GoogleFonts.inter(
                                  fontSize: 13.5,
                                  height: 1.5,
                                  color: isDark
                                      ? Colors.white70
                                      : const Color(0xFF3E2D24),
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                          ],

                          // Expandable Peach Clay Pill: Audio metadata
                          if (book.metadata.isNotEmpty) ...[
                            _ClayExpandablePeachPill(
                              title: 'Audio metadata',
                              expanded: _metadataExpanded,
                              isDark: isDark,
                              onToggle: () => setState(
                                  () => _metadataExpanded = !_metadataExpanded),
                              child: Column(
                                children: [
                                  for (final field in book.metadata.entries)
                                    if (field.key != 'Description')
                                      Padding(
                                        padding: const EdgeInsets.symmetric(
                                            vertical: 4),
                                        child: Row(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Expanded(
                                              flex: 2,
                                              child: Text(
                                                field.key,
                                                style: GoogleFonts.inter(
                                                  fontSize: 12.5,
                                                  fontWeight: FontWeight.w700,
                                                  color: isDark
                                                      ? Colors.white
                                                      : const Color(0xFF2D1E18),
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            Expanded(
                                              flex: 3,
                                              child: Text(
                                                field.value,
                                                style: GoogleFonts.inter(
                                                  fontSize: 12.5,
                                                  color: isDark
                                                      ? Colors.white70
                                                      : const Color(0xFF4B3830),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 14),
                          ],

                          // Progress Banner Card
                          Container(
                            padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? const Color(0xFF2B223D)
                                  : const Color(0xFFFCF8E6),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: isDark
                                    ? Colors.white12
                                    : Colors.white.withValues(alpha: 0.92),
                                width: 1.4,
                              ),
                              boxShadow: isDark
                                  ? null
                                  : const [
                                      BoxShadow(
                                        color: Color(0x225B459E),
                                        blurRadius: 18,
                                        offset: Offset(0, 8),
                                      ),
                                    ],
                            ),
                            child: Column(
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        statusLabel,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: GoogleFonts.inter(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 14,
                                          color: isDark
                                              ? Colors.white
                                              : const Color(0xFF2A1E48),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Flexible(
                                      child: Text(
                                        '${AudiobookDurationUtils.formatDuration(Duration(milliseconds: posMs))} / ${AudiobookDurationUtils.formatDuration(Duration(milliseconds: totalMs))}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        textAlign: TextAlign.right,
                                        style: GoogleFonts.inter(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w500,
                                          color: isDark
                                              ? Colors.white70
                                              : const Color(0xFF463B66),
                                          fontFeatures: const [
                                            FontFeature.tabularFigures()
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                _ClayDetailsProgressTrack(
                                  ratio: ratio,
                                  isDark: isDark,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),

                          // Primary CTA Button: Resume Playback / Start Listening
                          Stack(
                            clipBehavior: Clip.none,
                            children: [
                              Container(
                                width: double.infinity,
                                height: 54,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(999),
                                  gradient: const LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: [
                                      Color(0xFF6A4FCC),
                                      Color(0xFF5335B2),
                                      Color(0xFF472C9E),
                                    ],
                                  ),
                                  border: Border.all(
                                    color: const Color(0xFF8C76E2)
                                        .withValues(alpha: 0.7),
                                    width: 1,
                                  ),
                                  boxShadow: const [
                                    BoxShadow(
                                      color: Color(0x4D4B2FA8),
                                      blurRadius: 14,
                                      offset: Offset(0, 6),
                                    ),
                                  ],
                                ),
                                child: ElevatedButton.icon(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.transparent,
                                    foregroundColor: Colors.white,
                                    shadowColor: Colors.transparent,
                                    elevation: 0,
                                    shape: const StadiumBorder(),
                                  ),
                                  icon: const Icon(Icons.play_arrow_rounded,
                                      size: 26),
                                  label: Text(
                                    ratio > 0 && ratio < 1.0
                                        ? 'Resume Playback'
                                        : 'Start Listening',
                                    style: GoogleFonts.inter(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  onPressed: () async {
                                    if (kIsWeb) {
                                      context.push(
                                          '/audiobooks/${book.id}/player');
                                      return;
                                    }
                                    final playback = ref.read(
                                        audiobookPlaybackServiceProvider);
                                    await playback.loadAudiobook(
                                        book: book, autoPlay: true);
                                    if (context.mounted) {
                                      context.push(
                                          '/audiobooks/${book.id}/player');
                                    }
                                  },
                                ),
                              ),
                              const Positioned(
                                right: -2,
                                top: -6,
                                child: IgnorePointer(
                                  child: ClaySparkle(
                                    size: 13,
                                    color: Color(0xFFF6C65B),
                                  ),
                                ),
                              ),
                              const Positioned(
                                right: -10,
                                top: 6,
                                child: IgnorePointer(
                                  child: ClaySparkle(
                                    size: 9,
                                    color: Color(0xFFEC8464),
                                  ),
                                ),
                              ),
                            ],
                          ),

                          const SizedBox(height: 18),

                          // Expandable Chapters Section
                          if (hasEmbeddedChapters) ...[
                            Theme(
                              data: theme.copyWith(
                                  dividerColor: Colors.transparent),
                              child: ExpansionTile(
                                tilePadding:
                                    const EdgeInsets.symmetric(horizontal: 4),
                                iconColor: isDark
                                    ? Colors.white
                                    : const Color(0xFF2A1E48),
                                collapsedIconColor: isDark
                                    ? Colors.white
                                    : const Color(0xFF2A1E48),
                                title: Text(
                                  'Chapters (${chapters.length})',
                                  style: GoogleFonts.inter(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w600,
                                    color: isDark
                                        ? Colors.white
                                        : const Color(0xFF2A1E48),
                                  ),
                                ),
                                children: [
                                  for (final chapter in chapters)
                                    Container(
                                      margin: const EdgeInsets.only(bottom: 8),
                                      decoration: BoxDecoration(
                                        color: isDark
                                            ? const Color(0xFF2D2342)
                                            : const Color(0xFFEAE3FA),
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                      child: Material(
                                        type: MaterialType.transparency,
                                        borderRadius: BorderRadius.circular(14),
                                        clipBehavior: Clip.antiAlias,
                                        child: ListTile(
                                          dense: true,
                                          contentPadding:
                                              const EdgeInsets.symmetric(
                                                  horizontal: 14, vertical: 2),
                                          title: Text(
                                            chapter.title,
                                            style: GoogleFonts.inter(
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.w600,
                                              color: isDark
                                                  ? Colors.white
                                                  : const Color(0xFF2A1E48),
                                            ),
                                          ),
                                          trailing: Text(
                                            AudiobookDurationUtils
                                                .formatDuration(chapter.start),
                                            style: GoogleFonts.inter(
                                              fontSize: 12,
                                              color: isDark
                                                  ? Colors.white60
                                                  : const Color(0xFF5D507A),
                                            ),
                                          ),
                                          onTap: () async {
                                            final index = tracks.indexWhere(
                                                (track) =>
                                                    track.id ==
                                                    chapter.trackId);
                                            if (index < 0) return;
                                            if (!kIsWeb) {
                                              await ref
                                                  .read(
                                                      audiobookPlaybackServiceProvider)
                                                  .loadAudiobook(
                                                    book: book,
                                                    initialTrackIndex: index,
                                                    initialPosition:
                                                        chapter.start,
                                                    autoPlay: true,
                                                  );
                                            }
                                            if (context.mounted) {
                                              context.push(
                                                  '/audiobooks/${book.id}/player');
                                            }
                                          },
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 10),
                          ],

                          // Track List Header
                          Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              'Tracks (${tracks.length})',
                              style: GoogleFonts.nunito(
                                fontSize: 19,
                                fontWeight: FontWeight.w900,
                                color: isDark
                                    ? Colors.white
                                    : const Color(0xFF2A1E48),
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),

                          // Track Cards
                          ListView.builder(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            itemCount: tracks.length,
                            itemBuilder: (context, index) {
                              final t = tracks[index];
                              return Container(
                                margin: const EdgeInsets.only(bottom: 10),
                                decoration: BoxDecoration(
                                  color: isDark
                                      ? const Color(0xFF2D2342)
                                      : const Color(0xFFE7E0F8),
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: isDark
                                        ? Colors.white10
                                        : Colors.white.withValues(alpha: 0.7),
                                    width: 1,
                                  ),
                                  boxShadow: isDark
                                      ? null
                                      : const [
                                          BoxShadow(
                                            color: Color(0x145B459E),
                                            blurRadius: 10,
                                            offset: Offset(0, 4),
                                          ),
                                        ],
                                ),
                                child: Material(
                                  type: MaterialType.transparency,
                                  borderRadius: BorderRadius.circular(16),
                                  clipBehavior: Clip.antiAlias,
                                  child: ListTile(
                                    contentPadding: const EdgeInsets.symmetric(
                                        horizontal: 14, vertical: 2),
                                    leading: Container(
                                      width: 30,
                                      height: 30,
                                      decoration: BoxDecoration(
                                        color: isDark
                                            ? const Color(0xFF3E3159)
                                            : const Color(0xFFFCF8E6),
                                        shape: BoxShape.circle,
                                      ),
                                      child: Center(
                                        child: Text(
                                          '${t.trackOrder}',
                                          style: GoogleFonts.inter(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                            color: isDark
                                                ? Colors.white
                                                : const Color(0xFF2A1E48),
                                          ),
                                        ),
                                      ),
                                    ),
                                    title: Text(
                                      t.chapterTitle ?? t.fileName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: GoogleFonts.inter(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                        color: isDark
                                            ? Colors.white
                                            : const Color(0xFF2A1E48),
                                      ),
                                    ),
                                    trailing: Text(
                                      AudiobookDurationUtils.formatDuration(
                                        Duration(milliseconds: t.durationMs),
                                      ),
                                      style: GoogleFonts.inter(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w500,
                                        color: isDark
                                            ? Colors.white70
                                            : const Color(0xFF473B66),
                                        fontFeatures: const [
                                          FontFeature.tabularFigures()
                                        ],
                                      ),
                                    ),
                                    onTap: () async {
                                      if (!kIsWeb) {
                                        final playback = ref.read(
                                            audiobookPlaybackServiceProvider);
                                        await playback.loadAudiobook(
                                          book: book,
                                          initialTrackIndex: index,
                                          autoPlay: true,
                                        );
                                      }
                                      if (context.mounted) {
                                        context.push(
                                            '/audiobooks/${book.id}/player');
                                      }
                                    },
                                  ),
                                ),
                              );
                            },
                          ),

                          if (bookmarks.isNotEmpty) ...[
                            const SizedBox(height: 18),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: Text(
                                'Bookmarks (${bookmarks.length})',
                                style: GoogleFonts.nunito(
                                  fontSize: 19,
                                  fontWeight: FontWeight.w900,
                                  color: isDark
                                      ? Colors.white
                                      : const Color(0xFF2A1E48),
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),
                            ...bookmarks.map(
                              (b) => Container(
                                margin: const EdgeInsets.only(bottom: 8),
                                decoration: BoxDecoration(
                                  color: isDark
                                      ? const Color(0xFF2D2342)
                                      : const Color(0xFFE7E0F8),
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                child: Material(
                                  type: MaterialType.transparency,
                                  borderRadius: BorderRadius.circular(16),
                                  clipBehavior: Clip.antiAlias,
                                  child: ListTile(
                                    dense: true,
                                    contentPadding: const EdgeInsets.symmetric(
                                        horizontal: 14, vertical: 2),
                                    leading: Icon(
                                      b.isFavorite
                                          ? Icons.star_rounded
                                          : Icons.bookmark_rounded,
                                      color: b.isFavorite
                                          ? AppColors.gold
                                          : primary,
                                    ),
                                    title: Text(
                                      b.title,
                                      style: GoogleFonts.inter(
                                        fontWeight: FontWeight.w600,
                                        color: isDark
                                            ? Colors.white
                                            : const Color(0xFF2A1E48),
                                      ),
                                    ),
                                    subtitle: Text(
                                      '${b.category.toUpperCase()} · ${AudiobookDurationUtils.formatDuration(Duration(milliseconds: b.positionMs))}',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: isDark
                                            ? Colors.white60
                                            : const Color(0xFF5D507A),
                                      ),
                                    ),
                                    onTap: () async {
                                      if (!kIsWeb) {
                                        final playback = ref.read(
                                            audiobookPlaybackServiceProvider);
                                        await playback.loadAudiobook(
                                          book: book,
                                          initialTrackIndex: b.trackIndex,
                                          initialPosition: Duration(
                                              milliseconds: b.positionMs),
                                          autoPlay: true,
                                        );
                                      }
                                      if (context.mounted) {
                                        context.push(
                                            '/audiobooks/${book.id}/player');
                                      }
                                    },
                                  ),
                                ),
                              ),
                            ),
                          ],

                          const SizedBox(height: 36),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showCoverOptions(BuildContext context, Audiobook book) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (context) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.file_upload_outlined),
                title: const Text('Pick Image from Device'),
                onTap: () async {
                  Navigator.pop(context);
                  final result = await FilePicker.platform.pickFiles(type: FileType.image, withData: kIsWeb);
                  if (result != null && mounted) {
                    final artworkService = ref.read(audiobookArtworkServiceProvider);
                    final file = result.files.single;
                    final bytes = kIsWeb ? file.bytes : null;
                    final path = kIsWeb ? null : file.path;
                    final savedPath = bytes != null
                        ? await artworkService.saveEmbeddedArtwork(bytes)
                        : path != null ? await artworkService.saveCustomArtwork(path) : null;
                    if (!mounted) return;
                    if (savedPath != null) {
                      final updated = book.copyWith(coverPath: savedPath);
                      await ref.read(audiobookLocalDatasourceProvider).updateAudiobook(updated);
                      setState(() {});
                    }
                  }
                },
              ),
              ListTile(
                leading: const Icon(Icons.search_rounded),
                title: const Text('Search Online Covers (OpenLibrary)'),
                onTap: () {
                  Navigator.pop(context);
                  _searchOnlineCoverDialog(context, book);
                },
              ),
            ],
          ),
        );
      },
    );
  }

  void _searchOnlineCoverDialog(BuildContext context, Audiobook book) async {
    final artworkService = ref.read(audiobookArtworkServiceProvider);
    showDialog(
      context: context,
      builder: (context) {
        return FutureBuilder(
          future: artworkService.searchOnlineCovers(title: book.title, author: book.author),
          builder: (context, snapshot) {
            if (!snapshot.hasData) {
              return const AlertDialog(
                content: SizedBox(
                  height: 100,
                  child: Center(child: CircularProgressIndicator()),
                ),
              );
            }

            final results = snapshot.data!;
            if (results.isEmpty) {
              return AlertDialog(
                title: const Text('Online Covers'),
                content: const Text('No matching covers found for this book.'),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close'))
                ],
              );
            }

            return AlertDialog(
              title: const Text('Select a Cover'),
              content: SizedBox(
                width: double.maxFinite,
                height: 300,
                child: GridView.builder(
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    childAspectRatio: 0.7,
                    crossAxisSpacing: 10,
                    mainAxisSpacing: 10,
                  ),
                  itemCount: results.length,
                  itemBuilder: (context, index) {
                    final item = results[index];
                    return InkWell(
                      onTap: () async {
                        final savedPath = await artworkService.downloadAndSaveCover(item.fullCoverUrl);
                        if (savedPath != null) {
                          final updated = book.copyWith(coverPath: savedPath);
                          await ref.read(audiobookLocalDatasourceProvider).updateAudiobook(updated);
                          if (mounted) setState(() {});
                        }
                        if (context.mounted) Navigator.pop(context);
                      },
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Image.network(item.thumbnailUrl, fit: BoxFit.cover),
                      ),
                    );
                  },
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _confirmDelete(BuildContext context, Audiobook book) {
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Remove Audiobook'),
        content: Text('Are you sure you want to remove "${book.title}" from your library? Audio files on your device will remain intact.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel')),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: Colors.redAccent),
            onPressed: () async {
              Navigator.pop(dialogContext);
              await ref.read(audiobookLibraryProvider.notifier).deleteAudiobook(book.id);
              if (mounted) Navigator.pop(this.context);
            },
            child: const Text('Remove'),
          ),
        ],
      ),
    );
  }
}

String _descriptionText(String source) {
  if (!RegExp(r'</?[a-z][^>]*>', caseSensitive: false).hasMatch(source)) {
    return source;
  }
  final spaced = source
      .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
      .replaceAllMapped(
        RegExp(r'</(?:p|div|li|h[1-6])\s*>', caseSensitive: false),
        (match) => '${match[0]}\n\n',
      );
  final fragment = html.parseFragment(spaced);
  for (final element in fragment.querySelectorAll('script, style')) {
    element.remove();
  }
  return fragment.nodes.map((node) => node.text ?? '').join().trim();
}

class _ClaySquareActionButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final List<Color> colors;
  final Color iconColor;
  final Color shadowColor;
  final VoidCallback onTap;

  const _ClaySquareActionButton({
    required this.icon,
    required this.tooltip,
    required this.colors,
    required this.iconColor,
    required this.shadowColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: colors,
          ),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.45),
            width: 1.1,
          ),
          boxShadow: [
            BoxShadow(
              color: shadowColor,
              blurRadius: 10,
              offset: const Offset(0, 5),
            ),
            BoxShadow(
              color: Colors.white.withValues(alpha: 0.6),
              blurRadius: 3,
              offset: const Offset(-1, -1),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: onTap,
            child: Center(
              child: Icon(icon, size: 22, color: iconColor),
            ),
          ),
        ),
      ),
    );
  }
}

class _ClayDetailsHeroCover extends StatelessWidget {
  final String? coverPath;
  final String title;
  final String author;
  final bool isDark;

  const _ClayDetailsHeroCover({
    required this.coverPath,
    required this.title,
    required this.author,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 248,
      height: 196,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          // Floating Clay Sparkles & Confetti around the book
          const Positioned(
            left: 14,
            top: 24,
            child: _ClayConfettiDash(
              color: Color(0xFFA794E0),
              angle: -0.65,
              length: 12,
            ),
          ),
          const Positioned(
            left: 26,
            top: 16,
            child: _ClayConfettiDash(
              color: Color(0xFFB4A3E8),
              angle: -0.25,
              length: 10,
            ),
          ),
          Positioned(
            left: 0,
            top: 86,
            child: ClaySparkle(
              size: 10,
              color: Colors.white.withValues(alpha: 0.75),
            ),
          ),
          const Positioned(
            left: 10,
            bottom: 34,
            child: ClaySparkle(
              size: 16,
              color: Color(0xFFDF7E6D),
            ),
          ),
          const Positioned(
            right: 8,
            top: 40,
            child: ClaySparkle(
              size: 18,
              color: Color(0xFFF7C948),
            ),
          ),
          const Positioned(
            right: 4,
            top: 76,
            child: ClaySparkle(
              size: 12,
              color: Color(0xFFB5A5E3),
            ),
          ),
          const Positioned(
            right: 14,
            bottom: 24,
            child: _ClayConfettiDash(
              color: Color(0xFFED8E70),
              angle: 1.15,
              length: 11,
            ),
          ),
          const Positioned(
            right: 26,
            bottom: 14,
            child: _ClayConfettiDash(
              color: Color(0xFFD66D53),
              angle: 0.9,
              length: 9,
            ),
          ),

          // Chunky 3D Pastel Lavender Book Casing
          Container(
            width: 176,
            height: 184,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: isDark
                    ? const [Color(0xFF6B589F), Color(0xFF4A3A77)]
                    : const [Color(0xFFB8A8E8), Color(0xFF9683CF)],
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF4A3485)
                      .withValues(alpha: isDark ? 0.5 : 0.32),
                  blurRadius: 24,
                  offset: const Offset(0, 14),
                ),
                if (!isDark)
                  const BoxShadow(
                    color: Colors.white,
                    blurRadius: 8,
                    offset: Offset(-3, -3),
                  ),
              ],
            ),
            child: Stack(
              children: [
                // Creamy page edge block along the bottom
                Positioned(
                  left: 10,
                  right: 10,
                  bottom: 6,
                  height: 16,
                  child: Container(
                    decoration: BoxDecoration(
                      color: const Color(0xFFF6EEDB),
                      borderRadius: const BorderRadius.vertical(
                        bottom: Radius.circular(12),
                      ),
                      border: Border.all(
                        color: const Color(0xFFE0D2B5),
                        width: 1,
                      ),
                    ),
                  ),
                ),

                // Front Cover Artwork inset
                Positioned(
                  left: 7,
                  right: 7,
                  top: 6,
                  bottom: 18,
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x28000000),
                          blurRadius: 6,
                          offset: Offset(0, 3),
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: AudiobookCover(
                        coverPath: coverPath,
                        title: title,
                        author: author,
                        width: 162,
                        height: 160,
                        borderRadius: 16,
                        showShadow: false,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ClayConfettiDash extends StatelessWidget {
  final Color color;
  final double angle;
  final double length;

  const _ClayConfettiDash({
    required this.color,
    required this.angle,
    required this.length,
  });

  @override
  Widget build(BuildContext context) {
    return Transform.rotate(
      angle: angle,
      child: Container(
        width: 4,
        height: length,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(999),
          boxShadow: [
            BoxShadow(
              color: color.withValues(alpha: 0.35),
              blurRadius: 2,
              offset: const Offset(0, 1),
            ),
          ],
        ),
      ),
    );
  }
}

class _ClayExpandablePeachPill extends StatelessWidget {
  final String title;
  final bool expanded;
  final bool isDark;
  final VoidCallback onToggle;
  final Widget child;

  const _ClayExpandablePeachPill({
    required this.title,
    required this.expanded,
    required this.isDark,
    required this.onToggle,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: isDark
              ? const [Color(0xFF47352B), Color(0xFF392921)]
              : const [Color(0xFFF9DFC4), Color(0xFFF1C9A3)],
        ),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.1)
              : Colors.white.withValues(alpha: 0.65),
          width: 1.2,
        ),
        boxShadow: isDark
            ? null
            : const [
                BoxShadow(
                  color: Color(0x287A4B24),
                  blurRadius: 12,
                  offset: Offset(0, 5),
                ),
              ],
      ),
      child: Material(
        color: Colors.transparent,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: onToggle,
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: GoogleFonts.inter(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: isDark
                              ? const Color(0xFFFFE7D0)
                              : const Color(0xFF2B1E48),
                        ),
                      ),
                    ),
                    AnimatedRotation(
                      turns: expanded ? 0.5 : 0.0,
                      duration: const Duration(milliseconds: 200),
                      child: Icon(
                        Icons.keyboard_arrow_down_rounded,
                        size: 22,
                        color: isDark
                            ? const Color(0xFFFFE7D0)
                            : const Color(0xFF2B1E48),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            AnimatedCrossFade(
              firstChild: const SizedBox.shrink(),
              secondChild: Padding(
                padding: const EdgeInsets.fromLTRB(18, 0, 18, 16),
                child: child,
              ),
              crossFadeState: expanded
                  ? CrossFadeState.showSecond
                  : CrossFadeState.showFirst,
              duration: const Duration(milliseconds: 200),
            ),
          ],
        ),
      ),
    );
  }
}

class _ClayDetailsProgressTrack extends StatelessWidget {
  final double ratio;
  final bool isDark;

  const _ClayDetailsProgressTrack({
    required this.ratio,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final trackWidth = constraints.maxWidth;
        const thumbWidth = 12.0;
        final clamped = ratio.clamp(0.0, 1.0);
        final thumbLeft =
            math.max(0.0, (trackWidth - thumbWidth) * clamped);
        final fillWidth = math.max(thumbWidth, trackWidth * clamped);

        return SizedBox(
          height: 22,
          child: Stack(
            alignment: Alignment.centerLeft,
            children: [
              // Recessed Lavender Track
              Container(
                width: trackWidth,
                height: 10,
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xFF3E3159)
                      : const Color(0xFFD0C4EC),
                  borderRadius: BorderRadius.circular(999),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.12),
                      blurRadius: 3,
                      offset: const Offset(0, 1),
                    ),
                  ],
                ),
              ),

              // Active Purple-Lavender Progress Fill
              if (clamped > 0)
                Container(
                  width: fillWidth,
                  height: 10,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF7B63D4), Color(0xFFA392E4)],
                    ),
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),

              // 3D Coral Pill Thumb
              Positioned(
                left: thumbLeft,
                child: Container(
                  width: thumbWidth,
                  height: 20,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0xFFF59B7C), Color(0xFFDD6D4C)],
                    ),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.6),
                      width: 0.8,
                    ),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x45A8472C),
                        blurRadius: 5,
                        offset: Offset(0, 2),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
