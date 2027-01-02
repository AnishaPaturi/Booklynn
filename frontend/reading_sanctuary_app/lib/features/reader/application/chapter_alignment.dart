import '../../../core/account_preferences.dart';
import '../data/models/reader_chapter.dart';
import '../data/models/reader_position.dart';

/// Only align explicit, unique chapter labels. Track numbers and spine
/// indexes may include introductions or differ between editions.
class ChapterAlignment {
  static int? number(String? title) =>
      int.tryParse(RegExp(r'^\s*(?:chapter|ch\.?)\s+(\d+)(?:\s|$|[:—–-])',
                  caseSensitive: false)
              .firstMatch(title ?? '')
              ?.group(1) ??
          '');

  static int? match(List<String?> titles, int chapter) {
    final matches = titles.indexed.where((e) => number(e.$2) == chapter);
    return matches.length == 1 ? matches.single.$1 : null;
  }

  static Iterable<ReaderChapter> flatten(List<ReaderChapter> chapters) sync* {
    for (final c in chapters) {
      yield c;
      yield* flatten(c.subchapters);
    }
  }

  static int? current(List<ReaderChapter> toc, ReaderPosition pos) {
    final href = pos.sectionHref;
    final page = pos.pageNumber;
    Iterable<ReaderChapter> candidates;
    if (href != null && href.isNotEmpty) {
      candidates = toc.where((c) => c.href?.split('#').first == href);
    } else if (pos.locationType != 'EPUB_CFI' && page != null) {
      final pages = toc
          .map((c) => c.pageNumber)
          .whereType<int>()
          .where((p) => p > 0 && p <= page)
          .toList()
        ..sort();
      if (pages.isEmpty) return null;
      candidates = toc.where((c) => c.pageNumber == pages.last);
    } else {
      return null;
    }
    if (candidates.length != 1) return null;
    final n = number(candidates.single.title);
    return n != null && match(toc.map((c) => c.title).toList(), n) != null
        ? n
        : null;
  }

  static Future<int?> target(String book, String format) async {
    final prefs = await AccountPreferences.getInstance();
    final parts = prefs.getString('chapter_alignment:$book')?.split('/');
    if (parts == null || parts.length != 2 || parts.first == format) {
      return null;
    }
    return int.tryParse(parts.last);
  }

  static Future<void> record(String book, String format, int chapter) async {
    final prefs = await AccountPreferences.getInstance();
    await prefs.setString('chapter_alignment:$book', '$format/$chapter');
  }
}
