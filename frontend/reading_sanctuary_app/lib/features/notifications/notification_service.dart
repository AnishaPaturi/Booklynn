import 'dart:async';
import 'dart:convert';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../../core/network/api_client.dart';
import '../../core/network/api_config.dart';
import '../../core/network/network_providers.dart';
import '../../shared/models/book.dart';
import '../authentication/presentation/providers/auth_provider.dart';
import 'notification_models.dart';

const MethodChannel notificationChannel =
    MethodChannel('booklynn/notifications');

bool get isAndroidNotifications =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS);

@pragma('vm:entry-point')
Future<void> booklynnFirebaseBackgroundHandler(RemoteMessage message) async {
  try {
    if (!isAndroidNotifications || message.notification != null) return;
    final owner = message.data['owner']?.toString();
    if (owner == null || owner.isEmpty) return;
    final title =
        message.notification?.title ?? message.data['title']?.toString();
    final body = message.notification?.body ?? message.data['body']?.toString();
    if (title == null || title.isEmpty || body == null) return;
    await notificationChannel.invokeMethod<void>('publish', {
      'owner': owner,
      'id': message.data['id']?.toString() ??
          message.messageId ??
          DateTime.now().millisecondsSinceEpoch.toString(),
      'category':
          (message.data['category']?.toString() ?? 'reading').toLowerCase(),
      'title': title,
      'body': body,
      'actionRoute':
          message.data['actionRoute']?.toString() ?? '/notifications',
    });
  } catch (_) {}
}

class BooklynnNotificationsState {
  const BooklynnNotificationsState({
    this.items = const [],
    this.preferences = const NotificationPreferences(),
    this.loading = false,
    this.syncing = false,
    this.systemAllowed = true,
    this.pendingRoute,
  });

  final List<BooklynnNotificationItem> items;
  final NotificationPreferences preferences;
  final bool loading;
  final bool syncing;
  final bool systemAllowed;
  final String? pendingRoute;

  int get unreadCount => items.where((item) => !item.read).length;

  BooklynnNotificationsState copyWith({
    List<BooklynnNotificationItem>? items,
    NotificationPreferences? preferences,
    bool? loading,
    bool? syncing,
    bool? systemAllowed,
    String? pendingRoute,
    bool clearPendingRoute = false,
  }) {
    return BooklynnNotificationsState(
      items: items ?? this.items,
      preferences: preferences ?? this.preferences,
      loading: loading ?? this.loading,
      syncing: syncing ?? this.syncing,
      systemAllowed: systemAllowed ?? this.systemAllowed,
      pendingRoute:
          clearPendingRoute ? null : (pendingRoute ?? this.pendingRoute),
    );
  }
}

final notificationsControllerProvider = StateNotifierProvider<
    BooklynnNotificationsController, BooklynnNotificationsState>((ref) {
  final authUser = ref.watch(authNotifierProvider.select((s) => s.user));
  final api = ref.read(apiClientProvider);
  final controller = BooklynnNotificationsController(
    api: api,
    userId: authUser?.id,
    token: authUser?.token,
  );
  unawaited(controller.initialize());
  return controller;
});

