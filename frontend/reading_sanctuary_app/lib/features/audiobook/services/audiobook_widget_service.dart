import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';

import '../../../core/services/ios_widget_service.dart';

class AudiobookWidgetService {
  static const String appGroupId = 'group.com.readingsanctuary.audiobooks';
  static const String androidWidgetProvider =
      'AudiobookNowPlayingWidgetProvider';

  static bool get supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  static Future<void> initialize() async {
    if (!supported) return;
    try {
      await HomeWidget.setAppGroupId(appGroupId);
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        await IOSWidgetService.initialize();
      }
    } catch (e) {
      debugPrint('HomeWidget init notice: $e');
    }
  }

  static Future<void> updateNowPlaying({
    required String title,
    required String author,
    String? coverPath,
    required bool isPlaying,
    required int positionMs,
    required int durationMs,
    required String audiobookId,
  }) async {
    if (!supported) return;

    if (defaultTargetPlatform == TargetPlatform.iOS) {
      await IOSWidgetService.updateNowPlaying(
        title: title,
        author: author,
        coverPath: coverPath,
        isPlaying: isPlaying,
        positionMs: positionMs,
        durationMs: durationMs,
        audiobookId: audiobookId,
      );
      return;
    }

    try {
      await initialize();
      await HomeWidget.saveWidgetData<String>('now_playing_title', title);
      await HomeWidget.saveWidgetData<String>('now_playing_author', author);
      await HomeWidget.saveWidgetData<String>(
        'now_playing_cover',
        coverPath ?? '',
      );
      await HomeWidget.saveWidgetData<bool>('is_playing', isPlaying);
      await HomeWidget.saveWidgetData<int>('position_ms', positionMs);
      await HomeWidget.saveWidgetData<int>('duration_ms', durationMs);
      await HomeWidget.saveWidgetData<String>('audiobook_id', audiobookId);

      await HomeWidget.updateWidget(
        androidName: androidWidgetProvider,
      );
    } catch (e) {
      debugPrint('Error updating home widget: $e');
    }
  }

  static Future<void> updateShelfWidget({
    required List<Map<String, String>> recentBooks,
  }) async {
    if (!supported) return;

    if (defaultTargetPlatform == TargetPlatform.iOS) {
      await IOSWidgetService.updateShelf(recentBooks: recentBooks);
      return;
    }

    try {
      await initialize();
      for (var i = 0; i < 3; i++) {
        final b =
            i < recentBooks.length ? recentBooks[i] : const <String, String>{};
        await HomeWidget.saveWidgetData<String>('shelf_${i}_id', b['id'] ?? '');
        await HomeWidget.saveWidgetData<String>(
          'shelf_${i}_title',
          b['title'] ?? '',
        );
        await HomeWidget.saveWidgetData<String>(
          'shelf_${i}_cover',
          b['cover'] ?? '',
        );
      }

      await HomeWidget.updateWidget(
        androidName: 'AudiobookShelfWidgetProvider',
      );
    } catch (e) {
      debugPrint('Error updating shelf widget: $e');
    }
  }
}
