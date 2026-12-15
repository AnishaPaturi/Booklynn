import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../core/design/booklynn_tokens.dart';
import '../../core/profile3d/profile_notification_scene_controllers.dart';
import '../../core/rendering3d/sanctuary_viewport.dart';
import '../audiobook/presentation/providers/audiobook_library_provider.dart';
import 'notification_models.dart';
import 'notification_service.dart';

bool get supportsBooklynnNotifications => true;

Future<void> openBooklynnNotifications(BuildContext context) {
  final router = GoRouter.maybeOf(context);
  if (router != null) {
    return router.push<void>('/notifications');
  }
  return Navigator.of(context).push<void>(
    MaterialPageRoute<void>(builder: (_) => const NotificationsScreen()),
  );
}

class BooklynnNotificationBell extends ConsumerStatefulWidget {
  const BooklynnNotificationBell({super.key});

  @override
  ConsumerState<BooklynnNotificationBell> createState() =>
      _BooklynnNotificationBellState();
}

class _BooklynnNotificationBellState
    extends ConsumerState<BooklynnNotificationBell> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onResume: () {
        if (!mounted) return;
        final controller = ref.read(notificationsControllerProvider.notifier);
        unawaited(controller.refresh(evaluate: true));
        final books = ref.read(catalogBooksProvider).valueOrNull;
        if (books != null) unawaited(controller.evaluateCatalog(books));
      },
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final books = ref.read(catalogBooksProvider).valueOrNull;
      if (books != null) {
        unawaited(
          ref.read(notificationsControllerProvider.notifier).evaluateCatalog(books),
        );
      }
      _consumePendingRoute(ref.read(notificationsControllerProvider).pendingRoute);
    });
  }

  void _consumePendingRoute(String? route) {
    if (route == null || route.isEmpty || !mounted) return;
    ref.read(notificationsControllerProvider.notifier).clearPendingRoute();
    final safeRoute = BooklynnNotificationItem.sanitizeActionRoute(route);
    if (safeRoute == null) return;
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      router.push(safeRoute);
    }
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(catalogBooksProvider, (_, next) {
      final books = next.valueOrNull;
      if (books != null) {
        unawaited(
          ref.read(notificationsControllerProvider.notifier).evaluateCatalog(books),
        );
      }
    });
    ref.listen<String?>(
      notificationsControllerProvider.select((s) => s.pendingRoute),
      (_, next) => _consumePendingRoute(next),
    );
    final unread = ref.watch(
      notificationsControllerProvider.select((s) => s.unreadCount),
    );
    return IconButton(
      tooltip: unread == 0 ? 'Notifications' : 'Notifications, $unread unread',
      icon: Badge(
        isLabelVisible: unread > 0,
        label: Text('$unread'),
        child: const Icon(Icons.notifications_outlined),
      ),
      onPressed: () => openBooklynnNotifications(context),
    );
  }
}

