import 'dart:convert';

import '../../../../core/design/booklynn_tokens.dart';
import '../../../../core/preferences/booklynn_preferences.dart';
import '../../../../features/book_discovery/services/local_device_books_service.dart';
import '../../../../features/authentication/presentation/providers/auth_provider.dart';
import '../../../../shared/services/providers.dart';
import '../../../../shared/services/http_book_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../../../core/widgets/clay_components.dart';
import '../../models/sync_models.dart';
import '../../providers/sync_providers.dart';
import '../widgets/sync_conflict_card.dart';

final _localStorageSummary = FutureProvider((ref) async {
  ref.watch(authNotifierProvider.select((state) => state.user?.id));
  ref.watch(booksProvider);
  final books = await LocalDeviceBooksService().getLocalBooks();
  final files = {
    for (final book in books)
      for (final file in book.files)
        if (file.storageKey?.startsWith('sha256:') ?? false)
          file.id: file.fileSize,
  };
  return (
    books
        .where((book) => book.files.any((file) => files.containsKey(file.id)))
        .length,
    files.values.fold<int>(0, (total, bytes) => total + bytes)
  );
});

class SyncSettingsScreen extends ConsumerStatefulWidget {
  const SyncSettingsScreen({super.key});

  @override
  ConsumerState<SyncSettingsScreen> createState() => _SyncSettingsScreenState();
}

class _SyncSettingsScreenState extends ConsumerState<SyncSettingsScreen> {
  List<SyncDeviceModel> _devices = [];
  bool _loadingDevices = false;

  @override
  void initState() {
    super.initState();
    _loadDevices();
  }

  Future<void> _loadDevices() async {
    setState(() => _loadingDevices = true);
    try {
      final api = ref.read(syncApiServiceProvider);
      final list = await api.listDevices();
      if (mounted) setState(() => _devices = list);
    } catch (_) {
      // Ignored if offline
    } finally {
      if (mounted) setState(() => _loadingDevices = false);
    }
  }

  bool _syncingLibrary = false;

