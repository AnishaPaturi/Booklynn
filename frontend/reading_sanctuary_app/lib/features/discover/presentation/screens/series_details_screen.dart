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

enum _SeriesOrder { publication, recommended, chronological }

class SeriesDetailsScreen extends ConsumerStatefulWidget {
  final String title;
  final String author;
  final String? isbn;

  const SeriesDetailsScreen({
    super.key,
    required this.title,
    required this.author,
    this.isbn,
  });

  @override
  ConsumerState<SeriesDetailsScreen> createState() =>
      _SeriesDetailsScreenState();
}

class _SeriesDetailsScreenState extends ConsumerState<SeriesDetailsScreen> {
  bool _loading = true;
  SeriesResolutionResult? _resolved;
  _SeriesOrder _order = _SeriesOrder.publication;
  final Set<String> _selectedTitles = <String>{};

  @override
  void initState() {
    super.initState();
    _identify();
  }

  Future<void> _identify() async {
    setState(() => _loading = true);
    final res = await AiDiscoverService(apiClient: ref.read(apiClientProvider))
        .identifySeries(
      title: widget.title,
      author: widget.author,
      isbn: widget.isbn,
    );
    if (!mounted) return;
    setState(() {
      _resolved = res;
      _loading = false;
    });
  }

  Book? _matchOwned(SeriesEntryItem entry, List<Book> owned) {
    final norm = entry.title.toLowerCase().trim();
    for (final b in owned) {
      if (b.status == ReadingStatus.deleted) continue;
      if (b.title.toLowerCase().trim() == norm) return b;
    }
    return null;
  }

