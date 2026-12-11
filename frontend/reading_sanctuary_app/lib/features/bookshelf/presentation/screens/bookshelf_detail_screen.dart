import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';

import '../../../../core/bookshelf3d/bookshelf3d.dart';
import '../../../../core/design/booklynn_tokens.dart';
import '../../../../core/rendering3d/rendering3d.dart';
import '../../../../shared/models/book.dart';
import '../../data/models/bookshelf_model.dart';
import '../providers/bookshelf_provider.dart';
import '../../utils/bookshelf_layouts.dart';
import '../../utils/bookshelf_themes.dart';
import '../widgets/add_books_sheet.dart';
import '../widgets/book_cover_grid.dart';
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
  late final BookshelfDetailSceneController _sceneController;

  String _searchQuery = '';
  String? _inspectedBookId;
  int _activeBay = 0;
  bool _arrangeMode = false;
  bool _savingArrangement = false;
  ShelfArrangementConfig? _draftConfig;

  @override
  void initState() {
    super.initState();
    _sceneController = BookshelfDetailSceneController(
      layout: ShelfLayoutEngine.compute(
        books: const [],
        config: const ShelfArrangementConfig(),
      ),
      config: const ShelfArrangementConfig(),
      onBookPicked: (bookId) {
        if (!mounted) return;
        setState(() => _inspectedBookId = bookId);
      },
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  ShelfArrangementConfig _effectiveConfig(BookshelfModel shelf) =>
      _draftConfig ?? ShelfArrangementConfig.fromBookshelfModel(shelf);

  void _enterArrangeMode(
    BookshelfModel shelf,
    List<Book> shelfBooks,
    ShelfLayoutResult layout,
  ) {
    final baseCfg = ShelfArrangementConfig.fromBookshelfModel(shelf);
    final placements = baseCfg.manualPlacements.isNotEmpty &&
            baseCfg.arrangementMode == BookArrangementMode.manual
        ? List<BookPlacementSpec>.from(baseCfg.manualPlacements)
        : [
            for (final placed in layout.placements)
              BookPlacementSpec(
                bookId: placed.spec.bookId,
                compartmentIndex:
                    placed.bayIndex * layout.compartmentsPerBay +
                        placed.compartmentIndex,
                orderIndex: placed.orderIndex,
                orientation: placed.orientation,
              ),
          ];

    setState(() {
      _inspectedBookId = null;
      _sceneController.inspectBook(null);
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
          content: Text('3D bookshelf arrangement synced to cloud.'),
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
    final virtualSpecs =
        filteredBooks.map((b) => VirtualBookSpec.fromBook(b)).toList();
    final layout = ShelfLayoutEngine.compute(
      books: virtualSpecs,
      config: config,
    );
    final safeBay = _activeBay.clamp(0, layout.totalBays - 1);
    _sceneController.syncLayout(layout, config, bayIndex: safeBay);

    final inspectedBook = _inspectedBookId == null
        ? null
        : shelfBooks.where((b) => b.id == _inspectedBookId).firstOrNull;
    final theme = BookshelfThemes.findById(shelf.themeColor);

    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          SanctuaryViewport(
            controller: _sceneController,
            enablePicking: true,
            preferredQuality: RenderQualityTier.high,
            fallbackBuilder: (context, status) => _ShelfDetailFallback(
              palette: palette,
              shelf: shelf,
              config: config,
              books: filteredBooks,
              theme: theme,
              onInspectBook: (b) => setState(() => _inspectedBookId = b.id),
              onRemoveBook: (b) async {
                await ref
                    .read(bookshelfListNotifierProvider.notifier)
                    .removeBookFromShelf(shelf.id, b.id);
              },
            ),
          ),
          SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PointerInterceptor(
                  child: Padding(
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
                            tooltip: 'Customize 3D shelf',
                            icon: const Icon(Icons.palette_rounded),
                            onPressed: () => ShelfCustomizeSheet.show(
                              context,
                              initialConfig: config,
                              hasManualOrder:
                                  config.manualPlacements.isNotEmpty,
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
                                _enterArrangeMode(shelf, filteredBooks, layout);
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
                              } else if (val == 'reset_cam') {
                                _sceneController.resetCamera();
                                setState(() => _inspectedBookId = null);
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
                                value: 'reset_cam',
                                child: Text('Reset 3D Camera'),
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
                ),
                PointerInterceptor(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: Row(
                      children: [
                        Expanded(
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
                                prefixIcon:
                                    const Icon(Icons.search_rounded, size: 18),
                                suffixIcon: _searchQuery.isNotEmpty
                                    ? IconButton(
                                        icon: const Icon(Icons.close_rounded,
                                            size: 16),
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
                        if (layout.totalBays > 1) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: palette.surface.withValues(alpha: 0.92),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: palette.border),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  tooltip: 'Previous bay',
                                  onPressed: safeBay > 0
                                      ? () {
                                          setState(
                                              () => _activeBay = safeBay - 1);
                                          _sceneController
                                              .setActiveBay(safeBay - 1);
                                        }
                                      : null,
                                  icon: const Icon(Icons.chevron_left_rounded),
                                ),
                                Text(
                                  'Bay ${safeBay + 1}/${layout.totalBays}',
                                  style: BooklynnTypography.label(
                                    context,
                                    size: 12,
                                  ),
                                ),
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  tooltip: 'Next bay',
                                  onPressed: safeBay < layout.totalBays - 1
                                      ? () {
                                          setState(
                                              () => _activeBay = safeBay + 1);
                                          _sceneController
                                              .setActiveBay(safeBay + 1);
                                        }
                                      : null,
                                  icon: const Icon(Icons.chevron_right_rounded),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const Spacer(),
                if (inspectedBook != null && !_arrangeMode)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                    child: Book3DInspectionOverlay(
                      book: inspectedBook,
                      onRotateAxis: (dx, dy, dz) => _sceneController
                          .rotateInspected(dx: dx, dy: dy, dz: dz),
                      onClose: () {
                        _sceneController.inspectBook(null);
                        setState(() => _inspectedBookId = null);
                      },
                      removeFromShelfLabel: 'Remove from Shelf',
                      onRemoveFromShelf: () async {
                        await ref
                            .read(bookshelfListNotifierProvider.notifier)
                            .removeBookFromShelf(shelf.id, inspectedBook.id);
                        _sceneController.inspectBook(null);
                        if (mounted) {
                          setState(() => _inspectedBookId = null);
                        }
                      },
                    ),
                  )
                else if (_arrangeMode)
                  PointerInterceptor(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                      child: _ArrangeModeDeck(
                        palette: palette,
                        books: filteredBooks,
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
                  )
                else if (filteredBooks.isNotEmpty)
                  PointerInterceptor(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                      child: SizedBox(
                        height: 46,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: filteredBooks.length,
                          separatorBuilder: (_, __) => const SizedBox(width: 8),
                          itemBuilder: (context, idx) {
                            final b = filteredBooks[idx];
                            return ActionChip(
                              avatar: const Icon(Icons.menu_book_rounded,
                                  size: 16),
                              label: Text(b.title),
                              backgroundColor:
                                  palette.surface.withValues(alpha: 0.92),
                              side: BorderSide(color: palette.border),
                              onPressed: () {
                                _sceneController.inspectBook(b.id);
                                setState(() => _inspectedBookId = b.id);
                              },
                            );
                          },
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

class _ShelfDetailFallback extends StatelessWidget {
  const _ShelfDetailFallback({
    required this.palette,
    required this.shelf,
    required this.config,
    required this.books,
    required this.theme,
    required this.onInspectBook,
    required this.onRemoveBook,
  });

  final BooklynnPalette palette;
  final BookshelfModel shelf;
  final ShelfArrangementConfig config;
  final List<Book> books;
  final BookshelfThemeOption theme;
  final ValueChanged<Book> onInspectBook;
  final ValueChanged<Book> onRemoveBook;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(gradient: palette.backgroundGradient),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 128, 16, 120),
        children: [
          BookCoverGrid(
            books: books,
            layoutStyle: BookshelfLayoutStyle.fromKey(shelf.layoutStyle),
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
