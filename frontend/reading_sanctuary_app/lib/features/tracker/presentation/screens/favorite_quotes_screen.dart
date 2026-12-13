import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import '../../../../core/design/booklynn_tokens.dart';
import '../../../../shared/models/book.dart';
import '../../../../shared/services/providers.dart';
import '../../../annotations/domain/annotation_type.dart';
import '../../../annotations/domain/book_annotation.dart';
import '../../../annotations/providers/annotation_providers.dart';
import '../../application/collection_annotations_provider.dart';
import '../../application/quotes_highlights_provider.dart';

enum _QuoteGrouping { recent, byBook, byAuthor }

/// Screen 24 — Favorite Quotes (`/quotes`):
/// Curated literary notebook implemented purely in native Flutter UI
/// (no 3D engine loop), preserving distinct quote identity independently of
/// highlights.
class FavoriteQuotesScreen extends ConsumerStatefulWidget {
  const FavoriteQuotesScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  ConsumerState<FavoriteQuotesScreen> createState() =>
      _FavoriteQuotesScreenState();
}

class _FavoriteQuotesScreenState extends ConsumerState<FavoriteQuotesScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  _QuoteGrouping _grouping = _QuoteGrouping.recent;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _showAddQuoteDialog(List<Book> books) async {
    final quoteCtrl = TextEditingController();
    final sourceCtrl = TextEditingController();
    final chapterCtrl = TextEditingController();
    final noteCtrl = TextEditingController();
    Book? selectedBook = books.firstOrNull;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Save Favorite Quote'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: quoteCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Quotation text',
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
                  controller: chapterCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Page or chapter (optional)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: noteCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Personal reflection (optional)',
                    border: OutlineInputBorder(),
                  ),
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
                final text = quoteCtrl.text.trim();
                if (text.isEmpty) return;
                final docFile = selectedBook?.files
                    .where((f) => !f.format.isAudio && f.id.isNotEmpty)
                    .firstOrNull;
                final pageNum = int.tryParse(chapterCtrl.text.trim());
                final note = noteCtrl.text.trim();

                if (selectedBook != null && docFile != null) {
                  await ref.read(annotationRepositoryProvider).saveAnnotation(
                        BookAnnotation(
                          id: '',
                          bookId: docFile.ownerBookId ?? selectedBook!.id,
                          bookFileId: docFile.id,
                          type: AnnotationType.quote,
                          selectedText: text,
                          noteText: note.isEmpty ? null : note,
                          pageNumber:
                              (pageNum != null && pageNum > 0) ? pageNum : null,
                          locationData: {
                            'bookTitle': selectedBook!.title,
                            'author': selectedBook!.author,
                            if (chapterCtrl.text.trim().isNotEmpty)
                              'chapter': chapterCtrl.text.trim(),
                          },
                          createdAt: DateTime.now(),
                          updatedAt: DateTime.now(),
                        ),
                      );
                  ref.invalidate(aggregatedQuotesProvider);
                } else {
                  await ref.read(quotesHighlightsProvider.notifier).addItem(
                        text: text,
                        source: selectedBook?.title ??
                            (sourceCtrl.text.trim().isNotEmpty
                                ? sourceCtrl.text.trim()
                                : 'Literary Notebook'),
                        chapter: chapterCtrl.text.trim(),
                        isQuote: true,
                      );
                }

                if (ctx.mounted) Navigator.of(ctx).pop();
              },
              child: const Text('Save Quote'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _editQuote(QuoteEntry entry) async {
    final ann = entry.annotation;
    if (ann == null) return;
    final noteCtrl = TextEditingController(text: entry.noteText ?? '');
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Edit Quote Reflection'),
        content: TextField(
          controller: noteCtrl,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText: 'Notes',
            border: OutlineInputBorder(),
          ),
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
                  );
              ref.invalidate(aggregatedQuotesProvider);
              if (ctx.mounted) Navigator.of(ctx).pop();
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  Future<void> _removeQuote(QuoteEntry entry) async {
    // Removing a favorite quote never deletes any original source highlight.
    if (entry.annotation != null) {
      await ref.read(annotationRepositoryProvider).deleteAnnotation(
            entry.annotation!.id,
            entry.annotation!.bookFileId,
          );
      ref.invalidate(aggregatedQuotesProvider);
    } else if (entry.legacyItem != null) {
      await ref
          .read(quotesHighlightsProvider.notifier)
          .removeItem(entry.legacyItem!.id);
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Removed quote from notebook.'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = BooklynnPalette.of(context);
    final books = ref.watch(booksProvider).valueOrNull ?? const [];
    final asyncQuotes = ref.watch(aggregatedQuotesProvider);
    final entries = asyncQuotes.valueOrNull ?? const [];

    final filtered = entries.where((q) {
      if (_searchQuery.isEmpty) return true;
      final needle = _searchQuery.toLowerCase();
      return q.text.toLowerCase().contains(needle) ||
          q.bookTitle.toLowerCase().contains(needle) ||
          q.author.toLowerCase().contains(needle) ||
          (q.noteText?.toLowerCase().contains(needle) ?? false);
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
                    hintText: 'Search quotations, authors, or books...',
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
                Row(
                  children: [
                    ChoiceChip(
                      label: const Text('Recent'),
                      selected: _grouping == _QuoteGrouping.recent,
                      onSelected: (_) =>
                          setState(() => _grouping = _QuoteGrouping.recent),
                    ),
                    const SizedBox(width: 6),
                    ChoiceChip(
                      label: const Text('By Book'),
                      selected: _grouping == _QuoteGrouping.byBook,
                      onSelected: (_) =>
                          setState(() => _grouping = _QuoteGrouping.byBook),
                    ),
                    const SizedBox(width: 6),
                    ChoiceChip(
                      label: const Text('By Author'),
                      selected: _grouping == _QuoteGrouping.byAuthor,
                      onSelected: (_) =>
                          setState(() => _grouping = _QuoteGrouping.byAuthor),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: asyncQuotes.isLoading && entries.isEmpty
                ? const Center(child: CircularProgressIndicator())
                : filtered.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(32),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.format_quote_rounded,
                                  size: 58, color: palette.accentSoft),
                              const SizedBox(height: 12),
                              Text(
                                'Saved favorite quotes will appear here',
                                textAlign: TextAlign.center,
                                style: BooklynnTypography.display(
                                  context,
                                  size: 18,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'Capture passages you love from the reader or add your own quotation.',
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
                    : _buildQuoteList(palette, filtered),
          ),
        ],
      ),
    );

    if (widget.embedded) return body;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: palette.canvasTop,
        title: Text(
          'Favorite Quotes',
          style: BooklynnTypography.display(context, size: 22),
        ),
      ),
      body: SafeArea(child: body),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showAddQuoteDialog(books),
        icon: const Icon(Icons.format_quote_rounded),
        label: const Text('New Quote'),
      ),
    );
  }

  Widget _buildQuoteList(
    BooklynnPalette palette,
    List<QuoteEntry> filtered,
  ) {
    if (_grouping == _QuoteGrouping.recent) {
      return ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 88),
        itemCount: filtered.length,
        separatorBuilder: (_, __) => const SizedBox(height: 12),
        itemBuilder: (_, idx) => _QuoteNotebookCard(
          palette: palette,
          quote: filtered[idx],
          onCopy: () {
            final q = filtered[idx];
            final attributed = q.author.isNotEmpty
                ? '"${q.text}" — ${q.bookTitle} (${q.author})'
                : '"${q.text}" — ${q.bookTitle}';
            Clipboard.setData(ClipboardData(text: attributed));
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Quote copied with attribution.'),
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
              ? () => _editQuote(filtered[idx])
              : null,
          onDelete: () => _removeQuote(filtered[idx]),
        ),
      );
    }

    final grouped = <String, List<QuoteEntry>>{};
    for (final q in filtered) {
      final key = _grouping == _QuoteGrouping.byAuthor
          ? (q.author.isEmpty ? 'Unknown Author' : q.author)
          : (q.bookTitle.isEmpty ? 'Personal Notebook' : q.bookTitle);
      grouped.putIfAbsent(key, () => []).add(q);
    }
    final headings = grouped.keys.toList();

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 88),
      itemCount: headings.length,
      itemBuilder: (_, idx) {
        final heading = headings[idx];
        final list = grouped[heading]!;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 12, 4, 8),
              child: Text(
                '$heading (${list.length})',
                style: BooklynnTypography.display(context, size: 16),
              ),
            ),
            ...list.map((q) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _QuoteNotebookCard(
                    palette: palette,
                    quote: q,
                    onCopy: () {
                      Clipboard.setData(ClipboardData(text: q.text));
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Quote copied.'),
                          behavior: SnackBarBehavior.floating,
                        ),
                      );
                    },
                    onOpenSource: () => navigateToAnnotationSource(
                      context,
                      book: q.book,
                      bookId: q.bookId,
                      bookFileId: q.bookFileId,
                      pageNumber: q.pageNumber,
                    ),
                    onEdit: q.isSyncedAnnotation ? () => _editQuote(q) : null,
                    onDelete: () => _removeQuote(q),
                  ),
                )),
          ],
        );
      },
    );
  }
}