class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});

  @override
  ConsumerState<NotificationsScreen> createState() =>
      _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  String _filter = 'All';
  bool _busy = false;
  String? _selectedId;
  String? _lastSyncedSig;
  late final CorrespondenceDeskSceneController _deskController;

  @override
  void initState() {
    super.initState();
    _deskController = CorrespondenceDeskSceneController(
      onPick: _handle3DPick,
    );
  }

  void _handle3DPick(Map<String, dynamic> payload) {
    if (!mounted) return;
    if (payload['type']?.toString() != 'notification') return;
    final id = payload['notificationId']?.toString();
    if (id == null || id.isEmpty) return;
    final items = ref.read(notificationsControllerProvider).items;
    final match = items.where((e) => e.id == id).firstOrNull;
    if (match != null) {
      unawaited(_openCorrespondenceSheet(match));
    }
  }

  Future<void> _openCorrespondenceSheet(BooklynnNotificationItem item) async {
    setState(() => _selectedId = item.id);
    unawaited(_deskController.openEnvelope(item.id));
    if (!item.read) {
      await _runBusy(
        () => ref.read(notificationsControllerProvider.notifier).markRead(item.id),
      );
    }
    if (!mounted) return;
    final safeRoute =
        BooklynnNotificationItem.sanitizeActionRoute(item.actionRoute);
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetCtx) {
        final now = DateTime.now();
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      child: Icon(_iconFor(item.category)),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.title,
                            style: Theme.of(context)
                                .textTheme
                                .titleMedium
                                ?.copyWith(fontWeight: FontWeight.w800),
                          ),
                          Text(
                            '${item.category.filterBucket} · ${item.relativeTimestamp(now)}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  item.body,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: 18),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.of(sheetCtx).pop(),
                      child: const Text('Close'),
                    ),
                    if (safeRoute != null && safeRoute != '/notifications') ...[
                      const SizedBox(width: 8),
                      FilledButton.icon(
                        icon: const Icon(Icons.open_in_new_rounded, size: 16),
                        label: const Text('Open'),
                        onPressed: () {
                          Navigator.of(sheetCtx).pop();
                          GoRouter.maybeOf(context)?.push(safeRoute);
                        },
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
    if (mounted) {
      setState(() => _selectedId = null);
      unawaited(_deskController.closeEnvelope());
    }
  }

  static const _filters = [
    'All',
    'Unread',
    'Reading',
    'Milestones',
    'Updates',
  ];

  static const _preferenceItems = <({
    NotificationCategory category,
    String title,
    String subtitle,
  })>[
    (
      category: NotificationCategory.reading,
      title: 'Daily reading reminders',
      subtitle: 'Get reminded to read every day.',
    ),
    (
      category: NotificationCategory.milestones,
      title: 'Reading milestones',
      subtitle: 'Celebrate your reading achievements.',
    ),
    (
      category: NotificationCategory.reviews,
      title: 'Review reminders',
      subtitle: 'Remember to review completed books.',
    ),
    (
      category: NotificationCategory.tbr,
      title: 'TBR reminders',
      subtitle: 'Get reminders about your reading list.',
    ),
    (
      category: NotificationCategory.reports,
      title: 'Monthly reading reports',
      subtitle: 'Receive your monthly statistics.',
    ),
    (
      category: NotificationCategory.updates,
      title: 'Product updates',
      subtitle: 'News about Booklynn features.',
    ),
  ];

  Future<void> _runBusy(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not update notifications.')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  IconData _iconFor(NotificationCategory category) => switch (category) {
        NotificationCategory.reading => Icons.menu_book_rounded,
        NotificationCategory.milestones => Icons.emoji_events_outlined,
        NotificationCategory.reviews => Icons.rate_review_outlined,
        NotificationCategory.tbr => Icons.bookmarks_outlined,
        NotificationCategory.reports => Icons.insights_outlined,
        NotificationCategory.updates => Icons.system_update_alt_rounded,
      };

  Future<void> _handleNotificationTap(BooklynnNotificationItem item) async {
    if (!item.read) {
      await _runBusy(
        () => ref.read(notificationsControllerProvider.notifier).markRead(item.id),
      );
    }
    if (!mounted) return;
    final route =
        BooklynnNotificationItem.sanitizeActionRoute(item.actionRoute);
    if (route != null && route.isNotEmpty && route != '/notifications') {
      final router = GoRouter.maybeOf(context);
      if (router != null) {
        await router.push(route);
      }
    } else {
      await _openCorrespondenceSheet(item);
    }
  }

  void _syncDeskScene(List<BooklynnNotificationItem> visible) {
    final sig = '${_selectedId ?? ''}|'
        '${visible.take(7).map((e) => '${e.id}:${e.read}').join(',')}';
    if (sig == _lastSyncedSig) return;
    _lastSyncedSig = sig;
    _deskController.items = visible;
    _deskController.selectedNotificationId = _selectedId;
    unawaited(
      _deskController.updateNotifications(visible, selectedId: _selectedId),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(notificationsControllerProvider);
    final controller = ref.read(notificationsControllerProvider.notifier);
    final prefs = state.preferences;
    final reminderTime = TimeOfDay(
      hour: prefs.reminderHour,
      minute: prefs.reminderMinute,
    );
    final now = DateTime.now();
    final palette = BooklynnPalette.of(context);
    final visible = state.items.where((entry) => switch (_filter) {
          'Unread' => !entry.read,
          'Reading' => entry.category.filterBucket == 'Reading',
          'Milestones' => entry.category.filterBucket == 'Milestones',
          'Updates' => entry.category.filterBucket == 'Updates',
          _ => true,
        }).toList();
    _syncDeskScene(visible);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [
          if (state.unreadCount > 0)
            TextButton(
              onPressed: _busy ? null : () => _runBusy(controller.markAllRead),
              child: const Text('Mark all as read'),
            ),
          IconButton(
            tooltip: 'Refresh notifications',
            onPressed: _busy || state.syncing
                ? null
                : () => _runBusy(() => controller.refresh(evaluate: true)),
            icon: state.syncing
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => controller.refresh(evaluate: true),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
          children: [
            // Genuine Full 3D Personal Correspondence Desk
            Container(
              decoration: BoxDecoration(
                color: palette.surface,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: palette.border, width: 1.2),
                boxShadow: [
                  BoxShadow(
                    color: palette.shadow,
                    blurRadius: 14,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 10, 8, 6),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Correspondence Desk',
                                style: GoogleFonts.lora(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: palette.ink,
                                ),
                              ),
                              Text(
                                visible.isEmpty
                                    ? 'Desk tray is clear'
                                    : '${state.unreadCount} unread · Tap a sealed letter or scroll to inspect',
                                style: GoogleFonts.inter(
                                  fontSize: 11.5,
                                  color: palette.inkMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Reset 3D camera',
                          icon: Icon(
                            Icons.center_focus_strong_rounded,
                            size: 19,
                            color: palette.inkMuted,
                          ),
                          onPressed: () =>
                              unawaited(_deskController.resetCamera()),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(
                    height: 190,
                    child: SanctuaryViewport(
                      controller: _deskController,
                      enablePicking: true,
                      fallbackBuilder: (context, status) => Container(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: palette.brightness == Brightness.dark
                                ? const [Color(0xFF28203E), Color(0xFF1A152C)]
                                : const [Color(0xFFF6F1FC), Color(0xFFEBE2F8)],
                          ),
                        ),
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              visible.isEmpty
                                  ? Icons.mark_email_read_outlined
                                  : Icons.mail_outline_rounded,
                              size: 36,
                              color: palette.accent,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              visible.isEmpty
                                  ? 'All letters opened and filed away'
                                  : '${visible.length} correspondence item${visible.length == 1 ? '' : 's'} on your desk',
                              textAlign: TextAlign.center,
                              style: GoogleFonts.lora(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: palette.ink,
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
            const SizedBox(height: 12),
            Card(
              child: ExpansionTile(
                title: const Text('Notification preferences'),
                subtitle: Text(
                  controller.isAuthenticated
                      ? 'Synced to your Booklynn account'
                      : 'Saved locally on this device',
                ),
                initiallyExpanded: state.items.isEmpty,
                children: [
                  for (final item in _preferenceItems)
                    SwitchListTile(
                      title: Text(item.title),
                      subtitle: Text(item.subtitle),
                      value: prefs.isEnabled(item.category),
                      onChanged: _busy
                          ? null
                          : (value) => _runBusy(
                                () => controller.updatePreferences(
                                  prefs.withCategory(item.category, value),
                                ),
                              ),
                    ),
                  ListTile(
                    leading: const Icon(Icons.schedule),
                    title: const Text('Reminder time'),
                    subtitle: Text(reminderTime.format(context)),
                    onTap: _busy
                        ? null
                        : () async {
                            final selected = await showTimePicker(
                              context: context,
                              initialTime: reminderTime,
                            );
                            if (mounted && selected != null) {
                              await _runBusy(
                                () => controller.updatePreferences(
                                  prefs.copyWith(
                                    reminderHour: selected.hour,
                                    reminderMinute: selected.minute,
                                  ),
                                ),
                              );
                            }
                          },
                  ),
                  if (isAndroidNotifications && !state.systemAllowed)
                    const ListTile(
                      leading: Icon(Icons.notifications_off_outlined),
                      title: Text('Allow system notifications'),
                      subtitle: Text('Enable them in device settings.'),
                      onTap: openAppSettings,
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final label in _filters)
                  ChoiceChip(
                    label: Text(label),
                    selected: label == _filter,
                    onSelected: (_) => setState(() => _filter = label),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            if (visible.isEmpty)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: Text('No notifications here yet.')),
              ),
            for (final entry in visible)
              Card(
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: entry.read
                        ? Theme.of(context).colorScheme.surfaceContainerHighest
                        : Theme.of(context).colorScheme.primaryContainer,
                    child: Icon(
                      _iconFor(entry.category),
                      color: entry.read
                          ? Theme.of(context).colorScheme.onSurfaceVariant
                          : Theme.of(context).colorScheme.primary,
                    ),
                  ),
                  title: Row(
                    children: [
                      Expanded(
                        child: Text(
                          entry.title,
                          style: TextStyle(
                            fontWeight:
                                entry.read ? FontWeight.w500 : FontWeight.w700,
                          ),
                        ),
                      ),
                      if (entry.isNewAt(now))
                        Container(
                          margin: const EdgeInsets.only(left: 8),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.primary,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            'New',
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.onPrimary,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                    ],
                  ),
                  subtitle: Text(
                    '${entry.body}\n${entry.relativeTimestamp(now)}',
                  ),
                  isThreeLine: true,
                  onTap: _busy ? null : () => _handleNotificationTap(entry),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
