import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../shared/models/book.dart';
import '../audiobook/presentation/providers/audiobook_library_provider.dart';

const _channel = MethodChannel('booklynn/notifications');
const _categories = {
  'reading': 'Daily reading reminder',
  'milestones': 'Reading milestones',
  'reviews': 'Review reminders',
  'tbr': 'TBR reminders',
  'reports': 'Monthly reading reports',
};

bool get supportsBooklynnNotifications =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

final _notificationState =
    FutureProvider.autoDispose<Map<String, dynamic>>((ref) async {
  if (!supportsBooklynnNotifications) return <String, dynamic>{};
  return await _channel.invokeMapMethod<String, dynamic>('state') ??
      <String, dynamic>{};
});

List<Map<String, dynamic>> _entries(Map<String, dynamic> state) =>
    (jsonDecode(state['history'] as String? ?? '[]') as List)
        .cast<Map<String, dynamic>>();

Future<void> openBooklynnNotifications(BuildContext context) =>
    Navigator.of(context).push<void>(MaterialPageRoute<void>(
      builder: (_) => const _NotificationsPage(),
    ));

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
        if (!supportsBooklynnNotifications) return;
        ref.invalidate(_notificationState);
        final books = ref.read(catalogBooksProvider).valueOrNull;
        if (books != null) _evaluateActivity(books);
      },
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !supportsBooklynnNotifications) return;
      final books = ref.read(catalogBooksProvider).valueOrNull;
      if (books != null) _evaluateActivity(books);
    });
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _evaluateActivity(List<Book> books) async {
    try {
      final settings = await _channel.invokeMapMethod<String, dynamic>('state');
      final enabled = (settings?['enabled'] as List? ?? []).toSet();
      final now = DateTime.now();
      final completed = books
          .where((book) => book.status == ReadingStatus.completed)
          .toList();
      final previousMonth = DateTime(now.year, now.month - 1);
      final monthStart = DateTime(now.year, now.month);
      final recent = completed.where((book) {
        final completedAt = book.completionDate;
        return completedAt != null &&
            !completedAt.isBefore(now.subtract(const Duration(days: 7))) &&
            !completedAt.isAfter(now);
      }).toList();

      Future<void> publish(
          String id, String category, String title, String body) {
        return _channel.invokeMethod<void>('publish', {
          'id': id,
          'category': category,
          'title': title,
          'body': body,
        });
      }

      if (enabled.contains('reviews')) {
        final unrated = recent.where((book) => book.rating == null).firstOrNull;
        if (unrated != null) {
          await publish('review:${unrated.id}', 'reviews', 'How was your read?',
              'A recently completed book is ready for your rating.');
        }
      }
      if (enabled.contains('milestones') && recent.isNotEmpty) {
        final count = completed.length;
        if (const [1, 5, 10, 25, 50, 100].contains(count)) {
          await publish('milestone:${recent.first.id}:$count', 'milestones',
              'Reading milestone unlocked', 'You completed $count books.');
        }
      }
      if (enabled.contains('tbr')) {
        final threshold = now.subtract(const Duration(days: 30));
        final waiting = books.where((book) =>
            (book.status == ReadingStatus.toRead ||
                book.status == ReadingStatus.wantToRead) &&
            book.addedAt.isBefore(threshold));
        if (waiting.isNotEmpty) {
          await publish(
              'tbr:${now.year}:${now.month}',
              'tbr',
              'Pick your next read',
              'A book has been on your TBR for 30 days.');
        }
      }
      if (enabled.contains('reports') && now.day <= 7) {
        final count = completed.where((book) {
          final date = book.completionDate?.toLocal();
          return date != null &&
              !date.isBefore(previousMonth) &&
              date.isBefore(monthStart);
        }).length;
        if (count > 0) {
          await publish('report:${now.year}:${now.month}', 'reports',
              'Last month in books', 'You completed $count books last month.');
        }
      }
      if (mounted) ref.invalidate(_notificationState);
    } on PlatformException catch (error) {
      debugPrint('Could not refresh Booklynn notifications: ${error.code}');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!supportsBooklynnNotifications) return const SizedBox.shrink();
    ref.listen(catalogBooksProvider, (_, next) {
      final books = next.valueOrNull;
      if (books != null) _evaluateActivity(books);
    });
    final unread = _entries(ref.watch(_notificationState).valueOrNull ?? {})
        .where((entry) => entry['read'] != true)
        .length;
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

class _NotificationsPage extends ConsumerStatefulWidget {
  const _NotificationsPage();

  @override
  ConsumerState<_NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends ConsumerState<_NotificationsPage> {
  String _filter = 'All';
  bool _busy = false;

  Future<void> _change(Future<void> Function() operation) async {
    setState(() => _busy = true);
    try {
      await operation();
      if (mounted) ref.invalidate(_notificationState);
    } on PlatformException {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not update notifications.')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _configure(String category, bool enabled, TimeOfDay time) =>
      _change(() async {
        if (enabled) await Permission.notification.request();
        await _channel.invokeMethod<void>('configure', {
          'category': category,
          'enabled': enabled,
          'hour': time.hour,
          'minute': time.minute,
        });
      });

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(_notificationState);
    return Scaffold(
      appBar: AppBar(title: const Text('Notifications')),
      body: state.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, stackTrace) => Center(
          child: TextButton(
            onPressed: () => ref.invalidate(_notificationState),
            child: const Text('Retry loading notifications'),
          ),
        ),
        data: (data) {
          final enabled = (data['enabled'] as List? ?? []).toSet();
          final time = TimeOfDay(
            hour: data['hour'] as int? ?? 20,
            minute: data['minute'] as int? ?? 0,
          );
          final entries = _entries(data);
          final visible = entries.where((entry) => switch (_filter) {
                'Unread' => entry['read'] != true,
                'Reading' => entry['category'] != 'milestones',
                'Milestones' => entry['category'] == 'milestones',
                _ => true,
              });
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
            children: [
              Card(
                child: ExpansionTile(
                  title: const Text('Notification preferences'),
                  initiallyExpanded: entries.isEmpty,
                  children: [
                    for (final category in _categories.entries)
                      SwitchListTile(
                        title: Text(category.value),
                        value: enabled.contains(category.key),
                        onChanged: _busy
                            ? null
                            : (value) => _configure(category.key, value, time),
                      ),
                    ListTile(
                      leading: const Icon(Icons.schedule),
                      title: const Text('Reminder time'),
                      subtitle: Text(time.format(context)),
                      onTap: _busy
                          ? null
                          : () async {
                              final selected = await showTimePicker(
                                  context: context, initialTime: time);
                              if (mounted && selected != null) {
                                await _configure('reading',
                                    enabled.contains('reading'), selected);
                              }
                            },
                    ),
                    if (data['allowed'] == false)
                      ListTile(
                        title: const Text('Allow system notifications'),
                        subtitle:
                            const Text('Enable them in Android settings.'),
                        onTap: openAppSettings,
                      ),
                  ],
                ),
              ),
              Wrap(
                spacing: 8,
                children: [
                  for (final label in [
                    'All',
                    'Unread',
                    'Reading',
                    'Milestones'
                  ])
                    ChoiceChip(
                      label: Text(label),
                      selected: label == _filter,
                      onSelected: (_) => setState(() => _filter = label),
                    ),
                ],
              ),
              if (entries.any((entry) => entry['read'] != true))
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: _busy
                        ? null
                        : () => _change(
                            () => _channel.invokeMethod<void>('markRead')),
                    child: const Text('Mark all as read'),
                  ),
                ),
              if (visible.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: Text('No notifications here yet.')),
                ),
              for (final entry in visible)
                Card(
                  child: ListTile(
                    leading: Icon(entry['read'] == true
                        ? Icons.notifications_none
                        : Icons.notifications_active_outlined),
                    title: Text(entry['title'] as String),
                    subtitle: Text('${entry['body']}\n'
                        '${MaterialLocalizations.of(context).formatShortDate(
                      DateTime.fromMillisecondsSinceEpoch(entry['at'] as int),
                    )}'),
                    isThreeLine: true,
                    onTap: _busy || entry['read'] == true
                        ? null
                        : () => _change(() => _channel.invokeMethod<void>(
                            'markRead', {'id': entry['id']})),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
