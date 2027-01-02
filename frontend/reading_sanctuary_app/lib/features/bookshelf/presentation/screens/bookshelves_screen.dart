import 'dart:async';
import 'dart:convert';
import '../../../audiobook/data/models/audiobook.dart';
import '../../../audiobook/presentation/providers/audiobook_provider.dart';
import '../../../home/presentation/providers/home_reading_progress_provider.dart';
import '../../../audiobook/presentation/providers/audiobook_library_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/account_preferences.dart';
import '../../../../core/widgets/clay_components.dart';
import '../../../../shared/models/book.dart';
import '../../../../shared/services/providers.dart';
import '../../../dnf/screens/dnf_cinematic_screen.dart';
import '../../../home/presentation/widgets/reader_sidebar.dart';
import '../../application/smart_shelf_service.dart';
import '../../application/shelf_slots.dart';
import '../../data/models/bookshelf_model.dart';
import '../../data/models/shelf_customization.dart';
import '../providers/book_size_provider.dart';
import '../providers/bookshelf_provider.dart';
import '../widgets/add_books_sheet.dart';
import '../widgets/book_3d_viewer_modal.dart';
import '../widgets/book_size_slider.dart';
import '../widgets/bookshelf_decoration.dart';
import '../widgets/bookshelf_section.dart';
import '../widgets/empty_library_state.dart';
import '../widgets/figurine_studio_modal.dart';
import '../widgets/library_header.dart';
import '../widgets/library_statistics.dart';
import '../widgets/library_toolbar.dart';
import '../widgets/spine_artwork.dart';
import 'bookshelf_detail_screen.dart';
import 'edit_bookshelf_screen.dart';

class BookshelvesScreen extends ConsumerStatefulWidget {
  final String activeRoute;

  const BookshelvesScreen({super.key, this.activeRoute = '/library'});

  @override
  ConsumerState<BookshelvesScreen> createState() => _BookshelvesScreenState();
}

class _BookshelvesScreenState extends ConsumerState<BookshelvesScreen> {
  static const _orderPrefsKey = 'booklynn_shelf_book_orders_v1';

  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  final Set<String> _tbrDrawnIds = {};
  String? _lastTbrId;
  SmartShelfCategory _selectedSmartCategory = SmartShelfCategory.all;
  Map<String, List<String>> _shelfBookOrders = {};

  @override
  void initState() {
    super.initState();
    _loadShelfBookOrders();
  }

