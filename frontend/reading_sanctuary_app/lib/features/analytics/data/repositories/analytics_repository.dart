import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import '../../../../core/network/api_config.dart';
import '../../../../core/services/ios_widget_service.dart';
import '../../../calendar/data/models/reading_calendar_models.dart';
import '../models/activity_session.dart';
import '../models/analytics_overview.dart';
import '../models/author_analytics.dart';
import '../models/books_completed.dart';
import '../models/daily_activity.dart';
import '../models/genre_analytics.dart';
import '../models/goal_progress.dart';
import '../models/listening_analytics.dart';
import '../models/reading_goal.dart';
import '../models/reading_pace.dart';
import '../models/reading_streak.dart';
import '../models/yearly_wrap_up.dart';

abstract class AnalyticsRepository {
  Future<AnalyticsOverviewResponse> getOverview(
      {DateTime? from, DateTime? to, String? timezone});
  Future<DailyActivityResponse> getActivity(
      {String period = 'MONTH', int? year, int? month, String? timezone});
  Future<StreakResponse> getStreaks({String? timezone});
  Future<CalendarMonthData> getCalendar(
      {int? year, int? month, String? timezone});
  Future<StreakResponse> toggleStreakFreeze({DateTime? date, String? timezone});
  Future<StreakResponse> markTodayComplete({String? timezone});
  Future<ReadingPaceResponse> getReadingPace(
      {int? year, DateTime? from, DateTime? to});
  Future<BooksCompletedResponse> getBooksCompleted({int? year});
  Future<GenreAnalyticsResponse> getGenres({int? year});
  Future<AuthorAnalyticsResponse> getAuthors({int? year});
  Future<ListeningAnalyticsResponse> getListening({int? year});
  Future<YearlyWrapUpResponse> getYearlyWrapUp({int? year});

  Future<List<ReadingGoalResponse>> getGoals({bool? activeOnly});
  Future<ReadingGoalResponse> createGoal(ReadingGoalRequest request);
  Future<ReadingGoalResponse> updateGoal(
      String goalId, ReadingGoalRequest request);
  Future<void> deleteGoal(String goalId);
  Future<GoalProgressResponse> getGoalProgress(String goalId);

  Future<ActivitySessionResponse> startSession(ActivitySessionRequest request);
  Future<ActivitySessionResponse> sendHeartbeat(
      String sessionId, ActivityHeartbeatRequest request);
  Future<ActivitySessionResponse> closeSession(
      String sessionId, CloseSessionRequest request);
  Future<List<ActivitySessionResponse>> getSessionHistory(
      {int page = 0, int size = 20});
}

class HttpAnalyticsRepository implements AnalyticsRepository {
  final String baseUrl;
  final String? Function() tokenProvider;

  final String? widgetOwner;
  HttpAnalyticsRepository({
    this.widgetOwner,
    String? baseUrl,
    required this.tokenProvider,
  }) : baseUrl = baseUrl ?? _resolveBaseUrl();

  static String _resolveBaseUrl() => ApiConfig.baseUrl;

