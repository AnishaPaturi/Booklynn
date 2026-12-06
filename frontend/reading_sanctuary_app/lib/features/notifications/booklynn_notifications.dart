import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:permission_handler/permission_handler.dart';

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
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      router.push(route);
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
    final route = item.actionRoute;
    if (route != null && route.isNotEmpty && route != '/notifications') {
      final router = GoRouter.maybeOf(context);
      if (router != null) {
        await router.push(route);
      }
    }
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
    final visible = state.items.where((entry) => switch (_filter) {
          'Unread' => !entry.read,
          'Reading' => entry.category.filterBucket == 'Reading',
          'Milestones' => entry.category.filterBucket == 'Milestones',
          'Updates' => entry.category.filterBucket == 'Updates',
          _ => true,
        }).toList();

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
                      subtitle: Text('Enable them in Android settings.'),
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