  Future<void> _loadShelfBookOrders() async {
    try {
      final prefs = await AccountPreferences.getInstance();
      final raw = prefs.getString(_orderPrefsKey);
      if (raw != null && raw.isNotEmpty && mounted) {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          final parsed = <String, List<String>>{};
          decoded.forEach((k, v) {
            if (v is List) {
              parsed[k.toString()] = v.map((e) => e.toString()).toList();
            }
          });
          setState(() => _shelfBookOrders = parsed);
        }
      }
    } catch (_) {}
  }

  Future<void> _saveShelfBookOrders() async {
    try {
      final prefs = await AccountPreferences.getInstance();
      await prefs.setString(_orderPrefsKey, jsonEncode(_shelfBookOrders));
    } catch (_) {}
  }

  List<Book> _applyShelfOrder(String shelfKey, List<Book> books,
      {BookshelfModel? customShelf}) {
    final savedIds = _shelfBookOrders[shelfKey];
    if (savedIds != null && savedIds.isNotEmpty) {
      final orderMap = <String, int>{
        for (var i = 0; i < savedIds.length; i++) savedIds[i]: i,
      };
      final sorted = List<Book>.from(books)
        ..sort((a, b) =>
            (orderMap[a.id] ?? 1 << 20).compareTo(orderMap[b.id] ?? 1 << 20));
      return sorted;
    }
    if (customShelf != null) {
      final cfg = ShelfArrangementConfig.fromBookshelfModel(customShelf);
      if (cfg.arrangementMode == BookArrangementMode.manual &&
          cfg.manualPlacements.isNotEmpty) {
        final orderMap = <String, int>{
          for (final p in cfg.manualPlacements) p.bookId: p.orderIndex,
        };
        final sorted = List<Book>.from(books)
          ..sort((a, b) =>
              (orderMap[a.id] ?? 1 << 20).compareTo(orderMap[b.id] ?? 1 << 20));
        return sorted;
      }
    }
    return books;
  }

  Future<void> _reorderWithinShelf(
    String shelfKey,
    List<Book> currentBooks,
    int oldIndex,
    int newIndex, {
    BookshelfModel? customShelf,
    List<Book>? fullShelfBooks,
  }) async {
    if (oldIndex < 0 || oldIndex >= currentBooks.length) return;
    final target = newIndex.clamp(0, currentBooks.length);
    if (target == oldIndex || target == oldIndex + 1) return;
    final orderedIds = ShelfSlots.insertAtVisibleGap(
      (fullShelfBooks ?? currentBooks).map((b) => b.id).toList(),
      currentBooks.map((b) => b.id).toList(),
      currentBooks[oldIndex].id,
      target,
    );
    try {
      await _persistShelfOrder(shelfKey, orderedIds, customShelf: customShelf);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not save shelf order: $e')),
      );
    }
  }

  Future<void> _persistShelfOrder(
    String shelfKey,
    List<String> orderedIds, {
    BookshelfModel? customShelf,
  }) async {
    setState(() {
      _shelfBookOrders = Map<String, List<String>>.from(_shelfBookOrders)
        ..[shelfKey] = orderedIds;
    });
    await _saveShelfBookOrders();
    if (!mounted) return;

    if (customShelf != null) {
      final existingCfg =
          ShelfArrangementConfig.fromBookshelfModel(customShelf);
      final placements = [
        for (var i = 0; i < orderedIds.length; i++)
          BookPlacementSpec(
            bookId: orderedIds[i],
            compartmentIndex: i ~/ ShelfSlots.perTier,
            orderIndex: i,
            orientation: existingCfg.manualPlacements
                    .where((p) => p.bookId == orderedIds[i])
                    .firstOrNull
                    ?.orientation ??
                BookDisplayOrientation.upright,
          ),
      ];
      final nextCfg = existingCfg.copyWith(
        arrangementMode: BookArrangementMode.manual,
        manualPlacements: placements,
      );
      await ref.read(bookshelfListNotifierProvider.notifier).updateShelf(
            shelfId: customShelf.id,
            arrangementConfig: nextCfg.toJsonString(),
          );
    }
  }

  Future<void> _handleDropToCustomShelf(
    ShelfBookDragPayload payload,
    BookshelfModel targetShelf,
    List<Book> destinationBooks,
    List<Book> visibleBooks,
    int targetIndex,
  ) async {
    final fromShelfId = payload.sourceShelfId.startsWith('custom:')
        ? payload.sourceShelfId.substring('custom:'.length)
        : null;
    if (fromShelfId == targetShelf.id) return;
    try {
      await ref
          .read(bookshelfListNotifierProvider.notifier)
          .moveBookBetweenShelves(
            fromShelfId: fromShelfId,
            toShelfId: targetShelf.id,
            bookId: payload.book.id,
          );
      if (!mounted) return;
      final orderedIds = ShelfSlots.insertAtVisibleGap(
        destinationBooks.map((book) => book.id).toList(),
        visibleBooks.map((book) => book.id).toList(),
        payload.book.id,
        targetIndex,
      );
      await _persistShelfOrder(
        'custom:${targetShelf.id}',
        orderedIds,
        customShelf: targetShelf,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(fromShelfId != null
              ? 'Moved "${payload.book.title}" to "${targetShelf.name}".'
              : 'Added "${payload.book.title}" to "${targetShelf.name}".'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not move book: $e')),
      );
    }
  }

  Future<void> _handleDropToStatusShelf(
    ShelfBookDragPayload payload,
    ReadingStatus targetStatus,
  ) async {
    if (payload.book.status == targetStatus) return;
    if (targetStatus == ReadingStatus.dnf) {
      await DnfCinematicScreen.trigger(context, book: payload.book);
      return;
    }
    try {
      await ref
          .read(booksProvider.notifier)
          .setStatus(payload.book.id, targetStatus);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content:
              Text('Moved "${payload.book.title}" to ${targetStatus.label}.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not move book: $e')),
      );
    }
  }

  Future<void> _openMoveBookToShelfSheet(
    Book book, {
    BookshelfModel? fromShelf,
  }) async {
    final shelves = ref.read(bookshelfListProvider);
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(ctx).size.height * 0.72,
        ),
        decoration: const BoxDecoration(
          color: Color(0xFFFAF8FF),
          borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
        ),
        child: SafeArea(
          top: false,
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
            children: [
              Text(
                'Move "${book.title}"',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.inter(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: ClayColors.textDark,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'Reading Shelves',
                style: GoogleFonts.inter(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: ClayColors.textMuted,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final st in const [
                    ReadingStatus.currentlyReading,
                    ReadingStatus.wantToRead,
                    ReadingStatus.completed,
                    ReadingStatus.dnf,
                  ])
                    ChoiceChip(
                      label: Text(st.label),
                      selected: book.status == st,
                      onSelected: (_) async {
                        Navigator.of(ctx).pop();
                        if (st == ReadingStatus.dnf) {
                          await DnfCinematicScreen.trigger(context, book: book);
                        } else {
                          await ref
                              .read(booksProvider.notifier)
                              .setStatus(book.id, st);
                        }
                      },
                    ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                'Custom Bookshelves',
                style: GoogleFonts.inter(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: ClayColors.textMuted,
                ),
              ),
              const SizedBox(height: 6),
              if (shelves.isEmpty)
                Text(
                  'Create a custom shelf first to move books into it.',
                  style: GoogleFonts.inter(
                    fontSize: 12.5,
                    color: ClayColors.textMuted,
                  ),
                )
              else
                for (final target in shelves)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(target.resolveIcon(),
                        color: ClayColors.primaryPurple),
                    title: Text(target.name),
                    subtitle: Text(
                      fromShelf?.id == target.id
                          ? 'Current shelf'
                          : target.bookIds.contains(book.id)
                              ? 'Already on this shelf'
                              : (fromShelf != null
                                  ? 'Move here from "${fromShelf.name}"'
                                  : 'Add to shelf'),
                    ),
                    trailing: fromShelf?.id == target.id
                        ? const Icon(Icons.check_circle_rounded,
                            color: ClayColors.primaryPurple)
                        : const Icon(Icons.arrow_forward_ios_rounded, size: 14),
                    onTap: fromShelf?.id == target.id
                        ? null
                        : () async {
                            Navigator.of(ctx).pop();
                            await ref
                                .read(bookshelfListNotifierProvider.notifier)
                                .moveBookBetweenShelves(
                                  fromShelfId: fromShelf?.id,
                                  toShelfId: target.id,
                                  bookId: book.id,
                                );
                            if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    fromShelf != null
                                        ? 'Moved "${book.title}" to "${target.name}".'
                                        : 'Added "${book.title}" to "${target.name}".',
                                  ),
                                ),
                              );
                            }
                          },
                  ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _showBookPreview(Book book, {BookshelfModel? shelf}) {
    if (book.id.startsWith('local-audio:')) {
      context.push(
          '/audiobooks/${Uri.encodeComponent(book.id.substring('local-audio:'.length))}');
      return;
    }
    final backBytes = ref.read(backCoverArtworkProvider(book.id)).valueOrNull;
    Book3dViewerModal.show(
      context,
      book: book,
      backCoverBytes: backBytes,
      onEditSpine: () async {
        await showSpineArtworkDialog(context, ref, book);
      },
      onMoveToShelf: () async {
        Navigator.of(context).pop();
        await _openMoveBookToShelfSheet(book, fromShelf: shelf);
      },
      onRemoveFromShelf: shelf != null
          ? () => ref
              .read(bookshelfListNotifierProvider.notifier)
              .removeBookFromShelf(shelf.id, book.id)
          : null,
    );
  }

  void _openCreateShelf() {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const EditBookshelfScreen()),
    );
  }

  void _openEditShelf(BookshelfModel shelf) {
    Navigator.of(context).push(
      MaterialPageRoute(
          builder: (_) => EditBookshelfScreen(existingShelf: shelf)),
    );
  }

  void _openShelfDetail(BookshelfModel shelf) {
    Navigator.of(context).push(
      MaterialPageRoute(
          builder: (_) => BookshelfDetailScreen(shelfId: shelf.id)),
    );
  }

  void _openAddBooks([BookshelfModel? shelf]) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => AddBooksSheet(shelf: shelf),
    );
  }

  void _confirmDeleteShelf(BookshelfModel shelf) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFFFAF8FF),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          'Delete Bookshelf?',
          style: GoogleFonts.inter(
            fontSize: 22,
            fontWeight: FontWeight.w700,
            color: ClayColors.textDark,
          ),
        ),
        content: Text(
          'Are you sure you want to delete "${shelf.name}"? Books will remain safe in your library.',
          style: GoogleFonts.inter(fontSize: 13, color: ClayColors.textMuted),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text('Cancel',
                style: GoogleFonts.inter(color: ClayColors.textMuted)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFC94A4A),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: () async {
              Navigator.of(ctx).pop();
              await ref
                  .read(bookshelfListNotifierProvider.notifier)
                  .deleteShelf(shelf.id);
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Deleted "${shelf.name}"'),
                    backgroundColor: ClayColors.textDark,
                    behavior: SnackBarBehavior.floating,
                  ),
                );
              }
            },
            child: const Text('Delete', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  void _openManageShelvesSheet(List<BookshelfModel> shelves) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return Container(
          height: MediaQuery.of(ctx).size.height * 0.7,
          decoration: const BoxDecoration(
            color: Color(0xFFFAF8FF),
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          ),
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Drag Handle
              Center(
                child: Container(
                  width: 42,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: ClayColors.softLilac,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Manage Bookshelves',
                    style: GoogleFonts.inter(
                      fontSize: 24,
                      fontWeight: FontWeight.w700,
                      color: ClayColors.textDark,
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () {
                      Navigator.of(ctx).pop();
                      _openCreateShelf();
                    },
                    icon: const Icon(Icons.add,
                        size: 18, color: ClayColors.primaryPurple),
                    label: Text(
                      'New Shelf',
                      style: GoogleFonts.inter(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: ClayColors.primaryPurple,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Expanded(
                child: shelves.isEmpty
                    ? Center(
                        child: Text(
                          'No custom bookshelves yet',
                          style: GoogleFonts.inter(color: ClayColors.textMuted),
                        ),
                      )
                    : ListView.separated(
                        itemCount: shelves.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 10),
                        itemBuilder: (_, index) {
                          final shelf = shelves[index];
                          return Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 12),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: ClayColors.clayBorder),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: ClayColors.lightLilac
                                        .withValues(alpha: 0.5),
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(shelf.resolveIcon(),
                                      size: 20,
                                      color: ClayColors.primaryPurple),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        shelf.name,
                                        style: GoogleFonts.inter(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w700,
                                          color: ClayColors.textDark,
                                        ),
                                      ),
                                      Text(
                                        '${shelf.bookCount} books',
                                        style: GoogleFonts.inter(
                                          fontSize: 11.5,
                                          color: ClayColors.textMuted,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Add 3D Figurine',
                                  icon: const Icon(
                                      Icons.accessibility_new_rounded,
                                      size: 18,
                                      color: ClayColors.primaryPurple),
                                  onPressed: () {
                                    Navigator.of(ctx).pop();
                                    FigurineStudioModal.show(
                                      context,
                                      shelfId: shelf.id,
                                    );
                                  },
                                ),
                                IconButton(
                                  icon: const Icon(Icons.edit_outlined,
                                      size: 18, color: ClayColors.textMuted),
                                  onPressed: () {
                                    Navigator.of(ctx).pop();
                                    _openEditShelf(shelf);
                                  },
                                ),
                                IconButton(
                                  icon: const Icon(Icons.delete_outline_rounded,
                                      size: 18, color: Color(0xFFC94A4A)),
                                  onPressed: () {
                                    Navigator.of(ctx).pop();
                                    _confirmDeleteShelf(shelf);
                                  },
                                ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }

  List<Book> _filterBooks(List<Book> books) {
    if (_searchQuery.isEmpty) return books;
    final q = _searchQuery.toLowerCase();
    return books.where((b) {
      return b.title.toLowerCase().contains(q) ||
          b.author.toLowerCase().contains(q);
    }).toList();
  }

  bool _matchesShelfOrBooks(String shelfName, List<Book> books) {
    if (_searchQuery.isEmpty) return true;
    final q = _searchQuery.toLowerCase();
    if (shelfName.toLowerCase().contains(q)) return true;
    return books.any((b) =>
        b.title.toLowerCase().contains(q) ||
        b.author.toLowerCase().contains(q));
  }

  static const List<(SmartShelfCategory, String, IconData)> _smartCategories = [
    (SmartShelfCategory.all, 'All Shelves', Icons.shelves),
    (SmartShelfCategory.genre, 'By Genre', Icons.category_rounded),
    (SmartShelfCategory.author, 'By Author', Icons.person_rounded),
    (SmartShelfCategory.readingStatus, 'By Status', Icons.timelapse_rounded),
    (SmartShelfCategory.bookStatus, 'By Lifecycle', Icons.inventory_2_rounded),
    (SmartShelfCategory.pageCount, 'By Page Count', Icons.menu_book_rounded),
    (SmartShelfCategory.rating, 'By Rating', Icons.star_rounded),
    (SmartShelfCategory.publisher, 'By Publisher', Icons.business_rounded),
    (SmartShelfCategory.format, 'By Format', Icons.devices_rounded),
    (SmartShelfCategory.price, 'By Price', Icons.payments_rounded),
    (SmartShelfCategory.spice, 'By Spice', Icons.whatshot_rounded),
    (
      SmartShelfCategory.recommendation,
      'By Recommendation',
      Icons.thumb_up_alt_rounded
    ),
    (SmartShelfCategory.mood, 'By Mood', Icons.mood_rounded),
    (
      SmartShelfCategory.series,
      'By Series',
      Icons.collections_bookmark_rounded
    ),
    (
      SmartShelfCategory.collections,
      'By Collections',
      Icons.folder_special_rounded
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final allShelves = ref.watch(bookshelfListProvider);
    final booksAsync = ref.watch(catalogBooksProvider);
    final allBooks = booksAsync.valueOrNull ?? [];
    final bookSizeState = ref.watch(bookSizeProvider);

    final progressByFile = ref.watch(homeProgressByFileIdProvider);
    final localAudiobooks = ref.watch(visibleLocalAudiobooksProvider);
    final standaloneAudio = ref.watch(standaloneLibraryAudiobooksProvider);
    final activeTrack = ref.watch(audiobookProvider.select(
      (state) =>
          state.isPlaying && !state.isCompleted ? state.currentTrack : null,
    ));
    final currentlyReadingBooks = allBooks.where((book) {
      if (book.status == ReadingStatus.completed ||
          book.status == ReadingStatus.dnf ||
          book.status == ReadingStatus.deleted ||
          book.status == ReadingStatus.onHold) {
        return false;
      }
      if (book.status == ReadingStatus.currentlyReading) return true;
      if (book.files.where((file) => file.format.isAudio).any((file) {
        if (activeTrack?.fileId == file.id) return true;
        return progressByFile[file.id]?.isListeningInProgress ?? false;
      })) {
        return true;
      }
      return localAudiobooks.any((audio) =>
          audio.status == AudiobookStatus.current &&
          (book.id == 'local-audio:${audio.id}' ||
              (!standaloneAudio.containsKey('local-audio:${audio.id}') &&
                  matchesAudiobookEdition(book, audio))));
    }).toList();
    final activeIds = currentlyReadingBooks.map((book) => book.id).toSet();
    final wantToReadBooks = allBooks
        .where((book) =>
            !activeIds.contains(book.id) &&
            (book.status == ReadingStatus.wantToRead ||
                book.status == ReadingStatus.toRead))
        .toList();
    final completedBooks =
        allBooks.where((b) => b.status == ReadingStatus.completed).toList();
    final dnfBooks =
        allBooks.where((b) => b.status == ReadingStatus.dnf).toList();

    // Filter custom shelves
    final filteredShelves = allShelves.where((shelf) {
      final idsSet = shelf.bookIds.toSet();
      final shelfBooks =
          allBooks.where((b) => b.belongsToShelf(idsSet)).toList();
      return _matchesShelfOrBooks(shelf.name, shelfBooks);
    }).toList();

    // Generate smart shelves if a specific category is selected
    final smartShelves = _selectedSmartCategory != SmartShelfCategory.all
        ? SmartShelfService.generateShelves(
            allBooks: allBooks,
            category: _selectedSmartCategory,
          )
        : <AutoShelf>[];

    final filteredSmartShelves = smartShelves.where((s) {
      final shelfBooks = _filterBooks(s.books);
      return _matchesShelfOrBooks(s.title, shelfBooks) &&
          (_searchQuery.isEmpty || shelfBooks.isNotEmpty);
    }).toList();

    final isLibraryEmpty = allBooks.isEmpty && allShelves.isEmpty;
    final showCurrentlyReading = currentlyReadingBooks.isNotEmpty ||
        (allBooks.isNotEmpty && allShelves.isEmpty);
    final showWantToRead = wantToReadBooks.isNotEmpty;
    final showCompleted = completedBooks.isNotEmpty;
    final showDnf = dnfBooks.isNotEmpty;

    final hasAnyMatchingShelf = _selectedSmartCategory == SmartShelfCategory.all
        ? (!isLibraryEmpty &&
            ((_searchQuery.isNotEmpty
                    ? (_matchesShelfOrBooks('All Books', allBooks) ||
                        _matchesShelfOrBooks('Currently Reading / Listening',
                            currentlyReadingBooks) ||
                        _matchesShelfOrBooks('Want to Read', wantToReadBooks) ||
                        _matchesShelfOrBooks('Completed', completedBooks) ||
                        _matchesShelfOrBooks('Did Not Finish', dnfBooks))
                    : allBooks.isNotEmpty) ||
                filteredShelves.isNotEmpty))
        : filteredSmartShelves.isNotEmpty;

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 850;

        return Scaffold(
          key: _scaffoldKey,
          backgroundColor: const Color(0xFFF4F0FA),
          drawer: isWide
              ? null
              : Drawer(
                  width: 220,
                  backgroundColor: Colors.transparent,
                  elevation: 0,
                  child: ReaderSidebar(
                    width: 220,
                    activeRoute: widget.activeRoute,
                    onItemTapped: () => Navigator.of(context).pop(),
                  ),
                ),
          body: Stack(
            children: [
              // Soft pastel lavender gradient canvas
              Positioned.fill(
                child: Container(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Color(0xFFF5F0FD),
                        Color(0xFFEEE6FA),
                        Color(0xFFEBE2F9),
                      ],
                    ),
                  ),
                ),
              ),
              const Positioned.fill(
                child: IgnorePointer(
                  child: _LibrarySparkles(),
                ),
              ),
              SafeArea(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (isWide) ReaderSidebar(activeRoute: widget.activeRoute),
                    Expanded(
                      child: Column(
                        children: [
                          Expanded(
                            child: CustomScrollView(
                              physics: const AlwaysScrollableScrollPhysics(
                                parent: BouncingScrollPhysics(),
                              ),
                              slivers: [
                                // 1. Library Header ("My Book Shelves - A little world for your stories.")
                                SliverPadding(
                                  padding: EdgeInsets.fromLTRB(
                                    isWide ? 32 : 18,
                                    14,
                                    isWide ? 32 : 18,
                                    6,
                                  ),
                                  sliver: SliverToBoxAdapter(
                                    child: LibraryHeader(
                                      title: 'My Book Shelves',
                                      subtitle:
                                          'A little world for your stories.',
                                      showMenuButton: !isWide,
                                      onMenuTap: () => _scaffoldKey.currentState
                                          ?.openDrawer(),
                                      onTrashTap: () =>
                                          context.push('/library/deleted'),
                                    ),
                                  ),
                                ),

                                // 2. Library Statistics (Total Books, Read, Reading)
                                SliverPadding(
                                  padding: EdgeInsets.fromLTRB(
                                    isWide ? 32 : 18,
                                    8,
                                    isWide ? 32 : 18,
                                    16,
                                  ),
                                  sliver: SliverToBoxAdapter(
                                    child: LibraryStatistics(
                                      totalBooks: allBooks.length,
                                      readCount: completedBooks.length,
                                      readingCount:
                                          currentlyReadingBooks.length,
                                      wantToReadCount: wantToReadBooks.length,
                                      totalShelves: allShelves.length,
                                      allBooks: allBooks,
                                    ),
                                  ),
                                ),

                                SliverPadding(
                                  padding: EdgeInsets.fromLTRB(
                                    isWide ? 32 : 18, 0, isWide ? 32 : 18, 12,
                                  ),
                                  sliver: SliverToBoxAdapter(
                                    child: OutlinedButton.icon(
                                      icon: const Icon(Icons.auto_awesome),
                                      label: const Text('Magical TBR Jar · Pick my next read'),
                                      onPressed: booksAsync.isLoading
                                          ? null
                                          : () async {
                                              final selected = await showDialog<Book>(
                                                context: context,
                                                builder: (_) => _TbrJarDialog(
                                                  books: wantToReadBooks,
                                                  drawnIds: _tbrDrawnIds,
                                                  lastId: _lastTbrId,
                                                  onDraw: (book) => _lastTbrId = book.id,
                                                ),
                                              );
                                              if (mounted && selected != null) {
                                                _showBookPreview(selected);
                                              }
                                            },
                                    ),
                                  ),
                                ),

                                // 3. Library Toolbar (Actions + Search)
                                SliverPadding(
                                  padding: EdgeInsets.fromLTRB(
                                    isWide ? 32 : 18,
                                    4,
                                    isWide ? 32 : 18,
                                    12,
                                  ),
                                  sliver: SliverToBoxAdapter(
                                    child: LibraryToolbar(
                                      searchController: _searchController,
                                      title: null,
                                      subtitle: null,
                                      onSearchChanged: (v) => setState(
                                          () => _searchQuery = v.trim()),
                                      onClearSearch: () {
                                        _searchController.clear();
                                        setState(() => _searchQuery = '');
                                      },
                                      onManageTap: () =>
                                          _openManageShelvesSheet(allShelves),
                                      onCreateShelfTap: _openCreateShelf,
                                      onAddBookTap: () => _openAddBooks(null),
                                    ),
                                  ),
                                ),

                                // 3.5 Bookshelf Controls (Covers/Spines switcher, Adjust Sizes, Smart categories)
                                SliverPadding(
                                  padding: EdgeInsets.fromLTRB(
                                    isWide ? 32 : 18,
                                    0,
                                    isWide ? 32 : 18,
                                    14,
                                  ),
                                  sliver: SliverToBoxAdapter(
                                    child:
                                        _buildShelfViewControls(bookSizeState),
                                  ),
                                ),

                                // 4. Bookshelf Sections: Built-in + Custom Shelves OR Smart Shelves
                                if (!hasAnyMatchingShelf)
                                  SliverPadding(
                                    padding: EdgeInsets.symmetric(
                                        horizontal: isWide ? 32 : 18),
                                    sliver: SliverToBoxAdapter(
                                      child: EmptyLibraryState(
                                        onCreateTap: _openCreateShelf,
                                        onImportTap: () => _openAddBooks(null),
                                        isSearch: _searchQuery.isNotEmpty,
                                      ),
                                    ),
                                  )
                                else
                                  SliverPadding(
                                    padding: EdgeInsets.symmetric(
                                        horizontal: isWide ? 32 : 18),
                                    sliver: SliverList(
                                      delegate: SliverChildListDelegate([
                                        if (_selectedSmartCategory ==
                                            SmartShelfCategory.all) ...[
                                          if (_matchesShelfOrBooks(
                                              'All Books', allBooks))
                                            () {
                                              final ordered = _applyShelfOrder(
                                                  'system:all',
                                                  _filterBooks(allBooks));
                                              return BookshelfSection(
                                                shelfId: 'system:all',
                                                figurines: ref.watch(
                                                            shelfFigurinesProvider)[
                                                        'system:all'] ??
                                                    const [],
                                                onFigurineTap: (fig) =>
                                                    FigurineStudioModal.show(
                                                        context,
                                                        shelfId: 'system:all',
                                                        tierCount: ((ordered
                                                                        .length +
                                                                    ShelfSlots
                                                                        .perTier -
                                                                    1) ~/
                                                                ShelfSlots
                                                                    .perTier)
                                                            .clamp(1, 100)
                                                            .toInt(),
                                                        initial: fig),
                                                title: 'All Books',
                                                bookCount: allBooks.length,
                                                books: ordered,
                                                icon: Icons
                                                    .library_books_outlined,
                                                accentColor:
                                                    ClayColors.primaryPurple,
                                                decorationType:
                                                    BookshelfDecorationType
                                                        .pottedPlant,
                                                onBookTap: _showBookPreview,
                                                onBookLongPress: (b) =>
                                                    _openMoveBookToShelfSheet(
                                                        b),
                                                onReorderBook:
                                                    (oldIdx, newIdx) =>
                                                        _reorderWithinShelf(
                                                            'system:all',
                                                            ordered,
                                                            oldIdx,
                                                            newIdx),
                                                onAddBooksTap: () => context
                                                    .push('/library/add'),
                                              );
                                            }(),
                                          // Shelf: Currently Reading
                                          if (_matchesShelfOrBooks(
                                                  'Currently Reading / Listening',
                                                  currentlyReadingBooks) &&
                                              (_searchQuery.isNotEmpty ||
                                                  showCurrentlyReading))
                                            () {
                                              final ordered = _applyShelfOrder(
                                                  'system:currently_reading',
                                                  _filterBooks(
                                                      currentlyReadingBooks));
                                              return BookshelfSection(
                                                shelfId:
                                                    'system:currently_reading',
                                                figurines: ref.watch(
                                                            shelfFigurinesProvider)[
                                                        'system:currently_reading'] ??
                                                    const [],
                                                onFigurineTap: (fig) =>
                                                    FigurineStudioModal.show(
                                                        context,
                                                        shelfId:
                                                            'system:currently_reading',
                                                        tierCount: ((ordered
                                                                        .length +
                                                                    ShelfSlots
                                                                        .perTier -
                                                                    1) ~/
                                                                ShelfSlots
                                                                    .perTier)
                                                            .clamp(1, 100)
                                                            .toInt(),
                                                        initial: fig),
                                                title:
                                                    'Currently Reading / Listening',
                                                bookCount: currentlyReadingBooks
                                                    .length,
                                                books: ordered,
                                                icon:
                                                    Icons.auto_stories_rounded,
                                                accentColor:
                                                    ClayColors.primaryPurple,
                                                decorationType:
                                                    BookshelfDecorationType
                                                        .pottedPlant,
                                                onBookTap: _showBookPreview,
                                                onBookLongPress: (b) =>
                                                    _openMoveBookToShelfSheet(
                                                        b),
                                                onReorderBook: (oldIdx,
                                                        newIdx) =>
                                                    _reorderWithinShelf(
                                                        'system:currently_reading',
                                                        ordered,
                                                        oldIdx,
                                                        newIdx),
                                                onAcceptBookDrop: (payload,
                                                        _) =>
                                                    _handleDropToStatusShelf(
                                                        payload,
                                                        ReadingStatus
                                                            .currentlyReading),
                                                onAddBooksTap: () => context
                                                    .push('/library/add'),
                                              );
                                            }(),

                                          // Shelf: Want to Read
                                          if (_matchesShelfOrBooks(
                                                  'Want to Read',
                                                  wantToReadBooks) &&
                                              (_searchQuery.isNotEmpty ||
                                                  showWantToRead))
                                            () {
                                              final ordered = _applyShelfOrder(
                                                  'system:want_to_read',
                                                  _filterBooks(
                                                      wantToReadBooks));
                                              return BookshelfSection(
                                                shelfId: 'system:want_to_read',
                                                figurines: ref.watch(
                                                            shelfFigurinesProvider)[
                                                        'system:want_to_read'] ??
                                                    const [],
                                                onFigurineTap: (fig) =>
                                                    FigurineStudioModal.show(
                                                        context,
                                                        shelfId:
                                                            'system:want_to_read',
                                                        tierCount: ((ordered
                                                                        .length +
                                                                    ShelfSlots
                                                                        .perTier -
                                                                    1) ~/
                                                                ShelfSlots
                                                                    .perTier)
                                                            .clamp(1, 100)
                                                            .toInt(),
                                                        initial: fig),
                                                title: 'Want to Read',
                                                bookCount:
                                                    wantToReadBooks.length,
                                                books: ordered,
                                                icon: Icons.bookmark_rounded,
                                                accentColor:
                                                    ClayColors.amberDark,
                                                decorationType:
                                                    BookshelfDecorationType
                                                        .stackedBooks,
                                                onBookTap: _showBookPreview,
                                                onBookLongPress: (b) =>
                                                    _openMoveBookToShelfSheet(
                                                        b),
                                                onReorderBook: (oldIdx,
                                                        newIdx) =>
                                                    _reorderWithinShelf(
                                                        'system:want_to_read',
                                                        ordered,
                                                        oldIdx,
                                                        newIdx),
                                                onAcceptBookDrop: (payload,
                                                        _) =>
                                                    _handleDropToStatusShelf(
                                                        payload,
                                                        ReadingStatus
                                                            .wantToRead),
                                                onAddBooksTap: () => context
                                                    .push('/library/add'),
                                              );
                                            }(),

                                          // Shelf: Completed
                                          if (_matchesShelfOrBooks('Completed',
                                                  completedBooks) &&
                                              (_searchQuery.isNotEmpty ||
                                                  showCompleted))
                                            () {
                                              final ordered = _applyShelfOrder(
                                                  'system:completed',
                                                  _filterBooks(completedBooks));
                                              return BookshelfSection(
                                                shelfId: 'system:completed',
                                                figurines: ref.watch(
                                                            shelfFigurinesProvider)[
                                                        'system:completed'] ??
                                                    const [],
                                                onFigurineTap: (fig) =>
                                                    FigurineStudioModal.show(
                                                        context,
                                                        shelfId:
                                                            'system:completed',
                                                        tierCount: ((ordered
                                                                        .length +
                                                                    ShelfSlots
                                                                        .perTier -
                                                                    1) ~/
                                                                ShelfSlots
                                                                    .perTier)
                                                            .clamp(1, 100)
                                                            .toInt(),
                                                        initial: fig),
                                                title: 'Completed',
                                                bookCount:
                                                    completedBooks.length,
                                                books: ordered,
                                                icon:
                                                    Icons.emoji_events_rounded,
                                                accentColor:
                                                    ClayColors.mintDark,
                                                decorationType:
                                                    BookshelfDecorationType
                                                        .cozyLamp,
                                                onBookTap: _showBookPreview,
                                                onBookLongPress: (b) =>
                                                    _openMoveBookToShelfSheet(
                                                        b),
                                                onReorderBook:
                                                    (oldIdx, newIdx) =>
                                                        _reorderWithinShelf(
                                                            'system:completed',
                                                            ordered,
                                                            oldIdx,
                                                            newIdx),
                                                onAcceptBookDrop: (payload,
                                                        _) =>
                                                    _handleDropToStatusShelf(
                                                        payload,
                                                        ReadingStatus
                                                            .completed),
                                                onAddBooksTap: () => context
                                                    .push('/library/add'),
                                              );
                                            }(),

                                          // Shelf: Did Not Finish (DNF Sanctuary)
                                          if (_matchesShelfOrBooks(
                                                  'Did Not Finish', dnfBooks) &&
                                              (_searchQuery.isNotEmpty ||
                                                  showDnf))
                                            () {
                                              final ordered = _applyShelfOrder(
                                                  'system:dnf',
                                                  _filterBooks(dnfBooks));
                                              return BookshelfSection(
                                                shelfId: 'system:dnf',
                                                figurines: ref.watch(
                                                            shelfFigurinesProvider)[
                                                        'system:dnf'] ??
                                                    const [],
                                                onFigurineTap: (fig) =>
                                                    FigurineStudioModal.show(
                                                        context,
                                                        shelfId: 'system:dnf',
                                                        tierCount: ((ordered
                                                                        .length +
                                                                    ShelfSlots
                                                                        .perTier -
                                                                    1) ~/
                                                                ShelfSlots
                                                                    .perTier)
                                                            .clamp(1, 100)
                                                            .toInt(),
                                                        initial: fig),
                                                title: 'Did Not Finish',
                                                bookCount: dnfBooks.length,
                                                books: ordered,
                                                icon: Icons
                                                    .local_fire_department_rounded,
                                                accentColor:
                                                    const Color(0xFFC5A059),
                                                decorationType:
                                                    BookshelfDecorationType
                                                        .candle,
                                                onBookTap: _showBookPreview,
                                                onBookLongPress: (b) =>
                                                    _openMoveBookToShelfSheet(
                                                        b),
                                                onReorderBook:
                                                    (oldIdx, newIdx) =>
                                                        _reorderWithinShelf(
                                                            'system:dnf',
                                                            ordered,
                                                            oldIdx,
                                                            newIdx),
                                                onAcceptBookDrop: (payload,
                                                        _) =>
                                                    _handleDropToStatusShelf(
                                                        payload,
                                                        ReadingStatus.dnf),
                                                onHeaderTap: () => context
                                                    .push('/tracker/dnf'),
                                                onAddBooksTap: () => context
                                                    .push('/tracker/dnf'),
                                              );
                                            }(),

                                          // Custom Bookshelves
                                          for (var i = 0;
                                              i < filteredShelves.length;
                                              i++) ...[
                                            () {
                                              final shelf = filteredShelves[i];
                                              final idsSet =
                                                  shelf.bookIds.toSet();
                                              final shelfBooks = allBooks
                                                  .where((b) =>
                                                      b.belongsToShelf(idsSet))
                                                  .toList();
                                              final orderedShelfBooks =
                                                  _applyShelfOrder(
                                                'custom:${shelf.id}',
                                                shelfBooks,
                                                customShelf: shelf,
                                              );
                                              final filteredShelfBooks =
                                                  _filterBooks(
                                                      orderedShelfBooks);
                                              final figurines = ref.watch(
                                                          shelfFigurinesProvider)[
                                                      shelf.id] ??
                                                  const <FigurineSpec>[];

                                              return BookshelfSection.fromModel(
                                                shelf: shelf,
                                                books: filteredShelfBooks,
                                                figurines: figurines,
                                                decorationSeed: i + 3,
                                                onBookTap: (b) =>
                                                    _showBookPreview(b,
                                                        shelf: shelf),
                                                onBookLongPress: (b) =>
                                                    _openMoveBookToShelfSheet(b,
                                                        fromShelf: shelf),
                                                onFigurineTap: (fig) =>
                                                    FigurineStudioModal.show(
                                                  context,
                                                  shelfId: shelf.id,
                                                  initial: fig,
                                                ),
                                                onReorderBook:
                                                    (oldIdx, newIdx) =>
                                                        _reorderWithinShelf(
                                                  'custom:${shelf.id}',
                                                  filteredShelfBooks,
                                                  oldIdx,
                                                  newIdx,
                                                  customShelf: shelf,
                                                  fullShelfBooks:
                                                      orderedShelfBooks,
                                                ),
                                                onAcceptBookDrop: (payload,
                                                        targetIndex) =>
                                                    _handleDropToCustomShelf(
                                                        payload,
                                                        shelf,
                                                        orderedShelfBooks,
                                                        filteredShelfBooks,
                                                        targetIndex),
                                                onHeaderTap: () =>
                                                    _openShelfDetail(shelf),
                                                onAddBooksTap: () =>
                                                    _openAddBooks(shelf),
                                              );
                                            }(),
                                          ],
                                        ] else ...[
                                          // Automatic Smart Shelves
                                          for (var i = 0;
                                              i < filteredSmartShelves.length;
                                              i++) ...[
                                            () {
                                              final shelf =
                                                  filteredSmartShelves[i];
                                              final shelfBooks =
                                                  _filterBooks(shelf.books);
                                              return BookshelfSection(
                                                title: shelf.title,
                                                bookCount: shelf.bookCount,
                                                books: shelfBooks,
                                                subtitle: shelf.subtitle,
                                                icon: shelf.icon,
                                                accentColor: shelf.accentColor,
                                                decorationType:
                                                    shelf.decorationType,
                                                onBookTap: _showBookPreview,
                                                onAddBooksTap: () => context
                                                    .push('/library/add'),
                                              );
                                            }(),
                                          ],
                                        ],
                                      ]),
                                    ),
                                  ),

                                // 5. Bottom Create Shelf Banner Card
                                SliverPadding(
                                  padding: EdgeInsets.fromLTRB(
                                    isWide ? 32 : 18,
                                    16,
                                    isWide ? 32 : 18,
                                    32,
                                  ),
                                  sliver: SliverToBoxAdapter(
                                    child: _buildCreateCornerCard(),
                                  ),
                                ),

                                // Spacing to keep clear of bottom navigation
                                const SliverToBoxAdapter(
                                  child: SizedBox(height: 70),
                                ),
                              ],
                            ),
                          ),
                          if (!isWide && !ShellNavigation.present(context))
                            ClayBottomNav(activeRoute: widget.activeRoute),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildShelfViewControls(BookSizeSettings bookSizeState) {
    final mode = bookSizeState.viewMode;
    final isResize = bookSizeState.isResizeModeActive;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            // 3D Clay View Mode Switcher [ Covers | Spines | Hybrid ]
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(999),
                gradient: const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0xFFFEFCFF),
                    Color(0xFFEDE6F8),
                  ],
                ),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.94),
                  width: 1.2,
                ),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF8C7AB8).withValues(alpha: 0.22),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _buildViewModeButton(
                      title: 'Covers',
                      icon: Icons.grid_view_rounded,
                      isSelected: mode == 'covers',
                      onTap: () => ref
                          .read(bookSizeProvider.notifier)
                          .setViewMode('covers'),
                    ),
                    _buildViewModeButton(
                      title: 'Spines',
                      icon: Icons.view_column_rounded,
                      isSelected: mode == 'spines',
                      onTap: () => ref
                          .read(bookSizeProvider.notifier)
                          .setViewMode('spines'),
                    ),
                    _buildViewModeButton(
                      title: 'Hybrid',
                      icon: Icons.view_carousel_rounded,
                      isSelected: mode == 'hybrid',
                      onTap: () => ref
                          .read(bookSizeProvider.notifier)
                          .setViewMode('hybrid'),
                    ),
                  ],
                ),
              ),
            ),

            // 3D Clay Adjust Sizes pill
            GestureDetector(
              onTap: () =>
                  ref.read(bookSizeProvider.notifier).toggleResizeMode(),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(999),
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: isResize
                        ? const [Color(0xFFFFC164), Color(0xFFE59835)]
                        : const [
                            Color(0xFFFFFFFF),
                            Color(0xFFEDE6FA),
                            Color(0xFFE0D5F5),
                          ],
                  ),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.94),
                    width: 1.2,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: (isResize
                              ? ClayColors.amberDark
                              : const Color(0xFF8C7AB8))
                          .withValues(alpha: 0.24),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      isResize
                          ? Icons.check_circle_rounded
                          : Icons.photo_size_select_large_rounded,
                      size: 15,
                      color: isResize ? Colors.white : const Color(0xFF281A45),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      isResize ? 'Done Resizing' : 'Adjust Sizes',
                      style: GoogleFonts.inter(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color:
                            isResize ? Colors.white : const Color(0xFF281A45),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        if (isResize) ...[
          const SizedBox(height: 12),
          const BookSizeSlider(),
        ],
        const SizedBox(height: 14),

        // 3D Clay Smart Shelves horizontal categories bar
        SizedBox(
          height: 44,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.symmetric(vertical: 3),
            itemCount: _smartCategories.length,
            separatorBuilder: (_, __) => const SizedBox(width: 9),
            itemBuilder: (ctx, index) {
              final cat = _smartCategories[index];
              final isSelected = _selectedSmartCategory == cat.$1;
              return GestureDetector(
                onTap: () {
                  setState(() {
                    _selectedSmartCategory = cat.$1;
                  });
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(999),
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: isSelected
                          ? const [
                              Color(0xFF4F3486),
                              Color(0xFF331F5D),
                            ]
                          : const [
                              Color(0xFFFEFCFF),
                              Color(0xFFEDE6F8),
                              Color(0xFFE0D5F4),
                            ],
                    ),
                    border: Border.all(
                      color: isSelected
                          ? Colors.white.withValues(alpha: 0.25)
                          : Colors.white.withValues(alpha: 0.94),
                      width: 1.1,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: isSelected
                            ? const Color(0xFF331F5D).withValues(alpha: 0.34)
                            : const Color(0xFF8C7AB8).withValues(alpha: 0.2),
                        blurRadius: 8,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        cat.$3,
                        size: 14,
                        color:
                            isSelected ? Colors.white : const Color(0xFF472B7A),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        cat.$2,
                        style: GoogleFonts.inter(
                          fontSize: 12,
                          fontWeight:
                              isSelected ? FontWeight.w700 : FontWeight.w600,
                          color: isSelected
                              ? Colors.white
                              : const Color(0xFF281A45),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildViewModeButton({
    required String title,
    required IconData icon,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          gradient: isSelected
              ? const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0xFF4F3486),
                    Color(0xFF331F5D),
                  ],
                )
              : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 14,
              color: isSelected ? Colors.white : const Color(0xFF281A45),
            ),
            const SizedBox(width: 5),
            Text(
              title,
              style: GoogleFonts.inter(
                fontSize: 12.5,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                color: isSelected ? Colors.white : const Color(0xFF281A45),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCreateCornerCard() {
    return GestureDetector(
      onTap: _openCreateShelf,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color(0xFFFCF9EA),
              Color(0xFFF5EED8),
            ],
          ),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.94),
            width: 1.4,
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF8C7AB8).withValues(alpha: 0.22),
              blurRadius: 18,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: const Color(0xFFD8ECFA),
                shape: BoxShape.circle,
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.8),
                  width: 1.0,
                ),
              ),
              child: const Icon(
                Icons.add_circle_outline_rounded,
                color: Color(0xFF4B8EC8),
                size: 26,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Create a new bookshelf',
                    style: GoogleFonts.inter(
                      fontSize: 17.5,
                      fontWeight: FontWeight.w800,
                      color: const Color(0xFF1B142C),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Make another little corner for your books',
                    style: GoogleFonts.inter(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                      color: const Color(0xFF342C47),
                    ),
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.chevron_right_rounded,
              size: 22,
              color: Color(0xFF3D3450),
            ),
          ],
        ),
      ),
    );
  }
}

