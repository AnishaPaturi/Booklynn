import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';

import '../../../core/design/booklynn_tokens.dart';
import '../../../core/reading3d/reading3d.dart';
import '../../../core/rendering3d/rendering3d.dart';
import '../../../core/widgets/clay_components.dart';
import '../../../shared/models/book.dart';
import '../../../shared/services/providers.dart';
import '../../home/presentation/widgets/reader_sidebar.dart';
import '../application/journal_provider.dart';
import 'new_journal_entry_screen.dart';

export '../application/journal_provider.dart' show JournalEntry, JournalNotifier, journalProvider;

/// Screen 28 — Journal (`/journal`):
/// Genuine full 3D personal writing desk displaying procedural virtual notebooks
/// mapped strictly to the user's real entries and book associations, paired
/// with accessible native entry browsing, search, edit, and deletion controls.
class JournalScreen extends ConsumerStatefulWidget {
  final bool openNew;

  const JournalScreen({super.key, this.openNew = false});

  @override
  ConsumerState<JournalScreen> createState() => _JournalScreenState();
}

class _JournalScreenState extends ConsumerState<JournalScreen> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  final TextEditingController _searchController = TextEditingController();
  late final JournalDeskSceneController _sceneController;

  String _searchQuery = '';
  int _focusedNotebookIndex = 0;
  bool _notebookOpened = false;

  @override
  void initState() {
    super.initState();
    _sceneController = JournalDeskSceneController(
      notebooks: const [],
      environment: ref.read(readingEnvironmentProvider),
      onNotebookPicked: (idx) {
        if (!mounted) return;
        setState(() {
          _focusedNotebookIndex = idx;
          _notebookOpened = true;
        });
        _sceneController.setOpened(true);
      },
    );
    if (widget.openNew) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _openNewEntry();
      });
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _openNewEntry({
    String? bookId,
    String? bookTitle,
    JournalEntry? existing,
  }) async {
    _sceneController.setOpened(true);
    await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => NewJournalEntryScreen(
          existingEntry: existing,
          initialBookId: bookId,
          initialBookTitle: bookTitle,
        ),
      ),
    );
  }

  Future<void> _confirmDeleteEntry(JournalEntry entry) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Journal Entry?'),
        content: Text(
          'Delete "${entry.title}"? Associated books, highlights, and favorite quotes will remain intact.',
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
    if (confirmed == true && mounted) {
      await ref.read(journalProvider.notifier).deleteEntry(entry.id);
    }
  }

  List<JournalNotebookSpec> _buildNotebooks(
    List<JournalEntry> entries,
    List<Book> books,
    JournalNotebookMaterial material,
  ) {
    final grouped = <String, List<JournalEntry>>{};
    for (final e in entries) {
      final key = e.bookTitle.trim().isEmpty ? 'Reading Journal' : e.bookTitle.trim();
      grouped.putIfAbsent(key, () => []).add(e);
    }
    if (grouped.isEmpty) return const [];

    return grouped.entries.map((group) {
      final matchedBook =
          books.where((b) => b.title == group.key).firstOrNull;
      final firstMat = group.value
          .map((e) => e.notebookMaterial)
          .whereType<String>()
          .firstOrNull;
      final nbMat = firstMat != null
          ? JournalNotebookMaterial.fromKey(firstMat)
          : material;

      final coverHex = matchedBook != null && matchedBook.coverColors.isNotEmpty
          ? '#${(matchedBook.coverColors.first.toARGB32() & 0x00FFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}'
          : nbMat.coverHex;

      return JournalNotebookSpec(
        key: group.key,
        title: group.key,
        subtitle: '${group.value.length} entr${group.value.length == 1 ? 'y' : 'ies'}',
        coverColorHex: coverHex,
        foilColorHex: nbMat.foilHex,
        entryCount: group.value.length,
      );
    }).toList();
  }

  void _openMaterialSheet(
    BooklynnPalette palette,
    ReadingEnvironmentState env,
  ) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: palette.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Notebook Cover Material',
                style: BooklynnTypography.display(context, size: 18),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: JournalNotebookMaterial.values.map((m) {
                  return ChoiceChip(
                    avatar: CircleAvatar(
                      backgroundColor: m.coverColor,
                      radius: 8,
                    ),
                    label: Text(m.label),
                    selected: env.journalMaterial == m,
                    onSelected: (_) {
                      ref
                          .read(readingEnvironmentProvider.notifier)
                          .setJournalMaterial(m);
                      Navigator.of(ctx).pop();
                    },
                  );
                }).toList(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = BooklynnPalette.of(context);
    final entries = ref.watch(journalProvider);
    final books = ref.watch(booksProvider).valueOrNull ?? const <Book>[];
    final env = ref.watch(readingEnvironmentProvider);

    final notebooks = _buildNotebooks(entries, books, env.journalMaterial);
    final safeFocus = notebooks.isEmpty
        ? 0
        : _focusedNotebookIndex.clamp(0, notebooks.length - 1);

    _sceneController.updateNotebooks(
      notebooks,
      nextFocus: safeFocus,
      isOpened: _notebookOpened,
      nextEnv: env,
    );

    final activeNotebookKey =
        notebooks.isEmpty ? null : notebooks[safeFocus].key;

    final filtered = entries.where((e) {
      if (_searchQuery.isEmpty) return true;
      final q = _searchQuery.toLowerCase();
      return e.title.toLowerCase().contains(q) ||
          e.bookTitle.toLowerCase().contains(q) ||
          e.content.toLowerCase().contains(q) ||
          e.tags.any((t) => t.toLowerCase().contains(q));
    }).toList();

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 850;

        return Scaffold(
          key: _scaffoldKey,
          backgroundColor: palette.canvasTop,
          drawer: isWide
              ? null
              : Drawer(
                  width: 220,
                  backgroundColor: Colors.transparent,
                  elevation: 0,
                  child: ReaderSidebar(
                    width: 220,
                    activeRoute: '/journal',
                    onItemTapped: () => Navigator.of(context).pop(),
                  ),
                ),
          floatingActionButton: PointerInterceptor(
            child: FloatingActionButton.extended(
              onPressed: () => _openNewEntry(),
              icon: const Icon(Icons.edit_note_rounded),
              label: const Text('New Entry'),
            ),
          ),
          body: Stack(
            fit: StackFit.expand,
            children: [
              // Layer 1: Genuine Full 3D Notebook Desk
              SanctuaryViewport(
                controller: _sceneController,
                enablePicking: true,
                preferredQuality: RenderQualityTier.balanced,
                fallbackBuilder: (context, status) => Container(
                  decoration: BoxDecoration(gradient: palette.backgroundGradient),
                ),
              ),
              SafeArea(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (isWide) const ReaderSidebar(activeRoute: '/journal'),
                    Expanded(
                      child: Column(
                        children: [
                          PointerInterceptor(
                            child: Padding(
                              padding:
                                  const EdgeInsets.fromLTRB(16, 10, 16, 6),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 8,
                                ),
                                decoration: BoxDecoration(
                                  color: palette.surface.withValues(alpha: 0.92),
                                  borderRadius: BorderRadius.circular(18),
                                  border: Border.all(color: palette.border),
                                ),
                                child: Row(
                                  children: [
                                    if (!isWide)
                                      IconButton(
                                        icon: const Icon(Icons.menu_rounded),
                                        tooltip: 'Menu',
                                        onPressed: () => _scaffoldKey
                                            .currentState
                                            ?.openDrawer(),
                                      ),
                                    Expanded(
                                      child: Text(
                                        'Reading Journal',
                                        textAlign: isWide
                                            ? TextAlign.start
                                            : TextAlign.center,
                                        style: BooklynnTypography.display(
                                          context,
                                          size: 21,
                                        ),
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: 'Notebook Material',
                                      icon: const Icon(Icons.palette_outlined),
                                      onPressed: () =>
                                          _openMaterialSheet(palette, env),
                                    ),
                                    IconButton(
                                      tooltip: 'New Entry',
                                      icon: const Icon(Icons.add_rounded),
                                      onPressed: () => _openNewEntry(),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          PointerInterceptor(
                            child: Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 16),
                              child: Container(
                                height: 44,
                                decoration: BoxDecoration(
                                  color: palette.surface.withValues(alpha: 0.92),
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(color: palette.border),
                                ),
                                child: TextField(
                                  controller: _searchController,
                                  onChanged: (v) =>
                                      setState(() => _searchQuery = v.trim()),
                                  decoration: InputDecoration(
                                    hintText:
                                        'Search your thoughts, book titles...',
                                    prefixIcon:
                                        const Icon(Icons.search_rounded),
                                    suffixIcon: _searchQuery.isNotEmpty
                                        ? IconButton(
                                            icon: const Icon(
                                                Icons.close_rounded,
                                                size: 18),
                                            onPressed: () {
                                              _searchController.clear();
                                              setState(
                                                  () => _searchQuery = '');
                                            },
                                          )
                                        : null,
                                    border: InputBorder.none,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          if (notebooks.isNotEmpty)
                            PointerInterceptor(
                              child: SizedBox(
                                height: 48,
                                child: ListView.separated(
                                  scrollDirection: Axis.horizontal,
                                  padding: const EdgeInsets.fromLTRB(
                                      16, 8, 16, 0),
                                  itemCount: notebooks.length,
                                  separatorBuilder: (_, __) =>
                                      const SizedBox(width: 8),
                                  itemBuilder: (_, idx) {
                                    final nb = notebooks[idx];
                                    return ChoiceChip(
                                      label: Text(
                                        '${nb.title} (${nb.entryCount})',
                                      ),
                                      selected: idx == safeFocus,
                                      onSelected: (_) {
                                        setState(() {
                                          _focusedNotebookIndex = idx;
                                          _notebookOpened = true;
                                        });
                                        _sceneController.setFocusIndex(idx);
                                        _sceneController.setOpened(true);
                                      },
                                    );
                                  },
                                ),
                              ),
                            ),
                          const Spacer(),
                          PointerInterceptor(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxHeight: 340),
                              child: filtered.isEmpty
                                  ? Padding(
                                      padding: const EdgeInsets.fromLTRB(
                                          16, 0, 16, 20),
                                      child: ClayCard(
                                        padding: const EdgeInsets.all(20),
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              Icons.auto_stories_outlined,
                                              size: 40,
                                              color: palette.accent,
                                            ),
                                            const SizedBox(height: 8),
                                            Text(
                                              entries.isEmpty
                                                  ? 'No journal entries yet'
                                                  : 'No matching journal entries',
                                              style: BooklynnTypography.display(
                                                context,
                                                size: 17,
                                              ),
                                            ),
                                            const SizedBox(height: 4),
                                            Text(
                                              'Capture thoughts, quotes, and book reflections inside your personal 3D notebook desk.',
                                              textAlign: TextAlign.center,
                                              style: BooklynnTypography.body(
                                                context,
                                                size: 12.5,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    )
                                  : ListView.separated(
                                      shrinkWrap: true,
                                      padding: const EdgeInsets.fromLTRB(
                                          16, 8, 16, 88),
                                      itemCount: filtered.length,
                                      separatorBuilder: (_, __) =>
                                          const SizedBox(height: 10),
                                      itemBuilder: (context, idx) {
                                        final entry = filtered[idx];
                                        final isHighlightedNotebook =
                                            activeNotebookKey == null ||
                                                entry.bookTitle.trim() ==
                                                    activeNotebookKey;
                                        return _JournalEntryCard(
                                          palette: palette,
                                          entry: entry,
                                          emphasized: isHighlightedNotebook,
                                          onTap: () =>
                                              _openNewEntry(existing: entry),
                                          onEdit: () =>
                                              _openNewEntry(existing: entry),
                                          onDelete: () =>
                                              _confirmDeleteEntry(entry),
                                          onOpenBook: entry.bookId != null
                                              ? () => context.push(
                                                    '/book/${Uri.encodeComponent(entry.bookId!)}',
                                                  )
                                              : null,
                                        );
                                      },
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
          bottomNavigationBar: isWide
              ? null
              : const SafeArea(
                  top: false,
                  child: ClayBottomNav(activeRoute: '/journal'),
                ),
        );
      },
    );
  }
}

class _JournalEntryCard extends StatelessWidget {
  const _JournalEntryCard({
    required this.palette,
    required this.entry,
    required this.emphasized,
    required this.onTap,
    required this.onEdit,
    required this.onDelete,
    this.onOpenBook,
  });

  final BooklynnPalette palette;
  final JournalEntry entry;
  final bool emphasized;
  final VoidCallback onTap;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback? onOpenBook;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: palette.surfaceElevated.withValues(alpha: emphasized ? 0.96 : 0.88),
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: palette.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: palette.accentSoft,
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Text(
                      entry.mood,
                      style: BooklynnTypography.label(
                        context,
                        size: 11,
                        color: palette.accentDeep,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      entry.bookTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: BooklynnTypography.label(context, size: 12),
                    ),
                  ),
                  Text(
                    DateFormat.yMMMd().format(entry.date),
                    style: BooklynnTypography.body(context, size: 11),
                  ),
                  PopupMenuButton<String>(
                    onSelected: (action) {
                      if (action == 'edit') onEdit();
                      if (action == 'book' && onOpenBook != null) onOpenBook!();
                      if (action == 'delete') onDelete();
                    },
                    itemBuilder: (_) => [
                      const PopupMenuItem(
                        value: 'edit',
                        child: Text('Edit Entry'),
                      ),
                      if (onOpenBook != null)
                        const PopupMenuItem(
                          value: 'book',
                          child: Text('Open Associated Book'),
                        ),
                      const PopupMenuItem(
                        value: 'delete',
                        child: Text('Delete Entry'),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                entry.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: BooklynnTypography.display(context, size: 16),
              ),
              const SizedBox(height: 4),
              Text(
                entry.content,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: BooklynnTypography.body(context, size: 13),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
