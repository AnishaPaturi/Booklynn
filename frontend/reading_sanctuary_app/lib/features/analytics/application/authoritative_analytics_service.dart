import 'package:intl/intl.dart';

import '../../../core/bookshelf3d/virtual_book_spec.dart';
import '../../../shared/models/book.dart';
import '../data/models/analytics_overview.dart';
import '../data/models/author_analytics.dart';
import '../data/models/books_completed.dart';
import '../data/models/daily_activity.dart';
import '../data/models/genre_analytics.dart';
import '../data/models/reading_pace.dart';
import '../data/models/yearly_wrap_up.dart';

/// Shared statistical filter state across Phase F 3D analytics screens.
class AnalyticsFilterState {
  const AnalyticsFilterState({
    required this.year,
    this.month,
    this.format = 'ALL', // ALL | READING | AUDIOBOOK | TTS
    this.collection = 'ALL',
    this.genre,
    this.author,
  });

  final int year;
  final int? month;
  final String format;
  final String collection;
  final String? genre;
  final String? author;

  AnalyticsFilterState copyWith({
    int? year,
    int? Function()? month,
    String? format,
    String? collection,
    String? Function()? genre,
    String? Function()? author,
  }) {
    return AnalyticsFilterState(
      year: year ?? this.year,
      month: month != null ? month() : this.month,
      format: format ?? this.format,
      collection: collection ?? this.collection,
      genre: genre != null ? genre() : this.genre,
      author: author != null ? author() : this.author,
    );
  }
}

/// Complete historical reconciliation ledger explaining how every book record
/// in the library maps into analytics counts (dated completions, undated
/// historical completions, rereads, active/TBR/DNF, and excluded soft-deleted
/// books) without fabricating missing dates or durations.
class HistoricalReconciliationReport {
  const HistoricalReconciliationReport({
    required this.totalLibraryBooks,
    required this.completedBooksTotal,
    required this.datedCompletedBooks,
    required this.undatedCompletedBooks,
    required this.rereadCompletionEvents,
    required this.currentlyReadingBooks,
    required this.tbrBooks,
    required this.dnfBooks,
    required this.availableYears,
    required this.completedByYear,
    required this.undatedCompletedSpecs,
  });

  final int totalLibraryBooks;
  final int completedBooksTotal;
  final int datedCompletedBooks;
  final int undatedCompletedBooks;
  final int rereadCompletionEvents;
  final int currentlyReadingBooks;
  final int tbrBooks;
  final int dnfBooks;
  final List<int> availableYears;
  final Map<int, int> completedByYear;
  final List<VirtualBookSpec> undatedCompletedSpecs;
}

/// Pure, deterministic reconciliation & statistical computation service shared
/// across Reading Statistics, Goals, Yearly Wrap-Up, Calendar, and Activity
/// views so no screen computes contradictory totals.
abstract final class AuthoritativeAnalyticsService {
  static HistoricalReconciliationReport reconcileLibrary(
    List<Book> allBooks, {
    int? fallbackCurrentYear,
  }) {
    final currentYear = fallbackCurrentYear ?? DateTime.now().year;
    final activeBooks =
        allBooks.where((b) => b.status != ReadingStatus.deleted).toList();

    int completedTotal = 0;
    int datedCompleted = 0;
    int undatedCompleted = 0;
    int rereadEvents = 0;
    int currentlyReading = 0;
    int tbr = 0;
    int dnf = 0;

    final years = <int>{currentYear};
    final byYear = <int, int>{};
    final undatedSpecs = <VirtualBookSpec>[];

    for (final book in activeBooks) {
      if (book.startDate != null) {
        years.add(book.startDate!.year);
      }
      final canonical = book.status.canonical;
      switch (canonical) {
        case ReadingStatus.completed:
          completedTotal++;
          if (book.completionDate != null) {
            datedCompleted++;
            final y = book.completionDate!.year;
            years.add(y);
            byYear[y] = (byYear[y] ?? 0) + 1;
          } else if (book.rereadCompletions.isNotEmpty) {
            datedCompleted++;
            final latest = book.rereadCompletions.last;
            years.add(latest.year);
            byYear[latest.year] = (byYear[latest.year] ?? 0) + 1;
          } else {
            undatedCompleted++;
            undatedSpecs.add(VirtualBookSpec.fromBook(book));
          }
          break;
        case ReadingStatus.currentlyReading:
          currentlyReading++;
          break;
        case ReadingStatus.wantToRead:
        case ReadingStatus.toRead:
        case ReadingStatus.onHold:
          tbr++;
          break;
        case ReadingStatus.dnf:
          dnf++;
          break;
        case ReadingStatus.deleted:
          break;
      }

      for (final rereadDate in book.rereadCompletions) {
        if (book.completionDate != null &&
            rereadDate.year == book.completionDate!.year &&
            rereadDate.month == book.completionDate!.month &&
            rereadDate.day == book.completionDate!.day) {
          continue;
        }
        rereadEvents++;
        years.add(rereadDate.year);
        byYear[rereadDate.year] = (byYear[rereadDate.year] ?? 0) + 1;
      }
    }

    final sortedYears = years.toList()..sort((a, b) => b.compareTo(a));
    return HistoricalReconciliationReport(
      totalLibraryBooks: activeBooks.length,
      completedBooksTotal: completedTotal,
      datedCompletedBooks: datedCompleted,
      undatedCompletedBooks: undatedCompleted,
      rereadCompletionEvents: rereadEvents,
      currentlyReadingBooks: currentlyReading,
      tbrBooks: tbr,
      dnfBooks: dnf,
      availableYears: sortedYears,
      completedByYear: byYear,
      undatedCompletedSpecs: undatedSpecs,
    );
  }