class _LibrarySparkles extends StatelessWidget {
  const _LibrarySparkles();

  @override
  Widget build(BuildContext context) {
    return const Stack(
      children: [
        Positioned(
          top: 86,
          right: 84,
          child: _LibraryStar(size: 13, color: Color(0xFFC7B8EB)),
        ),
        Positioned(
          top: 108,
          right: 70,
          child: _LibraryStar(size: 10, color: Color(0xFF5D42A6)),
        ),
        Positioned(
          top: 416,
          right: 16,
          child: _LibraryStar(size: 14, color: Color(0xFFF6CB46)),
        ),
        Positioned(
          top: 632,
          left: 12,
          child: _LibraryStar(size: 11, color: Color(0xFFF6CB46)),
        ),
        Positioned(
          top: 644,
          right: 16,
          child: _LibraryStar(size: 15, color: Color(0xFFF6CB46)),
        ),
      ],
    );
  }
}

class _LibraryStar extends StatelessWidget {
  final double size;
  final Color color;

  const _LibraryStar({required this.size, required this.color});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _LibraryStarPainter(color: color),
    );
  }
}

class _LibraryStarPainter extends CustomPainter {
  final Color color;

  _LibraryStarPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final path = Path()
      ..moveTo(cx, 0)
      ..quadraticBezierTo(cx, cy, size.width, cy)
      ..quadraticBezierTo(cx, cy, cx, size.height)
      ..quadraticBezierTo(cx, cy, 0, cy)
      ..quadraticBezierTo(cx, cy, cx, 0)
      ..close();

    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _LibraryStarPainter oldDelegate) =>
      oldDelegate.color != color;
}


