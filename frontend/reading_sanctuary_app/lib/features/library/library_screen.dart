import 'dart:async';
import 'library_logic.dart';
import '../audiobook/presentation/providers/audiobook_library_provider.dart';
import '../audiobook/presentation/widgets/audiobook_cover.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/widgets/clay_components.dart';
import '../../core/widgets/book_cover.dart';
import '../../shared/models/book.dart';
import '../../shared/services/providers.dart';
import '../audiobook/presentation/widgets/clay_audio_player_view.dart';
import '../bookshelf/presentation/widgets/add_books_sheet.dart';
import '../home/presentation/widgets/reader_sidebar.dart';
import 'presentation/widgets/advanced_filter_sheet.dart';
import 'presentation/widgets/book_grid_card.dart';

enum LibrarySortOption {
  recentlyAdded,
  modified,
  titleAsc,
  titleDesc,
  author,
  ratingHighest,
  ratingLowest,
  recentlyRead,
  series,
  filename,
  fileFormat,
  fileSize,
}

extension LibrarySortOptionX on LibrarySortOption {
  String get label => switch (this) {
        LibrarySortOption.recentlyAdded => 'Recently Added',
        LibrarySortOption.modified => 'Last modified',
        LibrarySortOption.titleAsc => 'Title: A–Z',
        LibrarySortOption.titleDesc => 'Title: Z–A',
        LibrarySortOption.author => 'Author',
        LibrarySortOption.ratingHighest => 'Rating: Highest',
        LibrarySortOption.ratingLowest => 'Rating: Lowest',
        LibrarySortOption.recentlyRead => 'Recently Read',
        LibrarySortOption.series => 'Series',
        LibrarySortOption.filename => 'File name',
        LibrarySortOption.fileFormat => 'File format',
        LibrarySortOption.fileSize => 'File size',
      };
}

enum _LibraryLayout {
  grid('Grid', Icons.grid_view_rounded),
  thumbnails('Thumbnails', Icons.photo_library_outlined),
  full('Full list', Icons.view_agenda_outlined),
  brief('Brief list', Icons.view_list_rounded);

  const _LibraryLayout(this.label, this.icon);

  final String label;
  final IconData icon;
  bool get isList => this == full || this == brief;
}

class LibraryScreen extends ConsumerStatefulWidget {
  const LibraryScreen({super.key});

