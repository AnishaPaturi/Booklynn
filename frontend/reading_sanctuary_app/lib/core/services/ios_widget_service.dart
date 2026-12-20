import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:home_widget/home_widget.dart';
import 'package:html/parser.dart' as html_parser;
import 'package:xml/xml.dart';

import '../network/api_config.dart';
import 'widget_data_builders.dart';

class IOSWidgetService {
  static const String appGroupId = 'group.com.readingsanctuary.audiobooks';
  static const MethodChannel _bridgeChannel =
      MethodChannel('booklynn/launcher_widgets');

  /// Upper bound published to the native widget catalog. The widget pages
  /// through this list instead of trying to render every book at once.
  static const int maxReaderCatalogBooks = 24;

  static const List<String> widgetKinds = [
    'AudiobookNowPlayingWidget',
    'AudiobookShelfWidget',
    'ReaderWidget',
    'ReadingStreakWidget',
    'TranscriptWidget',
    'TodayActivityWidget',
    'ReadingGoalsWidget',
    'ReadingCalendarWidget',
    'PersonalBookshelfWidget',
  ];

  static bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  static bool _initialized = false;

  static Future<void> initialize() async {
    if (!supported || _initialized) return;
    try {
      await HomeWidget.setAppGroupId(appGroupId);
      _initialized = true;
    } catch (e) {
      debugPrint('IOSWidgetService init notice: $e');
    }
  }

  static String? resolveCoverUrl(String? rawUrl) {
    if (rawUrl == null || rawUrl.isEmpty) return null;
    if (rawUrl.startsWith('http://') ||
        rawUrl.startsWith('https://') ||
        rawUrl.startsWith('data:image/') ||
        rawUrl.contains(';base64,') ||
        rawUrl.startsWith('file://') ||
        rawUrl.startsWith('widget_covers/')) {
      return rawUrl;
    }
    if (rawUrl.startsWith('/api/')) {
      final base = ApiConfig.baseUrl.replaceAll(RegExp(r'/$'), '');
      final rootBase = base.replaceAll(RegExp(r'/api/v1$'), '');
      return '$rootBase$rawUrl';
    }
    return rawUrl;
  }

  static Future<String> _cacheCover(
    String? source, {
    String? authToken,
  }) async {
    final resolved = resolveCoverUrl(source);
    if (!supported || resolved == null || resolved.isEmpty) return '';
    try {
      final cached = await _bridgeChannel.invokeMethod<String>(
        'cacheWidgetCover',
        {
          'source': resolved,
          if (authToken != null && authToken.isNotEmpty) 'authToken': authToken,
        },
      );
      return cached ?? '';
    } on MissingPluginException {
      return '';
    } on PlatformException {
      return '';
    }
  }

  static Future<void> _reloadKinds(List<String> kinds) async {
    for (final kind in kinds) {
      try {
        await HomeWidget.updateWidget(iOSName: kind);
      } catch (error) {
        debugPrint('IOSWidgetService reload $kind failed: $error');
      }
    }
  }