/// A local-only random picker; revealing a book never changes its status.
class _TbrJarDialog extends StatefulWidget {
  const _TbrJarDialog({required this.books, required this.drawnIds, required this.lastId, required this.onDraw});
  final List<Book> books;
  final Set<String> drawnIds;
  final String? lastId;
  final ValueChanged<Book> onDraw;

  @override
  State<_TbrJarDialog> createState() => _TbrJarDialogState();
}

class _TbrJarDialogState extends State<_TbrJarDialog> {
  Book? _picked;
  int _draw = 0;

  void _pick() {
    final unique = {for (final book in widget.books) book.id: book}.values.toList();
    if (unique.isEmpty) return;
    var candidates = unique.where((book) => !widget.drawnIds.contains(book.id)).toList();
    if (candidates.isEmpty) {
      widget.drawnIds.clear();
      candidates = unique.toList();
      final previous = _picked?.id ?? widget.lastId;
      if (candidates.length > 1) {
        candidates.removeWhere((book) => book.id == previous);
      }
    }
    final next = (candidates..shuffle()).first;
    setState(() {
      _picked = next;
      widget.drawnIds.add(next.id);
      widget.onDraw(next);
      _draw++;
    });
  }

  @override
  Widget build(BuildContext context) {
    final book = _picked;
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    final colors = Theme.of(context).colorScheme;
    return AlertDialog(
      title: const Text('Magical TBR Jar'),
      content: SizedBox(
        width: 340,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(widget.books.isEmpty
                  ? 'Add a book to Want to Read to fill your jar.'
                  : '${widget.books.length} stories waiting for you'),
              const SizedBox(height: 16),
              Semantics(
                button: true,
                label: 'Draw a book from the jar',
                child: InkWell(
                  borderRadius: BorderRadius.circular(24),
                  onTap: widget.books.isEmpty ? null : _pick,
                  child: AnimatedContainer(
                    duration: reduceMotion ? Duration.zero : const Duration(milliseconds: 350),
                    width: 164,
                    height: 172,
                    child: CustomPaint(
                      painter: _TbrGlassJarPainter(colors: colors, opened: book != null),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              if (widget.books.length == 1)
                const Text('Only one eligible book in your Want to Read shelf.'),
              AnimatedSwitcher(
                duration: reduceMotion ? Duration.zero : const Duration(milliseconds: 650),
                transitionBuilder: (child, animation) => FadeTransition(
                  opacity: animation,
                  child: SlideTransition(
                    position: Tween<Offset>(begin: const Offset(0, .3), end: Offset.zero).animate(animation),
                    child: child,
                  ),
                ),
                child: book == null
                    ? const Text('Tap the jar to reveal your next read.', key: ValueKey('jar'))
                    : Column(
                        key: ValueKey(_draw),
                        children: [
                          Icon(Icons.auto_awesome, color: colors.primary),
                          const SizedBox(height: 8),
                          SizedBox(
                            width: 108,
                            height: 156,
                            child: book.effectiveCoverUrl == null
                                ? Icon(Icons.menu_book, size: 64, color: colors.primary)
                                : Image.network(
                                    book.effectiveCoverUrl!,
                                    fit: BoxFit.contain,
                                    errorBuilder: (_, __, ___) => Icon(Icons.menu_book, size: 64, color: colors.primary),
                                  ),
                          ),
                          const SizedBox(height: 12),
                          Text(book.title, textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleLarge),
                          Text(book.author, textAlign: TextAlign.center),
                        ],
                      ),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: widget.books.isEmpty ? null : _pick,
                icon: const Icon(Icons.casino_outlined),
                label: Text(book == null ? 'Surprise me' : 'Pick again'),
              ),
              if (book != null)
                TextButton(
                  onPressed: () => Navigator.of(context).pop(book),
                  child: const Text('View book details'),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Close')),
      ],
    );
  }
}


class _TbrGlassJarPainter extends CustomPainter {
  const _TbrGlassJarPainter({required this.colors, required this.opened});
  final ColorScheme colors;
  final bool opened;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 164, size.height / 172);
    final body = Path()
      ..moveTo(49, 38)
      ..lineTo(115, 38)
      ..lineTo(115, 49)
      ..quadraticBezierTo(145, 60, 145, 85)
      ..lineTo(145, 145)
      ..quadraticBezierTo(145, 160, 128, 160)
      ..lineTo(36, 160)
      ..quadraticBezierTo(19, 160, 19, 145)
      ..lineTo(19, 85)
      ..quadraticBezierTo(19, 60, 49, 49)
      ..close();
    canvas.drawPath(body, Paint()..color = colors.primaryContainer.withOpacity(.55));
    canvas.save();
    canvas.clipPath(body);
    for (var i = 0; i < 7; i++) {
      canvas.save();
      canvas.translate(30.0 + i * 15, 135.0 - (i % 3) * 9);
      canvas.rotate((i.isEven ? -.12 : .12));
      final rect = RRect.fromRectAndRadius(Rect.fromLTWH(0, -42, 13, 52), const Radius.circular(3));
      canvas.drawRRect(rect, Paint()..color = [colors.primary, colors.tertiary, colors.secondary][i % 3]);
      canvas.drawLine(const Offset(3, -33), const Offset(10, -33), Paint()..color = colors.surface..strokeWidth = 1.5);
      canvas.restore();
    }
    canvas.restore();
    canvas.drawPath(body, Paint()..color = colors.primary..style = PaintingStyle.stroke..strokeWidth = 2);
    canvas.drawLine(const Offset(31, 85), const Offset(31, 132), Paint()..color = colors.onSurface.withOpacity(.22)..strokeWidth = 4..strokeCap = StrokeCap.round);
    canvas.save();
    canvas.translate(82, opened ? 19 : 35);
    if (opened) canvas.rotate(-.23);
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(-39, -9, 78, 18), const Radius.circular(5)), Paint()..color = colors.primary);
    canvas.restore();
    for (final point in [const Offset(13, 46), const Offset(147, 37), const Offset(153, 77)]) {
      final paint = Paint()..color = colors.tertiary..strokeWidth = 2..strokeCap = StrokeCap.round;
      canvas.drawLine(point - const Offset(5, 0), point + const Offset(5, 0), paint);
      canvas.drawLine(point - const Offset(0, 5), point + const Offset(0, 5), paint);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _TbrGlassJarPainter oldDelegate) =>
      oldDelegate.colors != colors || oldDelegate.opened != opened;
}
