import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:reading_sanctuary_app/app/locale_provider.dart';
import 'package:reading_sanctuary_app/app/theme/app_theme.dart';

import 'package:reading_sanctuary_app/core/widgets/clay_components.dart';
import 'package:reading_sanctuary_app/l10n/app_localizations.dart';
import 'package:reading_sanctuary_app/features/authentication/presentation/providers/auth_provider.dart';
import 'package:reading_sanctuary_app/features/home/presentation/widgets/reader_sidebar.dart';
import 'package:reading_sanctuary_app/features/library/widgets/clay_decorations.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  bool _readingReminders = true;
  bool _nightMode = false;
  bool _autoSync = true;
  int _activeTab = 0; // 0: Settings, 1: Preferences & Support

  bool _deletingAccount = false;

  Future<void> _confirmAccountDeletion() async {
    if (_deletingAccount) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete Account'),
        content: const Text(
          'This permanently deletes your Reading Sanctuary account and its '
          'server-stored library and reading data. This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: Theme.of(dialogContext).colorScheme.error),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Permanently delete'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;

    setState(() => _deletingAccount = true);
    try {
      await ref.read(authNotifierProvider.notifier).deleteAccount();
      if (mounted) context.go('/login');
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Could not delete your account. Please try again.'),
        ));
      }
    } finally {
      if (mounted) setState(() => _deletingAccount = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 850;

        return Scaffold(
          key: _scaffoldKey,
          backgroundColor: ClayColors.background,
          drawer: isWide
              ? null
              : Drawer(
                  width: 220,
                  backgroundColor: Colors.transparent,
                  elevation: 0,
                  child: ReaderSidebar(
                    width: 220,
                    activeRoute: '/settings',
                    onItemTapped: () => Navigator.of(context).pop(),
                  ),
                ),
          body: SafeArea(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (isWide) const ReaderSidebar(activeRoute: '/settings'),
                Expanded(
                  child: Stack(
                    children: [
                      // Sparkle Stars
                      const Positioned(
                        bottom: 90,
                        right: 20,
                        child: ClaySparkleStar(size: 32),
                      ),
                      const Positioned(
                        top: 40,
                        right: 24,
                        child: ClaySparkleStar(size: 24),
                      ),

                      Column(
                        children: [
                          // Header Bar
                          Padding(
                            padding: const EdgeInsets.fromLTRB(20, 16, 20, 10),
                            child: _buildHeader(isWide),
                          ),

                          // Segmented Tabs: [ Settings | Preferences ]
                          Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 20, vertical: 6),
                            child: _buildTabs(),
                          ),

                          // Main Scrollable Area
                          Expanded(
                            child: SingleChildScrollView(
                              physics: const AlwaysScrollableScrollPhysics(
                                  parent: BouncingScrollPhysics()),
                              padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                              child: _activeTab == 0
                                  ? _buildSettingsTab()
                                  : _buildPreferencesTab(),
                            ),
                          ),

                          // Mobile Bottom Nav
                          if (!isWide)
                            const ClayBottomNav(activeRoute: '/settings'),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildHeader(bool isWide) {
    final l10n = AppLocalizations.of(context);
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
            _activeTab == 0
                ? (l10n?.settingsTitle ?? 'Settings')
                : (l10n?.preferencesTitle ?? 'Preferences'),
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.inter(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: ClayColors.textDark,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildTabs() {
    return Container(
      height: 44,
      decoration: BoxDecoration(
        color: const Color(0xFFDDD2F5),
        borderRadius: BorderRadius.circular(22),
      ),
      padding: const EdgeInsets.all(4),
      child: Row(
        children: [
          Expanded(
            child: GestureDetector(
              onTap: () => setState(() => _activeTab = 0),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                decoration: BoxDecoration(
                  color: _activeTab == 0
                      ? ClayColors.deepPurple
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(18),
                ),
                alignment: Alignment.center,
                child: Text(
                  'Account & Security',
                  style: GoogleFonts.inter(
                    fontSize: 13.5,
                    fontWeight:
                        _activeTab == 0 ? FontWeight.w700 : FontWeight.w500,
                    color: _activeTab == 0
                        ? Colors.white
                        : const Color(0xFF6B558F),
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: GestureDetector(
              onTap: () => setState(() => _activeTab = 1),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                decoration: BoxDecoration(
                  color: _activeTab == 1
                      ? ClayColors.deepPurple
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(18),
                ),
                alignment: Alignment.center,
                child: Text(
                  'Preferences & Support',
                  style: GoogleFonts.inter(
                    fontSize: 13.5,
                    fontWeight:
                        _activeTab == 1 ? FontWeight.w700 : FontWeight.w500,
                    color: _activeTab == 1
                        ? Colors.white
                        : const Color(0xFF6B558F),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSettingsTab() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 1. Account & Privacy
        Text(
          'Account & Privacy',
          style: GoogleFonts.inter(
            fontSize: 17,
            fontWeight: FontWeight.w800,
            color: ClayColors.textDark,
          ),
        ),
        const SizedBox(height: 12),

        // Profile Settings wide card
        ClayTile(
          title: 'Profile Settings',
          color: ClayColors.lavender,
          iconWidget: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Image.asset(
              ref.watch(userAvatarAssetProvider),
              width: 38,
              height: 38,
              fit: BoxFit.cover,
            ),
          ),
          trailing: const Icon(Icons.arrow_forward_ios_rounded,
              color: Colors.white70, size: 16),
          onTap: () => context.go('/profile'),
        ),
        const SizedBox(height: 12),

        // Linked Accounts & Privacy
        Row(
          children: [
            Expanded(
              child: ClayTile(
                title: 'Linked\nAccounts',
                color: ClayColors.peach,
                icon: Icons.link_rounded,
                onTap: () {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Linked accounts managed')),
                  );
                },
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: ClayTile(
                title: 'Privacy &\nSecurity',
                color: ClayColors.coral,
                icon: Icons.security_rounded,
                onTap: () {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Security settings updated')),
                  );
                },
              ),
            ),
          ],
        ),

        const SizedBox(height: 28),

        // 2. Preferences
        Text(
          'Preferences',
          style: GoogleFonts.inter(
            fontSize: 17,
            fontWeight: FontWeight.w800,
            color: ClayColors.textDark,
          ),
        ),
        const SizedBox(height: 12),

        ClayTile(
          title: 'Theme & Display',
          subtitle: 'Home porcelain & lavender theme',
          color: ClayColors.lavender,
          icon: Icons.palette_rounded,
          onTap: () {
            ref.read(themeProvider.notifier).toggle();
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Theme refreshed to Home style')),
            );
          },
        ),
        const SizedBox(height: 12),

        ClayTile(
          title: AppLocalizations.of(context)?.languageLabel ?? 'Language',
          subtitle: LocaleController.labelFor(ref.watch(localeProvider)),
          color: ClayColors.peach,
          icon: Icons.language_rounded,
          onTap: () => _showLanguagePicker(context),
        ),
      ],
    );
  }

  Future<void> _showLanguagePicker(BuildContext context) async {
    final currentLocale = ref.read(localeProvider);
    final l10n = AppLocalizations.of(context);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFFFAF6EE),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: FractionallySizedBox(
          heightFactor: 0.72,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 12, 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      l10n?.languageLabel ?? 'Language',
                      style: GoogleFonts.inter(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: ClayColors.textDark,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => Navigator.of(ctx).pop(),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: ListView(
                  children: [
                    RadioListTile<String>(
                      value: '',
                      groupValue: currentLocale?.languageCode ?? '',
                      activeColor: ClayColors.deepPurple,
                      title: Text(l10n?.systemDefault ?? 'System Default'),
                      onChanged: (_) async {
                        await ref
                            .read(localeProvider.notifier)
                            .setLocale(null);
                        if (ctx.mounted) Navigator.of(ctx).pop();
                      },
                    ),
                    for (final entry
                        in LocaleController.languageDisplayNames.entries)
                      RadioListTile<String>(
                        value: entry.key,
                        groupValue: currentLocale?.languageCode ?? '',
                        activeColor: ClayColors.deepPurple,
                        title: Text(entry.value),
                        onChanged: (_) async {
                          await ref
                              .read(localeProvider.notifier)
                              .setLocale(Locale(entry.key));
                          if (ctx.mounted) Navigator.of(ctx).pop();
                        },
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPreferencesTab() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 1. Preferences
        Text(
          'Preferences',
          style: GoogleFonts.inter(
            fontSize: 17,
            fontWeight: FontWeight.w800,
            color: ClayColors.textDark,
          ),
        ),
        const SizedBox(height: 12),

        // Reading Reminders with 3D Switch
        ClayCard(
          color: ClayColors.peach,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              const Icon(Icons.alarm_rounded,
                  color: Color(0xFF4C2A1E), size: 28),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  'Reading Reminders',
                  style: GoogleFonts.inter(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF4C2A1E),
                  ),
                ),
              ),
              ClaySwitch(
                value: _readingReminders,
                onChanged: (v) => setState(() => _readingReminders = v),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Night Mode & Automatic Sync
        Row(
          children: [
            Expanded(
              child: ClayCard(
                color: ClayColors.lavender,
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        'Night\nMode',
                        style: GoogleFonts.inter(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    const Icon(Icons.nightlight_round,
                        color: Colors.white, size: 22),
                  ],
                ),
                onTap: () => setState(() => _nightMode = !_nightMode),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: ClayCard(
                color: ClayColors.skyBlue,
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        'Automatic\nSync',
                        style: GoogleFonts.inter(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFF244463),
                        ),
                      ),
                    ),
                    const Icon(Icons.sync_rounded,
                        color: Color(0xFF244463), size: 22),
                  ],
                ),
                onTap: () => setState(() => _autoSync = !_autoSync),
              ),
            ),
          ],
        ),

        const SizedBox(height: 28),

        // 2. Help & Support
        Text(
          'Help & Support',
          style: GoogleFonts.inter(
            fontSize: 17,
            fontWeight: FontWeight.w800,
            color: ClayColors.textDark,
          ),
        ),
        const SizedBox(height: 12),

        // FAQ & Contact Us
        Row(
          children: [
            Expanded(
              child: ClayTile(
                title: 'FAQ',
                color: ClayColors.deepPurple,
                icon: Icons.help_outline_rounded,
                onTap: () => context.push('/help'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: ClayTile(
                title: 'Contact Us',
                color: ClayColors.darkNavy,
                icon: Icons.mail_outline_rounded,
                onTap: () {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                        content: Text(
                            'Contact support: support@readingsanctuary.com')),
                  );
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // Terms of Service
        ClayTile(
          title: 'Terms of Service',
          color: ClayColors.darkNavy,
          icon: Icons.description_outlined,
          onTap: () {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Terms of Service opened')),
            );
          },
        ),

        const SizedBox(height: 16),

        if (ref.watch(authNotifierProvider).isAuthenticated) ...[
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _deletingAccount ? null : _confirmAccountDeletion,
              style: OutlinedButton.styleFrom(
                foregroundColor: Theme.of(context).colorScheme.error,
                minimumSize: const Size.fromHeight(48),
              ),
              icon: const Icon(Icons.person_remove_outlined),
              label: Text(
                  _deletingAccount ? 'Deleting account?' : 'Delete Account'),
            ),
          ),
          const SizedBox(height: 12),
        ],

        // Log Out / Guest Sign-In Button (Coral)
        SizedBox(
          width: double.infinity,
          height: 48,
          child: ElevatedButton.icon(
            onPressed: _deletingAccount
                ? null
                : () async {
                    if (!ref.read(authNotifierProvider).isAuthenticated &&
                        ref.read(guestModeProvider)) {
                      if (mounted) {
                        context.go('/login');
                      }
                      return;
                    }
                    await ref.read(authNotifierProvider.notifier).logout();
                    if (mounted) {
                      context.go('/login');
                    }
                  },
            icon: Icon(
              (!ref.watch(authNotifierProvider).isAuthenticated &&
                      ref.watch(guestModeProvider))
                  ? Icons.login_rounded
                  : Icons.logout_rounded,
              color: Colors.white,
              size: 20,
            ),
            label: Text(
              (!ref.watch(authNotifierProvider).isAuthenticated &&
                      ref.watch(guestModeProvider))
                  ? (AppLocalizations.of(context)?.signIn ?? 'Sign In')
                  : (AppLocalizations.of(context)?.logOut ?? 'Log Out'),
              style: GoogleFonts.inter(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: ClayColors.coral,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(24)),
              elevation: 4,
            ),
          ),
        ),
      ],
    );
  }
}