  static Future<void> updateNowPlaying({
    required String title,
    required String author,
    String? subtitle,
    String? narrator,
    String? coverPath,
    String? authToken,
    required bool isPlaying,
    required int positionMs,
    required int durationMs,
    required String audiobookId,
    String? route,
    double? speed,
    String? chapterTitle,
    int? chapterNumber,
    int? chapterCount,
    bool buffering = false,
    String? errorMessage,
    int skipBackwardMs = 15000,
    int skipForwardMs = 30000,
    String? accountId,
    bool darkTheme = false,
  }) async {
    if (!supported) return;
    try {
      await initialize();
      final cachedCover = await _cacheCover(coverPath, authToken: authToken);
      final speedLabel = speed != null ? '$speed×' : '';
      final remaining = durationMs > positionMs ? durationMs - positionMs : 0;
      await HomeWidget.saveWidgetData<bool>('signed_in', true);
      await HomeWidget.saveWidgetData<String>('now_playing_title', title);
      await HomeWidget.saveWidgetData<String>('now_playing_author', author);
      await HomeWidget.saveWidgetData<String>(
        'now_playing_subtitle',
        (subtitle != null && subtitle.isNotEmpty) ? subtitle : author,
      );
      await HomeWidget.saveWidgetData<String>(
        'now_playing_narrator',
        narrator ?? '',
      );
      if (coverPath == null || coverPath.isEmpty || cachedCover.isNotEmpty) {
        await HomeWidget.saveWidgetData<String>(
          'now_playing_cover',
          cachedCover,
        );
      }
      await HomeWidget.saveWidgetData<bool>('is_playing', isPlaying);
      await HomeWidget.saveWidgetData<int>('position_ms', positionMs);
      await HomeWidget.saveWidgetData<int>('duration_ms', durationMs);
      await HomeWidget.saveWidgetData<String>('audiobook_id', audiobookId);
      if (route != null && route.isNotEmpty) {
        await HomeWidget.saveWidgetData<String>('now_playing_route', route);
      }
      if (speed != null) {
        await HomeWidget.saveWidgetData<String>(
          'now_playing_speed',
          speedLabel,
        );
      }
      await HomeWidget.saveWidgetData<String>(
        'now_playing_chapter_title',
        chapterTitle ?? '',
      );
      await HomeWidget.saveWidgetData<int>(
        'now_playing_chapter_number',
        chapterNumber ?? 0,
      );
      await HomeWidget.saveWidgetData<int>(
        'now_playing_chapter_count',
        chapterCount ?? 0,
      );
      await HomeWidget.saveWidgetData<bool>('now_playing_buffering', buffering);
      await HomeWidget.saveWidgetData<String>(
        'now_playing_error',
        errorMessage ?? '',
      );
      await HomeWidget.saveWidgetData<int>('skip_backward_ms', skipBackwardMs);
      await HomeWidget.saveWidgetData<int>('skip_forward_ms', skipForwardMs);
      final envelope = jsonEncode(buildWidgetEnvelope(
        kind: WidgetKinds.nowPlaying,
        accountId: accountId,
        dataVersion: DateTime.now().millisecondsSinceEpoch,
        updatedAt: DateTime.now(),
        darkTheme: darkTheme,
        data: {
          'title': title,
          'author': author,
          'narrator': narrator ?? '',
          'subtitle': (subtitle != null && subtitle.isNotEmpty)
              ? subtitle
              : author,
          'cover': cachedCover,
          'route': route ?? '',
          'audiobookId': audiobookId,
          'isPlaying': isPlaying,
          'buffering': buffering,
          'error': errorMessage ?? '',
          'positionMs': positionMs,
          'durationMs': durationMs,
          'remainingMs': remaining,
          'speed': speedLabel,
          'speedValue': speed ?? 1.0,
          'chapterTitle': chapterTitle ?? '',
          'chapterNumber': chapterNumber ?? 0,
          'chapterCount': chapterCount ?? 0,
          'skipBackwardMs': skipBackwardMs,
          'skipForwardMs': skipForwardMs,
          'availability': 'ok',
        },
      ));
      await HomeWidget.saveWidgetData<String>(
        'widget_snapshot_now_playing',
        envelope,
      );
      await _reloadKinds([
        'AudiobookNowPlayingWidget',
        'AudiobookShelfWidget',
      ]);
    } catch (e) {
      debugPrint('IOSWidgetService nowPlaying error: $e');
    }
  }

