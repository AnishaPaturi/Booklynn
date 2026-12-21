import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:reading_sanctuary_app/core/network/api_client.dart';
import 'package:reading_sanctuary_app/features/notifications/booklynn_notifications.dart';
import 'package:reading_sanctuary_app/features/notifications/notification_models.dart';
import 'package:reading_sanctuary_app/features/notifications/notification_service.dart';
import 'package:reading_sanctuary_app/shared/models/book.dart';

class _FakeApiClient extends ApiClient {
  bool rejectPreferenceSave = false;
  _FakeApiClient() : super(tokenProvider: () => 'jwt-token');

  Map<String, dynamic> prefs = {
    'dailyReadingReminders': true,
    'readingMilestones': true,
    'reviewReminders': true,
    'tbrReminders': false,
    'monthlyReports': true,
    'productUpdates': false,
    'reminderHour': 20,
    'reminderMinute': 0,
    'timezone': 'UTC',
  };

  final List<Map<String, dynamic>> serverItems = [
    {
      'id': '11111111-1111-1111-1111-111111111111',
      'category': 'READING',
      'kind': 'DAILY_REMINDER',
      'title': 'Time to get back to reading!',
      'body': 'Your current book is waiting for you.',
      'actionRoute': '/tracker/reading',
      'read': false,
      'createdAt': DateTime.now()
          .subtract(const Duration(minutes: 10))
          .toUtc()
          .toIso8601String(),
    },
    {
      'id': '22222222-2222-2222-2222-222222222222',
      'category': 'MILESTONES',
      'kind': 'BOOK_MILESTONE',
      'title': 'Reading milestone unlocked!',
      'body': "You've completed 5 books this month.",
      'actionRoute': '/statistics',
      'read': true,
      'createdAt': DateTime.now()
          .subtract(const Duration(days: 1))
          .toUtc()
          .toIso8601String(),
    },
    {
      'id': '33333333-3333-3333-3333-333333333333',
      'category': 'UPDATES',
      'kind': 'UPLOAD_SUCCESS',
      'title': 'Book upload successful',
      'body': '"Fourth Wing" is ready in your library.',
      'actionRoute': '/book/333',
      'read': false,
      'createdAt': DateTime.now()
          .subtract(const Duration(minutes: 2))
          .toUtc()
          .toIso8601String(),
    },
  ];

  @override
  Future<dynamic> get(
    String endpoint, {
    Map<String, dynamic>? queryParameters,
    Map<String, String>? headers,
    Duration? timeout,
  }) async {
    if (endpoint == '/notifications/preferences') return prefs;
    if (endpoint == '/notifications') {
      return {'unreadCount': 2, 'items': serverItems};
    }
    return {};
  }

  @override
  Future<dynamic> post(
    String endpoint, {
    dynamic body,
    Map<String, dynamic>? queryParameters,
    Map<String, String>? headers,
    Duration? timeout,
  }) async {
    if (endpoint == '/notifications/evaluate') {
      return {'unreadCount': 2, 'items': serverItems};
    }
    if (endpoint == '/notifications/read-all') {
      for (final item in serverItems) {
        item['read'] = true;
      }
      return {'updated': serverItems.length};
    }
    if (endpoint.endsWith('/read')) {
      return {'read': true};
    }
    return {};
  }