  Future<void> _syncNow() async {
    if (_syncingLibrary) return;
    setState(() => _syncingLibrary = true);
    final engine = ref.read(syncEngineProvider);
    final repository = ref.read(bookRepositoryProvider);
    try {
      String? result;
      if (repository is HttpBookRepository && repository.syncLocalImports) {
        result = await repository.syncLocalLibrary();
      }
      final synced = await engine.syncNow();
      if (!mounted) return;
      ref.invalidate(booksProvider);
      await _loadDevices();
      if (!mounted) return;
      final syncMessage = synced
          ? 'Account sync complete.'
          : engine.sanitizedLastError ?? 'Account sync could not finish.';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content:
                Text([if (result != null) result, syncMessage].join('\n'))),
      );
    } finally {
      if (mounted) setState(() => _syncingLibrary = false);
    }
  }

  String _headlineForStatus(
    SyncStatus status, {
    required bool isAuthenticated,
    required int pendingCount,
  }) {
    if (!isAuthenticated) return 'Sign In Required for Cloud Sync';
    return switch (status) {
      SyncStatus.synced => pendingCount > 0
          ? 'Pending Upload ($pendingCount queued)'
          : 'Synchronized with Neon',
      SyncStatus.syncing => 'Synchronizing...',
      SyncStatus.offline => 'Offline Mode',
      SyncStatus.pendingChanges => 'Pending Upload ($pendingCount queued)',
      SyncStatus.error => 'Sync Error',
    };
  }

  Future<void> _copyDiagnostics({required bool isAuthenticated}) async {
    final engine = ref.read(syncEngineProvider);
    final payload = const JsonEncoder.withIndent('  ')
        .convert(engine.buildDiagnostics(isAuthenticated: isAuthenticated));
    await Clipboard.setData(ClipboardData(text: payload));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Redacted sync diagnostics copied to clipboard.'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final storage = ref.watch(_localStorageSummary);
    final status = ref.watch(syncStatusProvider);
    final engine = ref.watch(syncEngineProvider);
    final localDb = ref.watch(localStorageDbProvider);
    final conflicts = ref.watch(syncConflictsProvider);
    final accountPrefs = ref.watch(accountPreferencesStateProvider);
    final accountNotifier =
        ref.read(accountPreferencesStateProvider.notifier);
    final authState = ref.watch(authNotifierProvider);
    final palette = BooklynnPalette.of(context);
    final lastSync = localDb.getLastSyncTime();
    final deviceId = localDb.getDeviceId() ?? 'Not registered';
    final deviceName = localDb.getDeviceName() ?? 'Current Device';
    final cursor = localDb.getLastSyncCursor();

    final timeFormatter = DateFormat.yMMMd().add_jms();

    return Scaffold(
      backgroundColor: palette.canvasTop,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_rounded, color: palette.ink),
          tooltip: 'Back',
          onPressed: () =>
              context.canPop() ? context.pop() : context.go('/settings'),
        ),
        title: Text(
          'Storage & Sync',
          style: GoogleFonts.inter(
            color: palette.ink,
            fontWeight: FontWeight.w800,
            fontSize: 18,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Copy sync diagnostics',
            icon: Icon(Icons.content_copy_outlined, color: palette.accent),
            onPressed: () =>
                _copyDiagnostics(isAuthenticated: authState.isAuthenticated),
          ),
          IconButton(
            icon: Icon(Icons.refresh_rounded, color: palette.accent),
            tooltip: 'Sync Now',
            onPressed: engine.isSyncing || _syncingLibrary ? null : _syncNow,
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: RefreshIndicator(
        color: ClayColors.deepPurple,
        onRefresh: _syncNow,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(
            parent: BouncingScrollPhysics(),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 800),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Cloud Architecture Transparency Banner
                  ClayCard(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        Icon(Icons.dns_outlined, color: palette.accent),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Flutter App -> Railway API -> Neon PostgreSQL',
                                style: GoogleFonts.inter(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 13.5,
                                  color: palette.ink,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Your library, reading positions, highlights, and account preferences persist in Neon across devices.',
                                style: GoogleFonts.inter(
                                  fontSize: 12,
                                  color: palette.inkMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  if (!authState.isAuthenticated)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: ClayCard(
                        padding: const EdgeInsets.all(14),
                        child: Row(
                          children: [
                            const Icon(Icons.lock_outline_rounded,
                                color: Color(0xFFB33951)),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'Signed out: sign in to enable cloud sync with Railway & Neon.',
                                style: GoogleFonts.inter(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: palette.ink,
                                ),
                              ),
                            ),
                            TextButton(
                              onPressed: () => context.go('/login'),
                              child: const Text('Log In'),
                            ),
                          ],
                        ),
                      ),
                    ),

                  ListTile(
                    leading: const Icon(Icons.storage_outlined),
                    title: const Text('Temporary device cache'),
                    subtitle: Text(storage.when(
                      data: (value) =>
                          '${value.$1} cached items · ${(value.$2 / (1024 * 1024)).toStringAsFixed(1)} MB',
                      loading: () => 'Calculating…',
                      error: (_, __) => 'Storage information unavailable',
                    )),
                  ),
                  // Truthful Sync Status Header Card
                  ClayCard(
                    padding: const EdgeInsets.all(20),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: palette.surfaceMuted,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: palette.border),
                          ),
                          child: Icon(
                            !authState.isAuthenticated ||
                                    status == SyncStatus.offline
                                ? Icons.cloud_off_rounded
                                : status == SyncStatus.error
                                    ? Icons.error_outline_rounded
                                    : status == SyncStatus.synced &&
                                            engine.pendingCount == 0
                                        ? Icons.cloud_done_rounded
                                        : status == SyncStatus.syncing
                                            ? Icons.sync_rounded
                                            : Icons.cloud_upload_rounded,
                            color: status == SyncStatus.error
                                ? palette.error
                                : !authState.isAuthenticated ||
                                        status == SyncStatus.offline
                                    ? palette.inkMuted
                                    : status == SyncStatus.synced &&
                                            engine.pendingCount == 0
                                        ? palette.success
                                        : palette.accent,
                            size: 32,
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _headlineForStatus(
                                  status,
                                  isAuthenticated: authState.isAuthenticated,
                                  pendingCount: engine.pendingCount,
                                ),
                                style: GoogleFonts.inter(
                                  fontSize: 16.5,
                                  fontWeight: FontWeight.w800,
                                  color: palette.ink,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                lastSync != null
                                    ? 'Last synced: ${timeFormatter.format(lastSync)}'
                                    : 'Never synchronized on this device',
                                style: GoogleFonts.inter(
                                    fontSize: 12.5, color: palette.inkMuted),
                              ),
                              if (engine.sanitizedLastError != null) ...[
                                const SizedBox(height: 4),
                                Text(
                                  engine.sanitizedLastError!,
                                  style: GoogleFonts.inter(
                                      fontSize: 12, color: palette.error),
                                ),
                              ],
                            ],
                          ),
                        ),
                        ElevatedButton.icon(
                          onPressed: engine.isSyncing || _syncingLibrary
                              ? null
                              : _syncNow,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: ClayColors.deepPurple,
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16)),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 12),
                          ),
                          icon: engine.isSyncing
                              ? const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(
                                      strokeWidth: 2, color: Colors.white),
                                )
                              : const Icon(Icons.sync_rounded,
                                  size: 18, color: Colors.white),
                          label: Text(
                            (engine.isSyncing || _syncingLibrary)
                                ? 'Syncing...'
                                : 'Sync Now',
                            style: GoogleFonts.inter(
                                fontWeight: FontWeight.w700,
                                color: Colors.white),
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 16),
                  ClayCard(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Sync Controls & Categories',
                          style: GoogleFonts.inter(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: palette.ink,
                          ),
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Automatic Background Sync'),
                          subtitle: const Text(
                            'Periodically push outbox changes and pull updates',
                          ),
                          value: accountPrefs.autoSyncEnabled,
                          onChanged: accountNotifier.setAutoSyncEnabled,
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Wi-Fi Only Large Sync'),
                          subtitle: const Text(
                            'Defer heavy sync transfers on metered cellular links',
                          ),
                          value: accountPrefs.wifiOnlySync,
                          onChanged: accountNotifier.setWifiOnlySync,
                        ),
                        const Divider(height: 16),
                        for (final cat in const [
                          (
                            'Library, Editions & Bookshelves',
                            'Synced via Railway to Neon',
                          ),
                          (
                            'Reading Progress, Bookmarks & Notes',
                            'Real-time outbox + cursor pull',
                          ),
                          (
                            'Audiobook Playback & Listening History',
                            'Synced across mobile & desktop',
                          ),
                          (
                            'Notifications & Preferences',
                            'Account prefs synced; GPU prefs local',
                          ),
                        ])
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Text(
                                    cat.$1,
                                    style: GoogleFonts.inter(
                                      fontWeight: FontWeight.w600,
                                      fontSize: 12.5,
                                      color: palette.ink,
                                    ),
                                  ),
                                ),
                                Text(
                                  cat.$2,
                                  style: GoogleFonts.inter(
                                    fontSize: 11.5,
                                    color: palette.inkMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        const SizedBox(height: 10),
                        OutlinedButton.icon(
                          onPressed: () => _copyDiagnostics(
                            isAuthenticated: authState.isAuthenticated,
                          ),
                          icon: const Icon(Icons.copy_rounded, size: 17),
                          label: const Text('Copy Redacted Diagnostics'),
                        ),
                      ],
                    ),
                  ),

                  // Active Conflicts Section
                  if (conflicts.isNotEmpty) ...[
                    const SizedBox(height: 24),
                    Row(
                      children: [
                        const Icon(Icons.warning_amber_rounded,
                            color: ClayColors.coral, size: 20),
                        const SizedBox(width: 8),
                        Text(
                          'Conflicts Requiring Resolution (${conflicts.length})',
                          style: GoogleFonts.inter(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: ClayColors.textDark),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    for (final conflict in conflicts)
                      SyncConflictCard(conflict: conflict),
                  ],

                  // Outbox Queue Card
                  const SizedBox(height: 18),
                  ClayCard(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Pending Changes (Outbox)',
                              style: GoogleFonts.inter(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 15,
                                  color: ClayColors.textDark),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: engine.pendingCount > 0
                                    ? ClayColors.amber.withValues(alpha: 0.2)
                                    : const Color(0xFF2E9E67)
                                        .withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                '${engine.pendingCount} pending',
                                style: GoogleFonts.inter(
                                  color: engine.pendingCount > 0
                                      ? const Color(0xFFB47814)
                                      : const Color(0xFF2E9E67),
                                  fontWeight: FontWeight.w800,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        if (engine.pendingCount == 0)
                          Text(
                            'All offline changes have been sent to the cloud.',
                            style: GoogleFonts.inter(
                                color: ClayColors.textMuted, fontSize: 13),
                          )
                        else
                          Text(
                            '${engine.pendingCount} reading position, bookmark, note or goal updates saved locally and queued for upload.',
                            style: GoogleFonts.inter(
                                color: ClayColors.textMuted, fontSize: 13),
                          ),
                      ],
                    ),
                  ),

                  // Current Device Details Card
                  const SizedBox(height: 18),
                  ClayCard(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'This Device',
                          style: GoogleFonts.inter(
                              fontWeight: FontWeight.w800,
                              fontSize: 15,
                              color: ClayColors.textDark),
                        ),
                        const SizedBox(height: 12),
                        _DetailRow(label: 'Name', value: deviceName),
                        _DetailRow(
                            label: 'Platform', value: engine.devicePlatform),
                        _DetailRow(label: 'Identifier', value: deviceId),
                        _DetailRow(label: 'Sync Cursor', value: '$cursor'),
                      ],
                    ),
                  ),

                  // Other Devices List
                  const SizedBox(height: 24),
                  Text(
                    'Registered Devices',
                    style: GoogleFonts.inter(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: ClayColors.textDark),
                  ),
                  const SizedBox(height: 10),
                  if (_loadingDevices)
                    const Center(
                        child: Padding(
                            padding: EdgeInsets.all(20),
                            child: CircularProgressIndicator(
                                color: ClayColors.deepPurple)))
                  else if (_devices.isEmpty)
                    ClayCard(
                      padding: const EdgeInsets.all(22),
                      child: Center(
                        child: Text(
                          'No other devices registered yet. Log in on another phone or computer to sync.',
                          style: GoogleFonts.inter(color: ClayColors.textMuted),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    )
                  else
                    for (final dev in _devices)
                      ClayCard(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 8),
                        child: ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFAF7FE),
                              borderRadius: BorderRadius.circular(12),
                              border:
                                  Border.all(color: const Color(0xFFDDD2F5)),
                            ),
                            child: Icon(
                              dev.platform == 'ANDROID'
                                  ? Icons.phone_android_rounded
                                  : (dev.platform == 'IOS'
                                      ? Icons.phone_iphone_rounded
                                      : Icons.laptop_rounded),
                              color: ClayColors.deepPurple,
                              size: 22,
                            ),
                          ),
                          title: Text(
                            dev.deviceName,
                            style: GoogleFonts.inter(
                                fontWeight: FontWeight.w700,
                                color: ClayColors.textDark,
                                fontSize: 14),
                          ),
                          subtitle: Text(
                            dev.lastSeenAt != null
                                ? 'Last seen ${timeFormatter.format(dev.lastSeenAt!)} · Cursor ${dev.lastSyncCursor}'
                                : 'Cursor ${dev.lastSyncCursor}',
                            style: GoogleFonts.inter(
                                fontSize: 12, color: ClayColors.textMuted),
                          ),
                          trailing: dev.id == deviceId
                              ? Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 10, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: ClayColors.lavender
                                        .withValues(alpha: 0.35),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    'Current',
                                    style: GoogleFonts.inter(
                                        color: ClayColors.deepPurple,
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700),
                                  ),
                                )
                              : IconButton(
                                  icon: const Icon(Icons.delete_outline_rounded,
                                      size: 20, color: Colors.redAccent),
                                  tooltip: 'Deactivate device',
                                  onPressed: () async {
                                    final confirmed = await showDialog<bool>(
                                      context: context,
                                      builder: (ctx) => AlertDialog(
                                        shape: RoundedRectangleBorder(
                                            borderRadius:
                                                BorderRadius.circular(20)),
                                        title: Text('Deactivate Device',
                                            style: GoogleFonts.inter(
                                                fontWeight: FontWeight.w800)),
                                        content: Text(
                                            'Remove "${dev.deviceName}" from your synced devices?',
                                            style: GoogleFonts.inter()),
                                        actions: [
                                          TextButton(
                                            onPressed: () =>
                                                Navigator.pop(ctx, false),
                                            child: Text('Cancel',
                                                style: GoogleFonts.inter(
                                                    color:
                                                        ClayColors.textMuted)),
                                          ),
                                          ElevatedButton(
                                            style: ElevatedButton.styleFrom(
                                              backgroundColor: Colors.redAccent,
                                              shape: RoundedRectangleBorder(
                                                  borderRadius:
                                                      BorderRadius.circular(
                                                          14)),
                                            ),
                                            onPressed: () =>
                                                Navigator.pop(ctx, true),
                                            child: Text('Deactivate',
                                                style: GoogleFonts.inter(
                                                    color: Colors.white,
                                                    fontWeight:
                                                        FontWeight.w700)),
                                          ),
                                        ],
                                      ),
                                    );
                                    if (confirmed == true) {
                                      await ref
                                          .read(syncApiServiceProvider)
                                          .deactivateDevice(dev.id);
                                      _loadDevices();
                                    }
                                  },
                                ),
                        ),
                      ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  final String label;
  final String value;

  const _DetailRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label,
              style:
                  GoogleFonts.inter(color: ClayColors.textMuted, fontSize: 13)),
          Flexible(
            child: Text(
              value,
              style: GoogleFonts.inter(
                  color: ClayColors.textDark,
                  fontWeight: FontWeight.w600,
                  fontSize: 13),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}
