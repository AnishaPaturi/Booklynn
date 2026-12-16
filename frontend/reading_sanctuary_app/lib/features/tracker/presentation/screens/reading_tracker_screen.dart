import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import '../../../../core/design/booklynn_tokens.dart';
import '../../../../core/widgets/clay_components.dart';
import '../../../../shared/models/book.dart';
import '../../../../shared/services/providers.dart';
import '../../../../shared/utils/book_file_navigation.dart';
import '../../../bookshelf/presentation/widgets/book_inspection_overlay.dart';
import '../../../dnf/screens/dnf_cinematic_screen.dart';
import '../../../library/theme/bookshelf_theme.dart';
import 'favorite_quotes_screen.dart';
import 'saved_highlights_screen.dart';

/// Shared 2D collection hub implementing Screens 18–21 (`Currently Reading`,
/// `Want to Read / TBR`, `Completed Books`, and `Did Not Finish`), while
/// preserving routing for `isHighlightsMode` / `isQuotesMode`.
class ReadingTrackerScreen extends ConsumerStatefulWidget {
  final String title;
  final ReadingStatus? statusFilter;
  final bool isHighlightsMode;
  final bool isQuotesMode;

  const ReadingTrackerScreen({
    super.key,
    required this.title,
    this.statusFilter,
    this.isHighlightsMode = false,
    this.isQuotesMode = false,
  });

  @override
  ConsumerState<ReadingTrackerScreen> createState() =>
      _ReadingTrackerScreenState();
}

class _ReadingTrackerScreenState extends ConsumerState<ReadingTrackerScreen> {
  String? _inspectedBookId;
  int? _selectedYear;
  bool _busyTransition = false;

  List<Book> _filterBooks(List<Book> allBooks) {
    final filter = widget.statusFilter;
    if (filter == null) return allBooks;

    if (filter == ReadingStatus.wantToRead || filter == ReadingStatus.toRead) {
      return allBooks
          .where((b) =>
              b.status == ReadingStatus.wantToRead ||
              b.status == ReadingStatus.toRead)
          .toList();
    }

    if (filter == ReadingStatus.completed) {
      final completed =
          allBooks.where((b) => b.status == ReadingStatus.completed).toList();
      if (_selectedYear == null) return completed;
      return completed.where((b) {
        final primaryYear = b.completionDate?.year;
        final rereadYears = b.rereadCompletions.map((d) => d.year);
        return primaryYear == _selectedYear || rereadYears.contains(_selectedYear);
      }).toList();
    }

    return allBooks.where((b) => b.status == filter).toList();
  }

  List<int> _availableCompletionYears(List<Book> allBooks) {
    final years = <int>{};
    for (final b in allBooks.where((b) => b.status == ReadingStatus.completed)) {
      if (b.completionDate != null) years.add(b.completionDate!.year);
      for (final d in b.rereadCompletions) {
        years.add(d.year);
      }
    }
    final sorted = years.toList()..sort((a, b) => b.compareTo(a));
    return sorted;
  }