  Map<String, String> _headers() {
    final token = tokenProvider();
    return {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
  }

  @override
  Future<AnalyticsOverviewResponse> getOverview(
      {DateTime? from, DateTime? to, String? timezone}) async {
    final token = tokenProvider();
    if (token == null || token.isEmpty) {
      return const AnalyticsOverviewResponse(
        totalBooks: 0,
        completedBooks: 0,
        currentlyReadingBooks: 0,
        tbrBooks: 0,
        dnfBooks: 0,
        totalReadingMinutes: 0,
        totalAudiobookMinutes: 0,
        totalTtsMinutes: 0,
        activeReadingDays: 0,
        currentStreakDays: 0,
        booksCompletedThisYear: 0,
      );
    }
    final uri =
        Uri.parse('$baseUrl/analytics/overview').replace(queryParameters: {
      if (from != null) 'from': from.toIso8601String(),
      if (to != null) 'to': to.toIso8601String(),
      'timezone': timezone ?? _deviceTimeZone(),
    });
    final res = await http.get(uri, headers: _headers());
    if (res.statusCode == 200) {
      return AnalyticsOverviewResponse.fromJson(
          jsonDecode(res.body) as Map<String, dynamic>);
    }
    throw StateError('Failed to load overview (${res.statusCode})');
  }

  @override
  Future<DailyActivityResponse> getActivity(
      {String period = 'MONTH',
      int? year,
      int? month,
      String? timezone}) async {
    final token = tokenProvider();
    if (token == null || token.isEmpty) {
      return DailyActivityResponse(
        period: period,
        startDate: '',
        endDate: '',
        totalReadingMinutes: 0,
        totalAudiobookMinutes: 0,
        totalTtsMinutes: 0,
        totalMinutes: 0,
        dailyBreakdown: const [],
      );
    }
    final uri =
        Uri.parse('$baseUrl/analytics/activity').replace(queryParameters: {
      'period': period,
      if (year != null) 'year': year.toString(),
      if (month != null) 'month': month.toString(),
      'timezone': timezone ?? _deviceTimeZone(),
    });
    final res = await http.get(uri, headers: _headers());
    if (res.statusCode == 200) {
      return DailyActivityResponse.fromJson(
          jsonDecode(res.body) as Map<String, dynamic>);
    }
    throw StateError('Failed to load activity (${res.statusCode})');
  }

  Future<StreakResponse?> _androidCheckIns({bool mark = false}) async {
    if (kIsWeb ||
        (defaultTargetPlatform != TargetPlatform.android &&
            defaultTargetPlatform != TargetPlatform.iOS)) return null;
    List<String>? entries;
    try {
      entries = await const MethodChannel('booklynn/launcher_widgets')
          .invokeListMethod<String>(
              mark ? 'markReadingCheckIn' : 'getReadingCheckIns');
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
    if (entries == null || entries.isEmpty) return null;
    final dates = entries.toSet();
    final ordered = dates.toList()..sort();
    String key(DateTime date) => date.toIso8601String().split('T').first;
    final now = DateTime.now();
    final today = DateTime.utc(now.year, now.month, now.day);
    const day = Duration(days: 1);
    final todayDone = dates.contains(key(today));
    var cursor = todayDone ? today : today.subtract(day);
    var current = 0;
    while (dates.contains(key(cursor))) {
      current++;
      cursor = cursor.subtract(day);
    }
    var longest = 0;
    var run = 0;
    DateTime? previous;
    for (final date in ordered) {
      final parsed = DateTime.parse('${date}T00:00:00Z');
      run = previous?.add(day) == parsed ? run + 1 : 1;
      if (run > longest) longest = run;
      previous = parsed;
    }
    final thisYear =
        ordered.where((date) => date.startsWith('${today.year}-')).toList();
    final activeLastWeek =
        List.generate(7, (i) => key(today.subtract(Duration(days: i))))
            .where(dates.contains)
            .length;
    const weekdays = ['MON', 'TUE', 'WED', 'THU', 'FRI', 'SAT', 'SUN'];
    return StreakResponse(
      currentStreakDays: current,
      longestStreakDays: longest,
      lastActiveDate: ordered.last,
      activeDatesThisYear: thisYear,
      totalActiveDaysThisYear: thisYear.length,
      isTodayComplete: todayDone,
      momentumDaysActiveLast7: activeLastWeek,
      momentumStatus: activeLastWeek >= 5 ? 'Strong' : 'Building',
      weeklyActivity: List.generate(7, (index) {
        final date = today.add(Duration(days: index + 1 - today.weekday));
        final dateKey = key(date);
        return WeeklyDayStatus(
          date: dateKey,
          dayOfWeek: weekdays[index],
          isCompleted: dates.contains(dateKey),
          isToday: date == today,
          isFuture: date.isAfter(today),
          minutesRead: 0,
        );
      }),
    );
  }

  String _deviceTimeZone() {
    final minutes = DateTime.now().timeZoneOffset.inMinutes;
    final hours = (minutes.abs() ~/ 60).toString().padLeft(2, '0');
    final remainder = (minutes.abs() % 60).toString().padLeft(2, '0');
    return '${minutes < 0 ? '-' : '+'}$hours:$remainder';
  }

  Future<void> _syncDeviceStreak(StreakResponse response) async {
    if (kIsWeb) return;
    final payload = <String, dynamic>{
      'streak': response.currentStreakDays,
      'longestStreak': response.longestStreakDays,
      'checkedInToday': response.isTodayComplete,
      'dates': response.activeDatesThisYear,
      'frozenDates': response.frozenDays,
      'lastActiveDate': response.lastActiveDate ?? '',
      'totalActiveDays': response.totalActiveDaysThisYear,
    };
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      if (widgetOwner == null) return;
      await IOSWidgetService.updateStreak(
        accountId: widgetOwner,
        streak: response.currentStreakDays,
        checkedInToday: response.isTodayComplete,
        activeDates: response.activeDatesThisYear,
        frozenDates: response.frozenDays,
        longestStreak: response.longestStreakDays,
        lastActiveDate: response.lastActiveDate,
        totalActiveDays: response.totalActiveDaysThisYear,
      );
      return;
    }
    if (defaultTargetPlatform == TargetPlatform.android) {
      try {
        await const MethodChannel('booklynn/launcher_widgets')
            .invokeMethod<void>('syncStreak', payload);
      } on MissingPluginException {
        // Ignore in headless tests.
      } on PlatformException {
        // Ignore transient channel issues.
      }
    }
  }

  Future<StreakResponse?> _fetchRemoteStreak({String? timezone}) async {
    final token = tokenProvider();
    if (token == null || token.isEmpty) return null;
    try {
      final uri =
          Uri.parse('$baseUrl/analytics/streaks').replace(queryParameters: {
        'timezone': timezone ?? _deviceTimeZone(),
      });
      final res = await http.get(uri, headers: _headers());
      if (res.statusCode == 200) {
        final parsed = StreakResponse.fromJson(
            jsonDecode(res.body) as Map<String, dynamic>);
        unawaited(_syncDeviceStreak(parsed));
        return parsed;
      }
    } catch (_) {}
    return null;
  }

  ({int current, int longest}) _recomputeConsecutiveStreak(
    Set<String> activeDates,
    Set<String> frozenDates,
  ) {
    if (activeDates.isEmpty && frozenDates.isEmpty) {
      return (current: 0, longest: 0);
    }
    final now = DateTime.now();
    final today = DateTime.utc(now.year, now.month, now.day);
    const oneDay = Duration(days: 1);
    String fmt(DateTime d) => d.toIso8601String().split('T').first;

    final todayKey = fmt(today);
    final yesterdayKey = fmt(today.subtract(oneDay));
    DateTime? cursor;
    if (activeDates.contains(todayKey) || frozenDates.contains(todayKey)) {
      cursor = today;
    } else if (activeDates.contains(yesterdayKey) ||
        frozenDates.contains(yesterdayKey)) {
      cursor = today.subtract(oneDay);
    }
    int current = 0;
    while (cursor != null) {
      final key = fmt(cursor);
      if (activeDates.contains(key)) {
        current++;
      } else if (!frozenDates.contains(key)) {
        break;
      }
      cursor = cursor.subtract(oneDay);
    }

    final unionDates = <String>{...activeDates, ...frozenDates}.toList()
      ..sort();
    int longest = 0;
    int run = 0;
    DateTime? prev;
    for (final raw in unionDates) {
      final parsed = DateTime.tryParse('${raw}T00:00:00Z');
      if (parsed == null) continue;
      if (prev == null || parsed.difference(prev).inDays == 1) {
        if (activeDates.contains(raw)) run++;
      } else {
        run = activeDates.contains(raw) ? 1 : 0;
      }
      if (run > longest) longest = run;
      prev = parsed;
    }
    return (current: current, longest: longest);
  }

  StreakResponse _mergeStreakResponses(
    StreakResponse local,
    StreakResponse remote,
  ) {
    final mergedDates = <String>{
      ...local.activeDatesThisYear,
      ...remote.activeDatesThisYear,
    }.toList()
      ..sort();
    final frozenSet = remote.frozenDays.toSet();
    final computed =
        _recomputeConsecutiveStreak(mergedDates.toSet(), frozenSet);
    final currentStreakDays = [
      computed.current,
      remote.currentStreakDays,
      local.currentStreakDays,
    ].reduce((a, b) => a > b ? a : b);
    final longestStreakDays = [
      computed.longest,
      remote.longestStreakDays,
      local.longestStreakDays,
      currentStreakDays,
    ].reduce((a, b) => a > b ? a : b);
    return StreakResponse(
      currentStreakDays: currentStreakDays,
      longestStreakDays: longestStreakDays,
      lastActiveDate: remote.lastActiveDate ?? local.lastActiveDate,
      activeDatesThisYear: mergedDates,
      totalActiveDaysThisYear: mergedDates.length,
      isTodayComplete: local.isTodayComplete || remote.isTodayComplete,
      freezesAvailable: remote.freezesAvailable,
      freezesUsed: remote.freezesUsed,
      frozenDays: remote.frozenDays,
      momentumDaysActiveLast7:
          remote.momentumDaysActiveLast7 > local.momentumDaysActiveLast7
              ? remote.momentumDaysActiveLast7
              : local.momentumDaysActiveLast7,
      momentumStatus:
          remote.momentumDaysActiveLast7 >= local.momentumDaysActiveLast7
              ? remote.momentumStatus
              : local.momentumStatus,
      weeklyActivity: remote.weeklyActivity.isNotEmpty
          ? remote.weeklyActivity
          : local.weeklyActivity,
    );
  }

  @override
  Future<StreakResponse> getStreaks({String? timezone}) async {
    final local = await _androidCheckIns();
    final remote = await _fetchRemoteStreak(timezone: timezone);
    if (local != null && remote != null) {
      final resolved = _mergeStreakResponses(local, remote);
      unawaited(_syncDeviceStreak(resolved));
      return resolved;
    }
    if (remote != null) {
      unawaited(_syncDeviceStreak(remote));
      return remote;
    }
    if (local != null) {
      unawaited(_syncDeviceStreak(local));
      return local;
    }
    return const StreakResponse(
      currentStreakDays: 0,
      longestStreakDays: 0,
      activeDatesThisYear: [],
      totalActiveDaysThisYear: 0,
    );
  }

  @override
  Future<CalendarMonthData> getCalendar(
      {int? year, int? month, String? timezone}) async {
    final y = year ?? DateTime.now().year;
    final m = month ?? DateTime.now().month;
    try {
      final uri =
          Uri.parse('$baseUrl/analytics/calendar').replace(queryParameters: {
        'year': y.toString(),
        'month': m.toString(),
        'timezone': timezone ?? _deviceTimeZone(),
      });
      final res = await http.get(uri, headers: _headers());
      if (res.statusCode == 200) {
        return CalendarMonthData.fromJson(
            jsonDecode(res.body) as Map<String, dynamic>);
      }
    } catch (_) {}
    return CalendarMonthData.local(y, m);
  }

  @override
  Future<StreakResponse> toggleStreakFreeze(
      {DateTime? date, String? timezone}) async {
    try {
      final uri =
          Uri.parse('$baseUrl/analytics/freeze').replace(queryParameters: {
        if (date != null) 'date': date.toIso8601String().split('T').first,
        'timezone': timezone ?? _deviceTimeZone(),
      });
      final res = await http.post(uri, headers: _headers());
      if (res.statusCode == 200) {
        final parsed = StreakResponse.fromJson(
            jsonDecode(res.body) as Map<String, dynamic>);
        unawaited(_syncDeviceStreak(parsed));
        return parsed;
      }
    } catch (_) {}
    return getStreaks(timezone: timezone);
  }

  @override
  Future<StreakResponse> markTodayComplete({String? timezone}) async {
    final local = await _androidCheckIns(mark: true);
    StreakResponse? remote;
    final token = tokenProvider();
    if (token != null && token.isNotEmpty) {
      try {
        final uri = Uri.parse('$baseUrl/analytics/mark-today-complete')
            .replace(queryParameters: {
          'timezone': timezone ?? _deviceTimeZone(),
        });
        final res = await http.post(uri, headers: _headers());
        if (res.statusCode == 200) {
          remote = StreakResponse.fromJson(
              jsonDecode(res.body) as Map<String, dynamic>);
        }
      } catch (_) {}
    }
    if (local != null && remote != null) {
      final resolved = _mergeStreakResponses(local, remote);
      unawaited(_syncDeviceStreak(resolved));
      return resolved;
    }
    if (remote != null) {
      unawaited(_syncDeviceStreak(remote));
      return remote;
    }
    if (local != null) {
      unawaited(_syncDeviceStreak(local));
      return local;
    }
    return getStreaks(timezone: timezone);
  }

  @override
  Future<ReadingPaceResponse> getReadingPace(
      {int? year, DateTime? from, DateTime? to}) async {
    final token = tokenProvider();
    if (token == null || token.isEmpty) {
      return const ReadingPaceResponse(
        averageMinutesPerDay: 0,
        averagePagesPerDay: 0,
        averageMinutesPerSession: 0,
        totalSessions: 0,
      );
    }
    final uri = Uri.parse('$baseUrl/analytics/pace').replace(queryParameters: {
      if (year != null) 'year': year.toString(),
      if (from != null) 'from': from.toIso8601String(),
      if (to != null) 'to': to.toIso8601String(),
      'timezone': _deviceTimeZone(),
    });
    final res = await http.get(uri, headers: _headers());
    if (res.statusCode == 200) {
      return ReadingPaceResponse.fromJson(
          jsonDecode(res.body) as Map<String, dynamic>);
    }
    throw StateError('Failed to load reading pace (${res.statusCode})');
  }

  @override
  Future<BooksCompletedResponse> getBooksCompleted({int? year}) async {
    final token = tokenProvider();
    if (token == null || token.isEmpty) {
      return BooksCompletedResponse(
        year: year ?? DateTime.now().year,
        totalCompleted: 0,
        monthlyBreakdown: const [],
      );
    }
    final uri = Uri.parse('$baseUrl/analytics/books-completed')
        .replace(queryParameters: {
      if (year != null) 'year': year.toString(),
    });
    final res = await http.get(uri, headers: _headers());
    if (res.statusCode == 200) {
      return BooksCompletedResponse.fromJson(
          jsonDecode(res.body) as Map<String, dynamic>);
    }
    throw StateError('Failed to load books completed (${res.statusCode})');
  }

  @override
  Future<GenreAnalyticsResponse> getGenres({int? year}) async {
    final token = tokenProvider();
    if (token == null || token.isEmpty) {
      return const GenreAnalyticsResponse(
        totalCategorizedBooks: 0,
        topGenres: [],
      );
    }
    final uri =
        Uri.parse('$baseUrl/analytics/genres').replace(queryParameters: {
      if (year != null) 'year': year.toString(),
    });
    final res = await http.get(uri, headers: _headers());
    if (res.statusCode == 200) {
      return GenreAnalyticsResponse.fromJson(
          jsonDecode(res.body) as Map<String, dynamic>);
    }
    throw StateError('Failed to load genres (${res.statusCode})');
  }

  @override
  Future<AuthorAnalyticsResponse> getAuthors({int? year}) async {
    final token = tokenProvider();
    if (token == null || token.isEmpty) {
      return const AuthorAnalyticsResponse(
        totalAuthors: 0,
        topAuthors: [],
      );
    }
    final uri =
        Uri.parse('$baseUrl/analytics/authors').replace(queryParameters: {
      if (year != null) 'year': year.toString(),
    });
    final res = await http.get(uri, headers: _headers());
    if (res.statusCode == 200) {
      return AuthorAnalyticsResponse.fromJson(
          jsonDecode(res.body) as Map<String, dynamic>);
    }
    throw StateError('Failed to load authors (${res.statusCode})');
  }

  @override
  Future<ListeningAnalyticsResponse> getListening({int? year}) async {
    final token = tokenProvider();
    if (token == null || token.isEmpty) {
      return const ListeningAnalyticsResponse(
        totalListeningMinutes: 0,
        audiobookMinutes: 0,
        ttsMinutes: 0,
        audiobookPercentage: 0,
        ttsPercentage: 0,
        audiobooksCompleted: 0,
        totalAudiobookSessions: 0,
        totalTtsSessions: 0,
        averageListeningSpeed: 1.0,
      );
    }
    final uri =
        Uri.parse('$baseUrl/analytics/listening').replace(queryParameters: {
      if (year != null) 'year': year.toString(),
    });
    final res = await http.get(uri, headers: _headers());
    if (res.statusCode == 200) {
      return ListeningAnalyticsResponse.fromJson(
          jsonDecode(res.body) as Map<String, dynamic>);
    }
    throw StateError('Failed to load listening analytics (${res.statusCode})');
  }

  @override
  Future<YearlyWrapUpResponse> getYearlyWrapUp({int? year}) =>
      getWrappedReport(year: year);

  Future<YearlyWrapUpResponse> getWrappedReport({int? year, int? month}) async {
    final uri =
        Uri.parse('$baseUrl/analytics/wrap-up').replace(queryParameters: {
      if (year != null) 'year': year.toString(),
      if (month != null) 'month': month.toString(),
      'timezone': _deviceTimeZone(),
    });
    final res = await http
        .get(uri, headers: _headers())
        .timeout(const Duration(seconds: 20));
    if (res.statusCode != 200) {
      throw StateError('Could not load Booklynn Wrapped.');
    }
    final report = YearlyWrapUpResponse.fromJson(
        jsonDecode(res.body) as Map<String, dynamic>);
    if (month != null && report.month != month) {
      throw StateError('Monthly Wrapped is unavailable on this server.');
    }
    return report;
  }

  @override
  Future<List<ReadingGoalResponse>> getGoals({bool? activeOnly}) async {
    final uri = Uri.parse('$baseUrl/analytics/goals').replace(queryParameters: {
      if (activeOnly != null) 'activeOnly': activeOnly.toString(),
    });
    final res = await http.get(uri, headers: _headers());
    if (res.statusCode == 200) {
      final list = jsonDecode(res.body) as List<dynamic>;
      return list
          .map((e) => ReadingGoalResponse.fromJson(e as Map<String, dynamic>))
          .toList();
    }
    return const [];
  }

  @override
  Future<ReadingGoalResponse> createGoal(ReadingGoalRequest request) async {
    final res = await http.post(
      Uri.parse('$baseUrl/analytics/goals'),
      headers: _headers(),
      body: jsonEncode(request.toJson()),
    );
    if (res.statusCode == 201 || res.statusCode == 200) {
      return ReadingGoalResponse.fromJson(
          jsonDecode(res.body) as Map<String, dynamic>);
    }
    throw Exception('Failed to create goal: ${res.statusCode} ${res.body}');
  }

  @override
  Future<ReadingGoalResponse> updateGoal(
      String goalId, ReadingGoalRequest request) async {
    final res = await http.put(
      Uri.parse('$baseUrl/analytics/goals/$goalId'),
      headers: _headers(),
      body: jsonEncode(request.toJson()),
    );
    if (res.statusCode == 200) {
      return ReadingGoalResponse.fromJson(
          jsonDecode(res.body) as Map<String, dynamic>);
    }
    throw Exception('Failed to update goal: ${res.statusCode} ${res.body}');
  }

  @override
  Future<void> deleteGoal(String goalId) async {
    final res = await http.delete(
      Uri.parse('$baseUrl/analytics/goals/$goalId'),
      headers: _headers(),
    );
    if (res.statusCode != 204 && res.statusCode != 200) {
      throw Exception('Failed to delete goal: ${res.statusCode}');
    }
  }

  @override
  Future<GoalProgressResponse> getGoalProgress(String goalId) async {
    final res = await http.get(
      Uri.parse('$baseUrl/analytics/goals/$goalId/progress'),
      headers: _headers(),
    );
    if (res.statusCode == 200) {
      return GoalProgressResponse.fromJson(
          jsonDecode(res.body) as Map<String, dynamic>);
    }
    throw Exception('Failed to fetch goal progress: ${res.statusCode}');
  }

  @override
  Future<ActivitySessionResponse> startSession(
      ActivitySessionRequest request) async {
    final res = await http.post(
      Uri.parse('$baseUrl/analytics/sessions/start'),
      headers: _headers(),
      body: jsonEncode(request.toJson()),
    );
    if (res.statusCode == 201 || res.statusCode == 200) {
      return ActivitySessionResponse.fromJson(
          jsonDecode(res.body) as Map<String, dynamic>);
    }
    throw Exception('Failed to start session: ${res.statusCode} ${res.body}');
  }

  @override
  Future<ActivitySessionResponse> sendHeartbeat(
      String sessionId, ActivityHeartbeatRequest request) async {
    final res = await http.post(
      Uri.parse('$baseUrl/analytics/sessions/$sessionId/heartbeat'),
      headers: _headers(),
      body: jsonEncode(request.toJson()),
    );
    if (res.statusCode == 200) {
      return ActivitySessionResponse.fromJson(
          jsonDecode(res.body) as Map<String, dynamic>);
    }
    throw Exception('Failed to send heartbeat: ${res.statusCode} ${res.body}');
  }

  @override
  Future<ActivitySessionResponse> closeSession(
      String sessionId, CloseSessionRequest request) async {
    final res = await http.post(
      Uri.parse('$baseUrl/analytics/sessions/$sessionId/close'),
      headers: _headers(),
      body: jsonEncode(request.toJson()),
    );
    if (res.statusCode == 200) {
      return ActivitySessionResponse.fromJson(
          jsonDecode(res.body) as Map<String, dynamic>);
    }
    throw Exception('Failed to close session: ${res.statusCode} ${res.body}');
  }

  @override
  Future<List<ActivitySessionResponse>> getSessionHistory(
      {int page = 0, int size = 20}) async {
    final uri = Uri.parse('$baseUrl/analytics/sessions/history')
        .replace(queryParameters: {
      'page': page.toString(),
      'size': size.toString(),
    });
    final res = await http.get(uri, headers: _headers());
    if (res.statusCode == 200) {
      final list = jsonDecode(res.body) as List<dynamic>;
      return list
          .map((e) =>
              ActivitySessionResponse.fromJson(e as Map<String, dynamic>))
          .toList();
    }
    return const [];
  }
}