  @override
  Future<dynamic> put(
    String endpoint, {
    dynamic body,
    Map<String, dynamic>? queryParameters,
    Map<String, String>? headers,
    Duration? timeout,
  }) async {
    if (endpoint == '/notifications/preferences' &&
        body is Map<String, dynamic>) {
      if (rejectPreferenceSave) throw StateError('Offline');
      prefs = Map<String, dynamic>.from(body);
      return prefs;
    }
    return {};
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('reading alerts deduplicate by day and ignore other accounts', () async {
    final controller = BooklynnNotificationsController(
        api: _FakeApiClient(), userId: 'reader', token: 'jwt-token');
    addTearDown(controller.dispose);
    Future<void> send(String owner, int amount) =>
        controller.evaluateReadingDay(
            owner: owner,
            now: DateTime(2026, 12, 20, 21),
            day: '2026-12-20',
            progress: amount,
            target: 10,
            hasActivity: amount > 0,
            streak: 4,
            todayComplete: amount > 0);
    await send('other', 10);
    expect(controller.state.items, isEmpty);
    await send('reader', 0);
    await send('reader', 0);
    await send('reader', 10);
    await send('reader', 11);
    expect(controller.state.items.map((i) => i.kind),
        unorderedEquals(['STREAK_REMINDER', 'DAILY_GOAL_REACHED']));
  });

  test('offline preference edits survive restart and retry before refresh',
      () async {
    final api = _FakeApiClient()..rejectPreferenceSave = true;
    final original = BooklynnNotificationsController(
        api: api, userId: 'offline-user', token: 'test');
    await original.initialize();
    await original.updatePreferences(
        original.state.preferences.copyWith(productUpdates: true));
    expect(original.state.preferences.productUpdates, isTrue);
    original.dispose();

    final reopened = BooklynnNotificationsController(
        api: api, userId: 'offline-user', token: 'test');
    addTearDown(reopened.dispose);
    await reopened.initialize();
    expect(reopened.state.preferences.productUpdates, isTrue);
    api.rejectPreferenceSave = false;
    await reopened.refresh();
    expect(api.prefs['productUpdates'], isTrue);
    expect(reopened.state.preferences.productUpdates, isTrue);
  });

  test('NotificationPreferences defaults match spec', () {
    const prefs = NotificationPreferences();
    expect(prefs.dailyReadingReminders, isTrue);
    expect(prefs.readingMilestones, isTrue);
    expect(prefs.reviewReminders, isTrue);
    expect(prefs.tbrReminders, isFalse);
    expect(prefs.monthlyReports, isTrue);
    expect(prefs.productUpdates, isFalse);
    expect(prefs.reminderHour, 20);
    expect(prefs.reminderMinute, 0);
  });

  test('BooklynnNotificationItem formats relative timestamps and New badge',
      () {
    final now = DateTime(2026, 12, 5, 10, 0);
    final tenMinAgo = BooklynnNotificationItem(
      id: '1',
      category: NotificationCategory.reading,
      kind: 'DAILY_REMINDER',
      title: 'Time to read',
      body: 'Body',
      createdAt: DateTime(2026, 12, 5, 9, 50),
      read: false,
    );
    final yesterday = BooklynnNotificationItem(
      id: '2',
      category: NotificationCategory.milestones,
      kind: 'BOOK_MILESTONE',
      title: 'Milestone',
      body: 'Body',
      createdAt: DateTime(2026, 12, 4, 18, 0),
      read: true,
    );

    expect(tenMinAgo.relativeTimestamp(now), '10 minutes ago');
    expect(tenMinAgo.isNewAt(now), isTrue);
    expect(yesterday.relativeTimestamp(now), 'Yesterday');
    expect(yesterday.isNewAt(now), isFalse);
  });

  test(
      'BooklynnNotificationsController evaluates local catalog and isolates per user',
      () async {
    final api = _FakeApiClient();
    final controllerA = BooklynnNotificationsController(
        api: api, userId: 'user-a', token: null);
    await controllerA.initialize();

    final completedBook = Book(
      id: 'book-1',
      title: 'Finished Book',
      author: 'Author',
      genre: 'Dark Romance',
      description: 'Desc',
      status: ReadingStatus.completed,
      progress: 1.0,
      pages: 320,
      formats: const [BookFormat.ebook],
      coverColors: const [Color(0xFF4A3B69)],
      completionDate: DateTime.now().subtract(const Duration(days: 1)),
      addedAt: DateTime.now().subtract(const Duration(days: 10)),
    );
    await controllerA.evaluateCatalog([completedBook]);
    expect(
        controllerA.state.items
            .any((i) => i.category == NotificationCategory.reviews),
        isTrue);
    expect(
        controllerA.state.items
            .any((i) => i.category == NotificationCategory.milestones),
        isTrue);

    final controllerB = BooklynnNotificationsController(
        api: api, userId: 'user-b', token: null);
    await controllerB.initialize();
    expect(controllerB.state.items, isEmpty);
  });

  testWidgets(
      'NotificationsScreen renders 5 filters, 6 preferences, New badge, and Mark all as read',
      (tester) async {
    final api = _FakeApiClient();
    final controller = BooklynnNotificationsController(
      api: api,
      userId: 'user-1',
      token: 'jwt-token',
    );
    await tester.runAsync(() => controller.refresh(evaluate: true));

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          notificationsControllerProvider.overrideWith((_) => controller),
        ],
        child: const MaterialApp(home: NotificationsScreen()),
      ),
    );
    await tester.pump();

    expect(find.text('All'), findsOneWidget);
    expect(find.text('Unread'), findsOneWidget);
    expect(find.text('Reading'), findsOneWidget);
    expect(find.text('Milestones'), findsOneWidget);
    expect(find.text('Updates'), findsOneWidget);
    expect(find.text('Mark all as read'), findsOneWidget);
    expect(find.text('New'), findsWidgets);

    await tester.tap(find.text('Updates'));
    await tester.pump();
    expect(find.text('Book upload successful'), findsOneWidget);
    expect(find.text('Time to get back to reading!'), findsNothing);

    await tester.tap(find.text('Notification preferences'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Daily reading reminders'), findsOneWidget);
    expect(find.text('Reading milestones'), findsOneWidget);
    expect(find.text('Review reminders'), findsOneWidget);
    expect(find.text('TBR reminders'), findsOneWidget);
    expect(find.text('Monthly reading reports'), findsOneWidget);
    expect(find.text('Product updates'), findsOneWidget);

    await tester.tap(find.text('Mark all as read'));
    await tester.pump();
    expect(controller.state.unreadCount, 0);
  });
}