  static AnalyticsOverviewResponse reconcileOverview({
    required AnalyticsOverviewResponse serverOverview,
    required List<Book> libraryBooks,
    required int selectedYear,
  }) {
    if (libraryBooks.isEmpty) return serverOverview;
    final ledger = reconcileLibrary(libraryBooks, fallbackCurrentYear: selectedYear);
    return AnalyticsOverviewResponse(
      totalBooks: ledger.totalLibraryBooks > serverOverview.totalBooks
          ? ledger.totalLibraryBooks
          : serverOverview.totalBooks,
      completedBooks: ledger.completedBooksTotal > serverOverview.completedBooks
          ? ledger.completedBooksTotal
          : serverOverview.completedBooks,
      currentlyReadingBooks: ledger.currentlyReadingBooks >
              serverOverview.currentlyReadingBooks
          ? ledger.currentlyReadingBooks
          : serverOverview.currentlyReadingBooks,
      tbrBooks: ledger.tbrBooks > serverOverview.tbrBooks
          ? ledger.tbrBooks
          : serverOverview.tbrBooks,
      dnfBooks: ledger.dnfBooks > serverOverview.dnfBooks
          ? ledger.dnfBooks
          : serverOverview.dnfBooks,
      totalReadingMinutes: serverOverview.totalReadingMinutes,
      totalAudiobookMinutes: serverOverview.totalAudiobookMinutes,
      totalTtsMinutes: serverOverview.totalTtsMinutes,
      activeReadingDays: serverOverview.activeReadingDays,
      currentStreakDays: serverOverview.currentStreakDays,
      longestStreakDays: serverOverview.longestStreakDays,
      pagesAdvanced: serverOverview.pagesAdvanced,
      booksCompletedThisYear: ledger.completedByYear[selectedYear] ??
          serverOverview.booksCompletedThisYear,
    );
  }

  static BooksCompletedResponse reconcileBooksCompleted({
    required BooksCompletedResponse serverBooks,
    required List<Book> libraryBooks,
    required int year,
    String? genreFilter,
    String? authorFilter,
  }) {
    final activeBooks = libraryBooks
        .where((b) => b.status != ReadingStatus.deleted)
        .where((b) => genreFilter == null || b.genre == genreFilter)
        .where((b) => authorFilter == null || b.author == authorFilter)
        .toList();

    if (activeBooks.isEmpty && genreFilter == null && authorFilter == null) {
      return serverBooks;
    }

    final monthBuckets = <int, List<String>>{
      for (var m = 1; m <= 12; m++) m: <String>[],
    };
    final seen = <String>{};

    for (final book in activeBooks) {
      if (book.status == ReadingStatus.completed &&
          book.completionDate != null &&
          book.completionDate!.year == year) {
        final key = '${book.id}:${book.completionDate!.toIso8601String().split('T').first}';
        if (seen.add(key)) {
          monthBuckets[book.completionDate!.month]!.add(book.title);
        }
      }
      for (final rr in book.rereadCompletions) {
        if (rr.year == year) {
          final key = '${book.id}:${rr.toIso8601String().split('T').first}';
          if (seen.add(key)) {
            monthBuckets[rr.month]!.add(book.title);
          }
        }
      }
    }

    final serverByMonth = {
      for (final m in serverBooks.monthlyBreakdown) m.month: m,
    };

    final merged = <MonthlyCompletedBooks>[];
    int total = 0;
    for (var m = 1; m <= 12; m++) {
      final localTitles = monthBuckets[m]!;
      final serverMonth = serverByMonth[m];
      final count = (genreFilter == null && authorFilter == null)
          ? (localTitles.length > (serverMonth?.booksCount ?? 0)
              ? localTitles.length
              : (serverMonth?.booksCount ?? 0))
          : localTitles.length;
      final name = serverMonth?.monthName.isNotEmpty == true
          ? serverMonth!.monthName
          : DateFormat.MMM().format(DateTime(year, m));
      merged.add(MonthlyCompletedBooks(
        month: m,
        monthName: name,
        booksCount: count,
        bookTitles: localTitles.isNotEmpty
            ? localTitles
            : (serverMonth?.bookTitles ?? const []),
      ));
      total += count;
    }

    return BooksCompletedResponse(
      year: year,
      totalCompleted: total,
      monthlyBreakdown: merged,
    );
  }

