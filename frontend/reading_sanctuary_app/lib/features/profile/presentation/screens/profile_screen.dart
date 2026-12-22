import 'dart:async';
import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../../core/account_preferences.dart';
import '../../../../core/design/booklynn_tokens.dart';
import '../../../../core/preferences/booklynn_preferences.dart';
import '../../../../core/widgets/book_cover.dart';
import 'package:flutter/material.dart';
import '../widgets/html_avatar_selector.dart';
import '../../../analytics/application/authoritative_analytics_service.dart';
import '../../../reading_activity/reading_activity_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:reading_sanctuary_app/core/widgets/clay_components.dart';
import 'package:reading_sanctuary_app/features/analytics/application/analytics_providers.dart';
import 'package:reading_sanctuary_app/features/authentication/presentation/providers/auth_provider.dart';
import 'package:reading_sanctuary_app/features/home/presentation/widgets/reader_sidebar.dart';
import 'package:reading_sanctuary_app/features/reader/presentation/providers/reader_provider.dart';
import 'package:reading_sanctuary_app/shared/models/book.dart';
import 'package:reading_sanctuary_app/shared/services/providers.dart';

final _profilePreferencesProvider =
    FutureProvider<AccountPreferences?>((ref) async {
  final id = ref.watch(authNotifierProvider.select((state) => state.user?.id));
  if (id == null || id.isEmpty) return null;
  return AccountPreferences(await SharedPreferences.getInstance(), id);
});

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

  List<Book> _featuredBooksFor(
    List<Book> allBooks,
    ProfileFeaturedCollection mode,
    List<String> pinnedIds,
  ) {
    final active =
        allBooks.where((b) => b.status != ReadingStatus.deleted).toList();
    switch (mode) {
      case ProfileFeaturedCollection.pinned:
        final pinned = active.where((b) => pinnedIds.contains(b.id)).toList();
        return pinned.isNotEmpty
            ? pinned.take(6).toList()
            : active.take(6).toList();
      case ProfileFeaturedCollection.favorites:
        final favs = active.where((b) => (b.rating ?? 0) >= 4.0).toList();
        return favs.take(6).toList();
      case ProfileFeaturedCollection.currentlyReading:
        return active
            .where((b) => b.status == ReadingStatus.currentlyReading)
            .take(6)
            .toList();
      case ProfileFeaturedCollection.completed:
        return active
            .where((b) => b.status == ReadingStatus.completed)
            .take(6)
            .toList();
    }
  }

  String _computeReaderRank(List<Book> books) {
    final report = AuthoritativeAnalyticsService.reconcileLibrary(books);
    final completed = report.completedBooksTotal;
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
                        Color(0xFFF6F3FF),
                        Color(0xFFEFEAFB),
                        Color(0xFFEAE5FA),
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
                            child: _buildHeader(isWide),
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
                                        avatarAsset: avatarAsset,
                                        isBoy: isBoy,
                                      )
                                    : _buildLibraryTab(userName),
                              ),
                            ),
                          ),

                          // Mobile Bottom Nav
                          if (!isWide && !ShellNavigation.present(context))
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

  Widget _buildHeader(bool isWide) {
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
            'My Profile',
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
    required String avatarAsset,
    required bool isBoy,
  }) {
    final palette = BooklynnPalette.of(context);
    final books = ref.watch(booksProvider).valueOrNull ?? [];
    final reconciliation =
        AuthoritativeAnalyticsService.reconcileLibrary(books);
    final rankLabel = _computeReaderRank(books);
    final user = ref.watch(authNotifierProvider).user;
    final preferences = ref.watch(_profilePreferencesProvider).valueOrNull;
    final bio = preferences?.getString('profile.bio');
    final avatar = preferences?.getString('profile.avatar');
    final accountPrefs = ref.watch(accountPreferencesStateProvider);
    final hasToken = (ref.watch(authTokenProvider) ?? '').isNotEmpty;
    final streak =
        hasToken ? ref.watch(readingStreakProvider).valueOrNull : null;
    final pins = preferences?.getStringList('profile.pinnedBooks') ?? const [];
    final featuredBooks = _featuredBooksFor(
      books,
      accountPrefs.profileFeaturedCollection,
      pins,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 2D Personal Reading Study Card
        Container(
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: palette.border, width: 1.3),
            boxShadow: [
              BoxShadow(
                color: palette.shadow,
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 8, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Personal Study',
                            style: GoogleFonts.lora(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: palette.ink,
                            ),
                          ),
                          Text(
                            '${accountPrefs.profileStudyTheme.label} · ${accountPrefs.profileLighting.label}',
                            style: GoogleFonts.inter(
                              fontSize: 11,
                              color: palette.inkMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Study environment presets',
                      icon: Icon(
                        Icons.palette_outlined,
                        size: 20,
                        color: palette.accent,
                      ),
                      onPressed: () => _showStudyCustomizationSheet(context),
                    ),
                  ],
                ),
              ),
              Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: palette.brightness == Brightness.dark
                        ? const [Color(0xFF261D42), Color(0xFF1A142D)]
                        : const [Color(0xFFF3ECFC), Color(0xFFE7DBF7)],
                  ),
                ),
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.auto_stories_rounded,
                          size: 22,
                          color: palette.accent,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '$userName · $rankLabel',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.lora(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: palette.ink,
                            ),
                          ),
                        ),
                        Text(
                          '${reconciliation.completedBooksTotal} completed · ${streak?.currentStreakDays ?? 0}d streak',
                          style: GoogleFonts.inter(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: palette.inkMuted,
                          ),
                        ),
                      ],
                    ),
                    if (featuredBooks.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      SizedBox(
                        height: 92,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: featuredBooks.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(width: 10),
                          itemBuilder: (context, idx) {
                            final book = featuredBooks[idx];
                            return GestureDetector(
                              onTap: () => context.push('/book/${book.id}'),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(10),
                                child: SizedBox(
                                  width: 62,
                                  height: 92,
                                  child: BookCover(book: book),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    ActionChip(
                      avatar: const Icon(Icons.shelves, size: 15),
                      label: const Text('Bookshelves',
                          style: TextStyle(fontSize: 11.5)),
                      onPressed: () => context.push('/bookshelves'),
                    ),
                    ActionChip(
                      avatar: const Icon(Icons.edit_note_rounded, size: 15),
                      label: const Text('Journal',
                          style: TextStyle(fontSize: 11.5)),
                      onPressed: () => context.push('/journal'),
                    ),
                    ActionChip(
                      avatar: const Icon(Icons.bar_chart_rounded, size: 15),
                      label: const Text('Statistics',
                          style: TextStyle(fontSize: 11.5)),
                      onPressed: () => context.push('/statistics'),
                    ),
                    ActionChip(
                      avatar:
                          const Icon(Icons.track_changes_rounded, size: 15),
                      label:
                          const Text('Goals', style: TextStyle(fontSize: 11.5)),
                      onPressed: () => context.push('/statistics/goals'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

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
                    child: avatar != null
                        ? Image.memory(base64Decode(avatar),
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) =>
                                Image.asset(avatarAsset, fit: BoxFit.cover))
                        : Image.asset(avatarAsset, fit: BoxFit.cover),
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

              if (user?.email.isNotEmpty ?? false) Text(user!.email),
              if (bio?.isNotEmpty ?? false)
                Padding(
                  padding:
                      const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
                  child: Text(bio!, textAlign: TextAlign.center),
                ),
              TextButton(
                onPressed: () => _showEditProfileDialog(context, userName),
                child: const Text('Edit profile'),
              ),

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

        _buildSettingRow(Icons.auto_awesome_rounded, 'Booklynn Wrapped',
            () => context.push('/statistics/wrap-up')),
        const SizedBox(height: 12),
        const ProfileActivityStats(),
        const SizedBox(height: 12),
        _buildReadingDashboard(books),
        const SizedBox(height: 20),
        _buildAchievements(books),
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
        .where(
            (b) => b.status == ReadingStatus.currentlyReading || b.progress > 0)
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
        _buildSettingRow(Icons.auto_stories_outlined, 'Reading preferences',
            _editReadingPreferences),
        const SizedBox(height: 10),
        _buildSettingRow(Icons.settings_outlined, 'Preferences & account',
            () => context.push('/settings')),
        const SizedBox(height: 10),
        _buildSettingRow(Icons.help_outline_rounded, 'Help & about',
            () => context.push('/help')),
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

  Future<void> _showEditProfileDialog(
      BuildContext context, String currentName) async {
    final owner = ref.read(authNotifierProvider).user?.id;
    final preferences = ref.read(_profilePreferencesProvider).valueOrNull;
    if (preferences == null) return;
    var name = currentName;
    var bio = preferences.getString('profile.bio') ?? '';
    var avatar = preferences.getString('profile.avatar');
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(builder: (context, update) {
        return AlertDialog(
          title: const Text('Edit profile'),
          scrollable: true,
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                  initialValue: name,
                  onChanged: (text) => name = text,
                  maxLength: 80,
                  decoration: const InputDecoration(labelText: 'Display name')),
              TextFormField(
                  initialValue: bio,
                  onChanged: (text) => bio = text,
                  maxLength: 160,
                  maxLines: 2,
                  decoration: const InputDecoration(labelText: 'Short bio')),
              TextButton.icon(
                icon: const Icon(Icons.auto_awesome_rounded),
                label: const Text('Choose Archetype Avatar & Aura'),
                onPressed: () async {
                  final sel =
                      ref.read(selectedAvatarSelectionProvider).valueOrNull ??
                          const SelectedAvatarSelection();
                  await showModalBottomSheet<void>(
                    context: context,
                    isScrollControlled: true,
                    backgroundColor: Colors.transparent,
                    builder: (sheetCtx) => Container(
                      constraints: BoxConstraints(
                        maxHeight: MediaQuery.of(sheetCtx).size.height * 0.88,
                      ),
                      decoration: const BoxDecoration(
                        color: Color(0xFFF6F2FD),
                        borderRadius:
                            BorderRadius.vertical(top: Radius.circular(24)),
                      ),
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(16),
                        child: HtmlAvatarSelectorWidget(
                          initialAvatarId: sel.avatarId,
                          initialAuraId: sel.auraId,
                          initialCustomBytes: sel.customImageBytes,
                          onConfirm: (archetype, aura, customBytes) async {
                            await preferences.setString(
                                'booklynn_avatar_id', archetype.id);
                            await preferences.setString(
                                'booklynn_avatar_aura', aura.id);
                            if (customBytes != null) {
                              final encoded = base64Encode(customBytes);
                              await preferences.setString(
                                  'booklynn_avatar_custom_b64', encoded);
                              avatar = encoded;
                            } else {
                              await preferences
                                  .remove('booklynn_avatar_custom_b64');
                            }
                            ref.invalidate(selectedAvatarSelectionProvider);
                            if (sheetCtx.mounted) Navigator.pop(sheetCtx);
                          },
                        ),
                      ),
                    ),
                  );
                },
              ),
              TextButton.icon(
                icon: const Icon(Icons.photo_outlined),
                label: Text(avatar == null
                    ? 'Choose profile photo'
                    : 'Change profile photo'),
                onPressed: () async {
                  final result = await FilePicker.platform.pickFiles(
                    type: FileType.custom,
                    allowedExtensions: ['png', 'jpg', 'jpeg', 'webp'],
                    withData: true,
                  );
                  if (!context.mounted || result == null) return;
                  final bytes = result.files.single.bytes;
                  if (bytes == null || bytes.length > 512 * 1024) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                        content: Text('Choose an image under 512 KB.')));
                    return;
                  }
                  update(() => avatar = base64Encode(bytes));
                },
              ),
              if (avatar != null)
                TextButton(
                    onPressed: () => update(() => avatar = null),
                    child: const Text('Remove photo')),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Cancel')),
            FilledButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('Save')),
          ],
        );
      }),
    );
    if (!mounted ||
        saved != true ||
        ref.read(authNotifierProvider).user?.id != owner) return;
    final ok = name.trim().isNotEmpty &&
        (name.trim() == currentName ||
            await ref
                .read(authNotifierProvider.notifier)
                .updateDisplayName(name.trim()));
    if (!mounted || ref.read(authNotifierProvider).user?.id != owner) return;
    if (!ok) {
      ScaffoldMessenger.of(this.context).showSnackBar(
          const SnackBar(content: Text('Could not save the display name.')));
      return;
    }
    await preferences.setString('profile.bio', bio.trim());
    if (avatar == null) {
      await preferences.remove('profile.avatar');
    } else {
      await preferences.setString('profile.avatar', avatar!);
    }
    if (mounted) ref.invalidate(_profilePreferencesProvider);
  }

  Future<void> _editReadingPreferences() async {
    final preferences = ref.read(_profilePreferencesProvider).valueOrNull;
    if (preferences == null) return;
    final fields = [
      'Favourite genres',
      'Favourite author',
      'Favourite book',
      'Preferred format',
      'Preferred language',
      'Preferred theme'
    ];
    final values = {
      for (final field in fields)
        field: preferences.getString('profile.preference.$field') ?? '',
    };
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Reading preferences'),
        scrollable: true,
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          for (final field in fields)
            TextFormField(
                initialValue: values[field],
                maxLength: 100,
                decoration: InputDecoration(labelText: field),
                onChanged: (value) => values[field] = value),
        ]),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: const Text('Save')),
        ],
      ),
    );
    if (saved != true) return;
    for (final entry in values.entries) {
      await preferences.setString(
          'profile.preference.${entry.key}', entry.value.trim());
    }
  }

  Widget _buildReadingDashboard(List<Book> books) {
    final overview = ref.watch(analyticsOverviewProvider).valueOrNull;
    final streak = ref.watch(readingStreakProvider).valueOrNull;
    final activity = ref.watch(dailyActivityProvider).valueOrNull;
    final goal = ref
        .watch(readingGoalsProvider)
        .valueOrNull
        ?.where((item) => item.active && item.targetValue > 0)
        .firstOrNull;
    final progress = goal == null
        ? null
        : ref.watch(goalProgressProvider(goal.id)).valueOrNull;
    final completed =
        books.where((book) => book.status == ReadingStatus.completed).length;
    final reading = books
        .where((book) => book.status == ReadingStatus.currentlyReading)
        .length;
    final prefs = ref.watch(_profilePreferencesProvider).valueOrNull;
    final pins = prefs?.getStringList('profile.pinnedBooks') ?? const [];
    final pinned = books.where((book) => pins.contains(book.id)).toList();
    final days = activity?.dailyBreakdown.reversed.take(28).toList().reversed ??
        const [];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildSettingRow(Icons.insights_outlined, 'Reading statistics',
            () => context.push('/statistics')),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final item in [
            ('Books', '${books.length}'),
            ('Completed', '$completed'),
            ('Currently reading', '$reading'),
            (
              'Completion rate',
              '${books.isEmpty ? 0 : (completed / books.length * 100).round()}%'
            ),
            if (streak != null)
              ('Longest streak', '${streak.longestStreakDays} days'),
            if (overview != null)
              ('Finished this year', '${overview.booksCompletedThisYear}'),
            (
              'Reading time',
              overview == null
                  ? 'Unavailable'
                  : '${overview.totalReadingMinutes ~/ 60}h ${overview.totalReadingMinutes % 60}m'
            ),
          ])
            ClayCard(
              color: const Color(0xFFF9F6FF),
              borderRadius: 30,
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
              child: Text('${item.$1} · ${item.$2}',
                  style: const TextStyle(
                      color: ClayColors.textDark, fontWeight: FontWeight.w600)),
            ),
        ]),
        const SizedBox(height: 12),
        _buildSettingRow(Icons.flag_outlined, 'Reading goals',
            () => context.push('/statistics/goals')),
        if (goal != null) ...[
          const SizedBox(height: 8),
          Text('${goal.periodType.displayName} · ${goal.goalType.displayName}'),
          if (progress != null) ...[
            LinearProgressIndicator(
                value: (progress.currentValue / goal.targetValue)
                    .clamp(0.0, 1.0)
                    .toDouble()),
            Text(
                '${progress.currentValue} / ${goal.targetValue} ${goal.goalType.unit} · ${progress.remainingValue} remaining'),
          ],
        ],
        const SizedBox(height: 12),
        _buildSettingRow(Icons.favorite_border, 'Favourite books',
            () => _choosePinnedBooks(books, pins, prefs)),
        for (final book in pinned)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: SizedBox(width: 34, child: BookCover(book: book)),
            title: Text(book.title),
            subtitle: Text([book.author, book.genre]
                .where((value) => value.isNotEmpty)
                .join(' · ')),
            onTap: () => context.push('/book/${book.id}'),
          ),
        const SizedBox(height: 12),
        Text('Reading activity',
            style: Theme.of(context).textTheme.titleMedium),
        if (days.isEmpty)
          const Text('No recorded activity to show yet.')
        else
          Wrap(spacing: 5, runSpacing: 5, children: [
            for (final day in days)
              Tooltip(
                  message: '${day.date} · ${day.totalMinutes} min',
                  child: Container(
                      width: 16,
                      height: 16,
                      decoration: BoxDecoration(
                        color: day.totalMinutes > 0
                            ? ClayColors.primaryPurple
                            : ClayColors.softLilac,
                        borderRadius: BorderRadius.circular(4),
                      ))),
          ]),
      ],
    );
  }

  Future<void> _choosePinnedBooks(List<Book> books, List<String> pins,
      AccountPreferences? preferences) async {
    if (preferences == null) return;
    final selected =
        pins.where((id) => books.any((book) => book.id == id)).toSet();
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialog) => StatefulBuilder(
        builder: (context, update) => Dialog(
          backgroundColor: const Color(0xFFF8F5FD),
          insetPadding:
              const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(32)),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Pin up to five books',
                      style: Theme.of(context)
                          .textTheme
                          .headlineSmall
                          ?.copyWith(
                              fontWeight: FontWeight.w900,
                              color: ClayColors.textDark)),
                  const SizedBox(height: 14),
                  Flexible(
                    child: ListView.separated(
                      shrinkWrap: true,
                      padding: const EdgeInsets.fromLTRB(2, 3, 5, 12),
                      itemCount: books.length,
                      separatorBuilder: (_, index) =>
                          const SizedBox(height: 10),
                      itemBuilder: (context, index) {
                        final book = books[index];
                        final checked = selected.contains(book.id);
                        return ClayCard(
                          color: const Color(0xFFF5EFE6),
                          padding: EdgeInsets.zero,
                          child: CheckboxListTile(
                            contentPadding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 5),
                            title: Text(book.title,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    color: ClayColors.textDark)),
                            subtitle: Text(book.author),
                            fillColor: WidgetStateProperty.resolveWith(
                                (states) =>
                                    states.contains(WidgetState.selected)
                                        ? ClayColors.primaryPurple
                                        : const Color(0xFFFFFCF7)),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(20)),
                            checkboxShape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(5)),
                            value: checked,
                            onChanged: selected.length >= 5 && !checked
                                ? null
                                : (value) {
                                    update(() {
                                      if (value == true) {
                                        selected.add(book.id);
                                      } else {
                                        selected.remove(book.id);
                                      }
                                    });
                                  },
                          ),
                        );
                      },
                    ),
                  ),
                  if (books.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 12),
                      child:
                          Text('Add books to your library to pin them here.'),
                    ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                          child: ClayPillButton(
                              text: 'Cancel',
                              color: ClayColors.softLilac,
                              textColor: ClayColors.textDark,
                              height: 48,
                              onTap: () => Navigator.pop(dialog, false))),
                      const SizedBox(width: 14),
                      Expanded(
                          child: ClayPillButton(
                              text: 'Save',
                              height: 48,
                              onTap: () => Navigator.pop(dialog, true))),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    if (saved != true || !mounted) return;
    await preferences.setStringList('profile.pinnedBooks', selected.toList());
    if (mounted) ref.invalidate(_profilePreferencesProvider);
  }

  Future<void> _showStudyCustomizationSheet(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetCtx) {
        return Consumer(
          builder: (context, ref, _) {
            final prefs = ref.watch(accountPreferencesStateProvider);
            final notifier =
                ref.read(accountPreferencesStateProvider.notifier);
            return SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Study Environment & Featured Shelf',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Lighting',
                      style: Theme.of(context).textTheme.labelLarge,
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        for (final p in ProfileLightingPreset.values)
                          ChoiceChip(
                            label: Text(p.label),
                            selected: prefs.profileLighting == p,
                            onSelected: (_) => notifier.setProfileLighting(p),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Study Material & Mood',
                      style: Theme.of(context).textTheme.labelLarge,
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        for (final t in ProfileStudyTheme.values)
                          ChoiceChip(
                            label: Text(t.label),
                            selected: prefs.profileStudyTheme == t,
                            onSelected: (_) => notifier.setProfileStudyTheme(t),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Featured Bookshelf Collection',
                      style: Theme.of(context).textTheme.labelLarge,
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        for (final f in ProfileFeaturedCollection.values)
                          ChoiceChip(
                            label: Text(f.label),
                            selected: prefs.profileFeaturedCollection == f,
                            onSelected: (_) =>
                                notifier.setProfileFeaturedCollection(f),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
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
            Color(0xFFFFF5D5),
            Color(0xFFF3DDA8),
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