  static Future<void> updateShelf({
    required List<Map<String, String>> recentBooks,
    String? authToken,
  }) async {
    if (!supported) return;
    try {
      await initialize();
      await HomeWidget.saveWidgetData<bool>('signed_in', true);

      final catalog = <Map<String, String>>[];
      for (var i = 0; i < recentBooks.length && i < 8; i++) {
        final book = recentBooks[i];
        final cachedCover = await _cacheCover(
          book['cover'],
          authToken: authToken,
        );
        final id = book['id'] ?? 'shelf_$i';
        final title = book['title'] ?? 'Audiobook';
        final author = book['author'] ?? '';
        final route =
            book['route'] ?? '/audiobooks/${Uri.encodeComponent(id)}/player';
        catalog.add({
          'id': id,
          'title': title,
          'author': author,
          'cover': cachedCover,
          'route': route,
        });
      }

      await HomeWidget.saveWidgetData<String>(
        'listening_catalog',
        jsonEncode(catalog),
      );

      for (var i = 0; i < 3; i++) {
        final book = i < catalog.length ? catalog[i] : const <String, String>{};
        await HomeWidget.saveWidgetData<String>(
          'shelf_${i}_id',
          book['id'] ?? '',
        );
        await HomeWidget.saveWidgetData<String>(
          'shelf_${i}_title',
          book['title'] ?? '',
        );
        await HomeWidget.saveWidgetData<String>(
          'shelf_${i}_cover',
          book['cover'] ?? '',
        );
        await HomeWidget.saveWidgetData<String>(
          'shelf_${i}_route',
          book['route'] ?? '',
        );
      }

      // The native view prefers the versioned snapshot over the legacy catalog.
      // Invalidate the previous snapshot only after all legacy entries are saved.
      await HomeWidget.saveWidgetData<String>('widget_snapshot_shelf', null);
      await _reloadKinds([
        'AudiobookShelfWidget',
      ]);
    } catch (e) {
      debugPrint('IOSWidgetService shelf error: $e');
    }
  }

  static final Map<String, EpubWidgetPageBundle> _epubBundleCache = {};

  // EPUB extraction is CPU/IO heavy. Keep it off the UI path and process at
  // most one book at a time so a large shelf cannot saturate the device.
  static final List<_EpubCacheJob> _epubCacheQueue = [];
  static bool _isCachingEpub = false;

  static Future<EpubWidgetPageBundle?> _getOrExtractEpubBundle(
    String localFilePath,
  ) async {
    final cached = _epubBundleCache[localFilePath];
    if (cached != null) return cached;
    final extracted = await compute(extractEpubWidgetPages, localFilePath);
    if (extracted != null && extracted.pages.isNotEmpty) {
      if (_epubBundleCache.length >= 16) {
        _epubBundleCache.remove(_epubBundleCache.keys.first);
      }
      _epubBundleCache[localFilePath] = extracted;
    }
    return extracted;
  }

  /// Queues full EPUB extraction without blocking catalog publishing.
  static void ensureEpubWidgetPagesCached({
    required String fileId,
    required String localFilePath,
    int currentPage = 1,
  }) {
    if (!supported || fileId.isEmpty || localFilePath.isEmpty) return;
    final job = _EpubCacheJob(
      fileId: fileId,
      localFilePath: localFilePath,
      currentPage: currentPage,
    );
    final existing =
        _epubCacheQueue.indexWhere((item) => item.fileId == fileId);
    if (existing >= 0) {
      _epubCacheQueue[existing] = job;
    } else {
      _epubCacheQueue.add(job);
    }
    _drainEpubCacheQueue();
  }

  static void _drainEpubCacheQueue() {
    if (_isCachingEpub || _epubCacheQueue.isEmpty) return;
    _isCachingEpub = true;
    final job = _epubCacheQueue.removeAt(0);
    unawaited(() async {
      try {
        await initialize();
        final epub = await _getOrExtractEpubBundle(job.localFilePath);
        if (epub == null || epub.pages.isEmpty) return;
        final clampedPage = job.currentPage.clamp(1, epub.totalPages);
        await _bridgeChannel.invokeMethod<void>('cacheReaderPages', {
          'fileId': job.fileId,
          'currentPage': clampedPage,
          'totalPages': epub.totalPages,
          'pages': epub.pages,
          'spineIndices': epub.spineIndices,
          'format': 'EPUB',
        });
      } on MissingPluginException {
        // Ignore when running without native plugin.
      } on PlatformException {
        // Ignore EPUB pre-caching failures.
      } catch (e) {
        debugPrint('IOSWidgetService EPUB cache notice: $e');
      } finally {
        _isCachingEpub = false;
        if (_epubCacheQueue.isNotEmpty) _drainEpubCacheQueue();
      }
    }());
  }