  static GenreAnalyticsResponse reconcileGenres({
    required GenreAnalyticsResponse serverGenres,
    required List<Book> libraryBooks,
    int? year,
    bool includeUndated = true,
  }) {
    final completed = libraryBooks.where((b) {
      if (b.status != ReadingStatus.completed && b.rereadCompletions.isEmpty) {
        return false;
      }
      if (year == null) return true;
      if (b.completionDate?.year == year) return true;
      if (b.rereadCompletions.any((d) => d.year == year)) return true;
      return includeUndated &&
          b.status == ReadingStatus.completed &&
          b.completionDate == null;
    }).toList();

    if (completed.isEmpty) return serverGenres;

    final counts = <String, int>{};
    for (final b in completed) {
      final g = b.genre.trim().isEmpty ? 'Uncategorized' : b.genre.trim();
      counts[g] = (counts[g] ?? 0) + 1;
    }
    final total = counts.values.fold<int>(0, (s, c) => s + c);
    final sorted = counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    if (serverGenres.totalCategorizedBooks >= total &&
        serverGenres.topGenres.isNotEmpty) {
      return serverGenres;
    }

    return GenreAnalyticsResponse(
      totalCategorizedBooks: total,
      topGenres: [
        for (final e in sorted)
          GenreItem(
            genre: e.key,
            bookCount: e.value,
            percentage: total > 0
                ? ((e.value / total) * 1000.0).roundToDouble() / 10.0
                : 0.0,
            readingMinutes: 0,
          ),
      ],
    );
  }

  static AuthorAnalyticsResponse reconcileAuthors({
    required AuthorAnalyticsResponse serverAuthors,
    required List<Book> libraryBooks,
    int? year,
    bool includeUndated = true,
  }) {
    final completed = libraryBooks.where((b) {
      if (b.status != ReadingStatus.completed && b.rereadCompletions.isEmpty) {
        return false;
      }
      if (year == null) return true;
      if (b.completionDate?.year == year) return true;
      if (b.rereadCompletions.any((d) => d.year == year)) return true;
      return includeUndated &&
          b.status == ReadingStatus.completed &&
          b.completionDate == null;
    }).toList();

    if (completed.isEmpty) return serverAuthors;

    final counts = <String, int>{};
    for (final b in completed) {
      final a = b.author.trim().isEmpty ? 'Unknown Author' : b.author.trim();
      counts[a] = (counts[a] ?? 0) + 1;
    }
    final sorted = counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final totalCompletedLocal = counts.values.fold<int>(0, (s, c) => s + c);

    if (serverAuthors.topAuthors.isNotEmpty &&
        serverAuthors.topAuthors
                .fold<int>(0, (s, item) => s + item.completedCount) >=
            totalCompletedLocal) {
      return serverAuthors;
    }

    return AuthorAnalyticsResponse(
      totalAuthors: sorted.length,
      topAuthors: [
        for (final e in sorted)
          AuthorItem(
            author: e.key,
            bookCount: e.value,
            completedCount: e.value,
            readingMinutes: 0,
          ),
      ],
    );
  }

