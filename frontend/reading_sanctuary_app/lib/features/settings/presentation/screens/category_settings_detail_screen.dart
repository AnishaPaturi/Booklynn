import 'dart:io';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import '../../local_library_recovery.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/account_preferences.dart';
import '../../../../core/network/network_providers.dart';
import '../../../../core/widgets/clay_components.dart';

class SettingsCategoryMeta {
  final String key;
  final String title;
  final String subtitle;
  final IconData icon;
  final List<String> toggles;

  const SettingsCategoryMeta({
    required this.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.toggles,
  });
}

const List<SettingsCategoryMeta> booklynnAll16Settings = [
  SettingsCategoryMeta(
    key: 'account_profile',
    title: '1. Account & Profile',
    subtitle: 'Name, username, bio, avatar, sessions, security',
    icon: Icons.person_outline_rounded,
    toggles: [
      'Public Reader Discovery',
      'Show Literary Rank & XP',
      'Sync Connected Devices'
    ],
  ),
  SettingsCategoryMeta(
    key: 'appearance',
    title: '2. Appearance & Personalization',
    subtitle: 'Light/Dark schedule, density, haptics, animations, reading lamp',
    icon: Icons.palette_outlined,
    toggles: [
      'Sunrise/Sunset Theme Schedule',
      'Reduced Motion / Minimal Animations',
      'Haptic Feedback',
      'Compact Navigation Labels'
    ],
  ),
  SettingsCategoryMeta(
    key: 'library_imports',
    title: '3. Library & Imports',
    subtitle:
        'Layout, folder scans, hidden files, duplicate checks, metadata fetch',
    icon: Icons.library_books_outlined,
    toggles: [
      'Auto Metadata Refresh on Import',
      'Duplicate Checksum Detection',
      'Include Hidden Files in Scans',
      'Confirm Metadata Review Before Save'
    ],
  ),
  SettingsCategoryMeta(
    key: 'bookshelves_artwork',
    title: '4. Bookshelves & Artwork',
    subtitle: 'Display modes, R02 spine discovery, designed fallback, sizing',
    icon: Icons.shelves,
    toggles: [
      'Auto-Acquire R02 Verified Spines',
      'Allow Designed Spine Fallback',
      'Preserve Per-Book Hybrid Orientation',
      'Show 3D Figurines & Decor'
    ],
  ),
  SettingsCategoryMeta(
    key: 'reading_preferences',
    title: '5. Reading Preferences',
    subtitle: 'Reader themes, fonts, hyphenation, margins, per-book overrides',
    icon: Icons.menu_book_rounded,
    toggles: [
      'Save Reader Styles Per Book',
      'Hyphenation Enabled',
      'Volume Key Page Turn',
      'Auto Margin Crop for PDFs'
    ],
  ),
  SettingsCategoryMeta(
    key: 'audio_narration',
    title: '6. Audio & Narration',
    subtitle:
        'Standard TTS voices, smart skip, AI Multi-Voice styles & budgets',
    icon: Icons.headphones_rounded,
    toggles: [
      'Skip Repeated Headers & Footers',
      'Skip Page Numbers',
      'Continue Next Chapter Automatically',
      'Reuse Series Character Voices',
      'Background Pre-Generate Next Chapter'
    ],
  ),
  SettingsCategoryMeta(
    key: 'reading_sync',
    title: '7. Reading Synchronization',
    subtitle: '5-mode canonical position sync, read-along highlight, alignment',
    icon: Icons.sync_rounded,
    toggles: [
      'Unified 5-Mode Canonical Sync',
      'Word-Level Live Read-Along',
      'Tap Word to Seek Audio',
      'Auto-Scroll & Auto-Turn Page',
      'Keep Independent Progress on Abridged Editions'
    ],
  ),
  SettingsCategoryMeta(
    key: 'ai_discover',
    title: '8. Booklynn AI & Discover',
    subtitle: 'Response tone, AI privacy permissions, spoiler-free guards',
    icon: Icons.auto_awesome_rounded,
    toggles: [
      'Spoiler-Free Protection Active',
      'Allow AI Access to Highlights',
      'Allow AI Access to Journal & Voice Notes',
      'Hide Already Owned Books in Discover',
      'Hide DNF Books in Recommendations'
    ],
  ),
  SettingsCategoryMeta(
    key: 'journal_voice',
    title: '9. Journal & Voice Recording',
    subtitle: 'Scrapbook templates, AI grammar/organize, draft recovery',
    icon: Icons.edit_note_rounded,
    toggles: [
      'Auto-Create Journal Template on Book Completion',
      'Preserve Original Audio & Transcripts',
      'Separate Reread Journal Entries',
      'Auto Grammar & Capitalization Cleanup'
    ],
  ),
  SettingsCategoryMeta(
    key: 'goals_stats',
    title: '10. Goals, Statistics & Achievements',
    subtitle: 'Annual/weekly goals, rest days, grace days, streak rules',
    icon: Icons.emoji_events_outlined,
    toggles: [
      'Include Audiobooks in Book Goals',
      'Include Rereads in Statistics',
      'Include Novellas',
      'Allow Streak Grace Days',
      'Respect Reduced Motion on Celebrations'
    ],
  ),
  SettingsCategoryMeta(
    key: 'notifications',
    title: '11. Notifications & Reminders',
    subtitle:
        'Daily reminders, release alerts, Sideloadly 7-day refresh alerts',
    icon: Icons.notifications_none_rounded,
    toggles: [
      'Daily Reading Reminders',
      'Followed Author & Series Releases',
      'Import & Scan Completion Alerts',
      'Sideloadly 7-Day Signing Refresh Reminder',
      'Quiet Hours (22:00–07:00)'
    ],
  ),
  SettingsCategoryMeta(
    key: 'widgets',
    title: '12. Widgets',
    subtitle:
        'Sync privacy, widget font size, quick dictation & shelf snapshots',
    icon: Icons.widgets_outlined,
    toggles: [
      'Hide Book Titles on Lock Screen Widgets',
      'Auto Refresh Widget Snapshots',
      'Sync Reader Text Passages Offline'
    ],
  ),
  SettingsCategoryMeta(
    key: 'storage_backup',
    title: '13. Storage, Sync & Backup',
    subtitle: 'Device & cloud usage, duplicate cleanup, Wi-Fi-only transfers',
    icon: Icons.cloud_done_outlined,
    toggles: [
      'Download Large Audiobooks on Wi-Fi Only',
      'Auto-Clean Temporary Upload Chunks',
      'Offline Sync Queue Enabled'
    ],
  ),
  SettingsCategoryMeta(
    key: 'privacy_security',
    title: '14. Privacy & Security',
    subtitle:
        'Data minimization, local-first storage, active session protection',
    icon: Icons.shield_outlined,
    toggles: [
      'Keep Journal & Voice Notes Private by Default',
      'Require Confirmation Before Cloud AI Calls',
      'Redact Sensitive Info in Diagnostics'
    ],
  ),
  SettingsCategoryMeta(
    key: 'accessibility',
    title: '15. Accessibility',
    subtitle:
        'High-contrast labels, OpenDyslexic support, touch target padding',
    icon: Icons.accessibility_new_rounded,
    toggles: [
      'High-Contrast Text Mode',
      'Large Touch Targets (48dp Minimum)',
      'Prefer Screen-Reader Semantic Descriptions'
    ],
  ),
  SettingsCategoryMeta(
    key: 'help_about',
    title: '16. Help, Updates & About',
    subtitle: 'Diagnostics, Sideloadly IPA instructions, Railway & Neon status',
    icon: Icons.help_outline_rounded,
    toggles: ['Include Anonymized Diagnostics in Support Reports'],
  ),
];