  Future<void> _transitionBookStatus(
    Book book,
    ReadingStatus target, {
    required String confirmationMessage,
    bool openAfter = false,
  }) async {
    if (_busyTransition) return;
    setState(() => _busyTransition = true);
    try {
      await ref.read(booksProvider.notifier).setStatus(book.id, target);
      if (!mounted) return;
      setState(() => _inspectedBookId = null);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(confirmationMessage),
          behavior: SnackBarBehavior.floating,
        ),
      );
      if (openAfter && book.files.any((f) => !f.format.isAudio)) {
        await openBookDocument(context, book);
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not update "${book.title}": $e'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _busyTransition = false);
    }
  }

  void _inspectBook(Book book) {
    setState(() => _inspectedBookId = book.id);
  }

  void _closeInspection() {
    setState(() => _inspectedBookId = null);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.isHighlightsMode) {
      return const SavedHighlightsScreen();
    }
    if (widget.isQuotesMode) {
      return const FavoriteQuotesScreen();
    }

    final palette = BooklynnPalette.of(context);
    final allBooks = ref.watch(booksProvider).valueOrNull ?? const [];
    final books = _filterBooks(allBooks);
    final years = widget.statusFilter == ReadingStatus.completed
        ? _availableCompletionYears(allBooks)
        : const <int>[];

    final inspectedBook = _inspectedBookId == null
        ? null
        : books.where((b) => b.id == _inspectedBookId).firstOrNull;

    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          _TrackerListView(
            palette: palette,
            title: widget.title,
            statusFilter: widget.statusFilter,
            books: books,
            onInspect: _inspectBook,
            onTriggerDnf: (b) => DnfCinematicScreen.trigger(context, book: b),
          ),
          SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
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
                        IconButton(
                          tooltip: 'Back',
                          icon: const Icon(
                            Icons.arrow_back_ios_new_rounded,
                            size: 19,
                          ),
                          onPressed: () => context.canPop()
                              ? context.pop()
                              : context.go('/home'),
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                widget.title,
                                style: BooklynnTypography.display(
                                  context,
                                  size: 19,
                                ),
                              ),
                              Text(
                                '${books.length} book(s)',
                                style: BooklynnTypography.body(
                                  context,
                                  size: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (years.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: SizedBox(
                      height: 40,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        children: [
                          ChoiceChip(
                            label: const Text('All Years'),
                            selected: _selectedYear == null,
                            onSelected: (_) =>
                                setState(() => _selectedYear = null),
                          ),
                          ...years.map((y) => Padding(
                                padding: const EdgeInsets.only(left: 6),
                                child: ChoiceChip(
                                  label: Text('$y'),
                                  selected: _selectedYear == y,
                                  onSelected: (_) =>
                                      setState(() => _selectedYear = y),
                                ),
                              )),
                        ],
                      ),
                    ),
                  ),
                const Spacer(),
                if (inspectedBook != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                    child: BookInspectionOverlay(
                      book: inspectedBook,
                      onClose: _closeInspection,
                      extraAction: _buildCollectionAction(inspectedBook),
                    ),
                  )
                else if (books.isEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 0, 18, 22),
                    child: _EmptyCollectionBanner(
                      palette: palette,
                      statusFilter: widget.statusFilter,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget? _buildCollectionAction(Book book) {
    final filter = widget.statusFilter;
    if (filter == ReadingStatus.wantToRead || filter == ReadingStatus.toRead) {
      return FilledButton.icon(
        onPressed: _busyTransition
            ? null
            : () => _transitionBookStatus(
                  book,
                  ReadingStatus.currentlyReading,
                  confirmationMessage:
                      'Started reading "${book.title}". Moved to Currently Reading.',
                ),
        icon: const Icon(Icons.play_arrow_rounded, size: 17),
        label: const Text('Start Reading'),
      );
    }
    if (filter == ReadingStatus.completed) {
      return FilledButton.icon(
        onPressed: _busyTransition
            ? null
            : () => _transitionBookStatus(
                  book,
                  ReadingStatus.currentlyReading,
                  confirmationMessage:
                      'Started rereading "${book.title}". Completion history preserved.',
                ),
        icon: const Icon(Icons.replay_rounded, size: 17),
        label: const Text('Start Rereading'),
      );
    }
    if (filter == ReadingStatus.dnf) {
      return FilledButton.icon(
        onPressed: _busyTransition
            ? null
            : () => _transitionBookStatus(
                  book,
                  ReadingStatus.currentlyReading,
                  confirmationMessage:
                      'Resumed "${book.title}" with previous progress preserved.',
                ),
        icon: const Icon(Icons.restart_alt_rounded, size: 17),
        label: const Text('Resume Reading'),
      );
    }
    if (filter == ReadingStatus.currentlyReading) {
      return FilledButton.icon(
        onPressed: _busyTransition
            ? null
            : () => _transitionBookStatus(
                  book,
                  ReadingStatus.completed,
                  confirmationMessage:
                      'Marked "${book.title}" as Completed.',
                ),
        icon: const Icon(Icons.check_circle_rounded, size: 17),
        label: const Text('Mark Completed'),
      );
    }
    return null;
  }
}

class _EmptyCollectionBanner extends StatelessWidget {
  const _EmptyCollectionBanner({
    required this.palette,
    required this.statusFilter,
  });

  final BooklynnPalette palette;
  final ReadingStatus? statusFilter;

  @override
  Widget build(BuildContext context) {
    final isDnf = statusFilter == ReadingStatus.dnf;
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
          Icon(
            isDnf ? Icons.auto_stories_outlined : Icons.menu_book_rounded,
            size: 42,
            color: palette.accent,
          ),
          const SizedBox(height: 8),
          Text(
            isDnf
                ? 'No paused books in your archive'
                : 'No books in this collection yet',
            textAlign: TextAlign.center,
            style: BooklynnTypography.display(context, size: 18),
          ),
          const SizedBox(height: 6),
          Text(
            isDnf
                ? 'Books you intentionally set aside will remain safely archived here with their progress intact.'
                : 'Add books from your library or discovery shelf to populate this collection.',
            textAlign: TextAlign.center,
            style: BooklynnTypography.body(context, size: 13),
          ),
          const SizedBox(height: 14),
          FilledButton(
            onPressed: () => context.go('/library'),
            child: const Text('Browse Library'),
          ),
        ],
      ),
    );
  }
}