class BooklynnNotificationsController
    extends StateNotifier<BooklynnNotificationsState> {
  BooklynnNotificationsController({
    required ApiClient api,
    required String? userId,
    required String? token,
  })  : _api = api,
        _userId = userId,
        _token = token,
        super(const BooklynnNotificationsState());

  final ApiClient _api;
  final String? _userId;
  final String? _token;
  StreamSubscription<String>? _tokenSub;
  StreamSubscription<RemoteMessage>? _fgSub;
  StreamSubscription<RemoteMessage>? _tapSub;
  bool _initialized = false;
  bool _disposed = false;
  bool _preferencesPending = false;
  bool _sendingPreferences = false;
  int _preferencesRevision = 0;

  String get _ownerKey =>
      (_userId != null && _userId.isNotEmpty) ? _userId : 'guest';
  bool get isAuthenticated =>
      _userId != null &&
      _userId.isNotEmpty &&
      _token != null &&
      _token.isNotEmpty;

  String get _historyPrefKey => 'booklynn_notif_history_$_ownerKey';
  String get _prefsPrefKey => 'booklynn_notif_prefs_$_ownerKey';
  String get _seenPrefKey => 'booklynn_notif_seen_$_ownerKey';

  static String _localTimezone() {
    final now = DateTime.now();
    final minutes = now.timeZoneOffset.inMinutes;
    if (minutes == 0) return 'UTC';
    final abs = minutes.abs();
    return '${minutes < 0 ? '-' : '+'}'
        '${(abs ~/ 60).toString().padLeft(2, '0')}:'
        '${(abs % 60).toString().padLeft(2, '0')}';
  }

  Future<void> initialize() async {
    if (_initialized || _disposed) return;
    _initialized = true;
    await _loadCached();
    if (_disposed) return;
    await _syncNativeSession();
    if (_disposed) return;
    await _refreshAndroidStatus();
    if (_disposed) return;
    if (isAuthenticated) {
      await _initFcmAndRegisterDevice();
      await refresh(evaluate: true);
    }
  }

  Future<void> _loadCached() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (_disposed) return;
      final rawItems = prefs.getString(_historyPrefKey);
      final rawPrefs = prefs.getString(_prefsPrefKey);
      final items = rawItems == null
          ? <BooklynnNotificationItem>[]
          : (jsonDecode(rawItems) as List)
              .whereType<Map>()
              .map((e) => BooklynnNotificationItem.fromLocalJson(
                  Map<String, dynamic>.from(e)))
              .toList();
      final cachedPrefs = rawPrefs == null
          ? null
          : Map<String, dynamic>.from(jsonDecode(rawPrefs) as Map);
      final loadedPrefs = cachedPrefs == null
          ? NotificationPreferences(timezone: _localTimezone())
          : NotificationPreferences.fromJson(cachedPrefs);
      if (_preferencesRevision != 0) return;
      _preferencesPending = cachedPrefs?['pendingSync'] == true;
      if (!_disposed) {
        state = state.copyWith(items: items, preferences: loadedPrefs);
      }
    } catch (_) {}
  }

  Future<void> _persistCached() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_historyPrefKey,
          jsonEncode(state.items.take(100).map((e) => e.toJson()).toList()));
      await prefs.setString(
          _prefsPrefKey,
          jsonEncode({
            ...state.preferences.toJson(),
            'pendingSync': _preferencesPending
          }));
    } catch (_) {}
  }

  Future<void> _syncNativeSession() async {
    if (_disposed || !isAndroidNotifications) return;
    try {
      if (isAuthenticated) {
        await notificationChannel.invokeMethod<void>('setSession', {
          'owner': _ownerKey,
          'baseUrl': ApiConfig.baseUrl,
          'token': _token,
        });
      } else {
        await notificationChannel.invokeMethod<void>('setOwner', {
          'owner': _ownerKey,
        });
      }
      await _pushPrefsToNative(state.preferences);
    } on MissingPluginException {
      // Non-Android host environment.
    } on PlatformException {
      // Ignore native bridge error while offline.
    }
  }

  Future<void> _pushPrefsToNative(NotificationPreferences prefs) async {
    if (_disposed || !isAndroidNotifications) return;
    try {
      await notificationChannel.invokeMethod<void>('configureAll', {
        'owner': _ownerKey,
        'enabled': prefs.enabledLocalKeys,
        'hour': prefs.reminderHour,
        'minute': prefs.reminderMinute,
      });
    } on MissingPluginException {
      // Non-Android host environment.
    } on PlatformException {
      // Ignore native bridge error while offline.
    }
  }

  Future<void> _refreshAndroidStatus() async {
    if (_disposed || !isAndroidNotifications) return;
    try {
      final native =
          await notificationChannel.invokeMapMethod<String, dynamic>('state');
      if (native == null || _disposed) return;
      final allowed = native['allowed'] != false;
      final pendingRoute =
          await notificationChannel.invokeMethod<String>('takeRoute');
      if (_disposed) return;
      final nativeItems =
          (jsonDecode(native['history'] as String? ?? '[]') as List)
              .whereType<Map>()
              .map((e) => BooklynnNotificationItem.fromLocalJson(
                  Map<String, dynamic>.from(e)))
              .toList();
      final merged = _mergeItems(state.items, nativeItems);
      state = state.copyWith(
        systemAllowed: allowed,
        items: merged,
        pendingRoute: (pendingRoute != null && pendingRoute.isNotEmpty)
            ? pendingRoute
            : null,
      );
      await _persistCached();
    } on MissingPluginException {
      // Non-Android host environment.
    } on PlatformException {
      // Ignore native bridge error while offline.
    }
  }

  Future<String> _getOrCreateDeviceFingerprint() async {
    final prefs = await SharedPreferences.getInstance();
    var fp = prefs.getString('booklynn_device_fingerprint');
    if (fp == null || fp.isEmpty) {
      fp = const Uuid().v4();
      await prefs.setString('booklynn_device_fingerprint', fp);
    }
    return fp;
  }

  static String get _platformLabel {
    if (kIsWeb) return 'WEB';
    return switch (defaultTargetPlatform) {
      TargetPlatform.android => 'ANDROID',
      TargetPlatform.iOS => 'IOS',
      _ => 'DESKTOP',
    };
  }

  Future<bool> _ensureFirebaseInitialized() async {
    try {
      if (Firebase.apps.isNotEmpty) return true;
      final env = dotenv.isInitialized ? dotenv.env : const <String, String>{};
      final apiKey = env['FIREBASE_API_KEY'] ?? '';
      final appId = env['FIREBASE_APP_ID'] ?? '';
      final senderId = env['FIREBASE_MESSAGING_SENDER_ID'] ?? '';
      final projectId = env['FIREBASE_PROJECT_ID'] ?? '';
      if (apiKey.isNotEmpty &&
          appId.isNotEmpty &&
          senderId.isNotEmpty &&
          projectId.isNotEmpty) {
        await Firebase.initializeApp(
          options: FirebaseOptions(
            apiKey: apiKey,
            appId: appId,
            messagingSenderId: senderId,
            projectId: projectId,
          ),
        );
        return Firebase.apps.isNotEmpty;
      }
      await Firebase.initializeApp();
      return Firebase.apps.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  Future<void> _initFcmAndRegisterDevice() async {
    if (_disposed || !isAuthenticated) return;
    final fingerprint = await _getOrCreateDeviceFingerprint();
    if (await _ensureFirebaseInitialized()) {
      if (_disposed) return;
      try {
        final messaging = FirebaseMessaging.instance;
        if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
          await messaging.requestPermission();
          if (_disposed) return;
        }
        FirebaseMessaging.onBackgroundMessage(
            booklynnFirebaseBackgroundHandler);
        _tokenSub?.cancel();
        _tokenSub = messaging.onTokenRefresh.listen((newToken) {
          if (newToken.isNotEmpty) {
            unawaited(_registerDeviceWithBackend(newToken, fingerprint));
          }
        });
        final token = await messaging.getToken(
          vapidKey: kIsWeb && dotenv.isInitialized
              ? dotenv.env['FIREBASE_WEB_VAPID_KEY']
              : null,
        );
        if (_disposed) return;
        if (token != null && token.isNotEmpty) {
          unawaited(_registerDeviceWithBackend(token, fingerprint));
        }
        _fgSub?.cancel();
        _fgSub = FirebaseMessaging.onMessage.listen((msg) {
          unawaited(_handleForegroundFcm(msg));
        });
        _tapSub?.cancel();
        _tapSub = FirebaseMessaging.onMessageOpenedApp.listen((msg) {
          if (msg.data['owner'] != _ownerKey) return;
          final route = msg.data['actionRoute']?.toString();
          if (route != null && route.isNotEmpty && !_disposed) {
            state = state.copyWith(pendingRoute: route);
          }
        });
        final initial = await messaging.getInitialMessage();
        final initialRoute = initial?.data['actionRoute']?.toString();
        if (initial?.data['owner'] == _ownerKey &&
            initialRoute != null &&
            initialRoute.isNotEmpty &&
            !_disposed) {
          state = state.copyWith(pendingRoute: initialRoute);
        }
      } catch (_) {}
    }
    await _registerDeviceWithBackend('local:$fingerprint', fingerprint);
  }

  Future<void> _handleForegroundFcm(RemoteMessage message) async {
    if (_disposed || message.data['owner'] != _ownerKey) return;
    final title =
        message.data['title']?.toString() ?? message.notification?.title;
    final body = message.data['body']?.toString() ?? message.notification?.body;
    if (title != null && title.isNotEmpty && body != null) {
      await _publishLocal(
        id: message.data['id']?.toString() ??
            message.messageId ??
            DateTime.now().millisecondsSinceEpoch.toString(),
        category:
            NotificationCategory.fromRaw(message.data['category']?.toString()),
        kind: message.data['kind']?.toString() ?? 'PUSH',
        title: title,
        body: body,
        actionRoute: message.data['actionRoute']?.toString(),
        referenceId: message.data['referenceId']?.toString(),
        showTray: true,
      );
    }
    await refresh(evaluate: false);
  }

  Future<void> _registerDeviceWithBackend(
      String token, String fingerprint) async {
    if (!isAuthenticated || _disposed) return;
    try {
      await _api.post('/notifications/devices', body: {
        'fcmToken': token,
        'platform': _platformLabel,
        'deviceName': 'Booklynn $_platformLabel',
        'deviceFingerprint': fingerprint,
      });
    } catch (_) {}
  }

  Future<void> refresh({bool evaluate = false}) async {
    if (_disposed) return;
    await _refreshAndroidStatus();
    if (_disposed || !isAuthenticated) return;
    state = state.copyWith(syncing: true);
    try {
      final revision = _preferencesRevision;
      if (_preferencesPending) {
        await _syncPreferences();
      } else {
        final prefsJson = await _api.get('/notifications/preferences');
        if (prefsJson is Map<String, dynamic> &&
            !_disposed &&
            revision == _preferencesRevision &&
            !_preferencesPending) {
          final serverPrefs = NotificationPreferences.fromJson(prefsJson);
          state = state.copyWith(preferences: serverPrefs);
          await _persistCached();
          if (_disposed) return;
          await _pushPrefsToNative(serverPrefs);
        }
      }
      if (_disposed) return;
      final response = evaluate
          ? await _api.post('/notifications/evaluate')
          : await _api
              .get('/notifications', queryParameters: {'filter': 'ALL'});

      if (response is Map<String, dynamic> && !_disposed) {
        final rawList = (response['items'] as List?) ?? const [];
        final serverItems = rawList
            .whereType<Map>()
            .map((e) => BooklynnNotificationItem.fromApiJson(
                Map<String, dynamic>.from(e)))
            .toList();
        final merged = _mergeItems(serverItems, state.items);
        state = state.copyWith(items: merged);
        await _persistCached();
      }
    } catch (_) {
      // Offline cache remains available.
    } finally {
      if (!_disposed) state = state.copyWith(syncing: false);
    }
  }

  Future<void> updatePreferences(NotificationPreferences updated,
      {bool requestPermission = true}) async {
    final preferences = updated.copyWith(timezone: _localTimezone());
    _preferencesRevision++;
    _preferencesPending = isAuthenticated;
    state = state.copyWith(preferences: preferences);
    await _persistCached();
    if (_disposed) return;
    await _pushPrefsToNative(preferences);
    if (_disposed) return;
    if (requestPermission &&
        isAndroidNotifications &&
        preferences.enabledLocalKeys.isNotEmpty &&
        !state.systemAllowed) {
      try {
        if (defaultTargetPlatform == TargetPlatform.iOS) {
          await notificationChannel
              .invokeMethod<bool>('requestPermission', {'owner': _ownerKey});
        } else {
          await Permission.notification.request();
        }
      } on MissingPluginException {
        // Host tests and older native shells may not expose permission requests.
      } on PlatformException {
        // Android can reject a request while another permission dialog is open.
      }
    }
    if (_disposed) return;
    await _refreshAndroidStatus();
    await _syncPreferences();
  }

  Future<void> _syncPreferences() async {
    if (_disposed ||
        !isAuthenticated ||
        !_preferencesPending ||
        _sendingPreferences) return;
    _sendingPreferences = true;
    try {
      while (!_disposed && _preferencesPending) {
        final revision = _preferencesRevision;
        final saved = await _api.put('/notifications/preferences',
            body: state.preferences.toJson());
        if (_disposed) return;
        if (revision != _preferencesRevision) continue;
        if (saved is! Map<String, dynamic>) return;
        _preferencesPending = false;
        final preferences = NotificationPreferences.fromJson(saved);
        state = state.copyWith(preferences: preferences);
        await _persistCached();
        if (!_disposed && revision == _preferencesRevision) {
          await _pushPrefsToNative(preferences);
        }
      }
    } catch (_) {
      // Retain local choices and retry on the next refresh or app launch.
    } finally {
      _sendingPreferences = false;
    }
  }

  Future<void> markRead(String id) async {
    state = state.copyWith(
      items: [
        for (final item in state.items)
          item.id == id ? item.copyWith(read: true) : item
      ],
    );
    await _persistCached();
    if (isAndroidNotifications) {
      try {
        await notificationChannel.invokeMethod<void>('markRead', {'id': id});
      } catch (_) {}
    }
    if (isAuthenticated && _isUuid(id)) {
      try {
        await _api.post('/notifications/$id/read');
      } catch (_) {}
    }
  }

  Future<void> markAllRead() async {
    state = state.copyWith(
      items: [for (final item in state.items) item.copyWith(read: true)],
    );
    await _persistCached();
    if (isAndroidNotifications) {
      try {
        await notificationChannel.invokeMethod<void>('markRead');
      } catch (_) {}
    }
    if (isAuthenticated) {
      try {
        await _api.post('/notifications/read-all');
      } catch (_) {}
    }
  }

  void clearPendingRoute() {
    if (!_disposed && state.pendingRoute != null) {
      state = state.copyWith(clearPendingRoute: true);
    }
  }

  Future<void> evaluateReadingDay({
    required String owner,
    required DateTime now,
    required String day,
    required int progress,
    required int target,
    required bool hasActivity,
    required int streak,
    required bool todayComplete,
  }) async {
    if (_disposed || !isAuthenticated || owner != _userId) return;
    final preferences = state.preferences;
    if (target > 0 && progress >= target && preferences.readingMilestones) {
      await _publishLocal(
        id: 'daily-goal:$day',
        category: NotificationCategory.milestones,
        kind: 'DAILY_GOAL_REACHED',
        title: 'Daily goal reached',
        body: 'You reached your reading goal for today.',
        actionRoute: '/statistics/goals',
      );
      return;
    }
    final due = preferences.reminderHour * 60 + preferences.reminderMinute;
    if (!todayComplete &&
        !hasActivity &&
        streak > 0 &&
        preferences.dailyReadingReminders &&
        now.hour * 60 + now.minute >= due) {
      // The daily OS notification already owns the tray at this time.
      await _publishLocal(
        id: 'streak:$day',
        category: NotificationCategory.reading,
        kind: 'STREAK_REMINDER',
        title: 'Keep your $streak-day streak going',
        body: 'Open your library to continue reading today.',
        actionRoute: '/library',
        showTray: false,
      );
    }
  }

  Future<void> evaluateCatalog(List<Book> books) async {
    if (_disposed) return;
    final prefs = state.preferences;
    final now = DateTime.now();
    final completed =
        books.where((b) => b.status == ReadingStatus.completed).toList();
    final previousMonth = DateTime(now.year, now.month - 1);
    final monthStart = DateTime(now.year, now.month);
    final recent = completed.where((b) {
      final completedAt = b.completionDate;
      return completedAt != null &&
          !completedAt.isBefore(now.subtract(const Duration(days: 7))) &&
          !completedAt.isAfter(now);
    }).toList();

    if (prefs.reviewReminders) {
      final unrated = recent.where((b) => b.rating == null).firstOrNull;
      if (unrated != null) {
        await _publishLocal(
          id: 'review:${unrated.id}',
          category: NotificationCategory.reviews,
          kind: 'RATE_LATEST_READ',
          title: "Don't forget to rate your latest read.",
          body: '"${unrated.title}" is waiting for your rating.',
          actionRoute: '/book/${unrated.id}',
          referenceId: unrated.id,
        );
      }
    }

    if (prefs.readingMilestones && recent.isNotEmpty) {
      final count = completed.length;
      if (const [1, 5, 10, 25, 50, 100].contains(count)) {
        await _publishLocal(
          id: 'milestone:${recent.first.id}:$count',
          category: NotificationCategory.milestones,
          kind: 'BOOK_MILESTONE',
          title: 'Reading milestone unlocked!',
          body: "You've completed your ${_ordinal(count)} book!",
          actionRoute: '/statistics',
          referenceId: '$count',
        );
      }
    }

    if (prefs.tbrReminders) {
      final threshold = now.subtract(const Duration(days: 30));
      final waiting = books
          .where((b) =>
              (b.status == ReadingStatus.toRead ||
                  b.status == ReadingStatus.wantToRead) &&
              b.addedAt.isBefore(threshold))
          .toList();
      if (waiting.isNotEmpty) {
        await _publishLocal(
          id: 'tbr:${now.year}:${now.month}',
          category: NotificationCategory.tbr,
          kind: 'TBR_30_DAYS',
          title: 'It\'s time to pick your next book.',
          body:
              '"${waiting.first.title}" has been sitting on your TBR for 30 days.',
          actionRoute: '/book/${waiting.first.id}',
          referenceId: waiting.first.id,
        );
      }
    }

    if (prefs.monthlyReports && now.day <= 7) {
      final lastMonthBooks = completed.where((b) {
        final d = b.completionDate?.toLocal();
        return d != null &&
            !d.isBefore(previousMonth) &&
            d.isBefore(monthStart);
      }).toList();
      if (lastMonthBooks.isNotEmpty) {
        final monthName = _monthName(previousMonth.month);
        await _publishLocal(
          id: 'report:${now.year}:${now.month}',
          category: NotificationCategory.reports,
          kind: 'MONTHLY_REPORT',
          title: 'Your $monthName reading report is ready!',
          body: 'You read ${lastMonthBooks.length} '
              '${lastMonthBooks.length == 1 ? 'book' : 'books'} in $monthName.',
          actionRoute: '/statistics/wrap-up?year=${previousMonth.year}',
        );
      }
    }
  }

  Future<void> notifyBookUploaded(String bookId, String title) async {
    final safeTitle = title.trim().isEmpty ? 'Your book' : title.trim();
    await _publishLocal(
      id: 'upload:$bookId',
      category: NotificationCategory.updates,
      kind: 'UPLOAD_SUCCESS',
      title: 'Book upload successful',
      body: '"$safeTitle" is ready in your library.',
      actionRoute: '/book/$bookId',
      referenceId: bookId,
      bypassPreference: true,
    );
  }

  Future<void> notifyReadingSynced() async {
    final now = DateTime.now();
    final dayKey =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    await _publishLocal(
      id: 'sync:$dayKey',
      category: NotificationCategory.updates,
      kind: 'READING_SYNCED',
      title: 'Reading data synced',
      body: 'Your reading data has been synced.',
      actionRoute: '/reading-activity',
      bypassPreference: true,
    );
  }

  Future<void> notifyBookCompleted(Book book) async {
    if (!state.preferences.reviewReminders) return;
    await _publishLocal(
      id: 'review-finish:${book.id}',
      category: NotificationCategory.reviews,
      kind: 'BOOK_FINISHED_REVIEW',
      title: 'You finished a book! How was it?',
      body: 'Rate and review "${book.title}".',
      actionRoute: '/book/${book.id}',
      referenceId: book.id,
    );
  }

  Future<void> _publishLocal({
    required String id,
    required NotificationCategory category,
    required String kind,
    required String title,
    required String body,
    String? actionRoute,
    String? referenceId,
    bool showTray = true,
    bool bypassPreference = false,
  }) async {
    if (_disposed) return;
    if (!bypassPreference && !state.preferences.isEnabled(category)) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final seen = (prefs.getStringList(_seenPrefKey) ?? const []).toSet();
      if (_disposed || seen.contains(id)) return;
      final updated = [...seen, id];
      await prefs.setStringList(
          _seenPrefKey,
          updated.length > 512
              ? updated.sublist(updated.length - 512)
              : updated);
    } catch (_) {}

    if (_disposed) return;
    final item = BooklynnNotificationItem(
      id: id,
      category: category,
      kind: kind,
      title: title,
      body: body,
      actionRoute: actionRoute,
      referenceId: referenceId,
      createdAt: DateTime.now(),
    );
    state = state.copyWith(items: _mergeItems([item], state.items));
    await _persistCached();

    if (!_disposed && showTray && isAndroidNotifications) {
      try {
        await notificationChannel.invokeMethod<void>('publish', {
          'owner': _ownerKey,
          'id': id,
          'category': category.localKey,
          'title': title,
          'body': body,
          'actionRoute': actionRoute ?? '/notifications',
          'bypassPreference': bypassPreference,
        });
      } catch (_) {}
    }
  }

  static List<BooklynnNotificationItem> _mergeItems(
    List<BooklynnNotificationItem> primary,
    List<BooklynnNotificationItem> secondary,
  ) {
    final map = <String, BooklynnNotificationItem>{};
    for (final item in secondary) {
      map[item.id] = item;
    }
    for (final item in primary) {
      final existing = map[item.id];
      map[item.id] = existing == null
          ? item
          : item.copyWith(read: item.read || existing.read);
    }
    final list = map.values.toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list.take(100).toList();
  }

  static bool _isUuid(String value) => RegExp(
        r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
        caseSensitive: false,
      ).hasMatch(value);

  static String _ordinal(int n) {
    final mod100 = n % 100;
    if (mod100 >= 11 && mod100 <= 13) return '${n}th';
    return switch (n % 10) {
      1 => '${n}st',
      2 => '${n}nd',
      3 => '${n}rd',
      _ => '${n}th',
    };
  }

  static String _monthName(int month) => const [
        'January',
        'February',
        'March',
        'April',
        'May',
        'June',
        'July',
        'August',
        'September',
        'October',
        'November',
        'December',
      ][(month - 1).clamp(0, 11)];

  @override
  void dispose() {
    _disposed = true;
    _tokenSub?.cancel();
    _fgSub?.cancel();
    _tapSub?.cancel();
    super.dispose();
  }
}
