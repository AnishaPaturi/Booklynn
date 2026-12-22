import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:reading_sanctuary_app/core/design/booklynn_tokens.dart';
import 'package:reading_sanctuary_app/core/widgets/clay_components.dart';
import 'package:reading_sanctuary_app/features/home/presentation/widgets/reader_sidebar.dart';
import 'package:reading_sanctuary_app/features/library/theme/bookshelf_theme.dart';
import 'package:reading_sanctuary_app/shared/models/book.dart';
import 'package:reading_sanctuary_app/shared/services/providers.dart';
import 'package:reading_sanctuary_app/shared/utils/book_file_navigation.dart';

/// Screen 25 — Reading Hub (`/reading`):
/// Pure native Flutter practical workspace connecting active books, attached
/// EPUB/PDF/DOCX/TXT documents, Read Aloud narration, Highlights, Quotes, and
/// Journal without running a background 3D scene loop.
class ReadingScreen extends ConsumerStatefulWidget {
  const ReadingScreen({super.key});

  @override
  ConsumerState<ReadingScreen> createState() => _ReadingScreenState();
}

class _ReadingScreenState extends ConsumerState<ReadingScreen> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  late final ScrollController _scrollController;

  @override
  void initState() {
    super.initState();
    _scrollController = ScrollController();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  bool _hasReadableDoc(Book book) =>
      book.files.any((f) => !f.format.isAudio);

  bool _hasAudio(Book book) => book.files.any((f) => f.format.isAudio);

  void _openReadAloud(Book book) {
    final docFile = book.files.where((f) => !f.format.isAudio).firstOrNull;
    if (docFile == null) {
      context.push('/book/${Uri.encodeComponent(book.id)}');
      return;
    }
    context.pushNamed(
      'readAloud',
      pathParameters: {'bookId': book.id},
      queryParameters: {
        'file': docFile.id,
        'title': book.title,
        'format': docFile.format.name.toUpperCase(),
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = BooklynnPalette.of(context);
    final booksAsync = ref.watch(booksProvider);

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
                    activeRoute: '/reading',
                    onItemTapped: () => Navigator.of(context).pop(),
                  ),
                ),
          body: Container(
            decoration: BoxDecoration(gradient: palette.backgroundGradient),
            child: SafeArea(
              bottom: false,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (isWide) const ReaderSidebar(activeRoute: '/reading'),
                  Expanded(
                    child: booksAsync.when(
                      loading: () => Center(
                        child: CircularProgressIndicator(color: palette.accent),
                      ),
                      error: (e, _) => Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.cloud_off_rounded,
                                  size: 44, color: palette.error),
                              const SizedBox(height: 12),
                              Text(
                                'Failed to load reading workspace',
                                style: BooklynnTypography.display(context,
                                    size: 18),
                              ),
                              const SizedBox(height: 10),
                              FilledButton(
                                onPressed: () => ref.invalidate(booksProvider),
                                child: const Text('Retry'),
                              ),
                            ],
                          ),
                        ),
                      ),
                      data: (books) {
                        final activeBooks = books
                            .where((b) =>
                                b.status == ReadingStatus.currentlyReading)
                            .toList()
                          ..sort((a, b) => (b.lastOpenedAt ?? b.addedAt)
                              .compareTo(a.lastOpenedAt ?? a.addedAt));
                        final completedBooks = books
                            .where((b) => b.status == ReadingStatus.completed)
                            .toList();
                        final docAttachedCount =
                            books.where(_hasReadableDoc).length;

                        return SingleChildScrollView(
                          controller: _scrollController,
                          padding: const EdgeInsets.fromLTRB(20, 14, 20, 96),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _buildHeader(context, palette, isWide),
                              const SizedBox(height: 14),
                              if (activeBooks.isEmpty)
                                _buildEmptyReadingState(context, palette, books)
                              else ...[
                                _buildHeroCard(
                                    context, palette, activeBooks.first),
                                const SizedBox(height: 12),
                                _buildHeroButtons(
                                    context, palette, activeBooks.first),
                              ],
                              const SizedBox(height: 22),
                              _buildWorkspaceLinks(
                                context,
                                palette,
                                docAttachedCount: docAttachedCount,
                              ),
                              const SizedBox(height: 24),
                              Text(
                                'Currently Reading (${activeBooks.length})',
                                style:
                                    BooklynnTypography.display(context, size: 18),
                              ),
                              const SizedBox(height: 12),
                              _buildReadingList(
                                context,
                                palette,
                                activeBooks.length > 1
                                    ? activeBooks.skip(1).toList()
                                    : activeBooks,
                              ),
                              const SizedBox(height: 24),
                              Text(
                                'Recently Completed',
                                style:
                                    BooklynnTypography.display(context, size: 18),
                              ),
                              const SizedBox(height: 12),
                              _buildRecentlyFinished(context, palette, completedBooks),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
          bottomNavigationBar: ShellNavigation.present(context) || isWide
              ? null
              : const SafeArea(
                  top: false,
                  child: ClayBottomNav(activeRoute: '/reading'),
                ),
        );
      },
    );
  }

  Widget _buildHeader(
    BuildContext context,
    BooklynnPalette palette,
    bool isWide,
  ) {
    return Row(
      children: [
        if (!isWide) ...[
          IconButton(
            icon: Icon(Icons.menu_rounded, color: palette.ink, size: 24),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
            onPressed: () => _scaffoldKey.currentState?.openDrawer(),
          ),
          const SizedBox(width: 8),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Reading Hub',
                overflow: TextOverflow.ellipsis,
                style: BooklynnTypography.display(context, size: 23),
              ),
              Text(
                'Continue documents, Read Aloud, and saved annotations',
                style: BooklynnTypography.body(context, size: 12.5),
              ),
            ],
          ),
        ),
        IconButton(
          tooltip: 'Import Reading Document',
          onPressed: () => context.push('/library/add'),
          icon: Icon(Icons.add_circle_outline_rounded, color: palette.accent),
        ),
      ],
    );
  }

  Widget _buildEmptyReadingState(
    BuildContext context,
    BooklynnPalette palette,
    List<Book> allBooks,
  ) {
    return ClayCard(
      padding: const EdgeInsets.all(22),
      child: Column(
        children: [
          Icon(Icons.auto_stories_rounded, size: 48, color: palette.accent),
          const SizedBox(height: 10),
          Text(
            allBooks.isEmpty
                ? 'Your reading workspace is ready'
                : 'No books currently in progress',
            textAlign: TextAlign.center,
            style: BooklynnTypography.display(context, size: 18),
          ),
          const SizedBox(height: 6),
          Text(
            allBooks.isEmpty
                ? 'Import an EPUB, PDF, DOCX, or TXT file or pick a book from your library.'
                : 'Start a title from Want to Read or attach a document in your Library.',
            textAlign: TextAlign.center,
            style: BooklynnTypography.body(context, size: 13),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [
              FilledButton.icon(
                onPressed: () => context.push('/library/add'),
                icon: const Icon(Icons.upload_file_rounded, size: 18),
                label: const Text('Import Document'),
              ),
              OutlinedButton.icon(
                onPressed: () => context.go('/library'),
                icon: const Icon(Icons.library_books_rounded, size: 18),
                label: const Text('Browse Library'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildHeroCard(
    BuildContext context,
    BooklynnPalette palette,
    Book book,
  ) {
    final progressPct = (book.progress * 100).round().clamp(0, 100);
    final bookPalette = BookshelfTheme.paletteForId(book.id);
    final hasDoc = _hasReadableDoc(book);
    final hasAudio = _hasAudio(book);

    return ClayCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ClayBookMini(
                book: book,
                title: book.title,
                color: bookPalette.base,
                width: 68,
                height: 98,
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: hasDoc
                            ? palette.accentSoft
                            : palette.warmGold.withValues(alpha: 0.20),
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Text(
                        hasDoc
                            ? 'Document ready'
                            : hasAudio
                                ? 'Audiobook only'
                                : 'No readable file attached',
                        style: GoogleFonts.inter(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: hasDoc ? palette.accentDeep : palette.ink,
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      book.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: BooklynnTypography.display(context, size: 18),
                    ),
                    Text(
                      book.author.isEmpty ? 'Library Book' : book.author,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: BooklynnTypography.body(context, size: 13),
                    ),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: LinearProgressIndicator(
                        value: progressPct / 100.0,
                        minHeight: 7,
                        backgroundColor: palette.accentSoft,
                        valueColor: AlwaysStoppedAnimation<Color>(palette.accent),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      book.pages > 0
                          ? 'Page ${(book.progress * book.pages).round()}/${book.pages} · $progressPct%'
                          : '$progressPct% Completed',
                      style: BooklynnTypography.label(context, size: 12),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildHeroButtons(
    BuildContext context,
    BooklynnPalette palette,
    Book book,
  ) {
    final hasDoc = _hasReadableDoc(book);
    final hasAudio = _hasAudio(book);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 48,
          child: FilledButton.icon(
            onPressed: hasDoc
                ? () => openBookDocument(context, book)
                : () => context.push('/book/${Uri.encodeComponent(book.id)}'),
            icon: Icon(
              hasDoc ? Icons.auto_stories_rounded : Icons.attach_file_rounded,
              size: 19,
            ),
            label: Text(hasDoc ? 'Continue Reading' : 'Attach EPUB / PDF'),
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (hasDoc)
              OutlinedButton.icon(
                onPressed: () => _openReadAloud(book),
                icon: const Icon(Icons.record_voice_over_rounded, size: 17),
                label: const Text('Read Aloud'),
              ),
            if (hasAudio)
              OutlinedButton.icon(
                onPressed: () => openBookAudio(context, book),
                icon: const Icon(Icons.headphones_rounded, size: 17),
                label: const Text('Listen Audiobook'),
              ),
            OutlinedButton.icon(
              onPressed: () =>
                  context.push('/book/${Uri.encodeComponent(book.id)}'),
              icon: const Icon(Icons.menu_book_rounded, size: 17),
              label: const Text('Book Details & Notes'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildWorkspaceLinks(
    BuildContext context,
    BooklynnPalette palette, {
    required int docAttachedCount,
  }) {
    final items = [
      (
        icon: Icons.format_quote_rounded,
        title: 'Highlights',
        subtitle: 'Saved passages',
        route: '/highlights',
      ),
      (
        icon: Icons.auto_awesome_rounded,
        title: 'Favorite Quotes',
        subtitle: 'Curated lines',
        route: '/quotes',
      ),
      (
        icon: Icons.book_rounded,
        title: 'Journal',
        subtitle: 'Reflected notes',
        route: '/journal',
      ),
      (
        icon: Icons.library_add_rounded,
        title: 'Documents',
        subtitle: '$docAttachedCount file(s)',
        route: '/library',
      ),
    ];

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 2.35,
      ),
      itemCount: items.length,
      itemBuilder: (context, idx) {
        final item = items[idx];
        return ClayCard(
          onTap: () => context.push(item.route),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: palette.accentSoft,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(item.icon, size: 18, color: palette.accentDeep),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      item.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: BooklynnTypography.label(context, size: 13),
                    ),
                    Text(
                      item.subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: BooklynnTypography.body(context, size: 11.5),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildReadingList(
    BuildContext context,
    BooklynnPalette palette,
    List<Book> books,
  ) {
    if (books.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Text(
          'No other books currently active.',
          style: BooklynnTypography.body(context, size: 13),
        ),
      );
    }
    return ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: books.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final b = books[index];
        final bookPalette = BookshelfTheme.paletteForId(b.id);
        final pct = (b.progress * 100).round().clamp(0, 100);
        final hasDoc = _hasReadableDoc(b);

        return ClayCard(
          onTap: () => context.push('/book/${Uri.encodeComponent(b.id)}'),
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              ClayBookMini(
                book: b,
                title: b.title,
                color: bookPalette.base,
                width: 50,
                height: 70,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      b.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: BooklynnTypography.label(context, size: 14.5),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$pct% Read · ${hasDoc ? "Document ready" : "Metadata only"}',
                      style: BooklynnTypography.body(context, size: 12),
                    ),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: pct / 100.0,
                        minHeight: 5,
                        backgroundColor: palette.accentSoft,
                        valueColor:
                            AlwaysStoppedAnimation<Color>(palette.accent),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.tonal(
                onPressed: hasDoc
                    ? () => openBookDocument(context, b)
                    : () => context.push('/book/${Uri.encodeComponent(b.id)}'),
                child: Text(hasDoc ? 'Resume' : 'Attach'),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildRecentlyFinished(
    BuildContext context,
    BooklynnPalette palette,
    List<Book> books,
  ) {
    if (books.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Text(
          'No completed books yet.',
          style: BooklynnTypography.body(context, size: 13),
        ),
      );
    }
    return SizedBox(
      height: 108,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        itemCount: books.length,
        separatorBuilder: (_, __) => const SizedBox(width: 14),
        itemBuilder: (context, index) {
          final b = books[index];
          final bookPalette = BookshelfTheme.paletteForId(b.id);
          return ClayBookMini(
            book: b,
            title: b.title,
            color: bookPalette.base,
            width: 66,
            height: 92,
            hasCheck: true,
            onTap: () => context.push('/book/${Uri.encodeComponent(b.id)}'),
          );
        },
      ),
    );
  }
}
