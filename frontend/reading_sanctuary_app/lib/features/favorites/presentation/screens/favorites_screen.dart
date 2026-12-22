import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:reading_sanctuary_app/core/widgets/book_cover.dart';
import 'package:reading_sanctuary_app/core/widgets/clay_components.dart';
import 'package:reading_sanctuary_app/shared/models/book.dart';
import 'package:reading_sanctuary_app/shared/services/providers.dart';
import 'package:reading_sanctuary_app/features/home/presentation/widgets/reader_sidebar.dart';
import 'package:reading_sanctuary_app/features/library/theme/bookshelf_theme.dart';
import 'package:reading_sanctuary_app/features/library/widgets/clay_decorations.dart';

class FavoritesScreen extends ConsumerStatefulWidget {
  const FavoritesScreen({super.key});

  @override
  ConsumerState<FavoritesScreen> createState() => _FavoritesScreenState();
}

class _FavoritesScreenState extends ConsumerState<FavoritesScreen> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  int _viewMode = 0; // 0: Books, 1: Authors, 2: Folders & Quick Access

  @override
  Widget build(BuildContext context) {
    final booksAsync = ref.watch(booksProvider);

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 850;

        return Scaffold(
          key: _scaffoldKey,
          backgroundColor: ClayColors.background,
          extendBody: true,
          drawer: isWide
              ? null
              : Drawer(
                  width: 220,
                  backgroundColor: Colors.transparent,
                  elevation: 0,
                  child: ReaderSidebar(
                    width: 220,
                    activeRoute: '/favorites',
                    onItemTapped: () => Navigator.of(context).pop(),
                  ),
                ),
          bottomNavigationBar: ShellNavigation.present(context) || isWide
              ? null
              : const SafeArea(
                  top: false,
                  child: ClayBottomNav(activeRoute: '/favorites'),
                ),
          body: Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0xFFF6F3FC),
                  Color(0xFFF1ECFA),
                  Color(0xFFEBE4F8),
                ],
              ),
            ),
            child: SafeArea(
              bottom: false,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (isWide) const ReaderSidebar(activeRoute: '/favorites'),
                  Expanded(
                    child: Stack(
                      children: [
                        // Background sparkles
                        const Positioned(
                          bottom: 92,
                          right: 26,
                          child: IgnorePointer(
                            child: ClaySparkleStar(size: 24),
                          ),
                        ),
                        const Positioned(
                          bottom: 36,
                          right: 18,
                          child: IgnorePointer(
                            child: ClaySparkleStar(size: 30),
                          ),
                        ),

                        Column(
                          children: [
                            // Header Bar
                            Padding(
                              padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
                              child: _buildHeader(isWide),
                            ),

                            // Segmented Tabs: [ Books | Authors | Folders ]
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 20,
                                vertical: 8,
                              ),
                              child: _buildSegmentedTabs(),
                            ),

                            // Content
                            Expanded(
                              child: booksAsync.when(
                                loading: () => const Center(
                                  child: CircularProgressIndicator(
                                    color: ClayColors.primaryPurple,
                                  ),
                                ),
                                error: (e, _) => Center(
                                  child: Text(
                                    'Failed to load favorites',
                                    style: GoogleFonts.inter(),
                                  ),
                                ),
                                data: (books) {
                                  if (_viewMode == 0) {
                                    return _buildBooksTab(books, isWide);
                                  } else if (_viewMode == 1) {
                                    return _buildAuthorsTab(books, isWide);
                                  } else {
                                    return _buildFoldersTab(books, isWide);
                                  }
                                },
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildHeader(bool isWide) {
    return Row(
      children: [
        if (!isWide) ...[
          IconButton(
            icon: const Icon(Icons.menu_rounded,
                color: ClayColors.deepPurple, size: 24),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
            onPressed: () => _scaffoldKey.currentState?.openDrawer(),
          ),
          const SizedBox(width: 8),
        ],
        Expanded(
          child: Text(
            _viewMode == 2 ? 'Favorites' : 'My Favorites',
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.inter(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: ClayColors.textDark,
            ),
          ),
        ),
        IconButton(
          icon: const Icon(Icons.search_rounded,
              color: ClayColors.deepPurple, size: 22),
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(),
          onPressed: () => context.go('/discover'),
        ),
        const SizedBox(width: 10),
        IconButton(
          icon: const Icon(Icons.tune_rounded,
              color: ClayColors.deepPurple, size: 22),
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(),
          onPressed: () => context.go('/library'),
        ),
      ],
    );
  }

  Widget _buildSegmentedTabs() {
    return Container(
      height: 44,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFFE7DFFA),
            Color(0xFFDAD0F4),
          ],
        ),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.75),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF8C7AB8).withValues(alpha: 0.16),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      padding: const EdgeInsets.all(4),
      child: Row(
        children: [
          Expanded(child: _tabButton('Books', 0)),
          Expanded(child: _tabButton('Authors', 1)),
          Expanded(child: _tabButton('Folders', 2)),
        ],
      ),
    );
  }

  Widget _tabButton(String label, int index) {
    final active = _viewMode == index;
    return GestureDetector(
      onTap: () => setState(() => _viewMode = index),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        decoration: BoxDecoration(
          gradient: active
              ? const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0xFF6B58D6),
                    Color(0xFF5441BF),
                  ],
                )
              : null,
          borderRadius: BorderRadius.circular(999),
          boxShadow: active
              ? [
                  BoxShadow(
                    color: const Color(0xFF5441BF).withValues(alpha: 0.35),
                    blurRadius: 8,
                    offset: const Offset(0, 3),
                  ),
                ]
              : null,
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: GoogleFonts.inter(
            fontSize: 13.5,
            fontWeight: active ? FontWeight.w700 : FontWeight.w600,
            color: active ? Colors.white : const Color(0xFF6B558F),
          ),
        ),
      ),
    );
  }

  Widget _buildBooksTab(List<Book> books, bool isWide) {
    // Show top favorites
    final favBooks = books.where((b) => b.isFavorite).toList();

    if (favBooks.isEmpty) {
      return Center(
        child: Padding(
          padding: EdgeInsets.fromLTRB(32, 32, 32, isWide ? 32 : 108),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.favorite_border_rounded,
                size: 54,
                color: ClayColors.coral,
              ),
              const SizedBox(height: 14),
              Text(
                'No favorite books yet',
                style: GoogleFonts.inter(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: ClayColors.textDark,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Books you rate highly or finish will appear here.',
                textAlign: TextAlign.center,
                style: GoogleFonts.inter(
                  fontSize: 13,
                  color: ClayColors.textMuted,
                ),
              ),
              const SizedBox(height: 20),
              _buildExploreLibraryButton(),
            ],
          ),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, box) {
        final width = box.maxWidth;
        final crossAxisCount = width >= 1100
            ? 4
            : width >= 720
                ? 3
                : 2;

        return CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(
            parent: BouncingScrollPhysics(),
          ),
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
              sliver: SliverGrid(
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: crossAxisCount,
                  crossAxisSpacing: 14,
                  mainAxisSpacing: 14,
                  childAspectRatio: 1.04,
                ),
                delegate: SliverChildBuilderDelegate(
                  (context, index) {
                    final book = favBooks[index];
                    return _FavoriteCoverCard(
                      book: book,
                      onTap: () => context.push('/book/${book.id}'),
                    );
                  },
                  childCount: favBooks.length,
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  20,
                  22,
                  20,
                  isWide ? 36 : 104,
                ),
                child: Center(child: _buildExploreLibraryButton()),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildExploreLibraryButton() {
    return GestureDetector(
      onTap: () => context.go('/library'),
      child: Container(
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: 28),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color(0xFF6B58D6),
              Color(0xFF5441BF),
            ],
          ),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.3),
            width: 1.0,
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF5441BF).withValues(alpha: 0.36),
              blurRadius: 14,
              offset: const Offset(0, 6),
            ),
            BoxShadow(
              color: Colors.white.withValues(alpha: 0.35),
              blurRadius: 2,
              offset: const Offset(0, -1),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              'Explore Library',
              style: GoogleFonts.inter(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAuthorsTab(List<Book> books, bool isWide) {
    final Map<String, int> authorCounts = {};
    for (final b in books) {
      final a = b.author.trim();
      if (a.isNotEmpty &&
          a.toLowerCase() != 'unknown author' &&
          a.toLowerCase() != 'community author') {
        authorCounts[a] = (authorCounts[a] ?? 0) + 1;
      }
    }
    final authors = authorCounts.entries
        .map((e) => {'name': e.key, 'books': e.value})
        .toList()
      ..sort((a, b) => (b['books'] as int).compareTo(a['books'] as int));

    if (authors.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.person_outline_rounded,
                  size: 54, color: ClayColors.primaryPurple),
              const SizedBox(height: 14),
              Text(
                'No favorite authors yet',
                style: GoogleFonts.inter(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: ClayColors.textDark,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Authors from your library will appear here.',
                textAlign: TextAlign.center,
                style: GoogleFonts.inter(
                    fontSize: 13, color: ClayColors.textMuted),
              ),
            ],
          ),
        ),
      );
    }

    return ListView.separated(
      padding: EdgeInsets.fromLTRB(20, 8, 20, isWide ? 24 : 104),
      physics:
          const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
      itemCount: authors.length,
      separatorBuilder: (_, __) => const SizedBox(height: 14),
      itemBuilder: (context, index) {
        final a = authors[index];
        return ClayCard(
          child: Row(
            children: [
              Container(
                width: 50,
                height: 50,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: Color(0xFFE5D7FA),
                ),
                child: const Icon(Icons.person_rounded,
                    color: ClayColors.primaryPurple, size: 28),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      a['name'] as String,
                      style: GoogleFonts.inter(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: ClayColors.textDark,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${a['books']} books in favorites',
                      style: GoogleFonts.inter(
                        fontSize: 12.5,
                        color: ClayColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              const ClayHeartButton(initialFav: true),
            ],
          ),
        );
      },
    );
  }

  Widget _buildFoldersTab(List<Book> books, bool isWide) {
    return SingleChildScrollView(
      physics:
          const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
      padding: EdgeInsets.fromLTRB(20, 4, 20, isWide ? 28 : 104),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Favorite Folders header
          Text(
            'Favorite Folders',
            style: GoogleFonts.inter(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: ClayColors.textDark,
            ),
          ),
          const SizedBox(height: 12),

          // 2x2 Grid of Clay Tiles
          Row(
            children: [
              Expanded(
                child: ClayTile(
                  title: 'Currently\nReading',
                  color: ClayColors.lavender,
                  icon: Icons.menu_book_rounded,
                  height: 82,
                  onTap: () => context.go('/reading'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ClayTile(
                  title: 'Must\nRead',
                  color: ClayColors.peach,
                  icon: Icons.star_rounded,
                  height: 82,
                  onTap: () => context.go('/library'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: ClayTile(
                  title: 'Want to\nBuy',
                  color: ClayColors.coral,
                  icon: Icons.shopping_cart_rounded,
                  height: 82,
                  onTap: () => context.go('/library'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ClayTile(
                  title: 'Audiobooks',
                  color: ClayColors.mint,
                  icon: Icons.headphones_rounded,
                  height: 82,
                  onTap: () => context.go('/reading'),
                ),
              ),
            ],
          ),

          const SizedBox(height: 24),

          // Quick Access
          Text(
            'Quick Access',
            style: GoogleFonts.inter(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: ClayColors.textDark,
            ),
          ),
          const SizedBox(height: 14),

          if (books.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Text(
                'No books added for quick access yet.',
                style: GoogleFonts.inter(
                    fontSize: 13, color: ClayColors.textMuted),
              ),
            )
          else
            SizedBox(
              height: 104,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                itemCount: books.take(4).length,
                separatorBuilder: (_, __) => const SizedBox(width: 14),
                itemBuilder: (context, index) {
                  final b = books[index];
                  final palette = BookshelfTheme.paletteForId(b.id);
                  return ClayBookMini(
                    book: b,
                    title: b.title,
                    color: palette.base,
                    hasHeart: index % 2 == 0,
                    hasStar: index % 2 != 0,
                    onTap: () => context.push('/book/${b.id}'),
                  );
                },
              ),
            ),

          const SizedBox(height: 24),

          // "Want to organize?" Banner
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            decoration: BoxDecoration(
              color: ClayColors.darkNavy,
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.2),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Want to organize?',
                    style: GoogleFonts.inter(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ),
                ClayPillButton(
                  text: 'Create Folder +',
                  color: ClayColors.peach,
                  textColor: const Color(0xFF3B2356),
                  onTap: () {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                          content: Text('Create Folder dialog opened')),
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FavoriteCoverCard extends StatelessWidget {
  final Book book;
  final VoidCallback onTap;

  const _FavoriteCoverCard({
    required this.book,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color(0xFFFFFFFF),
              Color(0xFFF6F2FC),
            ],
          ),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.94),
            width: 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF6C5CE7).withValues(alpha: 0.12),
              blurRadius: 14,
              offset: const Offset(0, 6),
            ),
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 4,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Center(
          child: BookCover(
            book: book,
            borderRadius: 6,
            elevation: 6,
            aspectRatio: 2 / 3,
          ),
        ),
      ),
    );
  }
}