  static Future<void> updateReader({
    required String title,
    required String text,
    required int page,
    String? bookId,
    String? fileId,
    String? format,
    int? totalPages,
    double? progressPercentage,
    String? coverPath,
    String? localFilePath,
    String? authToken,
    bool cachePages = true,
  }) async {
    if (!supported) return;
    try {
      await initialize();
      final resolvedFormat = (format ?? 'PDF').toUpperCase();
      var resolvedPage = page < 1 ? 1 : page;
      var resolvedTotalPages = totalPages;
      var resolvedText = text;
      var resolvedProgress = progressPercentage;
      EpubWidgetPageBundle? epubBundle;

      if (resolvedFormat == 'EPUB' &&
          localFilePath != null &&
          localFilePath.isNotEmpty) {
        try {
          epubBundle = await _getOrExtractEpubBundle(localFilePath);
          if (epubBundle != null && epubBundle.pages.isNotEmpty) {
            var matchedPage = 1;
            final normalizedAnchor =
                text.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();
            if (normalizedAnchor.length >= 16) {
              final prefix = normalizedAnchor.substring(
                0,
                normalizedAnchor.length.clamp(0, 32),
              );
              for (final entry in epubBundle.pages.entries) {
                final candidate =
                    entry.value.toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
                if (candidate.contains(prefix)) {
                  matchedPage = int.tryParse(entry.key) ?? 1;
                  break;
                }
              }
            }
            if (matchedPage == 1 &&
                progressPercentage != null &&
                progressPercentage > 0) {
              matchedPage =
                  ((progressPercentage / 100.0) * (epubBundle.totalPages - 1))
                          .round() +
                      1;
            } else if (matchedPage == 1 && resolvedPage > 1) {
              matchedPage = resolvedPage;
            }
            resolvedPage = matchedPage.clamp(1, epubBundle.totalPages);
            resolvedTotalPages = epubBundle.totalPages;
            resolvedProgress ??= epubBundle.totalPages > 0
                ? (resolvedPage * 100.0 / epubBundle.totalPages)
                    .clamp(0.0, 100.0)
                : 0.0;
            final pageText = epubBundle.pages['$resolvedPage'];
            if (pageText != null && pageText.isNotEmpty) {
              resolvedText = pageText;
            }
          }
        } catch (_) {}
      }

      String? route;
      if (bookId != null && fileId != null) {
        route = Uri(
          pathSegments: ['', 'reader', bookId, fileId],
          queryParameters: {
            'title': title,
            'format': resolvedFormat,
          },
        ).toString();
      }
      String cachedCover = '';
      if (coverPath != null && coverPath.isNotEmpty) {
        cachedCover = await _cacheCover(coverPath, authToken: authToken);
      }

      await HomeWidget.saveWidgetData<bool>('signed_in', true);
      await HomeWidget.saveWidgetData<bool>('reader_browsing', false);
      await HomeWidget.saveWidgetData<String>('reader_title', title);
      await HomeWidget.saveWidgetData<String>('reader_text', resolvedText);
      await HomeWidget.saveWidgetData<int>('reader_page', resolvedPage);
      await HomeWidget.saveWidgetData<String>('reader_book_id', bookId);
      await HomeWidget.saveWidgetData<String>('reader_file_id', fileId);
      await HomeWidget.saveWidgetData<String>('reader_format', resolvedFormat);
      await HomeWidget.saveWidgetData<int>('reader_total_pages', resolvedTotalPages);
      await HomeWidget.saveWidgetData<double>('reader_progress', resolvedProgress);
      await HomeWidget.saveWidgetData<String>('reader_route', route);
      await HomeWidget.saveWidgetData<String>('reader_cover', cachedCover);
      await HomeWidget.saveWidgetData<int>('reader_updated_at_ms', DateTime.now().millisecondsSinceEpoch);
      await _reloadKinds(['ReaderWidget']);

      if (fileId != null && fileId.isNotEmpty) {
        try {
          await _bridgeChannel.invokeMethod<void>('syncReaderPosition', {
            if (bookId != null) 'bookId': bookId,
            'fileId': fileId,
            'title': title,
            'format': resolvedFormat,
            'page': resolvedPage,
            if (resolvedTotalPages != null) 'totalPages': resolvedTotalPages,
            if (resolvedProgress != null) 'progress': resolvedProgress,
            'text': resolvedText,
            if (route != null) 'route': route,
            'updatedAtMs': DateTime.now().millisecondsSinceEpoch,
          });
        } on MissingPluginException {
          // Ignore when running without native bridge.
        } on PlatformException {
          // Ignore native position sync failures.
        }
      }

      if (cachePages &&
          localFilePath != null &&
          localFilePath.isNotEmpty &&
          fileId != null &&
          fileId.isNotEmpty) {
        if (resolvedFormat == 'PDF') {
          try {
            await _bridgeChannel.invokeMethod<void>('cacheReaderPages', {
              'fileId': fileId,
              'localFilePath': localFilePath,
              'currentPage': resolvedPage,
              'format': 'PDF',
              'syncPosition': true,
            });
          } on MissingPluginException {
            // Ignore when running without native plugin.
          } on PlatformException {
            // Ignore page caching failures.
          }
        } else if (resolvedFormat == 'EPUB' &&
            epubBundle != null &&
            epubBundle.pages.isNotEmpty) {
          try {
            await _bridgeChannel.invokeMethod<void>('cacheReaderPages', {
              'fileId': fileId,
              'currentPage': resolvedPage,
              'totalPages': epubBundle.totalPages,
              'pages': epubBundle.pages,
              'spineIndices': epubBundle.spineIndices,
              'format': 'EPUB',
              'syncPosition': true,
            });
          } on MissingPluginException {
            // Ignore when running without native plugin.
          } on PlatformException {
            // Ignore EPUB page caching failures.
          }
        }
      }

      await _reloadKinds(['ReaderWidget']);
    } catch (e) {
      debugPrint('IOSWidgetService reader error: $e');
    }
  }

