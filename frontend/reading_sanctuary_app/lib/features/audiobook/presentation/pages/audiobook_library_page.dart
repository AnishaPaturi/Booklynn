import '../../../../core/widgets/clay_components.dart';
import '../../../../shared/services/providers.dart';
import '../../../../shared/models/book.dart';
import '../../../../core/network/network_providers.dart';
import '../../../../shared/utils/book_file_navigation.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../home/presentation/widgets/reader_sidebar.dart';
import '../../data/models/audiobook.dart';
import '../providers/audiobook_library_provider.dart';
import '../providers/audiobook_providers.dart';
import '../widgets/audiobook_cover.dart';
import '../widgets/audiobook_grid.dart';
import '../widgets/audiobook_list_tile.dart';
import '../../utils/audiobook_duration_utils.dart';

class AudiobookLibraryPage extends ConsumerStatefulWidget {
  const AudiobookLibraryPage({super.key});

  @override
  ConsumerState<AudiobookLibraryPage> createState() =>
      _AudiobookLibraryPageState();
}

class _AudiobookLibraryPageState extends ConsumerState<AudiobookLibraryPage> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  final TextEditingController _searchController = TextEditingController();
  final Set<String> _recoveringCoverIds = <String>{};

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = isDark ? const Color(0xFFD8C2FF) : const Color(0xFF553689);
    final ink = isDark ? const Color(0xFFF2E8FF) : const Color(0xFF2C1649);
    final lilac = isDark ? const Color(0xFF493761) : const Color(0xFFDDD2F1);

    final filter = ref.watch(audiobookLibraryFilterProvider);
    final filterNotifier = ref.read(audiobookLibraryFilterProvider.notifier);
    final books = ref.watch(filteredAudiobooksProvider);
    final libraryState = ref.watch(audiobookLibraryProvider);
    final attachedBooks = ref.watch(attachedLibraryAudioProvider);
    final localDb = ref.watch(audiobookLocalDatasourceProvider);
    final resumeSuggestion = ref.watch(audiobookResumeSuggestionProvider);

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 850;
        final wide = constraints.maxWidth >= 950;
        final gutter = wide ? 20.0 : 16.0;

        return Scaffold(
          key: _scaffoldKey,
          backgroundColor:
              isDark ? const Color(0xFF282036) : const Color(0xFFDAD9F0),
          drawer: isWide
              ? null
              : Drawer(
                  width: 220,
                  backgroundColor: Colors.transparent,
                  elevation: 0,
                  child: ReaderSidebar(
                    width: 220,
                    activeRoute: '/audiobooks',
                    onItemTapped: () => Navigator.of(context).pop(),
                  ),
                ),
          floatingActionButton: DecoratedBox(
            decoration: _raised(const Color(0xFF744ED0), 24),
            child: SizedBox(
              height: wide ? 76 : 56,
              width: wide ? 190 : null,
              child: FloatingActionButton.extended(
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(24)),
                backgroundColor: Colors.transparent,
                foregroundColor: Colors.white,
                elevation: 0,
                highlightElevation: 0,
                extendedPadding: const EdgeInsets.symmetric(horizontal: 25),
                icon: const Icon(Icons.record_voice_over_outlined, size: 26),
                label: Text('Read Aloud',
                    style: TextStyle(fontSize: wide ? 19 : 15)),
                onPressed: () => context.push('/audiobooks/read-aloud'),
              ),
            ),
          ),
          bottomNavigationBar: ShellNavigation.present(context) || isWide
              ? null
              : const SafeArea(
                  top: false,
                  child: ClayBottomNav(activeRoute: '/audiobooks'),
                ),
          body: CustomPaint(
            painter: _LibraryBackdrop(isDark),
            child: SafeArea(
              bottom: false,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (isWide) const ReaderSidebar(activeRoute: '/audiobooks'),
                  Expanded(
                    child: Column(
                      children: [
                        // Top Header Bar
                        Padding(
                          padding: EdgeInsets.fromLTRB(
                            gutter,
                            wide ? 16 : 10,
                            gutter,
                            6,
                          ),
                          child: Row(
                            children: [
                              if (!isWide) ...[
                                _headerAction(
                                  Icons.menu_rounded,
                                  'Menu',
                                  lilac,
                                  primary,
                                  () => _scaffoldKey.currentState?.openDrawer(),
                                ),
                                const SizedBox(width: 10),
                              ],
                              Expanded(
                                child: Text(
                                  'Audiobooks',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: GoogleFonts.nunito(
                                    fontWeight: FontWeight.w900,
                                    fontSize: wide ? 43 : 29,
                                    letterSpacing: -0.8,
                                    color: ink,
                                    shadows: const [
                                      Shadow(
                                          color: Color(0x44331C57),
                                          blurRadius: 5,
                                          offset: Offset(0, 3)),
                                    ],
                                  ),
                                ),
                              ),
                              _headerAction(
                                  Icons.bookmark_rounded,
                                  'All Bookmarks',
                                  lilac,
                                  primary,
                                  () => context.push('/audiobooks/bookmarks')),
                              _headerAction(
                                  Icons.history_rounded,
                                  'Listening History',
                                  lilac,
                                  primary,
                                  () => context.push('/audiobooks/history')),
                              _headerAction(
                                  Icons.settings_rounded,
                                  'Audiobook Settings',
                                  lilac,
                                  primary,
                                  () => context.push('/audiobooks/settings')),
                            ],
                          ),
                        ),
                        Expanded(
                          child: RefreshIndicator(
                            onRefresh: () async {
                              ref.invalidate(booksProvider);
                              await ref
                                  .read(audiobookLibraryProvider.notifier)
                                  .refresh();
                            },
                            child: CustomScrollView(
                              physics: const AlwaysScrollableScrollPhysics(),
                              slivers: [
                                SliverToBoxAdapter(
                                  child: Padding(
                                    padding: EdgeInsets.fromLTRB(
                                        gutter, 10, gutter, 15),
                                    child: DecoratedBox(
                                      decoration: _raised(lilac, 36),
                                      child: Padding(
                                        padding: const EdgeInsets.all(5),
                                        child: TextField(
                                          controller: _searchController,
                                          onChanged: filterNotifier.setQuery,
                                          style: TextStyle(
                                              color: ink,
                                              fontSize: wide ? 22 : 16),
                                          decoration: InputDecoration(
                                            hintText:
                                                'Search books and authors...',
                                            hintStyle: TextStyle(
                                                color:
                                                    ink.withValues(alpha: .62)),
                                            prefixIcon: Icon(
                                                Icons.search_rounded,
                                                size: wide ? 27 : 22,
                                                color: primary),
                                            suffixIcon: _searchController
                                                    .text.isNotEmpty
                                                ? IconButton(
                                                    tooltip: 'Clear search',
                                                    icon: const Icon(
                                                        Icons.clear_rounded,
                                                        size: 18),
                                                    onPressed: () {
                                                      _searchController.clear();
                                                      filterNotifier
                                                          .setQuery('');
                                                    },
                                                  )
                                                : null,
                                            filled: true,
                                            fillColor: isDark
                                                ? const Color(0xFF352944)
                                                : const Color(0xFFF0EBFC),
                                            contentPadding:
                                                EdgeInsets.symmetric(
                                                    vertical: wide ? 17 : 12),
                                            border: OutlineInputBorder(
                                              borderRadius:
                                                  BorderRadius.circular(31),
                                              borderSide: BorderSide.none,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),

                                // Status Filter Tabs
                                SliverToBoxAdapter(
                                  child: Padding(
                                    padding: EdgeInsets.symmetric(
                                        horizontal: gutter, vertical: 4),
                                    child: SingleChildScrollView(
                                      scrollDirection: Axis.horizontal,
                                      padding:
                                          const EdgeInsets.only(bottom: 10),
                                      child: Row(
                                        children: [
                                          _buildStatusFilterChip(
                                            label: 'All',
                                            face: isDark
                                                ? lilac
                                                : const Color(0xFF6845A8),
                                            isSelected: filter.status == null,
                                            onSelected: () =>
                                                filterNotifier.setStatus(null),
                                            primary: primary,
                                            isDark: isDark,
                                          ),
                                          const SizedBox(width: 8),
                                          _buildStatusFilterChip(
                                            label: 'Current',
                                            face: isDark
                                                ? lilac
                                                : const Color(0xFFF8B992),
                                            isSelected: filter.status ==
                                                AudiobookStatus.current,
                                            onSelected: () =>
                                                filterNotifier.setStatus(
                                                    AudiobookStatus.current),
                                            primary: primary,
                                            isDark: isDark,
                                          ),
                                          const SizedBox(width: 8),
                                          _buildStatusFilterChip(
                                            label: 'Not started',
                                            face: isDark
                                                ? lilac
                                                : const Color(0xFFE3D5F1),
                                            isSelected: filter.status ==
                                                AudiobookStatus.notStarted,
                                            onSelected: () =>
                                                filterNotifier.setStatus(
                                                    AudiobookStatus.notStarted),
                                            primary: primary,
                                            isDark: isDark,
                                          ),
                                          const SizedBox(width: 8),
                                          _buildStatusFilterChip(
                                            label: 'Completed',
                                            face: isDark
                                                ? lilac
                                                : const Color(0xFFFFEED1),
                                            isSelected: filter.status ==
                                                AudiobookStatus.completed,
                                            onSelected: () =>
                                                filterNotifier.setStatus(
                                                    AudiobookStatus.completed),
                                            primary: primary,
                                            isDark: isDark,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),

                                // Continue Listening Resume Banner
                                if (resumeSuggestion != null &&
                                    filter.query.isEmpty &&
                                    filter.status == null)
                                  SliverToBoxAdapter(
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 16, vertical: 12),
                                      child: Container(
                                        padding: const EdgeInsets.all(14),
                                        decoration: BoxDecoration(
                                          gradient: LinearGradient(
                                            colors: isDark
                                                ? [
                                                    const Color(0xFF2C1810),
                                                    AppColors.card
                                                  ]
                                                : [
                                                    AppColors.parchment,
                                                    Colors.white
                                                  ],
                                          ),
                                          borderRadius:
                                              BorderRadius.circular(14),
                                          border: Border.all(
                                              color: primary.withValues(
                                                  alpha: 0.3)),
                                        ),
                                        child: Row(
                                          children: [
                                            AudiobookCover(
                                              coverPath: resumeSuggestion
                                                  .audiobook.coverPath,
                                              title: resumeSuggestion
                                                  .audiobook.title,
                                              author: resumeSuggestion
                                                  .audiobook.author,
                                              width: 56,
                                              height: 56,
                                              borderRadius: 8,
                                            ),
                                            const SizedBox(width: 14),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    'CONTINUE LISTENING',
                                                    style: GoogleFonts.inter(
                                                      fontSize: 10,
                                                      fontWeight:
                                                          FontWeight.w800,
                                                      color: primary,
                                                      letterSpacing: 1.2,
                                                    ),
                                                  ),
                                                  const SizedBox(height: 3),
                                                  Text(
                                                    resumeSuggestion
                                                        .audiobook.title,
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: GoogleFonts.inter(
                                                      fontSize: 15,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      color: isDark
                                                          ? AppColors.ivory
                                                          : AppColors.textDark,
                                                    ),
                                                  ),
                                                  Text(
                                                    resumeSuggestion
                                                            .chapterTitle ??
                                                        'Position: ${AudiobookDurationUtils.formatDuration(Duration(milliseconds: resumeSuggestion.positionMs))}',
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: GoogleFonts.inter(
                                                      fontSize: 12,
                                                      color: Colors.grey,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            IconButton.filled(
                                              style: IconButton.styleFrom(
                                                backgroundColor: primary,
                                                foregroundColor: isDark
                                                    ? AppColors.espresso
                                                    : AppColors.ivory,
                                              ),
                                              icon: const Icon(
                                                  Icons.play_arrow_rounded),
                                              onPressed: () {
                                                _openPlayer(context,
                                                    resumeSuggestion.audiobook,
                                                    autoPlay: true);
                                              },
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),

                                // Controls Bar: View mode toggle & Sort by dropdown
                                SliverToBoxAdapter(
                                  child: Padding(
                                    padding: EdgeInsets.fromLTRB(
                                        gutter, wide ? 22 : 10, gutter, 12),
                                    child: Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        Text(
                                          'All Audiobooks (${books.length})',
                                          style: GoogleFonts.inter(
                                            fontSize: wide ? 21 : 16,
                                            fontWeight: FontWeight.w800,
                                            color: ink,
                                          ),
                                        ),
                                        Row(
                                          children: [
                                            PopupMenuButton<String>(
                                              initialValue: filter.sortBy,
                                              tooltip: 'Sort by',
                                              icon: Icon(Icons.sort_rounded,
                                                  size: 27, color: primary),
                                              onSelected: (val) =>
                                                  filterNotifier.setSortBy(val),
                                              itemBuilder: (context) => [
                                                const PopupMenuItem(
                                                  value: 'recentlyPlayed',
                                                  child:
                                                      Text('Recently Played'),
                                                ),
                                                const PopupMenuItem(
                                                  value: 'recentlyAdded',
                                                  child: Text('Recently Added'),
                                                ),
                                                const PopupMenuItem(
                                                  value: 'title',
                                                  child: Text('Title (A-Z)'),
                                                ),
                                                const PopupMenuItem(
                                                  value: 'author',
                                                  child: Text('Author (A-Z)'),
                                                ),
                                              ],
                                            ),
                                            IconButton(
                                              icon: Icon(
                                                filter.gridView
                                                    ? Icons
                                                        .format_list_bulleted_rounded
                                                    : Icons.grid_view_rounded,
                                                size: 26,
                                                color: primary,
                                              ),
                                              tooltip: filter.gridView
                                                  ? 'Switch to List'
                                                  : 'Switch to Grid',
                                              onPressed: () => filterNotifier
                                                  .toggleGridView(),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                ),

                                // Book List or Grid
                                if (books.isEmpty && libraryState.isLoading)
                                  const SliverToBoxAdapter(
                                    child: Center(
                                        child: CircularProgressIndicator()),
                                  )
                                else if (books.isEmpty &&
                                    libraryState.errorMessage != null)
                                  SliverToBoxAdapter(
                                    child: Center(
                                      child: TextButton(
                                        onPressed: () => ref
                                            .read(audiobookLibraryProvider
                                                .notifier)
                                            .refresh(),
                                        child: const Text(
                                            'Could not load audiobooks. Retry'),
                                      ),
                                    ),
                                  )
                                else if (books.isEmpty)
                                  SliverFillRemaining(
                                    hasScrollBody: false,
                                    child: Center(
                                      child: Padding(
                                        padding: const EdgeInsets.all(32),
                                        child: Column(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            Icon(
                                              Icons.headphones_rounded,
                                              size: 64,
                                              color: isDark
                                                  ? Colors.white24
                                                  : Colors.black26,
                                            ),
                                            const SizedBox(height: 16),
                                            Text(
                                              'No audiobooks found',
                                              style: GoogleFonts.inter(
                                                fontSize: 18,
                                                fontWeight: FontWeight.w700,
                                                color: isDark
                                                    ? AppColors.ivory
                                                    : AppColors.textDark,
                                              ),
                                            ),
                                            const SizedBox(height: 6),
                                            Text(
                                              'Add an audiobook through Library to start listening.',
                                              textAlign: TextAlign.center,
                                              style: GoogleFonts.inter(
                                                fontSize: 13,
                                                color: Colors.grey,
                                              ),
                                            ),
                                            const SizedBox(height: 20),
                                            ElevatedButton.icon(
                                              style: ElevatedButton.styleFrom(
                                                backgroundColor: primary,
                                                foregroundColor: isDark
                                                    ? AppColors.espresso
                                                    : AppColors.ivory,
                                              ),
                                              icon:
                                                  const Icon(Icons.add_rounded),
                                              label: const Text('Open Library'),
                                              onPressed: () =>
                                                  context.go('/library'),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  )
                                else if (filter.gridView)
                                  SliverLayoutBuilder(
                                      builder: (context, constraints) {
                                    final targetWidth = wide ? 224.0 : 170.0;
                                    final spacing = wide ? 27.0 : 16.0;
                                    final available =
                                        constraints.crossAxisExtent -
                                            gutter * 2;
                                    final columns = ((available + spacing) /
                                            (targetWidth + spacing))
                                        .round()
                                        .clamp(1, 40);
                                    final cardWidth =
                                        ((available - (columns - 1) * spacing) /
                                                columns)
                                            .clamp(110.0, targetWidth);
                                    return SliverPadding(
                                      padding: EdgeInsets.fromLTRB(
                                          gutter, wide ? 15 : 8, gutter, 18),
                                      sliver: SliverGrid(
                                        gridDelegate:
                                            SliverGridDelegateWithFixedCrossAxisCount(
                                          crossAxisCount: columns,
                                          mainAxisSpacing: 23,
                                          crossAxisSpacing: spacing,
                                          mainAxisExtent: cardWidth * 1.47,
                                        ),
                                        delegate: SliverChildBuilderDelegate(
                                          (context, index) {
                                            final book = books[index];
                                            final prog =
                                                localDb.getProgress(book.id);
                                            return Align(
                                              alignment: Alignment.centerLeft,
                                              child: SizedBox(
                                                width: cardWidth,
                                                height: double.infinity,
                                                child: AudiobookGridCard(
                                                  audiobook: book,
                                                  libraryBook:
                                                      attachedBooks[book.id],
                                                  progress: prog,
                                                  onTap: () =>
                                                      _openDetailsOrPlayer(
                                                          context, book),
                                                  onMoreOptions: () =>
                                                      _showBookOptions(context, book),
                                                ),
                                              ),
                                            );
                                          },
                                          childCount: books.length,
                                        ),
                                      ),
                                    );
                                  })
                                else
                                  SliverPadding(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 16, vertical: 8),
                                    sliver: SliverList(
                                      delegate: SliverChildBuilderDelegate(
                                        (context, index) {
                                          final book = books[index];
                                          final prog =
                                              localDb.getProgress(book.id);
                                          return Padding(
                                            padding: const EdgeInsets.only(
                                                bottom: 10),
                                            child: AudiobookListTile(
                                              audiobook: book,
                                              libraryBook:
                                                  attachedBooks[book.id],
                                              progress: prog,
                                              onTap: () => _openDetailsOrPlayer(
                                                  context, book),
                                              onMoreOptions: () =>
                                                  _showBookOptions(
                                                      context, book),
                                            ),
                                          );
                                        },
                                        childCount: books.length,
                                      ),
                                    ),
                                  ),

                                const SliverToBoxAdapter(
                                    child: SizedBox(height: 100)),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _headerAction(IconData icon, String tooltip, Color face, Color ink,
      VoidCallback onPressed) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 3),
      child: DecoratedBox(
        decoration: _raised(face, 16),
        child: IconButton(
          icon: Icon(icon, color: ink),
          tooltip: tooltip,
          onPressed: onPressed,
        ),
      ),
    );
  }

  Widget _buildStatusFilterChip({
    required String label,
    required bool isSelected,
    required VoidCallback onSelected,
    required Color primary,
    required bool isDark,
    required Color face,
  }) {
    final ink = isSelected || isDark
        ? const Color(0xFFFFF2FF)
        : const Color(0xFF301D45);
    final radius = BorderRadius.circular(13);
    return Semantics(
      button: true,
      selected: isSelected,
      child: DecoratedBox(
        decoration: _raised(isSelected ? const Color(0xFF4C3083) : face, 13)
            .copyWith(
                border: Border.all(color: primary.withValues(alpha: .34))),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: radius,
            onTap: onSelected,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 10),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (isSelected) ...[
                    Icon(Icons.check_rounded, color: ink, size: 17),
                    const SizedBox(width: 7),
                  ],
                  Text(label,
                      style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: ink)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  BoxDecoration _raised(Color face, double radius) => BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.alphaBlend(const Color(0x36FFFFFF), face),
            face,
            Color.alphaBlend(const Color(0x301F103C), face),
          ],
        ),
        boxShadow: const [
          BoxShadow(
              color: Color(0x5D4C326C), blurRadius: 13, offset: Offset(-2, 5)),
          BoxShadow(
              color: Color(0x87FFFFFF), blurRadius: 6, offset: Offset(0, -2)),
        ],
      );

  void _openDetailsOrPlayer(BuildContext context, Audiobook book) {
    final attached = ref.read(attachedLibraryAudioProvider)[book.id];
    if (attached != null) {
      openBookAudio(context, attached);
      return;
    }
    context.push('/audiobooks/${Uri.encodeComponent(book.id)}');
  }

  void _openPlayer(BuildContext context, Audiobook book,
      {bool autoPlay = false}) async {
    final attached = ref.read(attachedLibraryAudioProvider)[book.id];
    if (attached != null) {
      await openBookAudio(context, attached);
      return;
    }
    if (kIsWeb) {
      context.push('/audiobooks/${book.id}/player');
      return;
    }
    final playbackService = ref.read(audiobookPlaybackServiceProvider);
    await playbackService.loadAudiobook(book: book, autoPlay: autoPlay);
    if (context.mounted) {
      context.push('/audiobooks/${book.id}/player');
    }
  }

  Future<void> _recoverStoredCover(
      BuildContext pageContext, Audiobook audiobook) async {
    final attached = ref.read(attachedLibraryAudioProvider)[audiobook.id];
    if (attached == null || attached.effectiveCoverUrl != null) return;
    final audio = attached.files.where(
      (file) => file.format.isAudio && file.id.trim().isNotEmpty,
    ).firstOrNull;
    if (audio == null || _recoveringCoverIds.contains(attached.id)) return;
    setState(() => _recoveringCoverIds.add(attached.id));
    try {
      await ref.read(apiClientProvider).post(
        '/api/v1/books/${attached.id}/files/${audio.id}/recover-cover',
        body: <String, dynamic>{},
      );
      ref.invalidate(booksProvider);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Audiobook artwork recovered. Refreshing library…'),
      ));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('No embedded artwork was recovered. Try another audio file or add a cover manually.'),
      ));
    } finally {
      if (mounted) setState(() => _recoveringCoverIds.remove(attached.id));
    }
  }

  void _showBookOptions(BuildContext pageContext, Audiobook book) {
    final isDark = Theme.of(pageContext).brightness == Brightness.dark;
    showModalBottomSheet(
      context: pageContext,
      backgroundColor: isDark ? AppColors.espresso : AppColors.ivory,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (context) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.info_outline_rounded),
                title: const Text('View Details'),
                onTap: () {
                  Navigator.pop(context);
                  _openDetailsOrPlayer(pageContext, book);
                },
              ),
              ListTile(
                leading: const Icon(Icons.play_circle_outline_rounded),
                title: const Text('Play Audiobook'),
                onTap: () {
                  Navigator.pop(context);
                  _openPlayer(pageContext, book, autoPlay: true);
                },
              ),
              if (ref.read(attachedLibraryAudioProvider)[book.id] case final libraryBook?
                  when libraryBook.effectiveCoverUrl == null &&
                      libraryBook.files.any((file) =>
                          file.format.isAudio && file.id.trim().isNotEmpty))
                ListTile(
                  leading: const Icon(Icons.image_search_rounded),
                  title: Text(_recoveringCoverIds.contains(libraryBook.id)
                      ? 'Recovering artwork…'
                      : 'Recover artwork from audio'),
                  enabled: !_recoveringCoverIds.contains(libraryBook.id),
                  onTap: () {
                    Navigator.pop(context);
                    _recoverStoredCover(pageContext, book);
                  },
                ),
              if (!ref.read(attachedLibraryAudioProvider).containsKey(book.id))
                ListTile(
                  leading: const Icon(Icons.delete_outline_rounded,
                      color: Colors.redAccent),
                  title: const Text('Move to Trash',
                      style: TextStyle(color: Colors.redAccent)),
                  onTap: () async {
                    Navigator.pop(context);
                    await ref
                        .read(audiobookLibraryProvider.notifier)
                        .deleteAudiobook(book.id);
                  },
                ),
            ],
          ),
        );
      },
    );
  }
}

class _LibraryBackdrop extends CustomPainter {
  const _LibraryBackdrop(this.dark);

  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final bounds = Offset.zero & size;
    canvas.drawRect(
        bounds,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: dark
                ? const [
                    Color(0xFF372C49),
                    Color(0xFF262036),
                    Color(0xFF30243F)
                  ]
                : const [
                    Color(0xFFE0DDF5),
                    Color(0xFFD3D2EE),
                    Color(0xFFE0DDF4)
                  ],
          ).createShader(bounds));
    canvas.drawPath(
      Path()
        ..moveTo(w * .54, 0)
        ..cubicTo(w * .58, h * .07, w * .51, h * .12, w * .59, h * .24)
        ..cubicTo(w * .71, h * .46, w * .81, h * .49, w, h * .45)
        ..lineTo(w, 0)
        ..close(),
      Paint()..color = dark ? const Color(0x334C3764) : const Color(0x3CABA9D9),
    );
    canvas.drawPath(
      Path()
        ..moveTo(w * .61, h)
        ..cubicTo(w * .73, h * .85, w * .64, h * .75, w * .68, h * .56)
        ..cubicTo(w * .72, h * .38, w * .88, h * .41, w, h * .49)
        ..lineTo(w, h)
        ..close(),
      Paint()..color = dark ? const Color(0x2B8B6AAD) : const Color(0x61F6F0FF),
    );
    final center = Offset(w - 105, h - 106);
    final sparkle = Path()
      ..moveTo(center.dx, center.dy - 20)
      ..quadraticBezierTo(
          center.dx + 6, center.dy - 6, center.dx + 20, center.dy)
      ..quadraticBezierTo(
          center.dx + 6, center.dy + 6, center.dx, center.dy + 20)
      ..quadraticBezierTo(
          center.dx - 6, center.dy + 6, center.dx - 20, center.dy)
      ..quadraticBezierTo(
          center.dx - 6, center.dy - 6, center.dx, center.dy - 20)
      ..close();
    canvas.drawPath(sparkle, Paint()..color = const Color(0x66FFFFFF));
  }

  @override
  bool shouldRepaint(_LibraryBackdrop oldDelegate) => dark != oldDelegate.dark;
}
