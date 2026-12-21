import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/network/network_providers.dart';
import '../../../../core/widgets/clay_components.dart';
import '../../../../shared/models/book.dart';
import '../../../../shared/services/providers.dart';
import '../../../audiobook/presentation/providers/audiobook_library_provider.dart';
import '../../../bookshelf/presentation/providers/bookshelf_provider.dart';
import '../../services/ai_discover_service.dart';

class AiDiscoverScreen extends ConsumerStatefulWidget {
  final String? initialQuery;
  final String initialMode;

  const AiDiscoverScreen({
    super.key,
    this.initialQuery,
    this.initialMode = 'TITLE_AUTHOR',
  });

  @override
  ConsumerState<AiDiscoverScreen> createState() => _AiDiscoverScreenState();
}

class _AiDiscoverScreenState extends ConsumerState<AiDiscoverScreen> {
  final TextEditingController _queryController = TextEditingController();
  Timer? _debounce;
  String _searchMode = 'TITLE_AUTHOR';
  bool _loading = false;
  bool _hideOwned = false;
  bool _spoilerFree = true;
  bool _includeNovellas = true;
  String _seriesPref = 'ANY';
  String? _error;
  List<DiscoveredCatalogBook> _results = const [];

  static const _modes = [
    ('TITLE_AUTHOR', 'Title / Author'),
    ('ISBN', 'ISBN'),
    ('GENRE_TROPE', 'Genre / Trope'),
    ('THEME_MOOD', 'Theme / Mood'),
    ('SIMILAR', 'Similar Books'),
    ('NATURAL', 'Describe'),
  ];