  @override
  ConsumerState<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends ConsumerState<LibraryScreen>
    with WidgetsBindingObserver {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  final TextEditingController _searchController = TextEditingController();
  Timer? _searchDebounce;
  String _searchQuery = '';

  LibrarySortOption _sortOption = LibrarySortOption.recentlyAdded;
  (bool, String)? _browseGroup;
  _LibraryLayout _layout = _LibraryLayout.grid;
  bool _rereadingOnly = false;
  LibraryFilterState _filters = const LibraryFilterState();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        ModalRoute.of(context)?.isCurrent == true) {
      ref.invalidate(booksProvider);
    }
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 220), () {
      if (mounted) {
        setState(() => _searchQuery = value);
      }
    });
  }

  void _openAddBooksSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const AddBooksSheet(),
    );
  }

  void _openAdvancedFilter(List<String> authors, List<String> genres) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      showDragHandle: false,
      builder: (_) => AdvancedFilterSheet(
        initialFilter: _filters,
        availableAuthors: authors,
        availableGenres: genres,
        onApply: (updated) {
          setState(() {
            _filters = updated;
          });
        },
      ),
    );
  }

  int _compareBookMetadata(Book a, Book b, String Function(Book) key) {
    final first = key(a).trim().toLowerCase();
    final second = key(b).trim().toLowerCase();
    if (first.isEmpty != second.isEmpty) return first.isEmpty ? 1 : -1;
    final order = first.compareTo(second);
    if (order != 0) return order;
    return a.title.toLowerCase().compareTo(b.title.toLowerCase());
  }

  List<Book> _filterAndSort(List<Book> books) {
    var result = List<Book>.from(books);

    if (_searchQuery.trim().isNotEmpty) {
      result = result
          .where((book) => matchesLibrarySearch(book, _searchQuery))
          .toList();
    }

    if (_rereadingOnly) {
      result = result
          .where((book) =>
              book.status == ReadingStatus.currentlyReading &&
              book.rereadSessions.isNotEmpty)
          .toList();
    }

    // 2. Reading Status Filter
    if (_filters.readingStatus != null) {
      result = result
          .where((b) => b.status.canonical == _filters.readingStatus!.canonical)
          .toList();
    }

    // 3. Book Status Filter
    if (_filters.bookStatus != null) {
      if (_filters.bookStatus == 'deleted') {
        result =
            result.where((b) => b.status == ReadingStatus.deleted).toList();
      } else {
        result =
            result.where((b) => b.status != ReadingStatus.deleted).toList();
      }
    } else {
      // By default hide deleted books from normal library view
      result = result.where((b) => b.status != ReadingStatus.deleted).toList();
    }

    // 4. Author Filter
    if (_filters.author != null) {
      result = result.where((b) => b.author == _filters.author).toList();
    }

    // 5. Genre Filter
    if (_filters.genre != null) {
      result = result.where((b) => b.genre == _filters.genre).toList();
    }

    // 6. Format Filter
    if (_filters.format != null) {
      final fmt = _filters.format!.toLowerCase();
      result = result.where((b) {
        return b.files.any((f) => f.format.extensionName == fmt);
      }).toList();
    }

    // 7. Minimum Rating Filter
    if (_filters.minRating != null) {
      result = result.where((b) {
        final r = b.rating ?? b.avgRating ?? 0.0;
        return r >= _filters.minRating!;
      }).toList();
    }

    final group = _browseGroup;
    if (group != null) {
      result = result.where((book) {
        final value = group.$1 ? book.series : book.author;
        return value?.trim().toLowerCase() == group.$2.toLowerCase();
      }).toList();
    }

    // 8. Sorting
    switch (_sortOption) {
      case LibrarySortOption.modified:
        result.sort((a, b) =>
            (b.modifiedAt ?? b.addedAt).compareTo(a.modifiedAt ?? a.addedAt));
        break;
      case LibrarySortOption.recentlyAdded:
        result.sort((a, b) => b.addedAt.compareTo(a.addedAt));
        break;
      case LibrarySortOption.titleAsc:
        result.sort(
            (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
        break;
      case LibrarySortOption.titleDesc:
        result.sort(
            (a, b) => b.title.toLowerCase().compareTo(a.title.toLowerCase()));
        break;
      case LibrarySortOption.author:
        result.sort(
            (a, b) => a.author.toLowerCase().compareTo(b.author.toLowerCase()));
        break;
      case LibrarySortOption.ratingHighest:
        result.sort((a, b) => (b.rating ?? b.avgRating ?? 0.0)
            .compareTo(a.rating ?? a.avgRating ?? 0.0));
        break;
      case LibrarySortOption.ratingLowest:
        result.sort((a, b) => (a.rating ?? a.avgRating ?? 0.0)
            .compareTo(b.rating ?? b.avgRating ?? 0.0));
        break;
      case LibrarySortOption.recentlyRead:
        result.sort((a, b) => (b.lastOpenedAt ?? b.addedAt)
            .compareTo(a.lastOpenedAt ?? a.addedAt));
        break;
      case LibrarySortOption.series:
        result.sort(
            (a, b) => _compareBookMetadata(a, b, (book) => book.series ?? ''));
        break;
      case LibrarySortOption.filename:
        result.sort((a, b) => _compareBookMetadata(
            a, b, (book) => book.files.firstOrNull?.fileName ?? ''));
        break;
      case LibrarySortOption.fileFormat:
        result.sort((a, b) => _compareBookMetadata(a, b, (book) {
              final formats = book.files
                  .map((file) => file.format.extensionName)
                  .toSet()
                  .toList()
                ..sort();
              return formats.join(', ');
            }));
        break;
      case LibrarySortOption.fileSize:
        int totalBytes(Book book) =>
            book.files.fold(0, (total, file) => total + file.fileSize);
        result.sort((a, b) {
          final size = totalBytes(b).compareTo(totalBytes(a));
          return size == 0
              ? _compareBookMetadata(a, b, (book) => book.title)
              : size;
        });
        break;
    }

    return result;
  }

  @override
  Widget build(BuildContext context) {
    final booksAsync = ref.watch(booksProvider);
    final localAudio = ref.watch(standaloneLibraryAudiobooksProvider);
    final allBooks =
        ref.watch(catalogBooksProvider).valueOrNull ?? const <Book>[];

    final availableAuthors = allBooks.map((b) => b.author).toSet().toList()
      ..sort();
    final availableGenres = allBooks.map((b) => b.genre).toSet().toList()
      ..sort();

    final filteredBooks = _filterAndSort(allBooks);

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 850;
        final gridColumns = constraints.maxWidth > 1100
            ? 5
            : (constraints.maxWidth > 800
                ? 4
                : (constraints.maxWidth > 500 ? 3 : 2));

        return Scaffold(
          key: _scaffoldKey,
          backgroundColor: const Color(0xFFECE7FA),
          drawer: isWide
              ? null
              : Drawer(
                  width: 220,
                  backgroundColor: Colors.transparent,
                  elevation: 0,
                  child: ReaderSidebar(
                    width: 220,
                    activeRoute: '/library',
                    onItemTapped: () => Navigator.of(context).pop(),
                  ),
                ),
          body: Container(
            width: double.infinity,
            height: double.infinity,
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0xFFEEEAFD),
                  Color(0xFFF3F0FD),
                  Color(0xFFE9E3F9),
                ],
              ),
            ),
            child: SafeArea(
              bottom: false,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (isWide) const ReaderSidebar(activeRoute: '/library'),
                  Expanded(
                    child: Stack(
                      children: [
                        const Positioned.fill(
                          child: IgnorePointer(
                            child: _LibraryBackdropSparkles(),
                          ),
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // Header & Action Bar
                            Padding(
                              padding: EdgeInsets.fromLTRB(
                                isWide ? 28 : 16,
                                12,
                                isWide ? 28 : 16,
                                8,
                              ),
                              child: _buildTopToolbar(
                                context,
                                isWide,
                                availableAuthors,
                                availableGenres,
                              ),
                            ),

                            // Search and Filter/Sort Bar
                            Padding(
                              padding: EdgeInsets.symmetric(
                                horizontal: isWide ? 28 : 16,
                                vertical: 6,
                              ),
                              child: _buildSearchAndFilterRow(
                                context,
                                availableAuthors,
                                availableGenres,
                              ),
                            ),

                            // Live Library Totals Strip (prevents zeroed summary mismatches)
                            Padding(
                              padding: EdgeInsets.symmetric(
                                horizontal: isWide ? 28 : 16,
                                vertical: 4,
                              ),
                              child: _buildLibraryStatsStrip(
                                  allBooks, filteredBooks),
                            ),

                            // Quick Filter Chips Row (Reading Status Quick Filter)
                            Padding(
                              padding: EdgeInsets.symmetric(
                                horizontal: isWide ? 28 : 16,
                                vertical: 6,
                              ),
                              child: _buildQuickFilterChips(),
                            ),
                            Padding(
                              padding: EdgeInsets.symmetric(
                                  horizontal: isWide ? 28 : 16),
                              child: Wrap(
                                alignment: WrapAlignment.start,
                                spacing: 8,
                                children: [
                                  OutlinedButton(
                                      onPressed: () =>
                                          _browseBooks(allBooks, series: false),
                                      child: const Text('Authors')),
                                  OutlinedButton(
                                      onPressed: () =>
                                          _browseBooks(allBooks, series: true),
                                      child: const Text('Series')),
                                  if (_browseGroup case final group?)
                                    InputChip(
                                        label: Text(group.$2),
                                        onDeleted: () => setState(
                                            () => _browseGroup = null)),
                                ],
                              ),
                            ),

                            // Book Cover Grid
                            Expanded(
                              child: (localAudio.isEmpty
                                      ? booksAsync
                                      : AsyncData(allBooks))
                                  .when(
                                loading: () => const Center(
                                  child: CircularProgressIndicator(
                                      color: ClayColors.deepPurple),
                                ),
                                error: (e, _) => Center(
                                  child: Text('Failed to load books: $e',
                                      style: GoogleFonts.inter(
                                          color: ClayColors.textMuted)),
                                ),
                                data: (_) {
                                  if (filteredBooks.isEmpty) {
                                    return _buildEmptyState();
                                  }

                                  return RefreshIndicator(
                                    color: ClayColors.deepPurple,
                                    onRefresh: () async {
                                      ref.invalidate(booksProvider);
                                      await Future.wait([
                                        ref.read(booksProvider.future),
                                        ref
                                            .read(audiobookLibraryProvider
                                                .notifier)
                                            .refresh(),
                                      ]);
                                    },
                                    child: _layout.isList
                                        ? _buildBookList(filteredBooks, isWide)
                                        : GridView.builder(
                                            padding: EdgeInsets.fromLTRB(
                                              isWide ? 28 : 16,
                                              10,
                                              isWide ? 28 : 16,
                                              24,
                                            ),
                                            physics:
                                                const AlwaysScrollableScrollPhysics(
                                              parent: BouncingScrollPhysics(),
                                            ),
                                            gridDelegate:
                                                SliverGridDelegateWithFixedCrossAxisCount(
                                              crossAxisCount: _layout ==
                                                      _LibraryLayout.thumbnails
                                                  ? gridColumns + 1
                                                  : gridColumns,
                                              crossAxisSpacing: 14,
                                              mainAxisSpacing: 14,
                                              childAspectRatio: _layout ==
                                                      _LibraryLayout.thumbnails
                                                  ? 0.72
                                                  : 0.67,
                                            ),
                                            itemCount: filteredBooks.length,
                                            itemBuilder: (context, index) {
                                              if (_layout ==
                                                  _LibraryLayout.thumbnails) {
                                                final book =
                                                    filteredBooks[index];
                                                return Semantics(
                                                  label: book.title,
                                                  button: true,
                                                  child: Tooltip(
                                                    message: book.title,
                                                    child: InkWell(
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                              14),
                                                      onTap: () =>
                                                          _openLibraryBook(
                                                              context, book),
                                                      child: _libraryCover(
                                                          book, 14),
                                                    ),
                                                  ),
                                                );
                                              }
                                              final row = index ~/ gridColumns;
                                              return BookGridCard(
                                                book: filteredBooks[index],
                                                useWarmPeach: row.isEven,
                                              );
                                            },
                                          ),
                                  );
                                },
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          bottomNavigationBar: ShellNavigation.present(context) || isWide
              ? null
              : const SafeArea(
                  top: false,
                  child: ClayBottomNav(activeRoute: '/library'),
                ),
        );
      },
    );
  }

  Future<void> _browseBooks(List<Book> books, {required bool series}) async {
    final groups = <String, (String, int)>{};
    for (final book in books) {
      if (book.status == ReadingStatus.deleted) continue;
      final label = (series ? book.series : book.author)?.trim();
      if (label == null || label.isEmpty) continue;
      final key = label.toLowerCase();
      final existing = groups[key];
      groups[key] = (existing?.$1 ?? label, (existing?.$2 ?? 0) + 1);
    }
    final options = groups.entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          children: [
            ListTile(title: Text(series ? 'Browse Series' : 'Browse Authors')),
            Expanded(
              child: options.isEmpty
                  ? Center(
                      child: Text(series
                          ? 'No series in your library'
                          : 'No authors in your library'))
                  : ListView.builder(
                      itemCount: options.length,
                      itemBuilder: (context, index) {
                        final (label, count) = options[index].value;
                        return ListTile(
                          title: Text(label),
                          trailing: Text('$count'),
                          onTap: () => Navigator.of(context).pop(label),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
    if (mounted && choice != null) {
      setState(() => _browseGroup = (series, choice));
    }
  }

  void _openLibraryBook(BuildContext context, Book book) {
    context.push('/book/${Uri.encodeComponent(book.id)}');
  }

  Widget _libraryCover(Book book, double radius) {
    final audio = ref.watch(standaloneLibraryAudiobooksProvider)[book.id];
    return audio == null
        ? BookCover(book: book, borderRadius: radius, fit: BoxFit.contain)
        : AudiobookCover(
            coverPath: audio.coverPath,
            title: audio.title,
            author: audio.author,
            width: double.infinity,
            height: double.infinity,
            borderRadius: radius,
            fit: BoxFit.contain,
            showShadow: false,
          );
  }

  Widget _buildBookList(List<Book> books, bool isWide) {
    final brief = _layout == _LibraryLayout.brief;
    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(isWide ? 28 : 16, 10, isWide ? 28 : 16, 24),
      itemCount: books.length,
      separatorBuilder: (_, __) => const Divider(height: 1),
      itemBuilder: (context, index) {
        final book = books[index];
        final series = book.series?.trim();
        return ListTile(
          dense: brief,
          leading: brief
              ? null
              : SizedBox(
                  width: 34,
                  height: 48,
                  child: _libraryCover(book, 5),
                ),
          title: Text(book.title, maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: Text(
              [
                book.author,
                if (!brief && series != null && series.isNotEmpty) series,
                if (!brief && book.id.startsWith('local-audio:')) 'Audiobook',
                if (!brief)
                  ...book.files.map((file) => file.format.label).toSet(),
              ].join(' · '),
              maxLines: brief ? 1 : 2,
              overflow: TextOverflow.ellipsis),
          onTap: () => _openLibraryBook(context, book),
        );
      },
    );
  }

  Widget _buildTopToolbar(
    BuildContext context,
    bool isWide,
    List<String> authors,
    List<String> genres,
  ) {
    final titleRow = Row(
      mainAxisSize: isWide ? MainAxisSize.min : MainAxisSize.max,
      children: [
        if (!isWide) ...[
          IconButton(
            icon: const Icon(Icons.menu_rounded,
                color: Color(0xFF33205D), size: 24),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
            onPressed: () => _scaffoldKey.currentState?.openDrawer(),
          ),
          const SizedBox(width: 4),
        ],
        Text(
          'Library',
          style: GoogleFonts.nunito(
            fontSize: isWide ? 32 : 26,
            fontWeight: FontWeight.w900,
            color: const Color(0xFF341F5E),
            letterSpacing: -0.4,
            shadows: const [
              Shadow(
                color: Color(0x28341F5E),
                offset: Offset(0, 2),
                blurRadius: 4,
              ),
            ],
          ),
        ),
        if (!isWide) const Spacer(),
        PopupMenuButton<_LibraryLayout>(
          tooltip: 'Library view',
          icon: Icon(_layout.icon, color: ClayColors.deepPurple),
          initialValue: _layout,
          onSelected: (layout) => setState(() => _layout = layout),
          itemBuilder: (_) => [
            for (final layout in _LibraryLayout.values)
              PopupMenuItem(value: layout, child: Text(layout.label)),
          ],
        ),
      ],
    );

    final addBooksBtn = Container(
      height: 40,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFF6B52CB),
            Color(0xFF5337B0),
            Color(0xFF472C9E),
          ],
        ),
        border: Border.all(
          color: const Color(0xFF8C76E2).withValues(alpha: 0.7),
          width: 1,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x454B2FA8),
            blurRadius: 10,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: ElevatedButton.icon(
        onPressed: _openAddBooksSheet,
        icon: const Icon(Icons.add_rounded, size: 18, color: Colors.white),
        label: Text(
          'Add Books',
          style: GoogleFonts.inter(
            color: Colors.white,
            fontSize: 13,
            fontWeight: FontWeight.w700,
          ),
        ),
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.transparent,
          shadowColor: Colors.transparent,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 15),
          shape: const StadiumBorder(),
        ),
      ),
    );

    final discoverBooksBtn = Container(
      height: 40,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFFFFFFF), Color(0xFFEDE7FB)],
        ),
        border: Border.all(color: const Color(0xFFDCD2F5), width: 1.2),
        boxShadow: const [
          BoxShadow(
            color: Color(0x205B459E),
            blurRadius: 10,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: OutlinedButton.icon(
        onPressed: () => context.push('/library/discover'),
        icon: const Icon(Icons.travel_explore_rounded,
            size: 17, color: Color(0xFF472C9E)),
        label: Text(
          'Scan Folders',
          style: GoogleFonts.inter(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: const Color(0xFF341F5E),
          ),
        ),
        style: OutlinedButton.styleFrom(
          backgroundColor: Colors.transparent,
          side: BorderSide.none,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          shape: const StadiumBorder(),
        ),
      ),
    );

    final manualBtn = _ClaySquareToolbarBtn(
      icon: Icons.edit_note_rounded,
      label: 'Add Manually',
      colors: const [Color(0xFFEDE7FC), Color(0xFFD9CEF5)],
      iconColor: const Color(0xFF472C9E),
      shadowColor: const Color(0x28533B94),
      onTap: () => context.push('/library/add-manual'),
    );

    final trashBtn = _ClaySquareToolbarBtn(
      icon: Icons.delete_outline_rounded,
      label: 'Deleted',
      colors: const [Color(0xFFF18B76), Color(0xFFDE624B)],
      iconColor: const Color(0xFF6B1D16),
      shadowColor: const Color(0x38A13222),
      onTap: () => context.push('/library/deleted'),
    );

    final aiDiscoverBtn = Container(
      height: 40,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFFFF3D5), Color(0xFFFFE4A8)],
        ),
        border: Border.all(color: const Color(0xFFF3CF82), width: 1.2),
        boxShadow: const [
          BoxShadow(
            color: Color(0x208C6A22),
            blurRadius: 10,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: OutlinedButton.icon(
        onPressed: () => context.push('/discover-online'),
        icon: const Icon(Icons.auto_awesome_rounded,
            size: 17, color: Color(0xFF6B4810)),
        label: Text(
          'AI Discover',
          style: GoogleFonts.inter(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: const Color(0xFF4A3106),
          ),
        ),
        style: OutlinedButton.styleFrom(
          backgroundColor: Colors.transparent,
          side: BorderSide.none,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          shape: const StadiumBorder(),
        ),
      ),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final actions = [
          addBooksBtn,
          aiDiscoverBtn,
          discoverBooksBtn,
          manualBtn,
          trashBtn,
        ];
        final columns = constraints.maxWidth >= 850 ? 5 : 2;
        final gap = 8.0;
        final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            titleRow,
            const SizedBox(height: 8),
            Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (var i = 0; i < actions.length; i++)
                  SizedBox(
                    width: columns == 2 && i == actions.length - 1
                        ? constraints.maxWidth
                        : width,
                    child: actions[i],
                  ),
              ],
            ),
          ],
        );
      },
    );
  }

  Widget _buildSearchAndFilterRow(
    BuildContext context,
    List<String> authors,
    List<String> genres,
  ) {
    return Row(
      children: [
        // Debounced Search Bar (Title, Author, Genre, Publisher, ISBN, Tropes)
        Expanded(
          child: Container(
            height: 42,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xFFE0D9F2), Color(0xFFECE7FA)],
              ),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.7),
                width: 1,
              ),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x185B459E),
                  blurRadius: 8,
                  offset: Offset(0, 3),
                ),
              ],
            ),
            child: TextField(
              controller: _searchController,
              textInputAction: TextInputAction.search,
              onChanged: _onSearchChanged,
              style: GoogleFonts.inter(
                fontSize: 13,
                color: const Color(0xFF281B45),
              ),
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search_rounded,
                    size: 20, color: Color(0xFF5D4E7B)),
                suffixIcon: _searchController.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear,
                            size: 18, color: Color(0xFF5D4E7B)),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _searchQuery = '');
                        },
                      )
                    : null,
                hintText: 'Search books',
                hintStyle: GoogleFonts.inter(
                    fontSize: 12.5, color: const Color(0xFF6B5E89)),
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(vertical: 11),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),

        // Sort Bottom Sheet Button
        GestureDetector(
          onTap: () => _openSortSheet(context),
          child: Container(
            height: 42,
            padding: const EdgeInsets.symmetric(horizontal: 13),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xFFFFFFFF), Color(0xFFECE6FB)],
              ),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                  color: Colors.white.withValues(alpha: 0.9), width: 1),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x1E5B459E),
                  blurRadius: 10,
                  offset: Offset(0, 4),
                ),
              ],
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.sort_rounded, size: 19, color: Color(0xFF4B328A)),
                SizedBox(width: 5),
                Text('Sort',
                    style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                        color: Color(0xFF281B45))),
              ],
            ),
          ),
        ),
        const SizedBox(width: 8),

        // More Filters Button
        InkWell(
          onTap: () => _openAdvancedFilter(authors, genres),
          borderRadius: BorderRadius.circular(999),
          child: Container(
            height: 42,
            padding: const EdgeInsets.symmetric(horizontal: 13),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: _filters.hasActiveFilters
                    ? const [Color(0xFF6B52CB), Color(0xFF472C9E)]
                    : const [Color(0xFFFFFFFF), Color(0xFFECE6FB)],
              ),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: _filters.hasActiveFilters
                    ? const Color(0xFF8C76E2)
                    : Colors.white.withValues(alpha: 0.9),
              ),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x1E5B459E),
                  blurRadius: 10,
                  offset: Offset(0, 4),
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.tune_rounded,
                  size: 19,
                  color: _filters.hasActiveFilters
                      ? Colors.white
                      : const Color(0xFF4B328A),
                ),
                const SizedBox(width: 5),
                Text(
                  _filters.hasActiveFilters ? 'Filtered' : 'Filter',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                    color: _filters.hasActiveFilters
                        ? Colors.white
                        : const Color(0xFF281B45),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildQuickFilterChips() {
    final chips = [
      (null, 'All Books', const [Color(0xFFEDE6FC), Color(0xFFDAD0F6)]),
      (
        ReadingStatus.currentlyReading,
        'Reading',
        const [Color(0xFFF9DEC1), Color(0xFFF1C69B)],
      ),
      (
        ReadingStatus.wantToRead,
        'TBR',
        const [Color(0xFFE9E0FA), Color(0xFFD7C8F5)],
      ),
      (
        ReadingStatus.completed,
        'Completed',
        const [Color(0xFFFCF7DA), Color(0xFFF4E9BF)],
      ),
      (
        ReadingStatus.onHold,
        'On Hold',
        const [Color(0xFFDDF3EC), Color(0xFFC2E7DC)],
      ),
      (
        ReadingStatus.dnf,
        'DNF',
        const [Color(0xFFFADCE2), Color(0xFFF2C2CC)],
      ),
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      child: Row(
        children: [
          for (final chip in chips)
            Padding(
              padding: const EdgeInsets.only(right: 8, bottom: 4),
              child: GestureDetector(
                onTap: () {
                  final alreadySelected = (!_rereadingOnly && _filters.readingStatus == chip.$1);
                  final select = !alreadySelected;
                  setState(() {
                    _rereadingOnly = false;
                    _filters = _filters.copyWith(
                      readingStatus: select ? chip.$1 : null,
                      clearReadingStatus: !select || chip.$1 == null,
                    );
                  });
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 15,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(999),
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: (!_rereadingOnly && _filters.readingStatus == chip.$1)
                          ? const [Color(0xFF47277F), Color(0xFF2D1557)]
                          : chip.$3,
                    ),
                    border: Border.all(
                      color: (!_rereadingOnly && _filters.readingStatus == chip.$1)
                          ? const Color(0xFF7B57B8)
                          : Colors.white.withValues(alpha: 0.78),
                      width: 1,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: ((!_rereadingOnly && _filters.readingStatus == chip.$1)
                                ? const Color(0xFF31185E)
                                : const Color(0xFF5B459E))
                            .withValues(alpha: 0.18),
                        blurRadius: 8,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Text(
                    chip.$2,
                    style: GoogleFonts.inter(
                      color: (!_rereadingOnly && _filters.readingStatus == chip.$1)
                          ? Colors.white
                          : const Color(0xFF281B45),
                      fontWeight: FontWeight.w700,
                      fontSize: 12.5,
                    ),
                  ),
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.only(right: 8, bottom: 4),
            child: FilterChip(
              label: const Text('Rereading'),
              selected: _rereadingOnly,
              onSelected: (selected) => setState(() {
                _rereadingOnly = selected;
                _filters = _filters.copyWith(clearReadingStatus: true);
              }),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.search_off_rounded,
                size: 54, color: Color(0xFFC7BCE0)),
            const SizedBox(height: 14),
            Text(
              'No books match your criteria',
              style: GoogleFonts.inter(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: ClayColors.textDark),
            ),
            const SizedBox(height: 6),
            Text(
              'Try clearing some filters or searching for something else.',
              textAlign: TextAlign.center,
              style:
                  GoogleFonts.inter(fontSize: 13, color: ClayColors.textMuted),
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: () {
                setState(() {
                  _searchController.clear();
                  _searchQuery = '';
                  _filters = const LibraryFilterState();
                });
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: ClayColors.deepPurple,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14)),
              ),
              child: const Text('Clear All Filters',
                  style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLibraryStatsStrip(List<Book> allBooks, List<Book> filteredBooks) {
    final active =
        allBooks.where((b) => b.status != ReadingStatus.deleted).toList();
    final readingCount =
        active.where((b) => b.status == ReadingStatus.currentlyReading).length;
    final tbrCount = active
        .where((b) =>
            b.status == ReadingStatus.wantToRead ||
            b.status == ReadingStatus.toRead)
        .length;
    final completedCount =
        active.where((b) => b.status == ReadingStatus.completed).length;

    Widget statChip(String label, int value, Color tint) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: tint.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: tint.withValues(alpha: 0.25)),
        ),
        child: Text(
          '$label: $value',
          style: GoogleFonts.inter(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: const Color(0xFF2E1E52),
          ),
        ),
      );
    }

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          statChip('Total', active.length, ClayColors.deepPurple),
          const SizedBox(width: 8),
          statChip('Reading', readingCount, const Color(0xFF5D53BA)),
          const SizedBox(width: 8),
          statChip('TBR', tbrCount, const Color(0xFFD68232)),
          const SizedBox(width: 8),
          statChip('Completed', completedCount, const Color(0xFF3A8F6B)),
          if (filteredBooks.length != active.length) ...[
            const SizedBox(width: 8),
            statChip('Showing', filteredBooks.length, const Color(0xFF6B5E89)),
          ],
        ],
      ),
    );
  }

  void _openSortSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: const BoxDecoration(
          color: Color(0xFFF6F2FD),
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 10),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFFCBBEF0),
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
                child: Row(
                  children: [
                    Text(
                      'Sort Library',
                      style: GoogleFonts.nunito(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: const Color(0xFF281B45),
                      ),
                    ),
                    const Spacer(),
                    Text(
                      _sortOption.label,
                      style: GoogleFonts.inter(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: ClayColors.deepPurple,
                      ),
                    ),
                  ],
                ),
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final opt in LibrarySortOption.values)
                      ListTile(
                        dense: true,
                        leading: Icon(
                          _sortOption == opt
                              ? Icons.radio_button_checked_rounded
                              : Icons.radio_button_off_rounded,
                          color: _sortOption == opt
                              ? ClayColors.deepPurple
                              : const Color(0xFF8B7DA8),
                          size: 20,
                        ),
                        title: Text(
                          opt.label,
                          style: GoogleFonts.inter(
                            fontSize: 13.5,
                            fontWeight: _sortOption == opt
                                ? FontWeight.w700
                                : FontWeight.w500,
                            color: const Color(0xFF281B45),
                          ),
                        ),
                        onTap: () {
                          setState(() => _sortOption = opt);
                          Navigator.of(ctx).pop();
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

class _ClaySquareToolbarBtn extends StatelessWidget {
  final IconData icon;
  final String label;
  final List<Color> colors;
  final Color iconColor;
  final Color shadowColor;
  final VoidCallback onTap;

  const _ClaySquareToolbarBtn({
    required this.icon,
    required this.label,
    required this.colors,
    required this.iconColor,
    required this.shadowColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: label,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10),
        height: 40,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: colors,
          ),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.6),
            width: 1.1,
          ),
          boxShadow: [
            BoxShadow(
              color: shadowColor,
              blurRadius: 8,
              offset: const Offset(0, 4),
            ),
            BoxShadow(
              color: Colors.white.withValues(alpha: 0.55),
              blurRadius: 2,
              offset: const Offset(-1, -1),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: onTap,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 20, color: iconColor),
                const SizedBox(width: 5),
                Flexible(
                    child: Text(label,
                        style: TextStyle(
                            color: iconColor, fontWeight: FontWeight.w700))),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LibraryBackdropSparkles extends StatelessWidget {
  const _LibraryBackdropSparkles();

  @override
  Widget build(BuildContext context) {
    return const Stack(
      children: [
        Positioned(
          top: 44,
          right: 76,
          child: _LibraryConfettiDash(
            color: Color(0xFFB5A4E6),
            angle: -0.5,
            length: 10,
          ),
        ),
        Positioned(
          top: 62,
          right: 26,
          child: ClaySparkle(size: 16, color: Color(0xFFF6C65B)),
        ),
        Positioned(
          top: 102,
          right: 20,
          child: ClaySparkle(size: 11, color: Color(0xFFB5A4E6)),
        ),
        Positioned(
          top: 146,
          right: 88,
          child: ClaySparkle(size: 13, color: Color(0xFFDF7E6D)),
        ),
        Positioned(
          top: 120,
          left: 116,
          child: _LibraryConfettiDash(
            color: Color(0xFFB5A4E6),
            angle: -0.4,
            length: 10,
          ),
        ),
        Positioned(
          top: 310,
          left: 8,
          child: ClaySparkle(size: 11, color: Color(0xFFF6C65B)),
        ),
        Positioned(
          top: 316,
          right: 8,
          child: ClaySparkle(size: 12, color: Color(0xFFF6C65B)),
        ),
        Positioned(
          bottom: 120,
          left: 10,
          child: ClaySparkle(size: 10, color: Color(0xFFF6C65B)),
        ),
        Positioned(
          bottom: 112,
          right: 10,
          child: ClaySparkle(size: 12, color: Color(0xFFF6C65B)),
        ),
      ],
    );
  }
}

class _LibraryConfettiDash extends StatelessWidget {
  final Color color;
  final double angle;
  final double length;

  const _LibraryConfettiDash({
    required this.color,
    required this.angle,
    required this.length,
  });

  @override
  Widget build(BuildContext context) {
    return Transform.rotate(
      angle: angle,
      child: Container(
        width: 3.5,
        height: length,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(999),
        ),
      ),
    );
  }
}
