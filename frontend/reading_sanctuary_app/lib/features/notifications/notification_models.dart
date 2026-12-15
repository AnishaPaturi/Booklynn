import 'package:flutter/material.dart';

enum NotificationCategory {
  reading('READING', 'reading'),
  milestones('MILESTONES', 'milestones'),
  reviews('REVIEWS', 'reviews'),
  tbr('TBR', 'tbr'),
  reports('REPORTS', 'reports'),
  updates('UPDATES', 'updates');

  const NotificationCategory(this.apiValue, this.localKey);
  final String apiValue;
  final String localKey;

  static NotificationCategory fromRaw(String? raw) {
    final normalized = (raw ?? '').trim().toUpperCase();
    return NotificationCategory.values.firstWhere(
      (c) => c.apiValue == normalized,
      orElse: () => NotificationCategory.reading,
    );
  }

  String get filterBucket => switch (this) {
        NotificationCategory.milestones => 'Milestones',
        NotificationCategory.updates => 'Updates',
        NotificationCategory.reading ||
        NotificationCategory.reviews ||
        NotificationCategory.tbr ||
        NotificationCategory.reports =>
          'Reading',
      };
}

class BooklynnNotificationItem {
  const BooklynnNotificationItem({
    required this.id,
    required this.category,
    required this.kind,
    required this.title,
    required this.body,
    required this.createdAt,
    this.actionRoute,
    this.referenceId,
    this.read = false,
  });

  final String id;
  final NotificationCategory category;
  final String kind;
  final String title;
  final String body;
  final String? actionRoute;
  final String? referenceId;
  final bool read;
  final DateTime createdAt;

  BooklynnNotificationItem copyWith({bool? read}) => BooklynnNotificationItem(
        id: id,
        category: category,
        kind: kind,
        title: title,
        body: body,
        actionRoute: actionRoute,
        referenceId: referenceId,
        read: read ?? this.read,
        createdAt: createdAt,
      );

  static String? sanitizeActionRoute(String? rawRoute) {
    if (rawRoute == null) return null;
    final trimmed = rawRoute.trim();
    if (trimmed.isEmpty || !trimmed.startsWith('/')) return null;
    if (trimmed.startsWith('//') ||
        trimmed.contains('://') ||
        trimmed.contains('..')) {
      return null;
    }
    const allowedPrefixes = <String>[
      '/home',
      '/library',
      '/reading',
      '/reader/',
      '/listen/',
      '/audiobooks',
      '/book/',
      '/bookshelves',
      '/bookshelf/',
      '/statistics',
      '/analytics',
      '/calendar',
      '/reading-activity',
      '/journal',
      '/highlights',
      '/quotes',
      '/profile',
      '/settings',
      '/sync/settings',
      '/notifications',
      '/help',
    ];
    final uri = Uri.tryParse(trimmed);
    if (uri == null || uri.hasScheme || uri.host.isNotEmpty) return null;
    final path = uri.path;
    if (allowedPrefixes.any((p) => path == p || path.startsWith(p))) {
      return trimmed;
    }
    return null;
  }

  bool isNewAt(DateTime now) =>
      !read && now.difference(createdAt).abs() < const Duration(hours: 24);

  String relativeTimestamp(DateTime now) {
    final diff = now.difference(createdAt);
    if (diff.inSeconds < 60) return 'Just now';
    if (diff.inMinutes < 60) {
      final m = diff.inMinutes;
      return m == 1 ? '1 minute ago' : '$m minutes ago';
    }
    if (diff.inHours < 24 && createdAt.day == now.day) {
      final h = diff.inHours;
      return h == 1 ? '1 hour ago' : '$h hours ago';
    }
    final yesterday = DateUtils.dateOnly(now).subtract(const Duration(days: 1));
    if (DateUtils.dateOnly(createdAt) == yesterday) {
      return 'Yesterday';
    }
    if (diff.inDays < 7) {
      final d = diff.inDays;
      return d == 1 ? '1 day ago' : '$d days ago';
    }
    final local = createdAt.toLocal();
    return '${local.year}-${local.month.toString().padLeft(2, '0')}-${local.day.toString().padLeft(2, '0')}';
  }

  factory BooklynnNotificationItem.fromApiJson(Map<String, dynamic> json) {
    return BooklynnNotificationItem(
      id: json['id']?.toString() ?? '',
      category: NotificationCategory.fromRaw(json['category']?.toString()),
      kind: json['kind']?.toString() ?? 'GENERAL',
      title: json['title']?.toString() ?? 'Notification',
      body: json['body']?.toString() ?? '',
      actionRoute: json['actionRoute']?.toString(),
      referenceId: json['referenceId']?.toString(),
      read: json['read'] == true,
      createdAt: DateTime.tryParse(json['createdAt']?.toString() ?? '') ??
          DateTime.now(),
    );
  }