  Future<void> _addMissing(List<SeriesEntryItem> entries, List<Book> owned,
      {bool selectedOnly = false}) async {
    var addedCount = 0;
    for (final entry in entries) {
      if (selectedOnly && !_selectedTitles.contains(entry.title)) continue;
      if (_matchOwned(entry, owned) != null) continue;
      await ref.read(booksProvider.notifier).addBook(
            Book(
              id: '',
              title: entry.title,
              author: entry.author.isNotEmpty ? entry.author : widget.author,
              genre: 'Fiction',
              description: 'Series entry (${entry.entryType})',
              isbn: entry.isbn,
              series: _resolved?.seriesName ?? widget.title,
              pages: 0,
              progress: 0.0,
              formats: const [BookFormat.ebook],
              status: ReadingStatus.wantToRead,
              coverImageUrl: entry.coverUrl,
              originalCoverReferenceUrl: entry.coverUrl,
              coverColors: const [Color(0xFF7B63D4), Color(0xFF472C9E)],
              addedAt: DateTime.now(),
            ),
          );
      addedCount++;
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(addedCount > 0
            ? 'Added $addedCount books to your TBR library.'
            : 'All selected books are already in your library.'),
        backgroundColor: ClayColors.deepPurple,
      ),
    );
  }

  Future<void> _createSeriesShelf() async {
    final name = _resolved?.seriesName ?? widget.title;
    await ref.read(bookshelfListNotifierProvider.notifier).createShelf(
          name: name,
          description: 'Series shelf for $name by ${widget.author}',
        );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Created "$name" bookshelf.'),
        backgroundColor: ClayColors.deepPurple,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final owned = ref.watch(catalogBooksProvider).valueOrNull ?? const <Book>[];
    final entries = List<SeriesEntryItem>.from(_resolved?.entries ?? const []);
    entries.sort((a, b) => switch (_order) {
          _SeriesOrder.publication =>
            a.publicationOrder.compareTo(b.publicationOrder),
          _SeriesOrder.recommended =>
            a.recommendedOrder.compareTo(b.recommendedOrder),
          _SeriesOrder.chronological =>
            a.chronologicalOrder.compareTo(b.chronologicalOrder),
        });

    final ownedCount = entries.where((e) => _matchOwned(e, owned) != null).length;
    final completedCount = entries
        .where((e) => _matchOwned(e, owned)?.status == ReadingStatus.completed)
        .length;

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
          _resolved?.seriesName ?? widget.title,
          style: GoogleFonts.nunito(
            fontSize: 20,
            fontWeight: FontWeight.w800,
            color: const Color(0xFF281B45),
          ),
        ),
      ),
      body: _loading
          ? const Center(
              child: CircularProgressIndicator(color: ClayColors.deepPurple),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 28),
              children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFFBF2),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'By ${_resolved?.primaryAuthor ?? widget.author}',
                        style: GoogleFonts.inter(
                            fontSize: 14, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '${entries.length} books · $ownedCount owned · $completedCount completed',
                        style: GoogleFonts.inter(
                            fontSize: 13, color: const Color(0xFF5D4E7B)),
                      ),
                      const SizedBox(height: 8),
                      LinearProgressIndicator(
                        value: entries.isEmpty
                            ? 0
                            : (completedCount / entries.length).clamp(0.0, 1.0),
                        backgroundColor: const Color(0xFFE3DAF6),
                        color: ClayColors.deepPurple,
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          ElevatedButton(
                            onPressed: () => _addMissing(entries, owned),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: ClayColors.deepPurple,
                              foregroundColor: Colors.white,
                            ),
                            child: const Text('Add Missing'),
                          ),
                          if (_selectedTitles.isNotEmpty)
                            OutlinedButton(
                              onPressed: () => _addMissing(entries, owned,
                                  selectedOnly: true),
                              child:
                                  Text('Add Selected (${_selectedTitles.length})'),
                            ),
                          OutlinedButton(
                            onPressed: _createSeriesShelf,
                            child: const Text('Create Series Shelf'),
                          ),
                          TextButton(
                            onPressed: () async {
                              await AiDiscoverService(
                                      apiClient: ref.read(apiClientProvider))
                                  .followTarget(
                                followType: 'SERIES',
                                targetKey: (_resolved?.seriesName ?? widget.title)
                                    .toLowerCase(),
                                displayName:
                                    _resolved?.seriesName ?? widget.title,
                              );
                              if (!context.mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Following series releases.'),
                                ),
                              );
                            },
                            child: const Text('Follow Series'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                SegmentedButton<_SeriesOrder>(
                  segments: const [
                    ButtonSegment(
                        value: _SeriesOrder.publication,
                        label: Text('Publication')),
                    ButtonSegment(
                        value: _SeriesOrder.recommended,
                        label: Text('Recommended')),
                    ButtonSegment(
                        value: _SeriesOrder.chronological,
                        label: Text('Chronological')),
                  ],
                  selected: {_order},
                  onSelectionChanged: (s) => setState(() => _order = s.first),
                ),
                const SizedBox(height: 12),
                for (final entry in entries)
                  Builder(builder: (context) {
                    final ownedBook = _matchOwned(entry, owned);
                    final posLabel = entry.seriesPosition != null
                        ? '#${entry.seriesPosition}'
                        : entry.entryType;
                    return Card(
                      color: Colors.white,
                      margin: const EdgeInsets.only(bottom: 10),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16)),
                      child: ListTile(
                        leading: Checkbox(
                          value: _selectedTitles.contains(entry.title),
                          onChanged: (v) => setState(() {
                            if (v == true) {
                              _selectedTitles.add(entry.title);
                            } else {
                              _selectedTitles.remove(entry.title);
                            }
                          }),
                        ),
                        title: Text('$posLabel · ${entry.title}',
                            style: GoogleFonts.nunito(
                                fontWeight: FontWeight.w700)),
                        subtitle: Text(
                          '${entry.entryType}${entry.isUpcoming ? ' · Upcoming' : ''}${ownedBook != null ? ' · Owned (${ownedBook.status.label})' : ' · Missing'}',
                        ),
                        trailing: ownedBook != null
                            ? TextButton(
                                onPressed: () => context.push(
                                    '/book/${Uri.encodeComponent(ownedBook.id)}'),
                                child: const Text('Open'),
                              )
                            : TextButton(
                                onPressed: () => _addMissing([entry], owned),
                                child: const Text('Add'),
                              ),
                      ),
                    );
                  }),
              ],
            ),
    );
  }
}