class _TrackerListView extends StatelessWidget {
  const _TrackerListView({
    required this.palette,
    required this.title,
    required this.statusFilter,
    required this.books,
    required this.onInspect,
    required this.onTriggerDnf,
  });

  final BooklynnPalette palette;
  final String title;
  final ReadingStatus? statusFilter;
  final List<Book> books;
  final ValueChanged<Book> onInspect;
  final ValueChanged<Book> onTriggerDnf;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(gradient: palette.backgroundGradient),
      child: books.isEmpty
          ? const SizedBox.shrink()
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 128, 16, 110),
              itemCount: books.length,
              separatorBuilder: (_, __) => const SizedBox(height: 12),
              itemBuilder: (context, index) {
                final book = books[index];
                final themePalette = BookshelfTheme.paletteForId(book.id);
                final pct = (book.progress * 100).round();
                final isDnf = statusFilter == ReadingStatus.dnf ||
                    book.status == ReadingStatus.dnf;

                return ClayCard(
                  onTap: () => onInspect(book),
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      ClayBookMini(
                        book: book,
                        title: book.title,
                        color: themePalette.base,
                        width: 54,
                        height: 74,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              book.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.inter(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                color: palette.ink,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              book.author,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.inter(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w500,
                                color: palette.inkMuted,
                              ),
                            ),
                            const SizedBox(height: 8),
                            if (isDnf)
                              Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFFFECB3),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      'Stopped at $pct%',
                                      style: GoogleFonts.inter(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: const Color(0xFFB78103),
                                      ),
                                    ),
                                  ),
                                  if (book.dnfDate != null)
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFEDE7F6),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        DateFormat.MMMd().format(book.dnfDate!),
                                        style: GoogleFonts.inter(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                          color: const Color(0xFF5E35B1),
                                        ),
                                      ),
                                    ),
                                  if (book.dnfReason != null &&
                                      book.dnfReason!.isNotEmpty)
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFFBE9E7),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        book.dnfReason!,
                                        style: GoogleFonts.inter(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                          color: const Color(0xFFD84315),
                                        ),
                                      ),
                                    ),
                                ],
                              )
                            else
                              Text(
                                '$pct% completed · ${book.pages} pages',
                                style: GoogleFonts.inter(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: palette.inkMuted,
                                ),
                              ),
                          ],
                        ),
                      ),
                      if (isDnf)
                        IconButton(
                          icon: const Icon(
                            Icons.local_fire_department_rounded,
                            size: 22,
                            color: Color(0xFFFF9800),
                          ),
                          tooltip: 'View Retirement Ceremony',
                          onPressed: () => onTriggerDnf(book),
                        ),
                    ],
                  ),
                );
              },
            ),
    );
  }
}