  @override
  void initState() {
    super.initState();
    _searchMode = widget.initialMode;
    final q = widget.initialQuery?.trim();
    if (q != null && q.isNotEmpty) {
      _queryController.text = q;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _runSearch(q);
      });
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _queryController.dispose();
    super.dispose();
  }

  Future<void> _runSearch([String? overrideQuery]) async {
    final q = (overrideQuery ?? _queryController.text).trim();
    if (q.isEmpty) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    final service = AiDiscoverService(apiClient: ref.read(apiClientProvider));
    final owned = ref.read(catalogBooksProvider).valueOrNull ?? const <Book>[];
    try {
      final found = await service.searchCatalogue(
        query: q,
        mode: _searchMode,
        spoilerFree: _spoilerFree,
        includeNovellas: _includeNovellas,
        seriesPreference: _seriesPref,
        ownedTitles: [for (final b in owned) b.title],
      );
      if (!mounted) return;
      setState(() {
        _results = found;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Search could not be completed. Check your connection and retry.';
      });
    }
  }

  Book? _findOwnedMatch(DiscoveredCatalogBook candidate, List<Book> owned) {
    final isbn=editionIsbn(candidate.isbn);
    final identity=bookEditionIdentity(candidate.title,candidate.author);
    Book? fallback;
    for(final b in owned){
      if(b.status==ReadingStatus.deleted)continue;
      final other=editionIsbn(b.isbn);
      if(isbn!=null && other!=null){
        if(isbn==other)return b;
        continue;
      }
      if(identity!=null && identity==bookEditionIdentity(b.title,b.author))fallback??=b;
    }
    return fallback;
  }

  Future<void> _addBook(
      DiscoveredCatalogBook item, ReadingStatus targetStatus) async {
    final existing = _findOwnedMatch(
        item, ref.read(catalogBooksProvider).valueOrNull ?? const []);
    if (existing != null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
              '"${existing.title}" is already in your Library (${existing.status.label}).'),
        ),
      );
      return;
    }

    final newBook = Book(
      id: '',
      title: item.title,
      author: item.author,
      genre: item.genre ?? 'Fiction',
      description: item.description ?? '',
      isbn: item.isbn,
      publisher: item.publisher,
      series: item.seriesName,
      pages: item.pageCount ?? 0,
      progress: 0.0,
      formats: const [BookFormat.ebook],
      status: targetStatus,
      coverImageUrl: item.coverUrl,
      originalCoverReferenceUrl: item.coverUrl,
      coverColors: const [Color(0xFF7B63D4), Color(0xFF472C9E)],
      addedAt: DateTime.now(),
    );

    await ref.read(booksProvider.notifier).addBook(newBook);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Added "${item.title}" to ${targetStatus.label}.'),
        backgroundColor: ClayColors.deepPurple,
      ),
    );
  }

  Future<void> _addToShelf(DiscoveredCatalogBook item) async {
    final shelves = ref.read(bookshelfListProvider);
    if (shelves.isEmpty) {
      await _addBook(item, ReadingStatus.wantToRead);
      return;
    }
    final shelfId = await showModalBottomSheet<String>(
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
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text('Choose Destination Shelf',
                    style: GoogleFonts.nunito(
                        fontSize: 17, fontWeight: FontWeight.w800)),
              ),
              for (final s in shelves)
                ListTile(
                  leading: const Icon(Icons.shelves, color: ClayColors.deepPurple),
                  title: Text(s.name),
                  onTap: () => Navigator.of(ctx).pop(s.id),
                ),
            ],
          ),
        ),
      ),
    );
    if (shelfId == null) return;
    await _addBook(item, ReadingStatus.wantToRead);
    final updatedBooks = ref.read(booksProvider).valueOrNull ?? const [];
    final added = _findOwnedMatch(item, updatedBooks);
    if (added != null) {
      await ref
          .read(bookshelfListNotifierProvider.notifier)
          .addBookToShelf(shelfId, added.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final owned = ref.watch(catalogBooksProvider).valueOrNull ?? const <Book>[];
    final displayItems = _results.where((item) {
      if (_hideOwned && _findOwnedMatch(item, owned) != null) return false;
      if (!_includeNovellas &&
          item.pageCount != null &&
          item.pageCount! > 0 &&
          item.pageCount! < 120) {
        return false;
      }
      if (_seriesPref == 'STANDALONE' &&
          item.seriesName != null &&
          item.seriesName!.isNotEmpty) {
        return false;
      }
      return true;
    }).toList();

    return Scaffold(
      backgroundColor: const Color(0xFFEEEAFD),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: Color(0xFF281B45)),
          onPressed: () =>
              context.canPop() ? context.pop() : context.go('/library'),
        ),
        title: Text(
          'AI Discover',
          style: GoogleFonts.nunito(
            fontSize: 21,
            fontWeight: FontWeight.w800,
            color: const Color(0xFF281B45),
          ),
        ),
        actions: [
          TextButton.icon(
            onPressed: () => context.push('/library/discover'),
            icon: const Icon(Icons.folder_open_rounded, size: 18),
            label: const Text('Local Folders'),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Column(
              children: [
                TextField(
                  controller: _queryController,
                  textInputAction: TextInputAction.search,
                  onSubmitted: _runSearch,
                  onChanged: (v) {
                    _debounce?.cancel();
                    if (v.trim().length >= 3) {
                      _debounce = Timer(const Duration(milliseconds: 550),
                          () => _runSearch(v));
                    }
                  },
                  decoration: InputDecoration(
                    filled: true,
                    fillColor: Colors.white,
                    hintText: 'Search books, authors, ISBN, tropes, or mood...',
                    prefixIcon: const Icon(Icons.auto_awesome_rounded,
                        color: ClayColors.deepPurple),
                    suffixIcon: IconButton(
                      icon: const Icon(Icons.search_rounded),
                      onPressed: () => _runSearch(),
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(20),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final (id, label) in _modes) ...[
                        ChoiceChip(
                          label: Text(label),
                          selected: _searchMode == id,
                          onSelected: (_) => setState(() => _searchMode = id),
                          selectedColor: const Color(0xFFDCD1FA),
                        ),
                        const SizedBox(width: 8),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      FilterChip(
                        label: const Text('Hide Owned'),
                        selected: _hideOwned,
                        onSelected: (v) => setState(() => _hideOwned = v),
                      ),
                      const SizedBox(width: 6),
                      FilterChip(
                        label: const Text('Spoiler-Free'),
                        selected: _spoilerFree,
                        onSelected: (v) => setState(() => _spoilerFree = v),
                      ),
                      const SizedBox(width: 6),
                      FilterChip(
                        label: const Text('Include Novellas'),
                        selected: _includeNovellas,
                        onSelected: (v) => setState(() => _includeNovellas = v),
                      ),
                      const SizedBox(width: 6),
                      ChoiceChip(
                        label: Text('Series: $_seriesPref'),
                        selected: _seriesPref != 'ANY',
                        onSelected: (_) => setState(() {
                          _seriesPref = switch (_seriesPref) {
                            'ANY' => 'COMPLETED',
                            'COMPLETED' => 'STANDALONE',
                            _ => 'ANY',
                          };
                        }),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(
                    child: CircularProgressIndicator(
                        color: ClayColors.deepPurple),
                  )
                : _error != null
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(_error!),
                            const SizedBox(height: 12),
                            ElevatedButton(
                              onPressed: () => _runSearch(),
                              child: const Text('Retry'),
                            ),
                          ],
                        ),
                      )
                    : displayItems.isEmpty
                        ? Center(
                            child: Text(
                              'Search verified books, series, tropes, and authors.',
                              style: GoogleFonts.inter(
                                  color: const Color(0xFF5D4E7B)),
                            ),
                          )
                        : ListView.builder(
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                            itemCount: displayItems.length,
                            itemBuilder: (context, idx) {
                              final item = displayItems[idx];
                              final existing = _findOwnedMatch(item, owned);
                              return Container(
                                margin: const EdgeInsets.only(bottom: 12),
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFFFBF2),
                                  borderRadius: BorderRadius.circular(20),
                                  boxShadow: const [
                                    BoxShadow(
                                      color: Color(0x185B459E),
                                      blurRadius: 12,
                                      offset: Offset(0, 5),
                                    ),
                                  ],
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        ClipRRect(
                                          borderRadius:
                                              BorderRadius.circular(10),
                                          child: item.coverUrl != null
                                              ? Image.network(
                                                  item.coverUrl!,
                                                  width: 58,
                                                  height: 86,
                                                  fit: BoxFit.cover,
                                                  errorBuilder: (_, __, ___) =>
                                                      _fallbackCover(),
                                                )
                                              : _fallbackCover(),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                item.title,
                                                style: GoogleFonts.nunito(
                                                  fontSize: 16,
                                                  fontWeight: FontWeight.w800,
                                                  color:
                                                      const Color(0xFF281B45),
                                                ),
                                              ),
                                              Text(
                                                item.author,
                                                style: GoogleFonts.inter(
                                                  fontSize: 13,
                                                  color:
                                                      const Color(0xFF5D4E7B),
                                                ),
                                              ),
                                              const SizedBox(height: 4),
                                              Wrap(
                                                spacing: 6,
                                                runSpacing: 4,
                                                children: [
                                                  if (item.genre != null)
                                                    _tag(item.genre!),
                                                  if (item.publishedDate != null)
                                                    _tag(item.publishedDate!),
                                                  if (existing != null)
                                                    _tag(
                                                        'In Library: ${existing.status.label}',
                                                        highlight: true),
                                                ],
                                              ),
                                              if (item.matchReason != null &&
                                                  item.matchReason!.isNotEmpty)
                                                Padding(
                                                  padding:
                                                      const EdgeInsets.only(top: 6),
                                                  child: Text(
                                                    item.matchReason!,
                                                    maxLines: 2,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: GoogleFonts.inter(
                                                      fontSize: 11.5,
                                                      fontStyle: FontStyle.italic,
                                                      color: const Color(
                                                          0xFF472C9E),
                                                    ),
                                                  ),
                                                ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 10),
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 6,
                                      children: [
                                        if (existing != null)
                                          ElevatedButton(
                                            onPressed: () => context.push(
                                                '/book/${Uri.encodeComponent(existing.id)}'),
                                            child: const Text('View Details'),
                                          )
                                        else ...[
                                          ElevatedButton(
                                            onPressed: () => _addBook(item,
                                                ReadingStatus.wantToRead),
                                            style: ElevatedButton.styleFrom(
                                              backgroundColor:
                                                  ClayColors.deepPurple,
                                              foregroundColor: Colors.white,
                                            ),
                                            child: const Text('Add to TBR'),
                                          ),
                                          OutlinedButton(
                                            onPressed: () => _addToShelf(item),
                                            child: const Text('Add to Shelf'),
                                          ),
                                        ],
                                        OutlinedButton(
                                          onPressed: () => context.push(
                                            '/series-details?title=${Uri.encodeQueryComponent(item.seriesName ?? item.title)}&author=${Uri.encodeQueryComponent(item.author)}&isbn=${Uri.encodeQueryComponent(item.isbn ?? '')}',
                                          ),
                                          child: const Text('Explore Series'),
                                        ),
                                        TextButton(
                                          onPressed: () async {
                                            final ok = await AiDiscoverService(
                                                    apiClient: ref.read(
                                                        apiClientProvider))
                                                .followTarget(
                                              followType: 'AUTHOR',
                                              targetKey: item.author
                                                  .toLowerCase()
                                                  .trim(),
                                              displayName: item.author,
                                            );
                                            if (!context.mounted) return;
                                            ScaffoldMessenger.of(context)
                                                .showSnackBar(
                                              SnackBar(
                                                content: Text(ok
                                                    ? 'Following ${item.author} for new releases.'
                                                    : 'Sign in required to save follows.'),
                                              ),
                                            );
                                          },
                                          child: const Text('Follow Author'),
                                        ),
                                      ],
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
  }

  Widget _fallbackCover() => Container(
        width: 58,
        height: 86,
        color: const Color(0xFFDCD1FA),
        child: const Icon(Icons.menu_book_rounded, color: ClayColors.deepPurple),
      );

  Widget _tag(String label, {bool highlight = false}) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: highlight
              ? const Color(0xFFDCFCE7)
              : const Color(0xFFEBE4FA),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          label,
          style: GoogleFonts.inter(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: const Color(0xFF2E1E52),
          ),
        ),
      );
}
