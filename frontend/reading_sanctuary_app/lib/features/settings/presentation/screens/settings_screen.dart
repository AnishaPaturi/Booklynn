import '../../../../core/rendering3d/quality_config.dart';
import '../../../../core/rendering3d/render_preference.dart';
import '../../../authentication/presentation/widgets/forgot_password_dialog.dart';
import 'package:flutter/material.dart';
import '../../../notifications/booklynn_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:reading_sanctuary_app/app/locale_provider.dart';
import 'package:reading_sanctuary_app/app/theme/app_theme.dart';

import 'package:reading_sanctuary_app/core/widgets/clay_components.dart';
import 'package:reading_sanctuary_app/l10n/app_localizations.dart';
import 'package:reading_sanctuary_app/shared/models/book.dart';
import 'package:reading_sanctuary_app/shared/services/providers.dart';
import 'package:reading_sanctuary_app/features/authentication/presentation/providers/auth_provider.dart';
import 'package:reading_sanctuary_app/features/book_discovery/providers/book_discovery_providers.dart';
import 'package:reading_sanctuary_app/features/home/presentation/widgets/reader_sidebar.dart';
import 'package:reading_sanctuary_app/features/library/widgets/clay_decorations.dart';
import '../providers/general_settings_provider.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  bool _nightMode = false;
  bool _autoSync = true;
  int _activeTab = 0; // 0: Settings, 1: Preferences & Support

  bool _deletingAccount = false;
  bool _scanTriggered = false;
  bool _scanningNow = false;
  int _scannedDocsCount = 0;
  String _backgroundScanStatus = 'Idle';

  Future<void> _confirmAccountDeletion() async {
    if (_deletingAccount) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete Account'),
        content: const Text(
          'This permanently deletes your Booklynn account and its '
          'server-stored library and reading data. This cannot be undone. '
          'Books and recordings stored on this device are kept.',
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

  final _renderQualityKey = GlobalKey();

  Future<void> _searchSettings() async {
    final destination = await showSearch<int>(
      context: context,
      delegate: _SettingsSearch(),
    );
    if (!mounted || destination == null) return;
    switch (destination) {
      case 0:
        setState(() => _activeTab = 1);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final target = _renderQualityKey.currentContext;
          if (target != null) Scrollable.ensureVisible(target);
        });
      case 1:
        context.push('/sync/settings');
      case 2:
        context.push('/notifications');
      case 3:
        context.push('/help');
      case 4:
        context.go('/profile');
    }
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
        IconButton(
          tooltip: 'Search settings',
          icon: const Icon(Icons.search),
          onPressed: _searchSettings,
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

        if (ref.watch(authNotifierProvider).isAuthenticated)
          ClayTile(
            title: 'Privacy & Security',
            subtitle: 'Private profile and account recovery',
            color: ClayColors.coral,
            icon: Icons.security_rounded,
            onTap: () => ForgotPasswordDialog.show(
              context,
              api: ref.read(authApiServiceProvider),
              setup: true,
            ),
          ),
        if (ref.watch(authNotifierProvider).isAuthenticated)
          ClayTile(
            title: 'Storage & Sync',
            subtitle: 'Sync your library and reading progress',
            color: ClayColors.lavender,
            icon: Icons.sync_rounded,
            onTap: () => context.push('/sync/settings'),
          ),
        const SizedBox(height: 16),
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
        const SizedBox(height: 24),

        // 3. General & Startup
        Text(
          'General',
          style: GoogleFonts.inter(
            fontSize: 17,
            fontWeight: FontWeight.w800,
            color: ClayColors.textDark,
          ),
        ),
        const SizedBox(height: 12),
        _buildGeneralAndFileScanSection(),
      ],
    );
  }

  Future<void> _startFileScan() async {
    if (_scanningNow) return;
    setState(() {
      _scanningNow = true;
      _scanTriggered = true;
      _backgroundScanStatus = 'Scanning active folders...';
    });
    try {
      final general = ref.read(generalSettingsProvider);
      final folderManager = ref.read(folderManagerServiceProvider);
      if (!folderManager.isInitialized) {
        await folderManager.initialize();
      }
      final scanner = ref.read(bookScannerServiceProvider)
        ..includeHiddenDotFiles = general.showHiddenDotFiles
        ..scanArea = general.scanArea;
      final found = await scanner.scanAllFolders(useBackgroundSnapshot: false);
      if (!mounted) return;
      setState(() {
        _scannedDocsCount = found.length;
        _backgroundScanStatus = 'Completed (${found.length} files)';
      });
    } catch (_) {
      if (mounted) {
        setState(() => _backgroundScanStatus = 'Scan error');
      }
    } finally {
      if (mounted) {
        setState(() => _scanningNow = false);
      }
    }
  }

  Widget _buildGeneralAndFileScanSection() {
    final general = ref.watch(generalSettingsProvider);
    final notifier = ref.read(generalSettingsProvider.notifier);
    final books = ref.watch(booksProvider).valueOrNull ?? const <Book>[];
    final activeBooks =
        books.where((b) => b.status != ReadingStatus.deleted).toList();
    final totalDocs = _scanTriggered
        ? (_scannedDocsCount > 0 ? _scannedDocsCount : activeBooks.length)
        : activeBooks.length;
    final totalAuthors = activeBooks
        .map((b) => b.author.trim())
        .where((a) => a.isNotEmpty)
        .toSet()
        .length;
    final totalSeries = activeBooks
        .map((b) => b.series?.trim() ?? '')
        .where((s) => s.isNotEmpty)
        .toSet()
        .length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClayCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
              'Read book when start',
              style: GoogleFonts.inter(
                fontWeight: FontWeight.w700,
                fontSize: 14.5,
                color: ClayColors.textDark,
              ),
            ),
            subtitle: Text(
              'Continue reading the last book on app startup',
              style: GoogleFonts.inter(
                fontSize: 12,
                color: ClayColors.textMuted,
              ),
            ),
            value: general.readBookOnStartup,
            onChanged: notifier.setReadBookOnStartup,
          ),
        ),
        const SizedBox(height: 16),
        Text(
          'File Scan',
          style: GoogleFonts.inter(
            fontSize: 17,
            fontWeight: FontWeight.w800,
            color: ClayColors.textDark,
          ),
        ),
        const SizedBox(height: 10),
        ClayCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  'Auto start',
                  style: GoogleFonts.inter(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                    color: ClayColors.textDark,
                  ),
                ),
                subtitle: Text(
                  'Automatically scan for new books on launch',
                  style: GoogleFonts.inter(
                      fontSize: 12, color: ClayColors.textMuted),
                ),
                value: general.autoStartScan,
                onChanged: notifier.setAutoStartScan,
              ),
              const Divider(height: 16),
              DropdownButtonFormField<FileScanArea>(
                initialValue: general.scanArea,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Scan area'),
                items: [
                  for (final area in FileScanArea.values)
                    DropdownMenuItem(value: area, child: Text(area.label)),
                ],
                onChanged: (area) {
                  if (area != null) notifier.setScanArea(area);
                },
              ),
              const SizedBox(height: 10),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  'Hidden files',
                  style: GoogleFonts.inter(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                    color: ClayColors.textDark,
                  ),
                ),
                subtitle: Text(
                  'Show files and folders starting with a dot (.)',
                  style: GoogleFonts.inter(
                      fontSize: 12, color: ClayColors.textMuted),
                ),
                value: general.showHiddenDotFiles,
                onChanged: notifier.setShowHiddenDotFiles,
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: _scanningNow ? null : _startFileScan,
                      icon: Icon(_scanningNow
                          ? Icons.sync_rounded
                          : Icons.search_rounded),
                      label: Text(_scanningNow ? 'Scanning...' : 'Start scan'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  OutlinedButton.icon(
                    onPressed: () => context.push('/discover-books'),
                    icon: const Icon(Icons.folder_open_rounded, size: 18),
                    label: const Text('Folders'),
                  ),
                ],
              ),
              if (_scanTriggered) ...[
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF3EEFA),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Total documents: $totalDocs',
                          style: GoogleFonts.inter(
                              fontWeight: FontWeight.w600, fontSize: 13)),
                      Text('Total authors: $totalAuthors',
                          style: GoogleFonts.inter(
                              fontWeight: FontWeight.w600, fontSize: 13)),
                      Text('Total series: $totalSeries',
                          style: GoogleFonts.inter(
                              fontWeight: FontWeight.w600, fontSize: 13)),
                      Text('Background task: $_backgroundScanStatus',
                          style: GoogleFonts.inter(
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                              color: ClayColors.deepPurple)),
                    ],
                  ),
                ),
              ],
            ],
          ),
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
                        await ref.read(localeProvider.notifier).setLocale(null);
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

        if (supportsBooklynnNotifications) ...[
          ListTile(
            leading: const Icon(Icons.notifications_outlined),
            title: const Text('Notifications'),
            onTap: () => openBooklynnNotifications(context),
          ),
          const SizedBox(height: 12),
        ],
        ValueListenableBuilder<RenderQualityTier?>(
          valueListenable: RenderPreference.selected,
          builder: (context, quality, _) => ListTile(
            leading: const Icon(Icons.view_in_ar_outlined),
            key: _renderQualityKey,
            title: const Text('3D rendering quality'),
            subtitle: const Text('Applies on this device'),
            trailing: DropdownButton<RenderQualityTier?>(
              value: quality,
              items: const [
                DropdownMenuItem(value: null, child: Text('Automatic')),
                DropdownMenuItem(
                    value: RenderQualityTier.powerSaver,
                    child: Text('Battery saver')),
                DropdownMenuItem(
                    value: RenderQualityTier.balanced, child: Text('Balanced')),
                DropdownMenuItem(
                    value: RenderQualityTier.high, child: Text('High')),
              ],
              onChanged: (tier) async {
                try {
                  if (await RenderPreference.save(tier)) return;
                } catch (_) {}
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                      content: Text('Could not save rendering quality.')),
                );
              },
            ),
          ),
        ),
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

        ClayTile(
          title: 'Help & About Booklynn',
          color: ClayColors.darkNavy,
          icon: Icons.info_outline,
          onTap: () => context.push('/help'),
        ),
        const SizedBox(height: 16),

        if (ref.watch(authNotifierProvider).isAuthenticated) ...[
          ListTile(
            leading: const Icon(Icons.key_outlined),
            title: const Text('Account recovery'),
            onTap: () => ForgotPasswordDialog.show(
              context,
              api: ref.read(authApiServiceProvider),
              setup: true,
            ),
          ),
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
                  _deletingAccount ? 'Deleting account…' : 'Delete Account'),
            ),
          ),
          const SizedBox(height: 12),
        ],

        // Log out
        SizedBox(
          width: double.infinity,
          height: 48,
          child: ElevatedButton.icon(
            onPressed: _deletingAccount
                ? null
                : () async {
                    await ref.read(authNotifierProvider.notifier).logout();
                    if (mounted) {
                      context.go('/login');
                    }
                  },
            icon: Icon(
              Icons.logout_rounded,
              color: Colors.white,
              size: 20,
            ),
            label: Text(
              AppLocalizations.of(context)?.logOut ?? 'Log Out',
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

class _SettingsSearch extends SearchDelegate<int> {
  static const _items = [
    ('3D rendering quality', 'Appearance, battery saver and performance'),
    ('Storage & Sync', 'Cloud data, offline changes and diagnostics'),
    ('Notifications', 'Reminders, inbox and permissions'),
    ('Help', 'Support and troubleshooting'),
    ('Profile', 'Account details and reading identity'),
  ];

  @override
  List<Widget> buildActions(BuildContext context) => [
        IconButton(
            tooltip: 'Clear search',
            icon: const Icon(Icons.clear),
            onPressed: () {
              query = '';
              showSuggestions(context);
            }),
      ];

  @override
  Widget buildLeading(BuildContext context) => BackButton(
        onPressed: () => Navigator.of(context).pop(),
      );

  @override
  Widget buildResults(BuildContext context) => buildSuggestions(context);

  @override
  Widget buildSuggestions(BuildContext context) {
    final terms = query.toLowerCase().trim().split(RegExp(r'\s+'));
    final matches = _items.indexed.where((entry) {
      final text = '${entry.$2.$1} ${entry.$2.$2}'.toLowerCase();
      return terms.every(text.contains);
    }).toList();
    if (matches.isEmpty)
      return const Center(child: Text('No settings match your search.'));
    return ListView(
      children: [
        for (final (index, item) in matches)
          ListTile(
              title: Text(item.$1),
              subtitle: Text(item.$2),
              onTap: () => close(context, index)),
      ],
    );
  }
}