  factory BooklynnNotificationItem.fromLocalJson(Map<String, dynamic> json) {
    final atMs = json['at'];
    final createdAt = atMs is int
        ? DateTime.fromMillisecondsSinceEpoch(atMs)
        : DateTime.tryParse(json['createdAt']?.toString() ?? '') ??
            DateTime.now();
    return BooklynnNotificationItem(
      id: json['id']?.toString() ?? '',
      category: NotificationCategory.fromRaw(json['category']?.toString()),
      kind: json['kind']?.toString() ?? 'LOCAL',
      title: json['title']?.toString() ?? 'Notification',
      body: json['body']?.toString() ?? '',
      actionRoute: json['actionRoute']?.toString(),
      referenceId: json['referenceId']?.toString(),
      read: json['read'] == true,
      createdAt: createdAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'category': category.apiValue,
        'kind': kind,
        'title': title,
        'body': body,
        'actionRoute': actionRoute,
        'referenceId': referenceId,
        'read': read,
        'createdAt': createdAt.toUtc().toIso8601String(),
      };
}

class NotificationPreferences {
  const NotificationPreferences({
    this.dailyReadingReminders = true,
    this.readingMilestones = true,
    this.reviewReminders = true,
    this.tbrReminders = false,
    this.monthlyReports = true,
    this.productUpdates = false,
    this.reminderHour = 20,
    this.reminderMinute = 0,
    this.timezone = 'UTC',
  });

  final bool dailyReadingReminders;
  final bool readingMilestones;
  final bool reviewReminders;
  final bool tbrReminders;
  final bool monthlyReports;
  final bool productUpdates;
  final int reminderHour;
  final int reminderMinute;
  final String timezone;

  bool isEnabled(NotificationCategory category) => switch (category) {
        NotificationCategory.reading => dailyReadingReminders,
        NotificationCategory.milestones => readingMilestones,
        NotificationCategory.reviews => reviewReminders,
        NotificationCategory.tbr => tbrReminders,
        NotificationCategory.reports => monthlyReports,
        NotificationCategory.updates => productUpdates,
      };

  NotificationPreferences withCategory(
      NotificationCategory category, bool enabled) {
    return switch (category) {
      NotificationCategory.reading =>
        copyWith(dailyReadingReminders: enabled),
      NotificationCategory.milestones => copyWith(readingMilestones: enabled),
      NotificationCategory.reviews => copyWith(reviewReminders: enabled),
      NotificationCategory.tbr => copyWith(tbrReminders: enabled),
      NotificationCategory.reports => copyWith(monthlyReports: enabled),
      NotificationCategory.updates => copyWith(productUpdates: enabled),
    };
  }

  NotificationPreferences copyWith({
    bool? dailyReadingReminders,
    bool? readingMilestones,
    bool? reviewReminders,
    bool? tbrReminders,
    bool? monthlyReports,
    bool? productUpdates,
    int? reminderHour,
    int? reminderMinute,
    String? timezone,
  }) {
    return NotificationPreferences(
      dailyReadingReminders:
          dailyReadingReminders ?? this.dailyReadingReminders,
      readingMilestones: readingMilestones ?? this.readingMilestones,
      reviewReminders: reviewReminders ?? this.reviewReminders,
      tbrReminders: tbrReminders ?? this.tbrReminders,
      monthlyReports: monthlyReports ?? this.monthlyReports,
      productUpdates: productUpdates ?? this.productUpdates,
      reminderHour: reminderHour ?? this.reminderHour,
      reminderMinute: reminderMinute ?? this.reminderMinute,
      timezone: timezone ?? this.timezone,
    );
  }

  List<String> get enabledLocalKeys => [
        if (dailyReadingReminders) NotificationCategory.reading.localKey,
        if (readingMilestones) NotificationCategory.milestones.localKey,
        if (reviewReminders) NotificationCategory.reviews.localKey,
        if (tbrReminders) NotificationCategory.tbr.localKey,
        if (monthlyReports) NotificationCategory.reports.localKey,
        if (productUpdates) NotificationCategory.updates.localKey,
      ];

  factory NotificationPreferences.fromJson(Map<String, dynamic> json) {
    return NotificationPreferences(
      dailyReadingReminders: json['dailyReadingReminders'] != false,
      readingMilestones: json['readingMilestones'] != false,
      reviewReminders: json['reviewReminders'] != false,
      tbrReminders: json['tbrReminders'] == true,
      monthlyReports: json['monthlyReports'] != false,
      productUpdates: json['productUpdates'] == true,
      reminderHour: (json['reminderHour'] as num?)?.toInt() ?? 20,
      reminderMinute: (json['reminderMinute'] as num?)?.toInt() ?? 0,
      timezone: json['timezone']?.toString() ?? 'UTC',
    );
  }

  Map<String, dynamic> toJson() => {
        'dailyReadingReminders': dailyReadingReminders,
        'readingMilestones': readingMilestones,
        'reviewReminders': reviewReminders,
        'tbrReminders': tbrReminders,
        'monthlyReports': monthlyReports,
        'productUpdates': productUpdates,
        'reminderHour': reminderHour,
        'reminderMinute': reminderMinute,
        'timezone': timezone,
      };
}
