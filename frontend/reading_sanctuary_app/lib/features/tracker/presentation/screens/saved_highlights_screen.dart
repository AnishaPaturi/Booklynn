import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../core/design/booklynn_tokens.dart';
import '../../../../shared/models/book.dart';
import '../../../../shared/services/providers.dart';
import '../../../annotations/domain/annotation_type.dart';
import '../../../annotations/domain/book_annotation.dart';
import '../../../annotations/providers/annotation_providers.dart';
import '../../application/collection_annotations_provider.dart';
import '../../application/quotes_highlights_provider.dart';

enum _HighlightGrouping { all, byBook, byDate }

/// Screen 23 — Saved Highlights (`/highlights`):
/// Pure native Flutter UI (no 3D rendering loop) prioritizing reading comfort,
/// organization by book/date/color, search, note editing, and reader location
/// navigation.
class SavedHighlightsScreen extends ConsumerStatefulWidget {
  const SavedHighlightsScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  ConsumerState<SavedHighlightsScreen> createState() =>
      _SavedHighlightsScreenState();
}

class _SavedHighlightsScreenState extends ConsumerState<SavedHighlightsScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  _HighlightGrouping _grouping = _HighlightGrouping.all;
  String? _colorFilter;

  static const List<(String, Color, String)> _highlightColors = [
    ('#F5E7A8', Color(0xFFF5E7A8), 'Sunlit Cream'),
    ('#BEE3DB', Color(0xFFBEE3DB), 'Sage Mist'),
    ('#D8CCF8', Color(0xFFD8CCF8), 'Soft Lilac'),
    ('#FFD6C9', Color(0xFFFFD6C9), 'Warm Coral'),
  ];

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _showAddHighlightDialog(List<Book> books) async {
    final textCtrl = TextEditingController();
    final noteCtrl = TextEditingController();
    final sourceCtrl = TextEditingController();
    final locatorCtrl = TextEditingController();
    Book? selectedBook = books.firstOrNull;
    var selectedHex = '#F5E7A8';

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Save Highlight'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: textCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Highlighted passage',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                if (books.isNotEmpty)
                  DropdownButtonFormField<Book>(
                    initialValue: selectedBook,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Associated Book',
                      border: OutlineInputBorder(),
                    ),
                    items: books
                        .map((b) => DropdownMenuItem(
                              value: b,
                              child: Text(
                                b.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ))
                        .toList(),
                    onChanged: (v) => setDialogState(() => selectedBook = v),
                  )
                else
                  TextField(
                    controller: sourceCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Book title or author',
                      border: OutlineInputBorder(),
                    ),
                  ),
                const SizedBox(height: 12),
                TextField(
                  controller: noteCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Note (optional)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: locatorCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Chapter or page (optional)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  children: _highlightColors.map((c) {
                    return ChoiceChip(
                      avatar: CircleAvatar(backgroundColor: c.$2),
                      label: Text(c.$3),
                      selected: selectedHex == c.$1,
                      onSelected: (_) => setDialogState(() => selectedHex = c.$1),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                final text = textCtrl.text.trim();
                if (text.isEmpty) return;
                final docFile = selectedBook?.files
                    .where((f) => !f.format.isAudio && f.id.isNotEmpty)
                    .firstOrNull;
                final note = noteCtrl.text.trim();
                final pageNum = int.tryParse(locatorCtrl.text.trim());

                if (selectedBook != null && docFile != null) {
                  await ref.read(annotationRepositoryProvider).saveAnnotation(
                        BookAnnotation(
                          id: '',
                          bookId: docFile.ownerBookId ?? selectedBook!.id,
                          bookFileId: docFile.id,
                          type: AnnotationType.highlight,
                          selectedText: text,
                          noteText: note.isEmpty ? null : note,
                          color: selectedHex,
                          pageNumber:
                              (pageNum != null && pageNum > 0) ? pageNum : null,
                          locationData: locatorCtrl.text.trim().isNotEmpty
                              ? {'chapter': locatorCtrl.text.trim()}
                              : const {},
                          createdAt: DateTime.now(),
                          updatedAt: DateTime.now(),
                        ),
                      );
                  ref.invalidate(aggregatedHighlightsProvider);
                } else {
                  await ref.read(quotesHighlightsProvider.notifier).addItem(
                        text: text,
                        source: selectedBook?.title ??
                            (sourceCtrl.text.trim().isNotEmpty
                                ? sourceCtrl.text.trim()
                                : 'Personal Library'),
                        chapter: locatorCtrl.text.trim(),
                        isQuote: false,
                      );
                }

                if (ctx.mounted) Navigator.of(ctx).pop();
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _editHighlight(HighlightEntry entry) async {
    final ann = entry.annotation;
    if (ann == null) return;
    final noteCtrl = TextEditingController(text: entry.noteText ?? '');
    var colorHex = entry.colorHex ?? '#F5E7A8';

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Edit Highlight'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: noteCtrl,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Associated Note',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                children: _highlightColors.map((c) {
                  return ChoiceChip(
                    avatar: CircleAvatar(backgroundColor: c.$2),
                    label: Text(c.$3),
                    selected: colorHex.toUpperCase() == c.$1.toUpperCase(),
                    onSelected: (_) => setDialogState(() => colorHex = c.$1),
                  );
                }).toList(),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                await ref.read(annotationRepositoryProvider).updateAnnotation(
                      ann.id,
                      ann.bookFileId,
                      noteText: noteCtrl.text.trim(),
                      color: colorHex,
                    );
                ref.invalidate(aggregatedHighlightsProvider);
                if (ctx.mounted) Navigator.of(ctx).pop();
              },
              child: const Text('Save Changes'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _saveAsFavoriteQuote(HighlightEntry entry) async {
    final ann = entry.annotation;
    if (ann != null && ann.bookFileId.isNotEmpty) {
      await ref.read(annotationRepositoryProvider).saveAnnotation(
            BookAnnotation(
              id: '',
              bookId: ann.bookId,
              bookFileId: ann.bookFileId,
              type: AnnotationType.quote,
              selectedText: entry.text,
              noteText: entry.noteText,
              pageNumber: entry.pageNumber,
              locationData: {
                ...ann.locationData,
                'sourceHighlightId': ann.id,
                'bookTitle': entry.bookTitle,
                'author': entry.author,
              },
              createdAt: DateTime.now(),
              updatedAt: DateTime.now(),
            ),
          );
      ref.invalidate(aggregatedQuotesProvider);
    } else {
      await ref.read(quotesHighlightsProvider.notifier).addItem(
            text: entry.text,
            source: entry.bookTitle,
            chapter: entry.chapterOrLocator ?? '',
            isQuote: true,
          );
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Saved copy to Favorite Quotes (highlight preserved).'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _deleteHighlight(HighlightEntry entry) async {
    if (entry.annotation != null) {
      await ref.read(annotationRepositoryProvider).deleteAnnotation(
            entry.annotation!.id,
            entry.annotation!.bookFileId,
          );
      ref.invalidate(aggregatedHighlightsProvider);
    } else if (entry.legacyItem != null) {
      await ref
          .read(quotesHighlightsProvider.notifier)
          .removeItem(entry.legacyItem!.id);
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Highlight deleted.'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = BooklynnPalette.of(context);
    final books = ref.watch(booksProvider).valueOrNull ?? const [];
    final asyncEntries = ref.watch(aggregatedHighlightsProvider);
    final entries = asyncEntries.valueOrNull ?? const [];

    final filtered = entries.where((e) {
      if (_colorFilter != null &&
          (e.colorHex ?? '#F5E7A8').toUpperCase() !=
              _colorFilter!.toUpperCase()) {
        return false;
      }
      if (_searchQuery.isEmpty) return true;
      final q = _searchQuery.toLowerCase();
      return e.text.toLowerCase().contains(q) ||
          e.bookTitle.toLowerCase().contains(q) ||
          e.author.toLowerCase().contains(q) ||
          (e.noteText?.toLowerCase().contains(q) ?? false);
    }).toList();

    final body = Container(
      decoration: BoxDecoration(gradient: palette.backgroundGradient),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
            child: Column(
              children: [
                TextField(
                  controller: _searchController,
                  onChanged: (v) => setState(() => _searchQuery = v.trim()),
                  decoration: InputDecoration(
                    hintText: 'Search highlights, books, authors, or notes...',
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: _searchQuery.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.close_rounded),
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _searchQuery = '');
                            },
                          )
                        : null,
                    filled: true,
                    fillColor: palette.surface,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: BorderSide(color: palette.border),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      ChoiceChip(
                        label: const Text('All'),
                        selected: _grouping == _HighlightGrouping.all,
                        onSelected: (_) =>
                            setState(() => _grouping = _HighlightGrouping.all),
                      ),
                      const SizedBox(width: 6),
                      ChoiceChip(
                        label: const Text('By Book'),
                        selected: _grouping == _HighlightGrouping.byBook,
                        onSelected: (_) => setState(
                            () => _grouping = _HighlightGrouping.byBook),
                      ),
                      const SizedBox(width: 6),
                      ChoiceChip(
                        label: const Text('By Date'),
                        selected: _grouping == _HighlightGrouping.byDate,
                        onSelected: (_) => setState(
                            () => _grouping = _HighlightGrouping.byDate),
                      ),
                      const SizedBox(width: 12),
                      FilterChip(
                        label: const Text('All Colors'),
                        selected: _colorFilter == null,
                        onSelected: (_) => setState(() => _colorFilter = null),
                      ),
                      ..._highlightColors.map((c) {
                        return Padding(
                          padding: const EdgeInsets.only(left: 6),
                          child: FilterChip(
                            avatar: CircleAvatar(backgroundColor: c.$2),
                            label: Text(c.$3.split(' ').first),
                            selected: _colorFilter == c.$1,
                            onSelected: (_) => setState(() {
                              _colorFilter =
                                  _colorFilter == c.$1 ? null : c.$1;
                            }),
                          ),
                        );
                      }),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: asyncEntries.isLoading && entries.isEmpty
                ? const Center(child: CircularProgressIndicator())
                : filtered.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(32),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.highlight_rounded,
                                  size: 56, color: palette.accentSoft),
                              const SizedBox(height: 12),
                              Text(
                                'Saved highlights will appear here',
                                textAlign: TextAlign.center,
                                style: BooklynnTypography.display(
                                  context,
                                  size: 18,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'Highlight passages inside the Booklynn reader or add a passage manually below.',
                                textAlign: TextAlign.center,
                                style: BooklynnTypography.body(
                                  context,
                                  size: 13.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                    : _buildGroupedList(palette, filtered),
          ),
        ],
      ),
    );

    if (widget.embedded) return body;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: palette.canvasTop,
        title: Text(
          'Saved Highlights',
          style: BooklynnTypography.display(context, size: 22),
        ),
      ),
      body: SafeArea(child: body),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showAddHighlightDialog(books),
        icon: const Icon(Icons.edit_note_rounded),
        label: const Text('New Highlight'),
      ),
    );
  }

  Widget _buildGroupedList(
    BooklynnPalette palette,
    List<HighlightEntry> filtered,
  ) {
    if (_grouping == _HighlightGrouping.all) {
      return ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 88),
        itemCount: filtered.length,
        separatorBuilder: (_, __) => const SizedBox(height: 12),
        itemBuilder: (_, idx) => _HighlightCard(
          palette: palette,
          entry: filtered[idx],
          onCopy: () {
            Clipboard.setData(ClipboardData(text: filtered[idx].text));
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Highlight copied to clipboard.'),
                behavior: SnackBarBehavior.floating,
              ),
            );
          },
          onOpenSource: () => navigateToAnnotationSource(
            context,
            book: filtered[idx].book,
            bookId: filtered[idx].bookId,
            bookFileId: filtered[idx].bookFileId,
            pageNumber: filtered[idx].pageNumber,
          ),
          onEdit: filtered[idx].isSyncedAnnotation
              ? () => _editHighlight(filtered[idx])
              : null,
          onSaveAsQuote: () => _saveAsFavoriteQuote(filtered[idx]),
          onDelete: () => _deleteHighlight(filtered[idx]),
        ),
      );
    }

    final groups = <String, List<HighlightEntry>>{};
    for (final item in filtered) {
      final key = _grouping == _HighlightGrouping.byBook
          ? (item.bookTitle.isEmpty ? 'Untitled Book' : item.bookTitle)
          : DateFormat.yMMMd().format(item.createdAt);
      groups.putIfAbsent(key, () => []).add(item);
    }
    final keys = groups.keys.toList();

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 88),
      itemCount: keys.length,
      itemBuilder: (_, sectionIdx) {
        final heading = keys[sectionIdx];
        final items = groups[heading]!;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 12, 4, 8),
              child: Text(
                '$heading (${items.length})',
                style: BooklynnTypography.display(context, size: 16),
              ),
            ),
            ...items.map((item) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _HighlightCard(
                    palette: palette,
                    entry: item,
                    onCopy: () {
                      Clipboard.setData(ClipboardData(text: item.text));
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Highlight copied to clipboard.'),
                          behavior: SnackBarBehavior.floating,
                        ),
                      );
                    },
                    onOpenSource: () => navigateToAnnotationSource(
                      context,
                      book: item.book,
                      bookId: item.bookId,
                      bookFileId: item.bookFileId,
                      pageNumber: item.pageNumber,
                    ),
                    onEdit: item.isSyncedAnnotation
                        ? () => _editHighlight(item)
                        : null,
                    onSaveAsQuote: () => _saveAsFavoriteQuote(item),
                    onDelete: () => _deleteHighlight(item),
                  ),
                )),
          ],
        );
      },
    );
  }
}

