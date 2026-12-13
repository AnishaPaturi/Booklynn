import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';

import '../../../../core/bookshelf3d/bookshelf3d.dart';
import '../../../../core/design/booklynn_tokens.dart';
import '../../../../core/rendering3d/rendering3d.dart';
import '../../../../shared/models/book.dart';
import '../../../audiobook/presentation/providers/audiobook_library_provider.dart';
import '../../../home/presentation/widgets/reader_sidebar.dart';
import '../../data/models/bookshelf_model.dart';
import '../providers/bookshelf_provider.dart';
import 'edit_bookshelf_screen.dart';

/// Screen 16 — All Bookshelves (`/bookshelves`):
/// Full 3D Personal Library Gallery displaying each collection as an individual
/// architectural bookshelf populated with its actual books.
class BookshelvesGallery3DView extends ConsumerStatefulWidget {
  const BookshelvesGallery3DView({
    super.key,
    required this.activeRoute,
    this.showSidebar = true,
  });

  final String activeRoute;
  final bool showSidebar;

  @override
  ConsumerState<BookshelvesGallery3DView> createState() =>
      _BookshelvesGallery3DViewState();
}

class _BookshelvesGallery3DViewState
    extends ConsumerState<BookshelvesGallery3DView> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  final TextEditingController _searchController = TextEditingController();
  late final BookshelfGallerySceneController _sceneController;
  String _searchQuery = '';
  int _focusedIndex = 0;

  @override
  void initState() {
    super.initState();
    _sceneController = BookshelfGallerySceneController(
      shelvesPayload: const [],
      onShelfPicked: (shelfId) {
        if (mounted) {
          context.push('/bookshelf/${Uri.encodeComponent(shelfId)}');
        }
      },
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> _buildShelvesPayload(
    List<BookshelfModel> shelves,
    List<Book> allBooks,
  ) {
    final byId = {for (final b in allBooks) b.id: b};
    return shelves.map((shelf) {
      final cfg = ShelfArrangementConfig.fromBookshelfModel(shelf);
      final books = <VirtualBookSpec>[];
      for (final id in shelf.bookIds.take(12)) {
        final b = byId[id];
        if (b != null) books.add(VirtualBookSpec.fromBook(b));
      }
      return {
        'id': shelf.id,
        'name': shelf.name,
        'material': {
          'baseColor': cfg.material.baseColorHex,
          'trimColor': cfg.material.trimColorHex,
          'roughness': cfg.material.roughness,
          'woodGrain': cfg.material.woodGrain,
        },
        'structure': {
          'hasSidePanels': cfg.structure.hasSidePanels,
          'hasBackPanel': cfg.structure.hasBackPanel,
        },
        'books': books.map((b) => b.toSceneJson()).toList(),
      };
    }).toList();
  }

  Future<void> _confirmDeleteShelf(BookshelfModel shelf) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Bookshelf?'),
        content: Text(
          'Delete "${shelf.name}"? Your books will remain safely in your library.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await ref
          .read(bookshelfListNotifierProvider.notifier)
          .deleteShelf(shelf.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Deleted "${shelf.name}". Books remain in Library.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not delete shelf: $e'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = BooklynnPalette.of(context);
    final shelves = ref.watch(bookshelfListProvider);
    final allBooks = ref.watch(catalogBooksProvider).valueOrNull ?? const [];
    final isWide = MediaQuery.sizeOf(context).width >= 850;

    final filtered = shelves.where((s) {
      if (_searchQuery.isEmpty) return true;
      return s.name.toLowerCase().contains(_searchQuery.toLowerCase());
    }).toList();

    final safeIndex = filtered.isEmpty
        ? 0
        : _focusedIndex.clamp(0, filtered.length - 1);
    final payload = _buildShelvesPayload(filtered, allBooks);
    _sceneController.updateShelves(payload, focusIndex: safeIndex);

    return Scaffold(
      key: _scaffoldKey,
      drawer: (!isWide && widget.showSidebar)
          ? Drawer(
              width: 220,
              backgroundColor: Colors.transparent,
              elevation: 0,
              child: ReaderSidebar(
                width: 220,
                activeRoute: widget.activeRoute,
                onItemTapped: () => Navigator.of(context).pop(),
              ),
            )
          : null,
      body: Row(
        children: [
          if (isWide && widget.showSidebar)
            ReaderSidebar(activeRoute: widget.activeRoute),
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                SanctuaryViewport(
                  controller: _sceneController,
                  enablePicking: true,
                  preferredQuality: RenderQualityTier.balanced,
                  fallbackBuilder: (context, status) => _GalleryFallbackView(
                    palette: palette,
                    shelves: filtered,
                    allBooks: allBooks,
                    onOpenShelf: (id) =>
                        context.push('/bookshelf/${Uri.encodeComponent(id)}'),
                    onCreateShelf: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const EditBookshelfScreen(),
                      ),
                    ),
                  ),
                ),
                SafeArea(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      PointerInterceptor(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                          child: Row(
                            children: [
                              if (!isWide)
                                IconButton.filledTonal(
                                  tooltip: 'Open navigation menu',
                                  onPressed: () =>
                                      _scaffoldKey.currentState?.openDrawer(),
                                  icon: const Icon(Icons.menu_rounded),
                                ),
                              if (!isWide) const SizedBox(width: 8),
                              Expanded(
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    color:
                                        palette.surface.withValues(alpha: 0.90),
                                    borderRadius: BorderRadius.circular(18),
                                    border: Border.all(color: palette.border),
                                  ),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(
                                              'All Bookshelves',
                                              style:
                                                  BooklynnTypography.display(
                                                context,
                                                size: 19,
                                              ),
                                            ),
                                            Text(
                                              '${shelves.length} collection(s) · ${allBooks.length} library books',
                                              style: BooklynnTypography.body(
                                                context,
                                                size: 12,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      FilledButton.icon(
                                        onPressed: () =>
                                            Navigator.of(context).push(
                                          MaterialPageRoute(
                                            builder: (_) =>
                                                const EditBookshelfScreen(),
                                          ),
                                        ),
                                        icon: const Icon(Icons.add_rounded,
                                            size: 18),
                                        label: const Text('New Shelf'),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      PointerInterceptor(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: Container(
                            height: 42,
                            decoration: BoxDecoration(
                              color: palette.surface.withValues(alpha: 0.88),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: palette.border),
                            ),
                            child: TextField(
                              controller: _searchController,
                              onChanged: (v) =>
                                  setState(() => _searchQuery = v.trim()),
                              decoration: InputDecoration(
                                hintText: 'Filter 3D bookshelves...',
                                prefixIcon: const Icon(Icons.search_rounded),
                                suffixIcon: _searchQuery.isNotEmpty
                                    ? IconButton(
                                        icon: const Icon(Icons.close_rounded,
                                            size: 18),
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
                      ),
                      const Spacer(),
                      PointerInterceptor(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                          child: filtered.isEmpty
                              ? _EmptyGalleryCard(
                                  palette: palette,
                                  hasSearch: _searchQuery.isNotEmpty,
                                  onCreate: () => Navigator.of(context).push(
                                    MaterialPageRoute(
                                      builder: (_) =>
                                          const EditBookshelfScreen(),
                                    ),
                                  ),
                                )
                              : _GalleryDeckBar(
                                  palette: palette,
                                  shelves: filtered,
                                  focusedIndex: safeIndex,
                                  onFocusChanged: (idx) {
                                    setState(() => _focusedIndex = idx);
                                    _sceneController.setFocusIndex(idx);
                                  },
                                  onOpenShelf: (shelf) => context.push(
                                    '/bookshelf/${Uri.encodeComponent(shelf.id)}',
                                  ),
                                  onEditShelf: (shelf) =>
                                      Navigator.of(context).push(
                                    MaterialPageRoute(
                                      builder: (_) => EditBookshelfScreen(
                                        existingShelf: shelf,
                                      ),
                                    ),
                                  ),
                                  onDeleteShelf: _confirmDeleteShelf,
                                ),
                        ),
                      ),
                    ],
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

class _GalleryDeckBar extends StatelessWidget {
  const _GalleryDeckBar({
    required this.palette,
    required this.shelves,
    required this.focusedIndex,
    required this.onFocusChanged,
    required this.onOpenShelf,
    required this.onEditShelf,
    required this.onDeleteShelf,
  });

  final BooklynnPalette palette;
  final List<BookshelfModel> shelves;
  final int focusedIndex;
  final ValueChanged<int> onFocusChanged;
  final ValueChanged<BookshelfModel> onOpenShelf;
  final ValueChanged<BookshelfModel> onEditShelf;
  final ValueChanged<BookshelfModel> onDeleteShelf;

  @override
  Widget build(BuildContext context) {
    final activeShelf = shelves[focusedIndex];
    final config = ShelfArrangementConfig.fromBookshelfModel(activeShelf);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: palette.surface.withValues(alpha: 0.93),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: palette.border),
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
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 40,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: shelves.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (context, idx) {
                final item = shelves[idx];
                final selected = idx == focusedIndex;
                return ChoiceChip(
                  avatar: Icon(item.resolveIcon(), size: 16),
                  label: Text('${item.name} (${item.bookCount})'),
                  selected: selected,
                  onSelected: (_) => onFocusChanged(idx),
                );
              },
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              CircleAvatar(
                backgroundColor: config.material.baseColor,
                child: Icon(
                  activeShelf.resolveIcon(),
                  color: Colors.white,
                  size: 18,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      activeShelf.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: BooklynnTypography.display(context, size: 17),
                    ),
                    Text(
                      '${activeShelf.bookCount} books · ${config.material.label} · ${config.structure.label}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: BooklynnTypography.body(context, size: 12),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Edit Bookshelf',
                onPressed: () => onEditShelf(activeShelf),
                icon: const Icon(Icons.edit_outlined),
              ),
              IconButton(
                tooltip: 'Delete Bookshelf',
                onPressed: () => onDeleteShelf(activeShelf),
                icon: Icon(Icons.delete_outline_rounded, color: palette.error),
              ),
              const SizedBox(width: 4),
              FilledButton(
                onPressed: () => onOpenShelf(activeShelf),
                child: const Text('Open 3D Shelf'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _EmptyGalleryCard extends StatelessWidget {
  const _EmptyGalleryCard({
    required this.palette,
    required this.hasSearch,
    required this.onCreate,
  });

  final BooklynnPalette palette;
  final bool hasSearch;
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: palette.surface.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.shelves, size: 40, color: palette.accent),
          const SizedBox(height: 8),
          Text(
            hasSearch
                ? 'No bookshelves match your search'
                : 'Your Personal Library Gallery Awaits',
            textAlign: TextAlign.center,
            style: BooklynnTypography.display(context, size: 18),
          ),
          const SizedBox(height: 4),
          Text(
            'Create custom 3D wooden or studio bookshelves to organize your reading sanctuary.',
            textAlign: TextAlign.center,
            style: BooklynnTypography.body(context, size: 13),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: onCreate,
            icon: const Icon(Icons.add_rounded),
            label: const Text('Create Bookshelf'),
          ),
        ],
      ),
    );
  }
}

class _GalleryFallbackView extends StatelessWidget {
  const _GalleryFallbackView({
    required this.palette,
    required this.shelves,
    required this.allBooks,
    required this.onOpenShelf,
    required this.onCreateShelf,
  });

  final BooklynnPalette palette;
  final List<BookshelfModel> shelves;
  final List<Book> allBooks;
  final ValueChanged<String> onOpenShelf;
  final VoidCallback onCreateShelf;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(gradient: palette.backgroundGradient),
      child: Center(
        child: shelves.isEmpty
            ? const SizedBox.shrink()
            : ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(18, 128, 18, 170),
                  itemCount: shelves.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (context, idx) {
                    final shelf = shelves[idx];
                    final cfg =
                        ShelfArrangementConfig.fromBookshelfModel(shelf);
                    return ListTile(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                        side: BorderSide(color: palette.border),
                      ),
                      tileColor: palette.surface.withValues(alpha: 0.90),
                      leading: CircleAvatar(
                        backgroundColor: cfg.material.baseColor,
                        child: Icon(shelf.resolveIcon(), color: Colors.white),
                      ),
                      title: Text(shelf.name),
                      subtitle: Text(
                        '${shelf.bookCount} books · ${cfg.material.label}',
                      ),
                      trailing: const Icon(Icons.arrow_forward_ios_rounded,
                          size: 16),
                      onTap: () => onOpenShelf(shelf.id),
                    );
                  },
                ),
              ),
      ),
    );
  }
}
