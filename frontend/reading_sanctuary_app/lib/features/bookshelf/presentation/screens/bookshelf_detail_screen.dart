import '../../application/shelf_slots.dart';
import 'dart:ui' as ui;
import 'package:cross_file/cross_file.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart'
    show kIsWeb, defaultTargetPlatform, TargetPlatform;
import '../widgets/bookshelf_section.dart';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/design/booklynn_tokens.dart';
import '../../../../shared/models/book.dart';
import '../../application/cover_palette_service.dart';
import '../../data/models/bookshelf_model.dart';
import '../../data/models/shelf_customization.dart';
import '../providers/bookshelf_provider.dart';
import '../../utils/bookshelf_layouts.dart';
import '../../utils/bookshelf_themes.dart';
import '../widgets/add_books_sheet.dart';
import '../widgets/book_3d_viewer_modal.dart';
import '../widgets/book_cover_grid.dart';
import '../widgets/book_inspection_overlay.dart';
import '../widgets/figurine_studio_modal.dart';
import '../widgets/shelf_customize_sheet.dart';
import '../widgets/shelf_decor_tray_sheet.dart';
import '../widgets/spine_artwork.dart';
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
  final _sceneBoundary = GlobalKey();
  bool _exporting = false;

  Future<void> _exportVisibleShelf() async {
    if (_exporting) return;
    _exporting = true;
    try {
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
      final boundary = _sceneBoundary.currentContext?.findRenderObject();
      if (boundary is! RenderRepaintBoundary || boundary.size.isEmpty) {
        throw StateError('Shelf is still loading.');
      }
      final pixels = math.min(2.0, 2048 / boundary.size.longestSide);
      final image = await boundary.toImage(pixelRatio: pixels);
      final uiData = await image
          .toByteData(format: ui.ImageByteFormat.png)
          .whenComplete(image.dispose);
      if (!mounted || uiData == null) return;
      final bytes =
          uiData.buffer.asUint8List(uiData.offsetInBytes, uiData.lengthInBytes);
      final path = await FilePicker.platform.saveFile(
          dialogTitle: 'Export visible shelf',
          fileName: 'booklynn-shelf.png',
          bytes: bytes,
          type: FileType.custom,
          allowedExtensions: ['png']);
      if (!kIsWeb &&
          path != null &&
          (defaultTargetPlatform == TargetPlatform.windows ||
              defaultTargetPlatform == TargetPlatform.macOS ||
              defaultTargetPlatform == TargetPlatform.linux)) {
        await XFile.fromData(bytes, mimeType: 'image/png').saveTo(path);
      }
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text(
                'Could not export this shelf. Try again once the artwork has loaded.')));
    } finally {
      _exporting = false;
    }
  }

  ShelfArrangementConfig? _draftConfig;
  final List<ShelfArrangementConfig> _undoStack = [];
  final List<ShelfArrangementConfig> _redoStack = [];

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
        list.sort(CoverPaletteService.compareForRainbow);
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
                compartmentIndex: i ~/ ShelfSlots.perTier,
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

  void _pushDraft(ShelfArrangementConfig next) {
    if (_draftConfig != null) {
      _undoStack.add(_draftConfig!);
    }
    _redoStack.clear();
    setState(() => _draftConfig = next);
  }

  void _undoDraft() {
    if (_undoStack.isEmpty) return;
    if (_draftConfig != null) _redoStack.add(_draftConfig!);
    setState(() => _draftConfig = _undoStack.removeLast());
  }

  void _redoDraft() {
    if (_redoStack.isEmpty) return;
    if (_draftConfig != null) _undoStack.add(_draftConfig!);
    setState(() => _draftConfig = _redoStack.removeLast());
  }

  void _shuffleDraft(List<Book> shelfBooks) {
    final cfg = _draftConfig;
    if (cfg == null) return;
    final ids = shelfBooks.map((b) => b.id).toList()..shuffle(math.Random());
    _pushDraft(cfg.copyWith(
      manualPlacements: [
        for (var i = 0; i < ids.length; i++)
          BookPlacementSpec(
            bookId: ids[i],
            compartmentIndex: i ~/ ShelfSlots.perTier,
            orderIndex: i,
            orientation: cfg.manualPlacements
                    .where((p) => p.bookId == ids[i])
                    .firstOrNull
                    ?.orientation ??
                BookDisplayOrientation.upright,
          ),
      ],
    ));
  }

  void _sortDraftByHeight(List<Book> shelfBooks) {
    final cfg = _draftConfig;
    if (cfg == null) return;
    final sorted = List<Book>.from(shelfBooks)
      ..sort((a, b) => b.pages.compareTo(a.pages));
    _pushDraft(cfg.copyWith(
      manualPlacements: [
        for (var i = 0; i < sorted.length; i++)
          BookPlacementSpec(
            bookId: sorted[i].id,
            compartmentIndex: i ~/ ShelfSlots.perTier,
            orderIndex: i,
            orientation: cfg.manualPlacements
                    .where((p) => p.bookId == sorted[i].id)
                    .firstOrNull
                    ?.orientation ??
                BookDisplayOrientation.upright,
          ),
      ],
    ));
  }

  void _sortDraftByColor(List<Book> shelfBooks) {
    final cfg = _draftConfig;
    if (cfg == null) return;
    final sorted = List<Book>.from(shelfBooks)
      ..sort(CoverPaletteService.compareForRainbow);
    _pushDraft(cfg.copyWith(
      manualPlacements: [
        for (var i = 0; i < sorted.length; i++)
          BookPlacementSpec(
            bookId: sorted[i].id,
            compartmentIndex: i ~/ ShelfSlots.perTier,
            orderIndex: i,
            orientation: cfg.manualPlacements
                    .where((p) => p.bookId == sorted[i].id)
                    .firstOrNull
                    ?.orientation ??
                BookDisplayOrientation.upright,
          ),
      ],
    ));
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
          compartmentIndex: i ~/ ShelfSlots.perTier,
          orderIndex: i,
          orientation: list[i].orientation,
        ),
    ];
    _pushDraft(cfg.copyWith(manualPlacements: reindexed));
  }

  Future<void> _moveBookDirectly(
    BookshelfModel shelf,
    ShelfArrangementConfig config,
    List<Book> orderedBooks,
    int from,
    int to,
  ) async {
    if (_savingArrangement || from < 0 || from >= orderedBooks.length ||
        orderedBooks.isEmpty) return;
    final target = to.clamp(0, orderedBooks.length - 1).toInt();
    if (target == from) return;
    final reordered = List<Book>.from(orderedBooks);
    reordered.insert(target, reordered.removeAt(from));
    final orientations = {
      for (final placement in config.manualPlacements)
        placement.bookId: placement.orientation,
    };
    await _saveConfig(shelf, config.copyWith(
      arrangementMode: BookArrangementMode.manual,
      manualPlacements: [
        for (var i = 0; i < reordered.length; i++)
          BookPlacementSpec(
            bookId: reordered[i].id,
            compartmentIndex: i ~/ ShelfSlots.perTier,
            orderIndex: i,
            orientation: orientations[reordered[i].id] ??
                BookDisplayOrientation.upright,
          ),
      ],
    ));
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
    if (!cfg.manualPlacements.any((p) => p.bookId == bookId)) return;
    _pushDraft(cfg.copyWith(manualPlacements: list));
  }

  void _setBookCompartmentInDraft(String bookId, int compartmentIndex) {
    final cfg = _draftConfig;
    if (cfg == null) return;
    final index = cfg.manualPlacements.indexWhere((p) => p.bookId == bookId);
    if (index < 0) return;
    final target = compartmentIndex * ShelfSlots.perTier;
    if (compartmentIndex < 0 || target >= cfg.manualPlacements.length) return;
    _moveBookInDraft(bookId, target - index);
  }

  Future<void> _saveConfig(
    BookshelfModel shelf,
    ShelfArrangementConfig nextCfg,
  ) async {
    setState(() => _savingArrangement = true);
    try {
      await ref.read(bookshelfListNotifierProvider.notifier).updateShelf(
            shelfId: shelf.id,
            layoutStyle:
                nextCfg.arrangementMode == BookArrangementMode.frontCoverFacing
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

  Future<void> _openR02BookPicker(List<Book> books) async {
    if (books.isEmpty) return;
    if (books.length == 1) {
      await showSpineArtworkDialog(context, ref, books.first);
      return;
    }
    final picked = await showModalBottomSheet<Book>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(ctx).size.height * 0.65,
        ),
        decoration: const BoxDecoration(
          color: Color(0xFFFAF8FF),
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(18, 14, 18, 8),
                child: Text(
                  'Choose Book for R02 Spine',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                ),
              ),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: books.length,
                  itemBuilder: (_, idx) {
                    final b = books[idx];
                    return ListTile(
                      leading: const Icon(Icons.menu_book_rounded),
                      title: Text(b.title,
                          maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text(b.author,
                          maxLines: 1, overflow: TextOverflow.ellipsis),
                      onTap: () => Navigator.of(ctx).pop(b),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (picked != null && mounted) {
      await showSpineArtworkDialog(context, ref, picked);
    }
  }

  Future<void> _openMoveBookToShelfSheet(
      BookshelfModel currentShelf, Book book) async {
    final shelves = ref.read(bookshelfListProvider);
    final targets = shelves.where((s) => s.id != currentShelf.id).toList();
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: const BoxDecoration(
          color: Color(0xFFFAF8FF),
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 8),
                child: Text(
                  'Move "${book.title}" to Shelf',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 17, fontWeight: FontWeight.w800),
                ),
              ),
              if (targets.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(20),
                  child: Text(
                      'No other bookshelves yet. Create another shelf first.'),
                )
              else
                for (final s in targets)
                  ListTile(
                    leading: Icon(s.resolveIcon()),
                    title: Text(s.name),
                    subtitle: Text('${s.bookCount} books'),
                    onTap: () async {
                      Navigator.of(ctx).pop();
                      await ref
                          .read(bookshelfListNotifierProvider.notifier)
                          .moveBookBetweenShelves(
                            fromShelfId: currentShelf.id,
                            toShelfId: s.id,
                            bookId: book.id,
                          );
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content:
                                Text('Moved "${book.title}" to "${s.name}".'),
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
    if (config.sortBy == ShelfSortCriterion.coverColor) {
      for (final book in filteredBooks) {
        ref.watch(coverPaletteProvider(book));
      }
    }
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
    final shelfFigurines =
        ref.watch(shelfFigurinesProvider)[shelf.id] ?? const <FigurineSpec>[];

    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          RepaintBoundary(
              key: _sceneBoundary,
              child: _ShelfDetailBody(
                palette: palette,
                shelf: shelf,
                config: config,
                layoutStyle: layoutStyle,
                books: orderedBooks,
                figures: shelfFigurines,
                arranging: _arrangeMode,
                onMove: _searchQuery.isEmpty && !_savingArrangement &&
                        (_arrangeMode || layoutStyle == BookshelfLayoutStyle.shelf)
                    ? (from, to) {
                        if (from < 0 || from >= orderedBooks.length) return;
                        if (_arrangeMode) {
                          _moveBookInDraft(orderedBooks[from].id, to - from);
                        } else {
                          _moveBookDirectly(shelf, config, orderedBooks, from, to);
                        }
                      }
                    : null,
                theme: theme,
                onInspectBook: (b) {
                  if (_arrangeMode) {
                    setState(() => _inspectedBookId = b.id);
                  } else {
                    Book3dViewerModal.show(
                      context,
                      book: b,
                      backCoverBytes:
                          ref.read(backCoverArtworkProvider(b.id)).valueOrNull,
                      onEditSpine: () async {
                        await showSpineArtworkDialog(context, ref, b);
                      },
                      onMoveToShelf: () async {
                        Navigator.of(context).pop();
                        await _openMoveBookToShelfSheet(shelf, b);
                      },
                      onRemoveFromShelf: () {
                        ref
                            .read(bookshelfListNotifierProvider.notifier)
                            .removeBookFromShelf(shelf.id, b.id);
                      },
                    );
                  }
                },
                onRemoveBook: (b) async {
                  await ref
                      .read(bookshelfListNotifierProvider.notifier)
                      .removeBookFromShelf(shelf.id, b.id);
                },
              )),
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
                          onSelected: (val) async {
                            if (val == 'refreshFigures') {
                              final ok = await ref
                                  .read(shelfFigurinesProvider.notifier)
                                  .loadAll();
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                                    content: Text(ok
                                        ? 'Figurines refreshed. Local drafts are preserved.'
                                        : 'Could not refresh. Check your connection and sign-in.')));
                              }
                            } else if (val == 'snapshot') {
                              await _exportVisibleShelf();
                            } else if (val == 'decor') {
                              await ShelfDecorTraySheet.show(
                                context,
                                shelfId: 'custom:${shelf.id}',
                                shelfTitle: shelf.name,
                                bookCount: orderedBooks.length,
                              );
                            } else if (val == 'figurine') {
                              await FigurineStudioModal.show(
                                context,
                                shelfId: shelf.id,
                                tierCount: math.max(
                                    1,
                                    (shelfBooks.length / ShelfSlots.perTier)
                                        .ceil()),
                              );
                            } else if (val == 'shuffle') {
                              if (!_arrangeMode)
                                _enterArrangeMode(shelf, orderedBooks);
                              _shuffleDraft(orderedBooks);
                            } else if (val == 'height') {
                              if (!_arrangeMode)
                                _enterArrangeMode(shelf, orderedBooks);
                              _sortDraftByHeight(orderedBooks);
                            } else if (val == 'color') {
                              if (!_arrangeMode)
                                _enterArrangeMode(shelf, orderedBooks);
                              final draft = _draftConfig;
                              for (var i = 0; i < orderedBooks.length; i += 6) {
                                await Future.wait(orderedBooks
                                    .skip(i)
                                    .take(6)
                                    .map((book) => ref.read(
                                        coverPaletteProvider(book).future)));
                                if (!mounted || !identical(draft, _draftConfig))
                                  return;
                              }
                              _sortDraftByColor(orderedBooks);
                            } else if (val == 'undo') {
                              _undoDraft();
                            } else if (val == 'redo') {
                              _redoDraft();
                            } else if (val == 'spine' &&
                                orderedBooks.isNotEmpty) {
                              await _openR02BookPicker(orderedBooks);
                            } else if (val == 'edit') {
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
                                value: 'refreshFigures',
                                child: Text('Refresh figurines')),
                            PopupMenuItem(
                                value: 'snapshot',
                                child: Text('Export visible shelf as PNG')),
                            PopupMenuItem(
                              value: 'decor',
                              child: Text('Decorate Shelf (30)'),
                            ),
                            PopupMenuItem(
                              value: 'figurine',
                              child: Text('Add 3D Figurine'),
                            ),
                            PopupMenuItem(
                              value: 'spine',
                              child: Text('R02 Spine Artwork'),
                            ),
                            PopupMenuItem(
                              value: 'shuffle',
                              child: Text('Shuffle Books'),
                            ),
                            PopupMenuItem(
                              value: 'height',
                              child: Text('Sort By Height'),
                            ),
                            PopupMenuItem(
                              value: 'color',
                              child: Text('Sort By Color'),
                            ),
                            PopupMenuItem(
                              value: 'undo',
                              child: Text('Undo Arrange'),
                            ),
                            PopupMenuItem(
                              value: 'redo',
                              child: Text('Redo Arrange'),
                            ),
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
                      onChanged: (v) => setState(() => _searchQuery = v.trim()),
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
    for (final book in books) {
      for (final file in book.files) {
        final owner = file.ownerBookId;
        if (owner != null) byId.putIfAbsent(owner, () => book);
      }
    }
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
                        (placement.compartmentIndex + 1) %
                            math.max(
                                1, (books.length / ShelfSlots.perTier).ceil()),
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
  final List<FigurineSpec> figures;
  final void Function(int, int)? onMove;
  final bool arranging;
  const _ShelfDetailBody({
    required this.arranging,
    required this.figures,
    required this.onMove,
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
    final tiers = math.max(1, (books.length / ShelfSlots.perTier).ceil());
    return Container(
      decoration: BoxDecoration(gradient: palette.backgroundGradient),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 134, 16, 120),
        children: [
          if (layoutStyle == BookshelfLayoutStyle.shelf || onMove != null)
            for (var tier = 0; tier < tiers; tier++)
              BookshelfSection(
                shelfId: 'custom:${shelf.id}',
                title: shelf.name,
                tierStart: tier * ShelfSlots.perTier,
                totalBooks: books.length,
                padding: const EdgeInsets.only(bottom: 10),
                books: books
                    .skip(tier * ShelfSlots.perTier)
                    .take(ShelfSlots.perTier)
                    .toList(),
                poses: {
                  for (final placement in config.manualPlacements)
                    placement.bookId: placement.orientation
                },
                figurines: figures
                    .where((fig) =>
                        fig.targetTierIndex.clamp(0, tiers - 1) == tier)
                    .toList(),
                onFigurineTap: (fig) => FigurineStudioModal.show(context,
                    shelfId: shelf.id, tierCount: tiers, initial: fig),
                onBookTap: onInspectBook,
                onReorderBook: onMove,
                allowBookDrag: arranging,
              )
          else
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
