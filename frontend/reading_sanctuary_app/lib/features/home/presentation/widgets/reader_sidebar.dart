import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/widgets/clay_components.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../authentication/presentation/providers/auth_provider.dart';

class ReaderSidebar extends ConsumerWidget {
  final VoidCallback? onItemTapped;
  final double? width;
  final String activeRoute;

  const ReaderSidebar({
    super.key,
    this.onItemTapped,
    this.width,
    this.activeRoute = '/home',
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final userName = ref.watch(userDisplayNameProvider);
    final avatarAsset = ref.watch(userAvatarAssetProvider);

    return Container(
      width: width ?? 210,
      decoration: BoxDecoration(
        color: activeRoute == '/home' ? null : ClayColors.deepLavender,
        gradient: activeRoute == '/home'
            ? const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xFF6A51CC),
                  Color(0xFF4E37A4),
                  Color(0xFF6048BC)
                ],
              )
            : null,
        boxShadow: activeRoute == '/home'
            ? const [
                BoxShadow(
                    color: Color(0x66523A76),
                    blurRadius: 13,
                    offset: Offset(4, 3))
              ]
            : null,
        borderRadius: const BorderRadius.only(
          topRight: Radius.circular(32),
          bottomRight: Radius.circular(32),
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 20),
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Profile Section in Menu Bar
            Center(
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: () {
                    onItemTapped?.call();
                    context.go('/profile');
                  },
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.2),
                        width: 1,
                      ),
                    ),
                    child: Column(
                      children: [
                        Stack(
                          children: [
                            Container(
                              width: 64,
                              height: 64,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border:
                                    Border.all(color: Colors.white, width: 2),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.12),
                                    blurRadius: 8,
                                    offset: const Offset(0, 3),
                                  ),
                                ],
                              ),
                              child: ClipOval(
                                child: Image.asset(
                                  avatarAsset,
                                  fit: BoxFit.cover,
                                ),
                              ),
                            ),
                            Positioned(
                              bottom: 2,
                              right: 2,
                              child: Container(
                                width: 14,
                                height: 14,
                                decoration: BoxDecoration(
                                  color: ClayColors.sageMint,
                                  shape: BoxShape.circle,
                                  border:
                                      Border.all(color: Colors.white, width: 2),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Hello, $userName!',
                          style: GoogleFonts.plusJakartaSans(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.2,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 3),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.person_outline_rounded,
                                  color: Colors.white, size: 12),
                              const SizedBox(width: 4),
                              Text(
                                'Profile',
                                style: GoogleFonts.plusJakartaSans(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 18),

            // Navigation Items
            Expanded(
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                child: Column(
                  children: [
                    _SidebarNavItem(
                      icon: Icons.home_rounded,
                      label: AppLocalizations.of(context)?.navHome ?? 'Home',
                      isActive:
                          activeRoute == '/home' || activeRoute == '/dashboard',
                      onTap: () {
                        onItemTapped?.call();
                        context.go('/home');
                      },
                    ),
                    const SizedBox(height: 8),
                    _SidebarNavItem(
                      icon: Icons.auto_stories_rounded,
                      label:
                          AppLocalizations.of(context)?.navLibrary ?? 'Library',
                      isActive: activeRoute == '/library',
                      onTap: () {
                        onItemTapped?.call();
                        context.go('/library');
                      },
                    ),
                    const SizedBox(height: 8),
                    _SidebarNavItem(
                      icon: Icons.shelves,
                      label: AppLocalizations.of(context)?.navBookshelves ??
                          'Bookshelves',
                      isActive: activeRoute == '/bookshelves',
                      onTap: () {
                        onItemTapped?.call();
                        context.go('/bookshelves');
                      },
                    ),
                    const SizedBox(height: 8),
                    _SidebarNavItem(
                      icon: Icons.explore_rounded,
                      label: 'Discover',
                      isActive: activeRoute == '/discover',
                      onTap: () {
                        onItemTapped?.call();
                        context.go('/discover');
                      },
                    ),
                    const SizedBox(height: 8),
                    _SidebarNavItem(
                      icon: Icons.insights_outlined,
                      label: 'Reading Activity',
                      isActive: activeRoute.startsWith('/reading-activity'),
                      onTap: () {
                        onItemTapped?.call();
                        context.push('/reading-activity');
                      },
                    ),
                    const SizedBox(height: 8),
                    _SidebarNavItem(
                      icon: Icons.edit_note_rounded,
                      label: 'Journal',
                      isActive: activeRoute == '/journal' ||
                          activeRoute == '/journal/new',
                      onTap: () {
                        onItemTapped?.call();
                        context.go('/journal');
                      },
                    ),
                    const SizedBox(height: 8),
                    _SidebarNavItem(
                      icon: Icons.mic_rounded,
                      label: 'Voice Recorder',
                      isActive: activeRoute == '/voice-recorder',
                      onTap: () {
                        onItemTapped?.call();
                        context.push('/voice-recorder');
                      },
                    ),
                    const SizedBox(height: 8),
                    _SidebarNavItem(
                      icon: Icons.favorite_rounded,
                      label: 'Favourites',
                      isActive: activeRoute == '/favorites',
                      onTap: () {
                        onItemTapped?.call();
                        context.go('/favorites');
                      },
                    ),
                    const SizedBox(height: 8),
                    _SidebarNavItem(
                      icon: Icons.headphones_rounded,
                      label: AppLocalizations.of(context)?.navAudiobooks ??
                          'Audiobooks',
                      isActive: activeRoute == '/audiobooks',
                      onTap: () {
                        onItemTapped?.call();
                        context.go('/audiobooks');
                      },
                    ),
                    const SizedBox(height: 8),
                    _SidebarNavItem(
                      icon: Icons.person_rounded,
                      label:
                          AppLocalizations.of(context)?.navProfile ?? 'Profile',
                      isActive: activeRoute == '/profile',
                      onTap: () {
                        onItemTapped?.call();
                        context.go('/profile');
                      },
                    ),
                    const SizedBox(height: 8),
                    _SidebarNavItem(
                      icon: Icons.delete_outline_rounded,
                      label: 'Trash',
                      isActive: activeRoute == '/library/deleted',
                      onTap: () {
                        onItemTapped?.call();
                        context.push('/library/deleted');
                      },
                    ),
                    const SizedBox(height: 8),
                    _SidebarNavItem(
                      icon: Icons.notifications_rounded,
                      label: 'Notifications',
                      isActive: activeRoute == '/notifications',
                      onTap: () {
                        onItemTapped?.call();
                        context.push('/notifications');
                      },
                    ),
                    const SizedBox(height: 8),
                    _SidebarNavItem(
                      icon: Icons.settings_rounded,
                      label: AppLocalizations.of(context)?.settingsTitle ??
                          'Settings',
                      isActive: activeRoute == '/settings' ||
                          activeRoute == '/sync/settings',
                      onTap: () {
                        onItemTapped?.call();
                        context.go('/settings');
                      },
                    ),
                    const SizedBox(height: 8),
                    _SidebarNavItem(
                      icon: Icons.help_outline_rounded,
                      label: 'Help',
                      isActive: activeRoute == '/help',
                      onTap: () {
                        onItemTapped?.call();
                        context.push('/help');
                      },
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 8),

            // Logout / Sign Out link
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () async {
                  await ref.read(authNotifierProvider.notifier).logout();
                  if (context.mounted) {
                    context.go('/login');
                  }
                },
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
                  child: Row(
                    children: [
                      const Icon(Icons.logout_rounded,
                          color: Colors.white70, size: 18),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Sign Out',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.plusJakartaSans(
                            color: Colors.white70,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SidebarNavItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool isActive;
  final VoidCallback onTap;

  const _SidebarNavItem({
    required this.icon,
    required this.label,
    this.isActive = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    if (isActive) {
      return Container(
        height: 44,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(22),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.08),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(22),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(
                children: [
                  Icon(icon, color: ClayColors.deepLavender, size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.plusJakartaSans(
                        color: ClayColors.deepLavender,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: onTap,
        child: Container(
          height: 42,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Row(
            children: [
              Icon(icon, color: Colors.white.withValues(alpha: 0.9), size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.plusJakartaSans(
                    color: Colors.white.withValues(alpha: 0.9),
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