class CategorySettingsDetailScreen extends ConsumerStatefulWidget {
  final SettingsCategoryMeta category;

  const CategorySettingsDetailScreen({super.key, required this.category});

  @override
  ConsumerState<CategorySettingsDetailScreen> createState() =>
      _CategorySettingsDetailScreenState();
}

class _CategorySettingsDetailScreenState
    extends ConsumerState<CategorySettingsDetailScreen> {
  final Map<String, bool> _values = {};
  bool _loading = true;
  bool _saving = false;

  String get _prefKey => 'booklynn_settings_cat_v1:${widget.category.key}';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final prefs = await AccountPreferences.getInstance();
    final raw = prefs.getString(_prefKey);
    Map<String, dynamic> decoded = {};
    if (raw != null) {
      try {
        decoded = jsonDecode(raw) as Map<String, dynamic>;
      } catch (_) {}
    }
    for (final t in widget.category.toggles) {
      _values[t] = (decoded[t] as bool?) ?? true;
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _toggle(String key, bool val) async {
    setState(() {
      _values[key] = val;
      _saving = true;
    });
    final prefs = await AccountPreferences.getInstance();
    await prefs.setString(_prefKey, jsonEncode(_values));
    try {
      await ref.read(apiClientProvider).put(
        '/settings/profiles/${widget.category.key}',
        body: {'settingsJson': jsonEncode(_values)},
      );
    } catch (_) {}
    if (mounted) setState(() => _saving = false);
  }

  Future<void> _resetCategory() async {
    final prefs = await AccountPreferences.getInstance();
    await prefs.remove(_prefKey);
    setState(() {
      for (final t in widget.category.toggles) {
        _values[t] = true;
      }
    });
    try {
      await ref
          .read(apiClientProvider)
          .delete('/settings/profiles/${widget.category.key}');
    } catch (_) {}
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Reset ${widget.category.title} to defaults.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFEEEAFD),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Text(
          widget.category.title,
          style: GoogleFonts.nunito(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: const Color(0xFF281B45),
          ),
        ),
        actions: [
          TextButton(onPressed: _resetCategory, child: const Text('Reset')),
        ],
      ),
      body: _loading
          ? const Center(
              child: CircularProgressIndicator(color: ClayColors.deepPurple),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
              children: [
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    widget.category.subtitle,
                    style: GoogleFonts.inter(
                        fontSize: 13, color: const Color(0xFF5D4E7B)),
                  ),
                ),
                if (widget.category.key == 'storage_backup' &&
                    AccountPreferences.isScoped)
                  const _RecoveryPanel(),
                for (final t in widget.category.toggles)
                  Card(
                    color: Colors.white,
                    margin: const EdgeInsets.only(bottom: 10),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16)),
                    child: SwitchListTile(
                      activeColor: ClayColors.deepPurple,
                      title: Text(
                        t,
                        style: GoogleFonts.inter(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF281B45),
                        ),
                      ),
                      value: _values[t] ?? true,
                      onChanged: (v) => _toggle(t, v),
                    ),
                  ),
                if (_saving)
                  const Padding(
                    padding: EdgeInsets.only(top: 8),
                    child: Text(
                      'Syncing setting to Railway...',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12, color: Colors.black54),
                    ),
                  ),
              ],
            ),
    );
  }
}

