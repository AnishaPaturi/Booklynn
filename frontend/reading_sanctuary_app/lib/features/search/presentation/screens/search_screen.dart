import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/widgets/book_cover.dart';
import '../../../../shared/models/book.dart';
import '../../../../shared/services/providers.dart';

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final _controller = TextEditingController();
  String _query = '';
  String? _genre;
  BookFormat? _format;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final books = ref.watch(booksProvider);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Search')),
      body: SafeArea(
        top: false,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Your library',
                          style: theme.textTheme.headlineMedium),
                      const SizedBox(height: 12),
                      SearchBar(
                        controller: _controller,
                        leading: const Icon(Icons.search_rounded),
                        hintText: 'Title, author, ISBN, or keyword',
                        padding: const WidgetStatePropertyAll(
                          EdgeInsets.symmetric(horizontal: 16),
                        ),
                        elevation: const WidgetStatePropertyAll(0),
                        backgroundColor: WidgetStatePropertyAll(
                          colors.surfaceContainerHigh,
                        ),
                        textInputAction: TextInputAction.search,
                        onChanged: (value) =>
                            setState(() => _query = value.trim()),
                        trailing: [
                          if (_query.isNotEmpty)
                            IconButton(
                              tooltip: 'Clear search',
                              onPressed: () {
                                _controller.clear();
                                setState(() => _query = '');
                              },
                              icon: const Icon(Icons.clear_rounded),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: books.when(
                    skipLoadingOnRefresh: false,
                    loading: () =>
                        const Center(child: CircularProgressIndicator()),
                    error: (_, __) => _SearchMessage(
                      icon: Icons.cloud_off_outlined,
                      message: 'Couldn’t load your library',
                      action: TextButton(
                        onPressed: () => ref.invalidate(booksProvider),
                        child: const Text('Try again'),
                      ),
                    ),
                    data: _results,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _results(List<Book> books) {
    final genres = books
        .map((b) => b.genre.trim())
        .where((g) => g.isNotEmpty)
        .toSet()
        .toList()
      ..sort();
    final activeGenre = genres.contains(_genre) ? _genre : null;
    final matches = books.where((book) {
      return (activeGenre == null || book.genre.trim() == activeGenre) &&
          (_format == null || book.formats.contains(_format)) &&
          matchesLibrarySearch(book, _query);
    }).toList();
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            children: [
              _formatChip('All formats', null),
              _formatChip('Ebook', BookFormat.ebook),
              _formatChip('Audiobook', BookFormat.audiobook),
              if (genres.isNotEmpty)
                PopupMenuButton<String>(
                  tooltip: 'Filter by genre',
                  initialValue: activeGenre ?? '',
                  onSelected: (genre) =>
                      setState(() => _genre = genre.isEmpty ? null : genre),
                  itemBuilder: (_) => [
                    const PopupMenuItem(value: '', child: Text('All genres')),
                    for (final genre in genres)
                      PopupMenuItem(value: genre, child: Text(genre)),
                  ],
                  child: Chip(
                    avatar: const Icon(Icons.tune_rounded, size: 17),
                    label: Text(activeGenre ?? 'Genre'),
                  ),
                ),
            ],
          ),
        ),
        if (books.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
            child: Semantics(
              liveRegion: true,
              child: Text(
                '${matches.length} ${matches.length == 1 ? 'book' : 'books'}',
                style: theme.textTheme.labelLarge?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
        Expanded(
          child: matches.isEmpty
              ? _SearchMessage(
                  icon: books.isEmpty
                      ? Icons.auto_stories_outlined
                      : Icons.search_off_rounded,
                  message: books.isEmpty
                      ? 'Your library is empty'
                      : 'No books match your search',
                  action: books.isEmpty
                      ? TextButton(
                          onPressed: () => context.push('/library/add'),
                          child: const Text('Add a book'),
                        )
                      : TextButton(
                          onPressed: () {
                            _controller.clear();
                            setState(() {
                              _query = '';
                              _genre = null;
                              _format = null;
                            });
                          },
                          child: const Text('Clear search and filters'),
                        ),
                )
              : ListView.separated(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
                  itemCount: matches.length,
                  separatorBuilder: (_, __) =>
                      const Divider(indent: 80, endIndent: 12, height: 1),
                  itemBuilder: (context, index) {
                    final book = matches[index];
                    return ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 8),
                      leading: SizedBox(
                        width: 44,
                        height: 56,
                        child: BookCover(
                            book: book, aspectRatio: null, borderRadius: 5),
                      ),
                      title: Text(book.title,
                          maxLines: 2, overflow: TextOverflow.ellipsis),
                      subtitle: Text(
                        [
                          book.author,
                          book.genre,
                          if (book.pages > 0) '${book.pages} pages'
                        ].where((part) => part.trim().isNotEmpty).join(' · '),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () =>
                          context.push('/book/${Uri.encodeComponent(book.id)}'),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _formatChip(String label, BookFormat? format) => Padding(
        padding: const EdgeInsetsDirectional.only(end: 8),
        child: ChoiceChip(
          label: Text(label),
          selected: _format == format,
          onSelected: (selected) =>
              setState(() => _format = selected ? format : null),
        ),
      );
}

bool matchesLibrarySearch(Book book, String input) {
  final query = input.trim().toLowerCase();
  if (query.isEmpty) return true;
  final isbn = book.isbn?.replaceAll(RegExp(r'[\s-]'), '').toLowerCase();
  final isbnQuery = query.replaceAll(RegExp(r'[\s-]'), '');
  if (isbn != null && isbnQuery.isNotEmpty && isbn.contains(isbnQuery)) {
    return true;
  }
  return [book.title, book.author, book.genre, book.description, ...book.tropes]
      .any((value) => value.toLowerCase().contains(query));
}

class _SearchMessage extends StatelessWidget {
  const _SearchMessage(
      {required this.icon, required this.message, required this.action});

  final IconData icon;
  final String message;
  final Widget action;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon,
                  size: 36, color: Theme.of(context).colorScheme.primary),
              const SizedBox(height: 12),
              Text(message, textAlign: TextAlign.center),
              action,
            ],
          ),
        ),
      );
}