  static Future<Map<String, dynamic>?> getWidgetReaderPosition(
    String fileId,
  ) async {
    if (!supported || fileId.isEmpty) return null;
    try {
      return await _bridgeChannel.invokeMapMethod<String, dynamic>(
        'getWidgetReaderPosition',
        {'fileId': fileId},
      );
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  static Future<Map<String, Map<String, dynamic>>>
      getAllWidgetReaderPositions() async {
    if (!supported) return const {};
    try {
      final raw = await _bridgeChannel.invokeMapMethod<String, dynamic>(
        'getWidgetReaderPositions',
      );
      if (raw == null || raw.isEmpty) return const {};
      final result = <String, Map<String, dynamic>>{};
      for (final entry in raw.entries) {
        if (entry.value is Map) {
          result[entry.key] = Map<String, dynamic>.from(entry.value as Map);
        }
      }
      return result;
    } on MissingPluginException {
      return const {};
    } on PlatformException {
      return const {};
    }
  }

  static Future<void> updateStreak({
    required int streak,
    bool checkedInToday = false,
    List<String>? activeDates,
    List<String>? frozenDates,
    String? accountId,
    int? longestStreak,
    String? lastActiveDate,
    int? totalActiveDays,
  }) async {
    if (!supported) return;
    try {
      await initialize();
      final now = DateTime.now();
      final syncedDate = widgetDateKey(now);
      try {
        await _bridgeChannel.invokeMethod<void>('syncStreak', {
          'streak': streak,
          'checkedInToday': checkedInToday,
          'syncedDate': syncedDate,
          if (activeDates != null) 'dates': activeDates,
          if (frozenDates != null) 'frozenDates': frozenDates,
          if (accountId != null && accountId.isNotEmpty) 'accountId': accountId,
          if (longestStreak != null) 'longestStreak': longestStreak,
          if (lastActiveDate != null) 'lastActiveDate': lastActiveDate,
          if (totalActiveDays != null) 'totalActiveDays': totalActiveDays,
        });
        return;
      } on MissingPluginException {
        // Fallback below if native bridge is absent in test environments.
      }
      await HomeWidget.saveWidgetData<bool>('signed_in', true);
      await HomeWidget.saveWidgetData<int>(
        'reading_streak',
        streak < 0 ? 0 : streak,
      );
      await HomeWidget.saveWidgetData<bool>(
        'streak_checked_in_today',
        checkedInToday,
      );
      await HomeWidget.saveWidgetData<String>('streak_synced_date', syncedDate);
      if (activeDates != null && activeDates.isNotEmpty) {
        await HomeWidget.saveWidgetData<List<String>>(
          'reading_check_in_dates',
          activeDates,
        );
      }
      if (frozenDates != null) {
        await HomeWidget.saveWidgetData<List<String>>(
          'reading_frozen_dates',
          frozenDates,
        );
      }
      if (longestStreak != null) {
        await HomeWidget.saveWidgetData<int>(
          'reading_longest_streak',
          longestStreak < 0 ? 0 : longestStreak,
        );
      }
      if (lastActiveDate != null) {
        await HomeWidget.saveWidgetData<String>(
          'streak_last_active_date',
          lastActiveDate,
        );
      }
      if (totalActiveDays != null) {
        await HomeWidget.saveWidgetData<int>(
          'streak_total_active_days',
          totalActiveDays < 0 ? 0 : totalActiveDays,
        );
      }
      await _reloadKinds(['ReadingStreakWidget', 'ReadingCalendarWidget']);
    } catch (e) {
      debugPrint('IOSWidgetService streak error: $e');
    }
  }

  static Future<void> updateTodayActivity({
    required int pagesRead,
    required int chaptersListened,
    required int readingMinutes,
    required int listeningMinutes,
  }) async {
    if (kIsWeb) return;
    if (defaultTargetPlatform == TargetPlatform.android) {
      try {
        await _bridgeChannel.invokeMethod<void>('syncTodayActivity', {
          'pagesRead': pagesRead,
          'chaptersListened': chaptersListened,
          'readingMinutes': readingMinutes,
          'listeningMinutes': listeningMinutes,
        });
      } on MissingPluginException {
        // Ignore in headless tests.
      } on PlatformException {
        // Ignore bridge errors.
      }
      return;
    }
    if (!supported) return;
    try {
      await initialize();
      await HomeWidget.saveWidgetData<bool>('signed_in', true);
      await HomeWidget.saveWidgetData<int>('today_pages_read', pagesRead);
      await HomeWidget.saveWidgetData<int>(
        'today_chapters_listened',
        chaptersListened,
      );
      await HomeWidget.saveWidgetData<int>(
        'today_reading_minutes',
        readingMinutes,
      );
      await HomeWidget.saveWidgetData<int>(
        'today_listening_minutes',
        listeningMinutes,
      );
      await _reloadKinds(['TodayActivityWidget']);
    } catch (e) {
      debugPrint('IOSWidgetService todayActivity error: $e');
    }
  }

  static Future<void> updateGoals({
    required int annualCurrent,
    required int annualTarget,
    required int weeklyCurrent,
    required int weeklyTarget,
    String label = 'Reading Goals',
  }) async {
    if (kIsWeb) return;
    if (defaultTargetPlatform == TargetPlatform.android) {
      try {
        await _bridgeChannel.invokeMethod<void>('syncGoals', {
          'annualCurrent': annualCurrent,
          'annualTarget': annualTarget,
          'weeklyCurrent': weeklyCurrent,
          'weeklyTarget': weeklyTarget,
          'label': label,
        });
      } on MissingPluginException {
        // Ignore in headless tests.
      } on PlatformException {
        // Ignore bridge errors.
      }
      return;
    }
    if (!supported) return;
    try {
      await initialize();
      await HomeWidget.saveWidgetData<bool>('signed_in', true);
      await HomeWidget.saveWidgetData<int>(
        'goals_annual_current',
        annualCurrent,
      );
      await HomeWidget.saveWidgetData<int>(
        'goals_annual_target',
        annualTarget,
      );
      await HomeWidget.saveWidgetData<int>(
        'goals_weekly_current',
        weeklyCurrent,
      );
      await HomeWidget.saveWidgetData<int>(
        'goals_weekly_target',
        weeklyTarget,
      );
      await HomeWidget.saveWidgetData<String>('goals_label', label);
      await _reloadKinds(['ReadingGoalsWidget']);
    } catch (e) {
      debugPrint('IOSWidgetService goals error: $e');
    }
  }

  static Future<void> updateTranscript({
    required String transcript,
  }) async {
    if (!supported) return;
    try {
      await initialize();
      final trimmed = transcript.length > 1200
          ? transcript.substring(transcript.length - 1200)
          : transcript;
      await HomeWidget.saveWidgetData<bool>('signed_in', true);
      await HomeWidget.saveWidgetData<String>('latest_transcript', trimmed);
      await _reloadKinds(['TranscriptWidget']);
    } catch (e) {
      debugPrint('IOSWidgetService transcript error: $e');
    }
  }

  static Future<void> clearAll() async {
    if (!supported) return;
    try {
      await initialize();
      _initialized = false;
      for (final key in [
        for (final kind in WidgetKinds.all) 'widget_snapshot_$kind',
        'now_playing_narrator',
        'now_playing_chapter_title',
        'now_playing_chapter_number',
        'now_playing_chapter_count',
        'now_playing_buffering',
        'now_playing_error',
        'skip_backward_ms',
        'skip_forward_ms',
        'reading_longest_streak',
        'streak_last_active_date',
        'streak_total_active_days',
        'widget_bookshelf_catalog',
        'now_playing_title',
        'now_playing_author',
        'now_playing_subtitle',
        'now_playing_cover',
        'now_playing_route',
        'now_playing_speed',
        'audiobook_id',
        'is_playing',
        'position_ms',
        'duration_ms',
        'listening_catalog',
        'reader_browsing',
        'reader_book_id',
        'reader_file_id',
        'reader_title',
        'reader_format',
        'reader_text',
        'reader_page_image',
        'reader_page',
        'reader_total_pages',
        'reader_progress',
        'reader_updated_at_ms',
        'reader_downloaded',
        'reader_shelf_page',
        'reader_font_size',
        'reader_cover',
        'reader_route',
        'reader_catalog',
        'widget_reader_positions',
        'widget_reader_cache_ids',
        'reading_streak',
        'streak_checked_in_today',
        'streak_synced_date',
        'reading_check_in_dates',
        'reading_frozen_dates',
        'latest_transcript',
        'widget_playback_commands',
        'today_pages_read',
        'today_chapters_listened',
        'today_reading_minutes',
        'today_listening_minutes',
        'goals_annual_current',
        'goals_annual_target',
        'goals_weekly_current',
        'goals_weekly_target',
        'goals_label',
        for (var i = 0; i < 3; i++) ...[
          'shelf_${i}_id',
          'shelf_${i}_title',
          'shelf_${i}_cover',
          'shelf_${i}_route',
        ],
      ]) {
        await HomeWidget.saveWidgetData<dynamic>(key, null);
      }
      await HomeWidget.saveWidgetData<bool>('signed_in', false);
      try {
        await _bridgeChannel.invokeMethod<void>('refreshAfterSignOut');
      } on MissingPluginException {
        // Ignore in widget tests without native bridge.
      } on PlatformException {
        // Ignore bridge cleanup error.
      }
      await _reloadKinds(widgetKinds);
    } catch (e) {
      debugPrint('IOSWidgetService cleanup error: $e');
    }
  }
}

class _EpubCacheJob {
  const _EpubCacheJob({
    required this.fileId,
    required this.localFilePath,
    required this.currentPage,
  });

  final String fileId;
  final String localFilePath;
  final int currentPage;
}

class EpubWidgetPageBundle {
  const EpubWidgetPageBundle({
    required this.totalPages,
    required this.pages,
    this.spineIndices = const {},
  });

  final int totalPages;
  final Map<String, String> pages;
  final Map<String, int> spineIndices;
}

EpubWidgetPageBundle? extractEpubWidgetPages(String filePath) {
  final file = File(filePath);
  if (!file.existsSync()) return null;
  final input = InputFileStream(filePath);
  try {
    final archive = ZipDecoder().decodeStream(input);
    String readEntry(String path) {
      final entry = archive.findFile(path);
      if (entry == null || entry.size <= 0 || entry.size > 2 * 1024 * 1024) {
        return '';
      }
      return utf8.decode(entry.content, allowMalformed: true);
    }

    final containerXml = readEntry('META-INF/container.xml');
    if (containerXml.isEmpty) return null;
    final container = XmlDocument.parse(containerXml);
    final opfPath = container.descendants
        .whereType<XmlElement>()
        .where((e) => e.name.local == 'rootfile')
        .firstOrNull
        ?.getAttribute('full-path');
    if (opfPath == null || opfPath.isEmpty) return null;

    final opfXml = readEntry(opfPath);
    if (opfXml.isEmpty) return null;
    final opf = XmlDocument.parse(opfXml);

    final manifest = <String, String>{};
    for (final item in opf.descendants
        .whereType<XmlElement>()
        .where((e) => e.name.local == 'item')) {
      final id = item.getAttribute('id');
      final href = item.getAttribute('href');
      if (id != null && href != null) manifest[id] = href;
    }

    final safeOpf = opfPath.replaceAll(' ', '%20');
    final baseUri = Uri.parse(safeOpf.startsWith('/') ? safeOpf : '/$safeOpf');
    final allPages = <String>[];
    final allSpines = <int>[];
    // No artificial truncation: process every readable spine entry in order.
    // Chunks are storage units (~1500 chars), not visual widget pages.
    var spineIndex = -1;

    for (final itemref in opf.descendants
        .whereType<XmlElement>()
        .where((e) => e.name.local == 'itemref')) {
      if (itemref.getAttribute('linear') == 'no') continue;
      spineIndex++;
      final idref = itemref.getAttribute('idref');
      final href = idref == null ? null : manifest[idref];
      if (href == null || href.isEmpty) continue;

      final resolved = Uri.decodeComponent(
        baseUri.resolve(href.replaceAll(' ', '%20')).path,
      ).replaceFirst(RegExp(r'^/+'), '');
      final rawHtml = readEntry(resolved);
      if (rawHtml.isEmpty) continue;

      final doc = html_parser.parse(rawHtml);
      final text = (doc.body?.text ?? doc.documentElement?.text ?? '')
          .replaceAll(RegExp(r'[ \t\r\n]+'), ' ')
          .trim();
      if (text.isEmpty) continue;

      var start = 0;
      while (start < text.length) {
        var end = (start + 1500).clamp(0, text.length);
        if (end < text.length) {
          final boundary = text.lastIndexOf(' ', end);
          if (boundary > start + 900) end = boundary;
        }
        final chunk = text.substring(start, end).trim();
        if (chunk.isNotEmpty) {
          allPages.add(chunk);
          allSpines.add(spineIndex);
        }
        start = end;
      }
    }

    if (allPages.isEmpty) return null;
    return EpubWidgetPageBundle(
      totalPages: allPages.length,
      pages: {
        for (var i = 0; i < allPages.length; i++) '${i + 1}': allPages[i],
      },
      spineIndices: {
        for (var i = 0; i < allSpines.length; i++) '${i + 1}': allSpines[i],
      },
    );
  } catch (_) {
    return null;
  } finally {
    input.closeSync();
  }
}