class _HighlightCard extends StatelessWidget {
  const _HighlightCard({
    required this.palette,
    required this.entry,
    required this.onCopy,
    required this.onOpenSource,
    required this.onSaveAsQuote,
    required this.onDelete,
    this.onEdit,
  });

  final BooklynnPalette palette;
  final HighlightEntry entry;
  final VoidCallback onCopy;
  final VoidCallback onOpenSource;
  final VoidCallback? onEdit;
  final VoidCallback onSaveAsQuote;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final locationParts = <String>[
      if (entry.chapterOrLocator != null &&
          entry.chapterOrLocator!.isNotEmpty)
        entry.chapterOrLocator!,
      if (entry.pageNumber != null) 'Page ${entry.pageNumber}',
      if (entry.epubCfi != null && entry.epubCfi!.isNotEmpty) 'EPUB locator',
    ];

    return Container(
      decoration: BoxDecoration(
        color: palette.surfaceElevated,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: palette.border),
        boxShadow: [
          BoxShadow(
            color: palette.shadow,
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: IntrinsicHeight(
        child: Row(
          children: [
            Container(
              width: 7,
              decoration: BoxDecoration(
                color: entry.color,
                borderRadius: const BorderRadius.horizontal(
                  left: Radius.circular(18),
                ),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 14, 10, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: entry.color.withValues(alpha: 0.28),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              entry.text,
                              style: BooklynnTypography.body(
                                context,
                                size: 14.5,
                              ).copyWith(
                                color: palette.ink,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                        PopupMenuButton<String>(
                          onSelected: (action) {
                            if (action == 'copy') onCopy();
                            if (action == 'open') onOpenSource();
                            if (action == 'edit' && onEdit != null) onEdit!();
                            if (action == 'quote') onSaveAsQuote();
                            if (action == 'delete') onDelete();
                          },
                          itemBuilder: (_) => [
                            const PopupMenuItem(
                              value: 'copy',
                              child: Text('Copy Highlight'),
                            ),
                            if (entry.bookId != null)
                              const PopupMenuItem(
                                value: 'open',
                                child: Text('Open in Book / Reader'),
                              ),
                            if (onEdit != null)
                              const PopupMenuItem(
                                value: 'edit',
                                child: Text('Edit Note / Color'),
                              ),
                            const PopupMenuItem(
                              value: 'quote',
                              child: Text('Save Copy to Favorite Quotes'),
                            ),
                            const PopupMenuItem(
                              value: 'delete',
                              child: Text('Delete Highlight'),
                            ),
                          ],
                        ),
                      ],
                    ),
                    if (entry.noteText != null &&
                        entry.noteText!.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        'Note: ${entry.noteText!}',
                        style: BooklynnTypography.body(context, size: 13),
                      ),
                    ],
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            entry.author.isNotEmpty
                                ? '${entry.bookTitle} · ${entry.author}'
                                : entry.bookTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: BooklynnTypography.label(
                              context,
                              size: 12,
                              color: palette.accentDeep,
                            ),
                          ),
                        ),
                        if (locationParts.isNotEmpty)
                          Text(
                            locationParts.join(' · '),
                            style: BooklynnTypography.body(context, size: 11),
                          )
                        else
                          Text(
                            DateFormat.MMMd().format(entry.createdAt),
                            style: BooklynnTypography.body(context, size: 11),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