class _RecoveryPanel extends StatefulWidget {
  const _RecoveryPanel();
  @override
  State<_RecoveryPanel> createState() => _RecoveryPanelState();
}

class _RecoveryPanelState extends State<_RecoveryPanel> {
  bool busy = false;
  String message = '';
  Future<void> run(String operation) async {
    if (busy) return;
    setState(() {
      busy = true;
      message = '';
    });
    try {
      final service = await LocalLibraryRecovery.open();
      switch (operation) {
        case 'backup':
          message = 'Saved ${await service.backup()} files on this device.';
        case 'restore':
          message =
              'Restored ${await service.restore()} missing files. Restart Booklynn to reload the library.';
        case 'clean':
          if (!mounted) return;
          final approved = await showDialog<bool>(
              context: context,
              builder: (ctx) => AlertDialog(
                      title: const Text('Remove older backups?'),
                      content: const Text(
                          'Only the latest completed backup will be kept. Files found only in older backups cannot be recovered.'),
                      actions: [
                        TextButton(
                            onPressed: () => Navigator.pop(ctx, false),
                            child: const Text('Cancel')),
                        TextButton(
                            onPressed: () => Navigator.pop(ctx, true),
                            child: const Text('Remove older backups'))
                      ]));
          if (approved == true)
            message =
                'Removed ${await service.cleanOlderBackups()} older backups.';
        case 'manifest':
          final rows = await service.inventory();
          final data = jsonEncode([
            for (final item in rows)
              {
                'title': item.title,
                'sha256': item.hash,
                'missing': !await item.file.exists()
              }
          ]);
          await service.check();
          await FilePicker.platform.saveFile(
              fileName: 'booklynn-media.json',
              bytes: Uint8List.fromList(utf8.encode(data)));
        case 'relink':
          final missing = [
            for (final item in await service.inventory())
              if (!await item.file.exists()) item
          ];
          if (missing.isEmpty) {
            message = 'No missing fingerprinted files.';
            return;
          }
          await service.check();
          if (!mounted) return;
          final item = await showModalBottomSheet<MediaEntry>(
              context: context,
              builder: (ctx) => SafeArea(
                  child: ListView.builder(
                      itemCount: missing.length,
                      itemBuilder: (_, i) => ListTile(
                          title: Text(missing[i].title),
                          subtitle: Text(missing[i].file.uri.pathSegments.last),
                          onTap: () => Navigator.pop(ctx, missing[i])))));
          if (item == null) return;
          final selection = await FilePicker.platform.pickFiles();
          final path = selection?.files.single.path;
          if (path == null) return;
          await service.relink(item, File(path));
          message = 'File matched and restored.';
      }
    } on StateError catch (e) {
      message = e.message;
    } catch (_) {
      message = 'Could not finish. Check available space and file access.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Card(
      child: Padding(
          padding: const EdgeInsets.all(14),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Local recovery',
                style: Theme.of(context).textTheme.titleMedium),
            const Text(
                'Backups use additional device space and are lost if you uninstall. Restore fills missing files and absent catalogs only. The exported list contains titles and fingerprints, without media.'),
            for (final action in const {
              'backup': 'Back up on this device',
              'restore': 'Restore missing files',
              'manifest': 'Export fingerprint list',
              'relink': 'Find and relink missing files',
              'clean': 'Remove older backups'
            }.entries)
              TextButton(
                  onPressed: busy ? null : () => run(action.key),
                  child: Text(action.value)),
            if (busy) const LinearProgressIndicator(),
            if (message.isNotEmpty) Text(message),
          ])));
}
