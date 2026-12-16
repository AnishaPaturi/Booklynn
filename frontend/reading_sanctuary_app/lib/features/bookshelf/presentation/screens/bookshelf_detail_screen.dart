import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/design/booklynn_tokens.dart';
import '../../../../shared/models/book.dart';
import '../../data/models/bookshelf_model.dart';
import '../../data/models/shelf_customization.dart';
import '../providers/bookshelf_provider.dart';
import '../../utils/bookshelf_layouts.dart';
import '../../utils/bookshelf_themes.dart';
import '../widgets/add_books_sheet.dart';
import '../widgets/book_cover_grid.dart';
import '../widgets/book_inspection_overlay.dart';
import '../widgets/shelf_customize_sheet.dart';
import 'edit_bookshelf_screen.dart';

class BookshelfDetailScreen extends ConsumerStatefulWidget {
  final String shelfId;

  const BookshelfDetailScreen({super.key, required this.shelfId});

  @override
  ConsumerState<BookshelfDetailScreen> createState() =>
      _BookshelfDetailScreenState();
}

class _BookshelfDetailScreenState extends ConsumerState<BookshelfDetailScreen> {
  final TextEditingController _searchController = TextEditingController();

  String _searchQuery = '';
  String? _inspectedBookId;
  bool _arrangeMode = false;
  bool _savingArrangement = false;
  ShelfArrangementConfig? _draftConfig;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  ShelfArrangementConfig _effectiveConfig(BookshelfModel shelf) =>
      _draftConfig ?? ShelfArrangementConfig.fromBookshelfModel(shelf);

