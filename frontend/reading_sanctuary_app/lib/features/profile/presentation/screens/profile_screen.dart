import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:reading_sanctuary_app/core/widgets/clay_components.dart';
import 'package:reading_sanctuary_app/features/analytics/application/analytics_providers.dart';
import 'package:reading_sanctuary_app/features/authentication/presentation/providers/auth_provider.dart';
import 'package:reading_sanctuary_app/features/home/presentation/widgets/discover_banner.dart';
import 'package:reading_sanctuary_app/features/home/presentation/widgets/hero_reading_banner.dart';
import 'package:reading_sanctuary_app/features/home/presentation/widgets/metric_cards_row.dart';
import 'package:reading_sanctuary_app/features/home/presentation/widgets/reader_sidebar.dart';
import 'package:reading_sanctuary_app/features/home/presentation/widgets/reading_overview_chart.dart';
import 'package:reading_sanctuary_app/features/home/presentation/widgets/recently_read_card.dart';
import 'package:reading_sanctuary_app/features/home/presentation/widgets/todays_picks_card.dart';
import 'package:reading_sanctuary_app/features/home/presentation/widgets/top_genres_chart.dart';
import 'package:reading_sanctuary_app/features/reader/presentation/providers/reader_provider.dart';
import 'package:reading_sanctuary_app/shared/models/book.dart';
import 'package:reading_sanctuary_app/shared/services/providers.dart';

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  int _activeTab = 0; // 0: Overview, 1: Shelves & Settings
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

  String _computeReaderRank(List<Book> books) {
    final completed =
        books.where((b) => b.status == ReadingStatus.completed).length;
    if (completed >= 10) return 'Grand Archivist';
    if (completed >= 5) return 'Avid Reader';
    return 'Book Lover';
  }

  @override
  Widget build(BuildContext context) {
    final userName = ref.watch(userDisplayNameProvider);
    final isBoy = ref.watch(userGenderProvider) == 'boy';
    final avatarAsset = ref.watch(userAvatarAssetProvider);

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 850;
        final contentWidth =
            isWide ? constraints.maxWidth - 260 : constraints.maxWidth - 40;
        final useTwoColumns = contentWidth >= 640;

        return Scaffold(
          key: _scaffoldKey,
          backgroundColor: const Color(0xFFF4F0FA),
          drawer: isWide
              ? null
              : Drawer(
                  width: 220,
                  backgroundColor: Colors.transparent,
                  elevation: 0,
                  child: ReaderSidebar(
                    width: 220,
                    activeRoute: '/profile',
                    onItemTapped: () => Navigator.of(context).pop(),
                  ),
                ),
          body: Stack(
            children: [
              // Soft pastel lavender gradient canvas
              Positioned.fill(
                child: Container(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Color(0xFFF5F0FD),
                        Color(0xFFEEE6FA),
                        Color(0xFFEAE1F9),
                      ],
                    ),
                  ),
                ),
              ),

              // Decorative pastel 4-point sparkles
              const Positioned.fill(
                child: IgnorePointer(
                  child: _ProfileSparkles(),
                ),
              ),

              SafeArea(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (isWide) const ReaderSidebar(activeRoute: '/profile'),
                    Expanded(
                      child: Column(
                        children: [
                          // 3D Clay Header Bar
                          Padding(
                            padding: const EdgeInsets.fromLTRB(20, 12, 20, 10),
                            child: _buildHeader(userName, isWide),
                          ),

                          // 3D Clay Segmented Tabs: [ Overview | Shelves & Settings ]
                          Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 20, vertical: 4),
                            child: _buildTabs(),
                          ),

                          // Main Scrollable Area
                          Expanded(
                            child: Scrollbar(
                              controller: _scrollController,
                              thumbVisibility: isWide,
                              child: SingleChildScrollView(
                                controller: _scrollController,
                                physics: const AlwaysScrollableScrollPhysics(
                                  parent: BouncingScrollPhysics(),
                                ),
                                padding: EdgeInsets.fromLTRB(
                                  20,
                                  12,
                                  20,
                                  isWide ? 24 : 32,
                                ),
                                child: _activeTab == 0
                                    ? _buildProfileTab(
                                        userName,
                                        useTwoColumns: useTwoColumns,
                                        avatarAsset: avatarAsset,
                                        isBoy: isBoy,
                                      )
                                    : _buildLibraryTab(userName),
                              ),
                            ),
                          ),

                          // Mobile Bottom Nav
                          if (!isWide)
                            const ClayBottomNav(activeRoute: '/profile'),
                        ],
                      ),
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

  Widget _buildHeader(String userName, bool isWide) {
    return Row(
      children: [
        if (!isWide) ...[
          GestureDetector(
            onTap: () => _scaffoldKey.currentState?.openDrawer(),
            child: Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color(0xFFFFFFFF),
                    Color(0xFFEDE6FA),
                    Color(0xFFDAD0F2),
                  ],
                ),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.92),
                  width: 1.2,
                ),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF8C7AB8).withValues(alpha: 0.25),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: const Icon(
                Icons.menu_rounded,
                color: Color(0xFF4F3486),
                size: 22,
              ),
            ),
          ),
          const SizedBox(width: 12),
        ],
        Expanded(
          child: Text(
            _activeTab == 0 ? 'My Profile' : "$userName's Library",
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.inter(
              fontSize: 22,
              fontWeight: FontWeight.w900,
              color: const Color(0xFF281948),
              letterSpacing: -0.3,
            ),
          ),
        ),
        GestureDetector(
          onTap: () => GoRouter.maybeOf(context)?.go('/settings'),
          child: Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xFFEDE6FA),
                  Color(0xFFD6C8F2),
                  Color(0xFFC5B4E8),
                ],
              ),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.85),
                width: 1.2,
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF8C7AB8).withValues(alpha: 0.25),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: const Icon(
              Icons.settings_rounded,
              color: Color(0xFF4F3486),
              size: 21,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildTabs() {
    return Container(
      height: 46,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFFE7DFF8),
            Color(0xFFDAD0F3),
          ],
        ),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.75),
          width: 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF8C7AB8).withValues(alpha: 0.18),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      padding: const EdgeInsets.all(4),
      child: Row(
        children: [
          Expanded(
            child: GestureDetector(
              onTap: () {
                setState(() => _activeTab = 0);
                if (_scrollController.hasClients) {
                  _scrollController.jumpTo(0);
                }
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(999),
                  gradient: _activeTab == 0
                      ? const LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Color(0xFF5D429E),
                            Color(0xFF3E2771),
                          ],
                        )
                      : null,
                  boxShadow: _activeTab == 0
                      ? [
                          BoxShadow(
                            color:
                                const Color(0xFF3E2771).withValues(alpha: 0.35),
                            blurRadius: 8,
                            offset: const Offset(0, 3),
                          ),
                        ]
                      : null,
                ),
                alignment: Alignment.center,
                child: Text(
                  'Overview',
                  style: GoogleFonts.inter(
                    fontSize: 13.5,
                    fontWeight:
                        _activeTab == 0 ? FontWeight.w700 : FontWeight.w500,
                    color: _activeTab == 0
                        ? Colors.white
                        : const Color(0xFF5A4882),
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: GestureDetector(
              onTap: () {
                setState(() => _activeTab = 1);
                if (_scrollController.hasClients) {
                  _scrollController.jumpTo(0);
                }
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(999),
                  gradient: _activeTab == 1
                      ? const LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Color(0xFF5D429E),
                            Color(0xFF3E2771),
                          ],
                        )
                      : null,
                  boxShadow: _activeTab == 1
                      ? [
                          BoxShadow(
                            color:
                                const Color(0xFF3E2771).withValues(alpha: 0.35),
                            blurRadius: 8,
                            offset: const Offset(0, 3),
                          ),
                        ]
                      : null,
                ),
                alignment: Alignment.center,
                child: Text(
                  'Shelves & Settings',
                  style: GoogleFonts.inter(
                    fontSize: 13.5,
                    fontWeight:
                        _activeTab == 1 ? FontWeight.w700 : FontWeight.w500,
                    color: _activeTab == 1
                        ? Colors.white
                        : const Color(0xFF5A4882),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProfileTab(
    String userName, {
    required bool useTwoColumns,
    required String avatarAsset,
    required bool isBoy,
  }) {
    final books = ref.watch(booksProvider).valueOrNull ?? [];
    final rankLabel = _computeReaderRank(books);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Avatar, Name, Rank Badge & Gender Switcher
        Center(
          child: Column(
            children: [
              GestureDetector(
                onTap: () => _showEditProfileDialog(context, userName),
                child: Container(
                  width: 108,
                  height: 108,
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(30),
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Color(0xFFF3ECFC),
                        Color(0xFFD5C7F0),
                        Color(0xFFC0B0E6),
                      ],
                    ),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.9),
                      width: 1.5,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF7D69AE).withValues(alpha: 0.28),
                        blurRadius: 18,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(24),
                    child: Image.asset(
                      avatarAsset,
                      fit: BoxFit.cover,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              GestureDetector(
                onTap: () => _showEditProfileDialog(context, userName),
                child: Text(
                  userName,
                  style: GoogleFonts.inter(
                    fontSize: 23,
                    fontWeight: FontWeight.w800,
                    color: const Color(0xFF23173D),
                  ),
                ),
              ),
              const SizedBox(height: 6),

              // Dynamic 3D Peach Reader Rank Badge
              GestureDetector(
                onTap: () => _showRankDialog(context, books, rankLabel),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(999),
                    gradient: const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Color(0xFFFFBC95),
                        Color(0xFFF58E5E),
                      ],
                    ),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.65),
                      width: 1.0,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFFE07142).withValues(alpha: 0.32),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Text(
                    rankLabel,
                    style: GoogleFonts.inter(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF3E1C10),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // Animated Character Gender Switcher (Girl / Boy)
              Builder(
                builder: (context) {
                  final authState = ref.watch(authNotifierProvider);
                  final userGender = authState.user?.gender;
                  final isGenderLocked =
                      userGender != null && userGender.trim().isNotEmpty;

                  void handleGenderSelect(String gender) {
                    if (isGenderLocked) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Gender cannot be changed once set.'),
                          behavior: SnackBarBehavior.floating,
                          duration: Duration(seconds: 2),
                        ),
                      );
                      return;
                    }
                    ref.read(userGenderProvider.notifier).state = gender;
                    ref.read(authNotifierProvider.notifier).setGender(gender);
                  }

                  return Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(999),
                      gradient: const LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Color(0xFFE7DFF8),
                          Color(0xFFDAD0F3),
                        ],
                      ),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.75),
                        width: 1.0,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color:
                              const Color(0xFF8C7AB8).withValues(alpha: 0.16),
                          blurRadius: 8,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    padding: const EdgeInsets.all(3),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _buildGenderPill(
                          label: 'Girl',
                          icon: Icons.female_rounded,
                          selected: !isBoy,
                          locked: isGenderLocked,
                          onTap: () => handleGenderSelect('girl'),
                        ),
                        _buildGenderPill(
                          label: 'Boy',
                          icon: Icons.male_rounded,
                          selected: isBoy,
                          locked: isGenderLocked,
                          onTap: () => handleGenderSelect('boy'),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ],
          ),
        ),

        const SizedBox(height: 18),

        // 3D Hero Banner
        const HeroReadingBanner(),
        const SizedBox(height: 16),

        // 4 Pastel Metric Cards
        const MetricCardsRow(),
        const SizedBox(height: 16),

        // Charts Section: Reading Overview & Top Genres
        if (useTwoColumns)
          const Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 5,
                child: ReadingOverviewChart(),
              ),
              SizedBox(width: 16),
              Expanded(
                flex: 4,
                child: TopGenresChart(),
              ),
            ],
          )
        else ...[
          const ReadingOverviewChart(),
          const SizedBox(height: 16),
          const TopGenresChart(),
        ],
        const SizedBox(height: 20),

        // Dynamic & Interactive Achievements Section
        _buildAchievements(books),
        const SizedBox(height: 20),

        // Lower Section: Recently Read & Today's Picks
        Builder(
          builder: (context) {
            final activeBooks = books
                .where((b) =>
                    b.status == ReadingStatus.currentlyReading ||
                    b.progress > 0)
                .toList()
              ..sort((a, b) {
                final aTime = a.lastOpenedAt ?? a.addedAt;
                final bTime = b.lastOpenedAt ?? b.addedAt;
                return bTime.compareTo(aTime);
              });
            final dynamicRecent = activeBooks
                .take(3)
                .map((b) => RecentlyReadBook(
                      title: b.title,
                      imagePath: 'assets/images/dashboard/book_midnight.png',
                      progress: b.progress,
                      book: b,
                    ))
                .toList();

            final recentCard = RecentlyReadCard(
              books: dynamicRecent.isNotEmpty ? dynamicRecent : null,
            );

            if (useTwoColumns) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 5,
                    child: recentCard,
                  ),
                  const SizedBox(width: 16),
                  const Expanded(
                    flex: 4,
                    child: TodaysPicksCard(),
                  ),
                ],
              );
            } else {
              return Column(
                children: [
                  recentCard,
                  const SizedBox(height: 16),
                  const TodaysPicksCard(),
                ],
              );
            }
          },
        ),
        const SizedBox(height: 18),

        // Bottom Discover New Books Banner
        const DiscoverBanner(),
        const SizedBox(height: 16),
      ],
    );
  }

  Widget _buildGenderPill({
    required String label,
    required IconData icon,
    required bool selected,
    required bool locked,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          gradient: selected
              ? const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0xFF5D429E),
                    Color(0xFF3E2771),
                  ],
                )
              : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 14,
              color: selected ? Colors.white : const Color(0xFF3E2968),
            ),
            const SizedBox(width: 4),
            Text(
              label,
              style: GoogleFonts.inter(
                fontSize: 12,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? Colors.white : const Color(0xFF3E2968),
              ),
            ),
            if (selected && locked) ...[
              const SizedBox(width: 4),
              const Icon(Icons.lock_rounded, size: 11, color: Colors.white70),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildAchievements(List<Book> books) {
    final hasToken = (ref.watch(authTokenProvider) ?? '').isNotEmpty;
    final streak =
        hasToken ? ref.watch(readingStreakProvider).valueOrNull : null;

    final completedCount =
        books.where((b) => b.status == ReadingStatus.completed).length;
    final activeCount = books
        .where((b) =>
            b.status == ReadingStatus.currentlyReading || b.progress > 0)
        .length;
    final streakCount = streak?.currentStreakDays ?? 0;

    final speedStars = completedCount.clamp(0, 5);
    final owlStars = (streakCount > 0 ? streakCount : activeCount).clamp(0, 5);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Achievements',
          style: GoogleFonts.inter(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: const Color(0xFF23173D),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: GestureDetector(
                onTap: () => _showAchievementDetail(
                  context,
                  title: 'Speed Reader',
                  stars: speedStars,
                  detail:
                      'Earned $speedStars/5 stars ($completedCount completed ${completedCount == 1 ? 'book' : 'books'}). Complete more books to unlock all 5 stars!',
                ),
                child: Container(
                  padding: const EdgeInsets.all(15),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(20),
                    gradient: const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Color(0xFFCFD8F4),
                        Color(0xFFB5C2EA),
                      ],
                    ),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.8),
                      width: 1.2,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF8C9BD4).withValues(alpha: 0.35),
                        blurRadius: 12,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Speed Reader',
                        style: GoogleFonts.inter(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                          shadows: [
                            Shadow(
                              color: Colors.black.withValues(alpha: 0.14),
                              offset: const Offset(0, 1),
                              blurRadius: 2,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: List.generate(5, (index) {
                          final isEarned = index < speedStars;
                          return Padding(
                            padding: const EdgeInsets.only(right: 2),
                            child: Icon(
                              isEarned
                                  ? Icons.star_rounded
                                  : Icons.star_border_rounded,
                              color: isEarned
                                  ? const Color(0xFFFFD460)
                                  : Colors.white60,
                              size: 18,
                            ),
                          );
                        }),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: GestureDetector(
                onTap: () => _showAchievementDetail(
                  context,
                  title: 'Night Owl',
                  stars: owlStars,
                  detail:
                      'Earned $owlStars/5 stars (${streakCount > 0 ? "$streakCount-day streak" : "$activeCount active reads"}). Keep your reading streak alive!',
                ),
                child: Container(
                  padding: const EdgeInsets.all(15),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(20),
                    gradient: const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Color(0xFF7058C2),
                        Color(0xFF4F389A),
                      ],
                    ),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.32),
                      width: 1.1,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF4F389A).withValues(alpha: 0.38),
                        blurRadius: 12,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Night Owl',
                        style: GoogleFonts.inter(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: List.generate(5, (index) {
                          final isEarned = index < owlStars;
                          return Padding(
                            padding: const EdgeInsets.only(right: 2),
                            child: Icon(
                              isEarned
                                  ? Icons.star_rounded
                                  : Icons.star_border_rounded,
                              color: isEarned
                                  ? const Color(0xFFFFD460)
                                  : Colors.white54,
                              size: 18,
                            ),
                          );
                        }),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  void _showAchievementDetail(
    BuildContext context, {
    required String title,
    required int stars,
    required String detail,
  }) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFFFAF6EE),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(color: Colors.white.withValues(alpha: 0.9)),
        ),
        title: Row(
          children: [
            const Icon(Icons.star_rounded, color: Color(0xFFF5B73B), size: 26),
            const SizedBox(width: 8),
            Text(
              title,
              style: GoogleFonts.inter(
                fontWeight: FontWeight.w800,
                color: const Color(0xFF472B7A),
              ),
            ),
          ],
        ),
        content: Text(
          detail,
          style: GoogleFonts.inter(
            fontSize: 13.5,
            color: const Color(0xFF2B223C),
            height: 1.45,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(
              'Close',
              style: GoogleFonts.inter(
                fontWeight: FontWeight.w700,
                color: const Color(0xFF4F3486),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showRankDialog(
    BuildContext context,
    List<Book> books,
    String rankLabel,
  ) {
    final completed =
        books.where((b) => b.status == ReadingStatus.completed).length;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFFFAF6EE),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Text(
          'Reader Rank: $rankLabel',
          style: GoogleFonts.inter(
            fontWeight: FontWeight.w800,
            color: const Color(0xFF472B7A),
          ),
        ),
        content: Text(
          'You have completed $completed ${completed == 1 ? 'book' : 'books'}.\n\n• 0–4 books: Book Lover\n• 5–9 books: Avid Reader\n• 10+ books: Grand Archivist',
          style: GoogleFonts.inter(
            fontSize: 13.5,
            color: const Color(0xFF2B223C),
            height: 1.45,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(
              'Got it',
              style: GoogleFonts.inter(
                fontWeight: FontWeight.w700,
                color: const Color(0xFF4F3486),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLibraryTab(String userName) {
    final books = ref.watch(booksProvider).valueOrNull ?? [];
    final favoritesCount = books.where((b) => (b.rating ?? 0) >= 4.0).length;
    final toReadCount =
        books.where((b) => b.status == ReadingStatus.wantToRead).length;
    final readingCount =
        books.where((b) => b.status == ReadingStatus.currentlyReading).length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClayTile(
          title: 'Favorites Shelf',
          subtitle: '$favoritesCount ${favoritesCount == 1 ? 'Book' : 'Books'}',
          color: ClayColors.coral,
          icon: Icons.favorite_rounded,
          height: 78,
          onTap: () => GoRouter.maybeOf(context)?.go('/favorites'),
        ),
        const SizedBox(height: 12),
        ClayTile(
          title: 'To Read List',
          subtitle: '$toReadCount ${toReadCount == 1 ? 'Book' : 'Books'}',
          color: ClayColors.peach,
          icon: Icons.alarm_rounded,
          height: 78,
          onTap: () => GoRouter.maybeOf(context)?.go('/library'),
        ),
        const SizedBox(height: 12),
        ClayTile(
          title: 'Currently Reading',
          subtitle: '$readingCount ${readingCount == 1 ? 'Book' : 'Books'}',
          color: ClayColors.lavender,
          icon: Icons.menu_book_rounded,
          height: 78,
          onTap: () => GoRouter.maybeOf(context)?.go('/reading'),
        ),

        const SizedBox(height: 28),

        Text(
          'Account Settings',
          style: GoogleFonts.inter(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: const Color(0xFF23173D),
          ),
        ),
        const SizedBox(height: 12),

        _buildSettingRow(Icons.person_outline_rounded, 'Edit Profile', () {
          _showEditProfileDialog(context, userName);
        }),
        const SizedBox(height: 10),
        _buildSettingRow(Icons.track_changes_rounded, 'Reading Goals', () {
          GoRouter.maybeOf(context)?.push('/statistics/goals');
        }),
        const SizedBox(height: 10),
        _buildSettingRow(Icons.logout_rounded, 'Log Out', () async {
          await ref.read(authNotifierProvider.notifier).logout();
          if (mounted) {
            GoRouter.maybeOf(context)?.go('/login');
          }
        }),
      ],
    );
  }

  void _showEditProfileDialog(BuildContext context, String currentName) {
    final textController =
        TextEditingController(text: currentName == 'Reader' ? '' : currentName);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFFFAF6EE),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Text(
          'Edit Profile Name',
          style: GoogleFonts.inter(
            fontWeight: FontWeight.w800,
            color: const Color(0xFF472B7A),
            fontSize: 18,
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Enter your display name:',
              style: GoogleFonts.inter(
                fontSize: 13,
                color: ClayColors.textMuted,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: textController,
              autofocus: true,
              decoration: InputDecoration(
                hintText: 'Your name',
                filled: true,
                fillColor: const Color(0xFFF4F0FA),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide.none,
                ),
                prefixIcon: const Icon(Icons.person_outline,
                    color: ClayColors.primaryPurple),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(
              'Cancel',
              style: GoogleFonts.inter(
                  color: ClayColors.textMuted, fontWeight: FontWeight.w600),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: ClayColors.primaryPurple,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16)),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
            ),
            onPressed: () async {
              final newName = textController.text.trim();
              if (newName.isNotEmpty) {
                final messenger = ScaffoldMessenger.of(context);
                Navigator.of(ctx).pop();
                final ok = await ref
                    .read(authNotifierProvider.notifier)
                    .updateDisplayName(newName);
                if (ok && mounted) {
                  messenger.showSnackBar(
                    SnackBar(
                      content: Text('Name updated to $newName!'),
                      behavior: SnackBarBehavior.floating,
                      backgroundColor: const Color(0xFF2E9E67),
                    ),
                  );
                }
              }
            },
            child: Text(
              'Save',
              style: GoogleFonts.inter(
                  color: Colors.white, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSettingRow(IconData icon, String label, VoidCallback onTap) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFFFCF9EA),
            Color(0xFFF5EED8),
          ],
        ),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.94),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF8C7AB8).withValues(alpha: 0.2),
            blurRadius: 12,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
            child: Row(
              children: [
                Icon(icon, color: const Color(0xFF4F3486), size: 22),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    label,
                    style: GoogleFonts.inter(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF23173D),
                    ),
                  ),
                ),
                const Icon(
                  Icons.chevron_right_rounded,
                  color: Color(0xFF6B5A94),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ProfileSparkles extends StatelessWidget {
  const _ProfileSparkles();

  @override
  Widget build(BuildContext context) {
    return const Stack(
      children: [
        Positioned(
          top: 56,
          right: 112,
          child: _ProfileStar(size: 18, color: Color(0xFFE97D6B)),
        ),
        Positioned(
          top: 48,
          right: 90,
          child: _ProfileStar(size: 12, color: Color(0xFFF6CB46)),
        ),
        Positioned(
          top: 300,
          left: 24,
          child: _ProfileStar(size: 14, color: Color(0xFFE97D6B)),
        ),
        Positioned(
          top: 365,
          right: 26,
          child: _ProfileStar(size: 15, color: Color(0xFFF6CB46)),
        ),
        Positioned(
          bottom: 105,
          right: 36,
          child: _ProfileStar(size: 16, color: Color(0xFFE97D6B)),
        ),
      ],
    );
  }
}

class _ProfileStar extends StatelessWidget {
  final double size;
  final Color color;

  const _ProfileStar({required this.size, required this.color});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _ProfileStarPainter(color: color),
    );
  }
}

class _ProfileStarPainter extends CustomPainter {
  final Color color;

  _ProfileStarPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final path = Path()
      ..moveTo(cx, 0)
      ..quadraticBezierTo(cx, cy, size.width, cy)
      ..quadraticBezierTo(cx, cy, cx, size.height)
      ..quadraticBezierTo(cx, cy, 0, cy)
      ..quadraticBezierTo(cx, cy, cx, 0)
      ..close();

    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _ProfileStarPainter oldDelegate) =>
      oldDelegate.color != color;
}
