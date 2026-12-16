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
import 'package:reading_sanctuary_app/core/design/booklynn_tokens.dart';
import 'package:reading_sanctuary_app/core/preferences/booklynn_preferences.dart';
import 'package:reading_sanctuary_app/core/sync/providers/sync_providers.dart';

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
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  int _activeTab = 0; // 0: Settings, 1: Preferences & Support

  bool _deletingAccount = false;
  bool _scanTriggered = false;
  bool _scanningNow = false;
  int _scannedDocsCount = 0;
  String _backgroundScanStatus = 'Idle';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  bool _matchesQuery(List<String> keywords) {
    final q = _searchQuery.trim().toLowerCase();
    if (q.isEmpty) return true;
    return keywords.any((k) => k.toLowerCase().contains(q));
  }

  Future<void> _confirmResetPreferences() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Reset Experience Preferences'),
        content: const Text(
          'This restores appearance, 3D rendering quality, accessibility, '
          'reader defaults, and bookshelf preferences back to defaults. '
          'Your library books, reading history, highlights, and account data '
          'will NOT be deleted.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Reset Preferences'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    await ref.read(devicePreferencesProvider.notifier).resetToDefaults();
    await ref
        .read(accountPreferencesStateProvider.notifier)
        .resetToDefaults();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Preferences restored to defaults. Your books and reading history remain intact.',
        ),
      ),
    );
  }

  void _showFeedbackAndDiagnosticsDialog() {
    final palette = BooklynnPalette.of(context);
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Booklynn Help & Diagnostics'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Need help or want to report a bug? Open Cloud Sync & '
              'Diagnostics to copy a redacted diagnostic bundle, or browse the '
              'Help Centre for troubleshooting guides.',
            ),
            const SizedBox(height: 12),
            Text(
              'Version: 0.1.0+4012 · Backend: Railway -> Neon PostgreSQL',
              style: GoogleFonts.inter(fontSize: 12, color: palette.inkMuted),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Close'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.of(ctx).pop();
              context.push('/sync/settings');
            },
            child: const Text('Open Diagnostics'),
          ),
        ],
      ),
    );
  }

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
    final devicePrefs = ref.watch(devicePreferencesProvider);
    final deviceNotifier = ref.read(devicePreferencesProvider.notifier);
    final accountPrefs = ref.watch(accountPreferencesStateProvider);
    final accountNotifier =
        ref.read(accountPreferencesStateProvider.notifier);
    final syncStatus = ref.watch(syncStatusProvider);
    final palette = BooklynnPalette.of(context);

    final showAccount = _matchesQuery([
      'account',
      'profile',
      'password',
      'security',
      'recovery',
      'storage',
      'sync',
      'devices',
    ]);
    final showRender3D = _matchesQuery([
      '3d',
      'render',
      'quality',
      'fps',
      'frame rate',
      'shadows',
      'anti-aliasing',
      'battery',
      'performance',
    ]);
    final showAccessibility = _matchesQuery([
      'accessibility',
      'reduced motion',
      'contrast',
      'screen reader',
    ]);
    final showTheme = _matchesQuery([
      'theme',
      'display',
      'dark',
      'parchment',
      'language',
      'locale',
    ]);
    final showReadingAndAudio = _matchesQuery([
      'reading',
      'reader',
      'font',
      'bookshelf',
      'shelf',
      'material',
      'audiobook',
      'narration',
      'notifications',
      'widgets',
    ]);
    final showGeneral = _matchesQuery([
      'general',
      'startup',
      'scan',
      'files',
      'cache',
      'wifi',
      'reset',
      'privacy',
      'delete',
    ]);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Central Settings Search
        TextField(
          controller: _searchController,
          decoration: InputDecoration(
            hintText: 'Search settings (3D quality, sync, reader, contrast)...',
            prefixIcon: const Icon(Icons.search_rounded),
            suffixIcon: _searchQuery.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Clear search',
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () {
                      _searchController.clear();
                      setState(() => _searchQuery = '');
                    },
                  ),
          ),
          onChanged: (value) => setState(() => _searchQuery = value),
        ),
        const SizedBox(height: 18),

        if (!showAccount &&
            !showRender3D &&
            !showAccessibility &&
            !showTheme &&
            !showReadingAndAudio &&
            !showGeneral)
          ClayCard(
            padding: const EdgeInsets.all(20),
            child: Center(
              child: Text(
                'No settings matched "$_searchQuery".',
                style: GoogleFonts.inter(
                  fontWeight: FontWeight.w600,
                  color: palette.inkMuted,
                ),
              ),
            ),
          ),

        // 1. Account & Privacy
        if (showAccount) ...[
          Text(
            'Account & Privacy',
            style: GoogleFonts.inter(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: palette.ink,
            ),
          ),
          const SizedBox(height: 12),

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

          if (ref.watch(authNotifierProvider).isAuthenticated) ...[
            ClayTile(
              title: 'Account Recovery & Password',
              subtitle: 'Manage account recovery and verified credentials',
              color: ClayColors.coral,
              icon: Icons.security_rounded,
              onTap: () => ForgotPasswordDialog.show(
                context,
                api: ref.read(authApiServiceProvider),
                setup: true,
              ),
            ),
            const SizedBox(height: 12),
          ],

          ClayTile(
            title: 'Cloud Sync & Devices',
            subtitle:
                'Status: ${syncStatus.name} · Railway API to Neon PostgreSQL',
            color: ClayColors.lavender,
            icon: Icons.sync_rounded,
            onTap: () => context.push('/sync/settings'),
          ),
          const SizedBox(height: 20),
        ],

        // 2. 3D Rendering & Performance (Device-Scoped)
        if (showRender3D) ...[
          Text(
            '3D Rendering & Performance',
            style: GoogleFonts.inter(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: palette.ink,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Saved per device so weaker and flagship phones keep independent settings.',
            style: GoogleFonts.inter(fontSize: 12, color: palette.inkMuted),
          ),
          const SizedBox(height: 10),
          ClayCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '3D Quality Tier',
                  style: GoogleFonts.inter(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                    color: palette.ink,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    for (final mode in RenderQualityMode.values)
                      ChoiceChip(
                        label: Text(mode.label),
                        selected: devicePrefs.qualityMode == mode,
                        onSelected: (_) =>
                            deviceNotifier.setQualityMode(mode),
                      ),
                  ],
                ),
                const Divider(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Frame-Rate Limit',
                      style: GoogleFonts.inter(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                        color: palette.ink,
                      ),
                    ),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final fps in const [30, 60])
                          ChoiceChip(
                            label: Text('$fps FPS'),
                            selected: devicePrefs.maxFps == fps,
                            onSelected: (_) => deviceNotifier.setMaxFps(fps),
                          ),
                      ],
                    ),
                  ],
                ),
                const Divider(height: 16),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Dynamic 3D Shadows'),
                  subtitle:
                      const Text('Cast soft desk and bookshelf shadows'),
                  value: devicePrefs.shadowsEnabled,
                  onChanged: deviceNotifier.setShadowsEnabled,
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Anti-Aliasing'),
                  subtitle: const Text('Smooth 3D book and furniture edges'),
                  value: devicePrefs.antialiasEnabled,
                  onChanged: deviceNotifier.setAntialiasEnabled,
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Battery Saver 3D Mode'),
                  subtitle: const Text(
                    'Caps frame rate to 30 FPS and reduces GPU resolution',
                  ),
                  value: devicePrefs.batterySaver3D,
                  onChanged: deviceNotifier.setBatterySaver3D,
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
        ],

        // 3. Accessibility & Motion (Device-Scoped)
        if (showAccessibility) ...[
          Text(
            'Accessibility & Motion',
            style: GoogleFonts.inter(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: palette.ink,
            ),
          ),
          const SizedBox(height: 10),
          ClayCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '3D Motion Preference',
                  style: GoogleFonts.inter(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                    color: palette.ink,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    ChoiceChip(
                      label: const Text('Follow System'),
                      selected: devicePrefs.reducedMotionOverride == null,
                      onSelected: (_) =>
                          deviceNotifier.setReducedMotionOverride(null),
                    ),
                    ChoiceChip(
                      label: const Text('Reduced Motion'),
                      selected: devicePrefs.reducedMotionOverride == true,
                      onSelected: (_) =>
                          deviceNotifier.setReducedMotionOverride(true),
                    ),
                    ChoiceChip(
                      label: const Text('Full Motion'),
                      selected: devicePrefs.reducedMotionOverride == false,
                      onSelected: (_) =>
                          deviceNotifier.setReducedMotionOverride(false),
                    ),
                  ],
                ),
                const Divider(height: 16),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('High Contrast Borders'),
                  subtitle:
                      const Text('Stronger outlines on cards and controls'),
                  value: devicePrefs.highContrast,
                  onChanged: deviceNotifier.setHighContrast,
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Accessible Data Summaries'),
                  subtitle: const Text(
                    'Show structured numeric tables alongside 3D visuals',
                  ),
                  value: devicePrefs.screenReaderSummaries,
                  onChanged: deviceNotifier.setScreenReaderSummaries,
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
        ],

        // 4. Theme & Display (Account-Scoped)
        if (showTheme) ...[
          Text(
            'Preferences',
            style: GoogleFonts.inter(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: palette.ink,
            ),
          ),
          const SizedBox(height: 12),

          ClayTile(
            title: 'Theme & Display',
            subtitle: accountPrefs.themeChoice == AppThemeChoice.dark
                ? 'Dark Night Sanctuary active'
                : 'Porcelain & Lavender Sanctuary active',
            color: ClayColors.lavender,
            icon: Icons.palette_rounded,
            onTap: () {
              final next = accountPrefs.themeChoice == AppThemeChoice.dark
                  ? AppThemeChoice.parchment
                  : AppThemeChoice.dark;
              accountNotifier.setThemeChoice(next);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    next == AppThemeChoice.dark
                        ? 'Dark Night theme activated'
                        : 'Porcelain & Lavender theme activated',
                  ),
                ),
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
          const SizedBox(height: 20),
        ],

        // 5. Reading, Bookshelves, Audio & Widgets (Account-Scoped)
        if (showReadingAndAudio) ...[
          Text(
            'Reading, Bookshelves & Audio',
            style: GoogleFonts.inter(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: palette.ink,
            ),
          ),
          const SizedBox(height: 10),
          ClayCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: accountPrefs.defaultReaderEnvironment,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Default 3D Reading Environment',
                  ),
                  items: const [
                    DropdownMenuItem(
                        value: 'cozyDesk', child: Text('Cozy Reading Desk')),
                    DropdownMenuItem(
                        value: 'naturalDaylight',
                        child: Text('Natural Daylight')),
                    DropdownMenuItem(
                        value: 'darkAcademia', child: Text('Dark Academia')),
                    DropdownMenuItem(
                        value: 'minimalStudio', child: Text('Minimal Studio')),
                    DropdownMenuItem(
                        value: 'distractionFree',
                        child: Text('Distraction-Free Focus')),
                  ],
                  onChanged: (v) {
                    if (v != null) accountNotifier.setDefaultReaderEnvironment(v);
                  },
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: accountPrefs.readerFontFamily,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Reader Typography Family',
                  ),
                  items: const [
                    DropdownMenuItem(value: 'Inter', child: Text('Inter')),
                    DropdownMenuItem(value: 'Lora', child: Text('Lora Serif')),
                    DropdownMenuItem(value: 'Georgia', child: Text('Georgia')),
                    DropdownMenuItem(value: 'Nunito', child: Text('Nunito')),
                  ],
                  onChanged: (v) {
                    if (v != null) accountNotifier.setReaderFontFamily(v);
                  },
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Reader Text Scale'),
                    Text('${(accountPrefs.readerFontScale * 100).round()}%'),
                  ],
                ),
                Slider(
                  value: accountPrefs.readerFontScale,
                  min: 0.8,
                  max: 1.6,
                  divisions: 8,
                  onChanged: accountNotifier.setReaderFontScale,
                ),
                DropdownButtonFormField<String>(
                  initialValue: accountPrefs.bookshelfMaterial,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Default Bookshelf Finish',
                  ),
                  items: const [
                    DropdownMenuItem(value: 'oak', child: Text('Natural Oak')),
                    DropdownMenuItem(
                        value: 'walnut', child: Text('Dark Walnut')),
                    DropdownMenuItem(value: 'cream', child: Text('Warm Cream')),
                    DropdownMenuItem(value: 'sage', child: Text('Sage Green')),
                    DropdownMenuItem(
                        value: 'matteBlack', child: Text('Matte Black')),
                  ],
                  onChanged: (v) {
                    if (v != null) accountNotifier.setBookshelfMaterial(v);
                  },
                ),
                const SizedBox(height: 8),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.headphones_rounded),
                  title: const Text('Audiobook & Narration Settings'),
                  subtitle:
                      const Text('Playback speed, sleep timer & Read-Aloud'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => context.push('/audiobooks/settings'),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.notifications_outlined),
                  title: const Text('Notification Schedule & Preferences'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => context.push('/notifications'),
                ),
                const ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.widgets_outlined),
                  title: Text('Home-Screen Widgets (13 Active)'),
                  subtitle: Text(
                    'Streak, Reader, Voice Recorder, and Audiobook widgets sync with your active Booklynn account.',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
        ],

        // 6. General, Sync Policy, Cache & File Scan
        if (showGeneral) ...[
          Text(
            'General',
            style: GoogleFonts.inter(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: palette.ink,
            ),
          ),
          const SizedBox(height: 12),
          ClayCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Wi-Fi Only Background Sync'),
                  subtitle: const Text(
                    'Pause large sync payloads when on cellular connections',
                  ),
                  value: accountPrefs.wifiOnlySync,
                  onChanged: accountNotifier.setWifiOnlySync,
                ),
                const Divider(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Temporary Device Cache Limit'),
                    Wrap(
                      spacing: 6,
                      children: [
                        for (final mb in const [128, 256, 512])
                          ChoiceChip(
                            label: Text('$mb MB'),
                            selected: devicePrefs.cacheLimitMb == mb,
                            onSelected: (_) => deviceNotifier.setCacheLimitMb(mb),
                          ),
                      ],
                    ),
                  ],
                ),
                const Divider(height: 14),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Private Analytics Mode'),
                  subtitle: const Text(
                    'Keep detailed reading habit summaries local to your study',
                  ),
                  value: accountPrefs.privateAnalyticsMode,
                  onChanged: accountNotifier.setPrivateAnalyticsMode,
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _buildGeneralAndFileScanSection(),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _confirmResetPreferences,
                  icon: const Icon(Icons.restore_rounded),
                  label: const Text('Reset Preferences'),
                ),
              ),
            ],
          ),
        ],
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
    final isDark = ref.watch(themeProvider) == AppThemeChoice.dark;
    final accountPrefs = ref.watch(accountPreferencesStateProvider);
    final accountNotifier =
        ref.read(accountPreferencesStateProvider.notifier);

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
        // Night Mode & Automatic Sync (real reactive state!)
        Row(
          children: [
            Expanded(
              child: ClayCard(
                color: isDark ? ClayColors.deepPurple : ClayColors.lavender,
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
                    Icon(
                      isDark
                          ? Icons.nightlight_round
                          : Icons.nightlight_outlined,
                      color: Colors.white,
                      size: 22,
                    ),
                  ],
                ),
                onTap: () {
                  final next = isDark
                      ? AppThemeChoice.parchment
                      : AppThemeChoice.dark;
                  accountNotifier.setThemeChoice(next);
                },
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: ClayCard(
                color: accountPrefs.autoSyncEnabled
                    ? ClayColors.skyBlue
                    : ClayColors.softLilac,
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
                    Icon(
                      accountPrefs.autoSyncEnabled
                          ? Icons.sync_rounded
                          : Icons.sync_disabled_rounded,
                      color: const Color(0xFF244463),
                      size: 22,
                    ),
                  ],
                ),
                onTap: () => accountNotifier
                    .setAutoSyncEnabled(!accountPrefs.autoSyncEnabled),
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
                onTap: _showFeedbackAndDiagnosticsDialog,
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