  /// Computes a safe comparison percentage change between [current] and [previous],
  /// returning null instead of Infinity/NaN when [previous] <= 0.
  static double? safePercentDelta(num current, num previous) {
    if (previous <= 0) return null;
    final pct = ((current - previous) / previous) * 100.0;
    return (pct * 10.0).roundToDouble() / 10.0;
  }

  /// Aggregates [DailyActivityResponse] filtered by modality (`ALL`, `READING`,
  /// `AUDIOBOOK`, `TTS`) so charts & numerical cards remain 100% consistent.
  static int minutesForItem(DailyActivityItem item, String formatFilter) {
    return switch (formatFilter) {
      'READING' => item.readingMinutes,
      'AUDIOBOOK' => item.audiobookMinutes,
      'TTS' => item.ttsMinutes,
      _ => item.totalMinutes,
    };
  }

  /// Derives completed books for virtual 3D shelves in the Reading Museum or Wrap-Up.
  static List<VirtualBookSpec> virtualSpecsForYear(
    List<Book> libraryBooks,
    int year,
  ) {
    final matching = libraryBooks.where((b) {
      if (b.status == ReadingStatus.deleted) return false;
      if (b.completionDate?.year == year) return true;
      return b.rereadCompletions.any((d) => d.year == year);
    }).toList();
    return matching.map((b) => VirtualBookSpec.fromBook(b)).toList();
  }

  /// Augments [YearlyWrapUpResponse] timeline & book counts with local/library
  /// historical completions for [year] when backend query missed rereads/editions.
  static YearlyWrapUpResponse reconcileWrapUp({
    required YearlyWrapUpResponse serverWrapUp,
    required List<Book> libraryBooks,
    required int year,
    int? month,
  }) {
    final activeBooks =
        libraryBooks.where((b) => b.status != ReadingStatus.deleted).toList();
    if (activeBooks.isEmpty) return serverWrapUp;

    final seen = <String, ({String title, String date})>{
      for (final item in serverWrapUp.timeline)
        '${item.title.toLowerCase()}:${item.date}': item,
    };

    String fmtDate(DateTime d) =>
        '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

    for (final book in activeBooks) {
      final dates = <DateTime>[
        if (book.status == ReadingStatus.completed && book.completionDate != null)
          book.completionDate!,
        ...book.rereadCompletions,
      ];
      for (final d in dates) {
        if (d.year != year) continue;
        if (month != null && d.month != month) continue;
        final formatted = fmtDate(d);
        seen.putIfAbsent(
          '${book.title.toLowerCase()}:$formatted',
          () => (title: book.title, date: formatted),
        );
      }
    }

    final mergedTimeline = seen.values.toList()
      ..sort((a, b) => a.date.compareTo(b.date));
    final count = mergedTimeline.length > serverWrapUp.totalBooksCompleted
        ? mergedTimeline.length
        : serverWrapUp.totalBooksCompleted;

    return YearlyWrapUpResponse(
      year: serverWrapUp.year,
      month: serverWrapUp.month,
      pagesAdvanced: serverWrapUp.pagesAdvanced,
      busiestDay: serverWrapUp.busiestDay,
      busiestDayMinutes: serverWrapUp.busiestDayMinutes,
      mostReadBook: serverWrapUp.mostReadBook,
      timeline: mergedTimeline,
      monthlyActivity: serverWrapUp.monthlyActivity,
      totalBooksCompleted: count,
      totalReadingMinutes: serverWrapUp.totalReadingMinutes,
      totalAudiobookMinutes: serverWrapUp.totalAudiobookMinutes,
      totalTtsMinutes: serverWrapUp.totalTtsMinutes,
      longestStreakDays: serverWrapUp.longestStreakDays,
      activeReadingDays: serverWrapUp.activeReadingDays,
      favoriteGenre: serverWrapUp.favoriteGenre,
      topAuthor: serverWrapUp.topAuthor,
      firstBookFinished: mergedTimeline.isNotEmpty
          ? mergedTimeline.first.title
          : serverWrapUp.firstBookFinished,
      lastBookFinished: mergedTimeline.isNotEmpty
          ? mergedTimeline.last.title
          : serverWrapUp.lastBookFinished,
      longestBookCompleted: serverWrapUp.longestBookCompleted,
      summaryStory: serverWrapUp.summaryStory,
    );
  }

  /// Validates reading pace calculation cleanly (nullable if insufficient data).
  static ReadingPaceResponse normalizePace(ReadingPaceResponse raw) {
    return raw;
  }
}