  List<Book> _orderedBooks(List<Book> books, ShelfArrangementConfig config) {
    final list = List<Book>.from(books);
    if (config.arrangementMode == BookArrangementMode.manual &&
        config.manualPlacements.isNotEmpty) {
      final orderMap = <String, int>{
        for (final p in config.manualPlacements) p.bookId: p.orderIndex,
      };
      list.sort((a, b) {
        final oa = orderMap[a.id] ?? 1 << 20;
        final ob = orderMap[b.id] ?? 1 << 20;
        return oa.compareTo(ob);
      });
      return list;
    }
    switch (config.sortBy) {
      case ShelfSortCriterion.recent:
        list.sort((a, b) => b.addedAt.compareTo(a.addedAt));
      case ShelfSortCriterion.title:
        list.sort(
            (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
      case ShelfSortCriterion.author:
        list.sort(
            (a, b) => a.author.toLowerCase().compareTo(b.author.toLowerCase()));
      case ShelfSortCriterion.readingStatus:
        list.sort((a, b) => a.status.index.compareTo(b.status.index));
      case ShelfSortCriterion.completionDate:
        list.sort((a, b) => (b.completionDate ?? b.addedAt)
            .compareTo(a.completionDate ?? a.addedAt));
      case ShelfSortCriterion.height:
      case ShelfSortCriterion.thickness:
        list.sort((a, b) => b.pages.compareTo(a.pages));
      case ShelfSortCriterion.coverColor:
        list.sort((a, b) {
          final ca = a.coverColors.isEmpty ? 0 : a.coverColors.first.toARGB32();
          final cb = b.coverColors.isEmpty ? 0 : b.coverColors.first.toARGB32();
          return ca.compareTo(cb);
        });
    }
    return list;
  }

  void _enterArrangeMode(
    BookshelfModel shelf,
    List<Book> shelfBooks,
  ) {
    final baseCfg = ShelfArrangementConfig.fromBookshelfModel(shelf);
    final placements = baseCfg.manualPlacements.isNotEmpty &&
            baseCfg.arrangementMode == BookArrangementMode.manual
        ? List<BookPlacementSpec>.from(baseCfg.manualPlacements)
        : [
            for (var i = 0; i < shelfBooks.length; i++)
              BookPlacementSpec(
                bookId: shelfBooks[i].id,
                compartmentIndex: i ~/ 8,
                orderIndex: i,
                orientation: BookDisplayOrientation.upright,
              ),
          ];

    setState(() {
      _inspectedBookId = null;
      _arrangeMode = true;
      _draftConfig = baseCfg.copyWith(
        arrangementMode: BookArrangementMode.manual,
        manualPlacements: placements,
      );
    });
  }

  void _moveBookInDraft(String bookId, int delta) {
    final cfg = _draftConfig;
    if (cfg == null) return;
    final list = List<BookPlacementSpec>.from(cfg.manualPlacements);
    final idx = list.indexWhere((p) => p.bookId == bookId);
    if (idx < 0) return;
    final target = (idx + delta).clamp(0, list.length - 1);
    if (target == idx) return;
    final item = list.removeAt(idx);
    list.insert(target, item);
    final reindexed = <BookPlacementSpec>[
      for (var i = 0; i < list.length; i++)
        BookPlacementSpec(
          bookId: list[i].bookId,
          compartmentIndex: list[i].compartmentIndex,
          orderIndex: i,
          orientation: list[i].orientation,
        ),
    ];
    setState(() {
      _draftConfig = cfg.copyWith(manualPlacements: reindexed);
    });
  }

  void _cycleBookOrientationInDraft(String bookId) {
    final cfg = _draftConfig;
    if (cfg == null) return;
    final list = cfg.manualPlacements.map((p) {
      if (p.bookId != bookId) return p;
      final nextOrient = switch (p.orientation) {
        BookDisplayOrientation.upright => BookDisplayOrientation.coverFacing,
        BookDisplayOrientation.coverFacing => BookDisplayOrientation.stacked,
        BookDisplayOrientation.stacked => BookDisplayOrientation.leaning,
        BookDisplayOrientation.leaning => BookDisplayOrientation.upright,
      };
      return BookPlacementSpec(
        bookId: p.bookId,
        compartmentIndex: p.compartmentIndex,
        orderIndex: p.orderIndex,
        orientation: nextOrient,
      );
    }).toList();
    setState(() {
      _draftConfig = cfg.copyWith(manualPlacements: list);
    });
  }

  void _setBookCompartmentInDraft(String bookId, int compartmentIndex) {
    final cfg = _draftConfig;
    if (cfg == null) return;
    final list = cfg.manualPlacements.map((p) {
      if (p.bookId != bookId) return p;
      return BookPlacementSpec(
        bookId: p.bookId,
        compartmentIndex: compartmentIndex,
        orderIndex: p.orderIndex,
        orientation: p.orientation,
      );
    }).toList();
    setState(() {
      _draftConfig = cfg.copyWith(manualPlacements: list);
    });
  }

  Future<void> _saveConfig(
    BookshelfModel shelf,
    ShelfArrangementConfig nextCfg,
  ) async {
    setState(() => _savingArrangement = true);
    try {
      await ref.read(bookshelfListNotifierProvider.notifier).updateShelf(
            shelfId: shelf.id,
            layoutStyle: nextCfg.arrangementMode ==
                    BookArrangementMode.frontCoverFacing
                ? BookshelfLayoutStyle.gallery.key
                : BookshelfLayoutStyle.shelf.key,
            arrangementConfig: nextCfg.toJsonString(),
          );
      if (!mounted) return;
      setState(() {
        _arrangeMode = false;
        _draftConfig = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Bookshelf arrangement synced to cloud.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not save arrangement: $e'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _savingArrangement = false);
    }
  }

  void _openAddBooks(BookshelfModel shelf) {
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
        title: const Text('Delete Bookshelf?'),
        content: Text(
          'Are you sure you want to delete "${shelf.name}"? The books will remain safely in your library.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              Navigator.of(ctx).pop();
              await ref
                  .read(bookshelfListNotifierProvider.notifier)
                  .deleteShelf(shelf.id);
              if (mounted) {
                context.canPop() ? context.pop() : context.go('/bookshelves');
              }
            },
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = BooklynnPalette.of(context);
    final shelf = ref.watch(bookshelfByIdProvider(widget.shelfId));
    final shelfBooks = ref.watch(booksByShelfProvider(widget.shelfId));

    if (shelf == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Bookshelf')),
        body: const Center(child: Text('Bookshelf not found.')),
      );
    }

    final filteredBooks = shelfBooks.where((b) {
      if (_searchQuery.isEmpty) return true;
      final q = _searchQuery.toLowerCase();
      return b.title.toLowerCase().contains(q) ||
          b.author.toLowerCase().contains(q);
    }).toList();

    final config = _effectiveConfig(shelf);
    final orderedBooks = _orderedBooks(filteredBooks, config);
    final layoutStyle = switch (config.arrangementMode) {
      BookArrangementMode.frontCoverFacing => BookshelfLayoutStyle.gallery,
      BookArrangementMode.horizontalStacks => BookshelfLayoutStyle.compact,
      _ => BookshelfLayoutStyle.fromKey(shelf.layoutStyle),
    };

    final inspectedBook = _inspectedBookId == null
        ? null
        : shelfBooks.where((b) => b.id == _inspectedBookId).firstOrNull;
    final theme = BookshelfThemes.findById(shelf.themeColor);

    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          _ShelfDetailBody(
            palette: palette,
            shelf: shelf,
            config: config,
            layoutStyle: layoutStyle,
            books: orderedBooks,
            theme: theme,
            onInspectBook: (b) => setState(() => _inspectedBookId = b.id),
            onRemoveBook: (b) async {
              await ref
                  .read(bookshelfListNotifierProvider.notifier)
                  .removeBookFromShelf(shelf.id, b.id);
            },
          ),
          SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: palette.surface.withValues(alpha: 0.92),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: palette.border),
                    ),
                    child: Row(
                      children: [
                        IconButton(
                          tooltip: 'Back',
                          icon: const Icon(Icons.arrow_back_ios_new_rounded,
                              size: 19),
                          onPressed: () => context.canPop()
                              ? context.pop()
                              : context.go('/bookshelves'),
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                shelf.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: BooklynnTypography.display(
                                  context,
                                  size: 18,
                                ),
                              ),
                              Text(
                                '${shelfBooks.length} books · ${config.material.label}',
                                style: BooklynnTypography.body(
                                  context,
                                  size: 11.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Add books',
                          icon: const Icon(Icons.library_add_rounded),
                          onPressed: () => _openAddBooks(shelf),
                        ),
                        IconButton(
                          tooltip: 'Customize shelf',
                          icon: const Icon(Icons.palette_rounded),
                          onPressed: () => ShelfCustomizeSheet.show(
                            context,
                            initialConfig: config,
                            hasManualOrder: config.manualPlacements.isNotEmpty,
                            onSave: (next) => _saveConfig(shelf, next),
                          ),
                        ),
                        IconButton(
                          tooltip: _arrangeMode
                              ? 'Exit Arrange Mode'
                              : 'Arrange Books',
                          icon: Icon(
                            _arrangeMode
                                ? Icons.check_circle_rounded
                                : Icons.swap_vert_circle_outlined,
                            color: _arrangeMode ? palette.accent : null,
                          ),
                          onPressed: () {
                            if (_arrangeMode) {
                              _saveConfig(shelf, config);
                            } else {
                              _enterArrangeMode(shelf, orderedBooks);
                            }
                          },
                        ),
                        PopupMenuButton<String>(
                          onSelected: (val) {
                            if (val == 'edit') {
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => EditBookshelfScreen(
                                    existingShelf: shelf,
                                  ),
                                ),
                              );
                            } else if (val == 'delete') {
                              _confirmDeleteShelf(shelf);
                            }
                          },
                          itemBuilder: (_) => const [
                            PopupMenuItem(
                              value: 'edit',
                              child: Text('Edit Shelf Metadata'),
                            ),
                            PopupMenuItem(
                              value: 'delete',
                              child: Text('Delete Shelf'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: Container(
                    height: 40,
                    decoration: BoxDecoration(
                      color: palette.surface.withValues(alpha: 0.90),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: palette.border),
                    ),
                    child: TextField(
                      controller: _searchController,
                      onChanged: (v) =>
                          setState(() => _searchQuery = v.trim()),
                      decoration: InputDecoration(
                        hintText: 'Filter books on shelf...',
                        prefixIcon: const Icon(Icons.search_rounded, size: 18),
                        suffixIcon: _searchQuery.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.close_rounded, size: 16),
                                onPressed: () {
                                  _searchController.clear();
                                  setState(() => _searchQuery = '');
                                },
                              )
                            : null,
                        border: InputBorder.none,
                      ),
                    ),
                  ),
                ),
                const Spacer(),
                if (inspectedBook != null && !_arrangeMode)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                    child: BookInspectionOverlay(
                      book: inspectedBook,
                      onClose: () => setState(() => _inspectedBookId = null),
                      removeFromShelfLabel: 'Remove from Shelf',
                      onRemoveFromShelf: () async {
                        await ref
                            .read(bookshelfListNotifierProvider.notifier)
                            .removeBookFromShelf(shelf.id, inspectedBook.id);
                        if (mounted) {
                          setState(() => _inspectedBookId = null);
                        }
                      },
                    ),
                  )
                else if (_arrangeMode)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                    child: _ArrangeModeDeck(
                      palette: palette,
                      books: orderedBooks,
                      config: config,
                      saving: _savingArrangement,
                      onMove: _moveBookInDraft,
                      onCycleOrientation: _cycleBookOrientationInDraft,
                      onSetCompartment: _setBookCompartmentInDraft,
                      onCancel: () => setState(() {
                        _arrangeMode = false;
                        _draftConfig = null;
                      }),
                      onReset: () => setState(() {
                        _draftConfig = config.copyWith(
                          arrangementMode: BookArrangementMode.automatic,
                          manualPlacements: const [],
                        );
                      }),
                      onSave: () => _saveConfig(shelf, config),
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

class _ArrangeModeDeck extends StatelessWidget {
  const _ArrangeModeDeck({
    required this.palette,
    required this.books,
    required this.config,
    required this.saving,
    required this.onMove,
    required this.onCycleOrientation,
    required this.onSetCompartment,
    required this.onCancel,
    required this.onReset,
    required this.onSave,
  });

  final BooklynnPalette palette;
  final List<Book> books;
  final ShelfArrangementConfig config;
  final bool saving;
  final void Function(String bookId, int delta) onMove;
  final ValueChanged<String> onCycleOrientation;
  final void Function(String bookId, int compartment) onSetCompartment;
  final VoidCallback onCancel;
  final VoidCallback onReset;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) {
    final byId = {for (final b in books) b.id: b};
    final items = config.manualPlacements
        .where((p) => byId.containsKey(p.bookId))
        .toList();

    return Container(
      constraints: const BoxConstraints(maxHeight: 270),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: palette.surface.withValues(alpha: 0.95),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: palette.borderFocused),
        boxShadow: [
          BoxShadow(
            color: palette.shadow,
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 4,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.auto_fix_high_rounded,
                      size: 18,
                      color: palette.accent,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Arrange Bookshelf',
                      style: BooklynnTypography.display(context, size: 16),
                    ),
                  ],
                ),
                Wrap(
                  spacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    TextButton(
                      onPressed: saving ? null : onReset,
                      child: const Text('Reset'),
                    ),
                    TextButton(
                      onPressed: saving ? null : onCancel,
                      child: const Text('Cancel'),
                    ),
                    FilledButton(
                      onPressed: saving ? null : onSave,
                      child: Text(saving ? 'Saving...' : 'Save Arrangement'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Flexible(
            child: ListView.separated(
              shrinkWrap: true,
              itemCount: items.length,
              separatorBuilder: (_, __) => const SizedBox(height: 6),
              itemBuilder: (context, idx) {
                final placement = items[idx];
                final book = byId[placement.bookId]!;
                return Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${idx + 1}. ${book.title}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: BooklynnTypography.label(context, size: 13),
                      ),
                    ),
                    ActionChip(
                      label: Text(
                        'S${placement.compartmentIndex + 1}',
                        style: const TextStyle(fontSize: 11),
                      ),
                      onPressed: () => onSetCompartment(
                        book.id,
                        (placement.compartmentIndex + 1) % 3,
                      ),
                    ),
                    const SizedBox(width: 4),
                    ActionChip(
                      label: Text(
                        placement.orientation.key,
                        style: const TextStyle(fontSize: 11),
                      ),
                      onPressed: () => onCycleOrientation(book.id),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: 'Move earlier',
                      onPressed: idx > 0 ? () => onMove(book.id, -1) : null,
                      icon: const Icon(Icons.arrow_upward_rounded, size: 18),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: 'Move later',
                      onPressed: idx < items.length - 1
                          ? () => onMove(book.id, 1)
                          : null,
                      icon: const Icon(Icons.arrow_downward_rounded, size: 18),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _ShelfDetailBody extends StatelessWidget {
  const _ShelfDetailBody({
    required this.palette,
    required this.shelf,
    required this.config,
    required this.layoutStyle,
    required this.books,
    required this.theme,
    required this.onInspectBook,
    required this.onRemoveBook,
  });

  final BooklynnPalette palette;
  final BookshelfModel shelf;
  final ShelfArrangementConfig config;
  final BookshelfLayoutStyle layoutStyle;
  final List<Book> books;
  final BookshelfThemeOption theme;
  final ValueChanged<Book> onInspectBook;
  final ValueChanged<Book> onRemoveBook;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(gradient: palette.backgroundGradient),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 134, 16, 120),
        children: [
          BookCoverGrid(
            books: books,
            layoutStyle: layoutStyle,
            totalCount: books.length,
            shelfWoodColor: config.material.baseColor,
            accentColor: theme.accentColor,
            onBookTap: onInspectBook,
            onRemoveBookTap: onRemoveBook,
          ),
        ],
      ),
    );
  }
}