class _QuoteNotebookCard extends StatelessWidget {
  const _QuoteNotebookCard({
    required this.palette,
    required this.quote,
    required this.onCopy,
    required this.onOpenSource,
    required this.onDelete,
    this.onEdit,
  });

  final BooklynnPalette palette;
  final QuoteEntry quote;
  final VoidCallback onCopy;
  final VoidCallback onOpenSource;
  final VoidCallback? onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final locator = [
      if (quote.chapterOrLocator != null &&
          quote.chapterOrLocator!.isNotEmpty)
        quote.chapterOrLocator!,
      if (quote.pageNumber != null) 'Page ${quote.pageNumber}',
    ].join(' · ');

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 18, 12, 16),
      decoration: BoxDecoration(
        color: palette.surfaceElevated,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: palette.border),
        boxShadow: [
          BoxShadow(
            color: palette.shadow,
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.format_quote_rounded,
                  size: 26, color: palette.accent),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  quote.text,
                  style: GoogleFonts.playfairDisplay(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w600,
                    fontStyle: FontStyle.italic,
                    height: 1.5,
                    color: palette.ink,
                  ),
                ),
              ),
              PopupMenuButton<String>(
                onSelected: (action) {
                  if (action == 'copy') onCopy();
                  if (action == 'open') onOpenSource();
                  if (action == 'edit' && onEdit != null) onEdit!();
                  if (action == 'delete') onDelete();
                },
                itemBuilder: (_) => [
                  const PopupMenuItem(value: 'copy', child: Text('Copy Quote')),
                  if (quote.bookId != null)
                    const PopupMenuItem(
                      value: 'open',
                      child: Text('Open Associated Book'),
                    ),
                  if (onEdit != null)
                    const PopupMenuItem(
                      value: 'edit',
                      child: Text('Edit Reflection'),
                    ),
                  const PopupMenuItem(
                    value: 'delete',
                    child: Text('Remove Quote'),
                  ),
                ],
              ),
            ],
          ),
          if (quote.noteText != null && quote.noteText!.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              quote.noteText!,
              style: BooklynnTypography.body(context, size: 13),
            ),
          ],
          const SizedBox(height: 12),
          const Divider(height: 1),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text(
                  quote.author.isNotEmpty
                      ? '— ${quote.bookTitle}, ${quote.author}'
                      : '— ${quote.bookTitle}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: BooklynnTypography.label(
                    context,
                    size: 12.5,
                    color: palette.accentDeep,
                  ),
                ),
              ),
              Text(
                locator.isNotEmpty
                    ? locator
                    : DateFormat.yMMMd().format(quote.createdAt),
                style: BooklynnTypography.body(context, size: 11.5),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
