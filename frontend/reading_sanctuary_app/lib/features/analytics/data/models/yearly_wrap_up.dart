class YearlyWrapUpResponse {
  final int year;
  final int? month;
  final int pagesAdvanced;
  final String? busiestDay;
  final int busiestDayMinutes;
  final String? mostReadBook;
  final List<({String title, String date})> timeline;
  final Map<int, int> monthlyActivity;
  final int totalBooksCompleted;
  final int totalReadingMinutes;
  final int totalAudiobookMinutes;
  final int totalTtsMinutes;
  final int longestStreakDays;
  final int activeReadingDays;
  final String? favoriteGenre;
  final String? topAuthor;
  final String? firstBookFinished;
  final String? lastBookFinished;
  final String? longestBookCompleted;
  final String? summaryStory;

  const YearlyWrapUpResponse({
    required this.year,
    this.month,
    this.pagesAdvanced = 0,
    this.busiestDay,
    this.busiestDayMinutes = 0,
    this.mostReadBook,
    this.timeline = const [],
    this.monthlyActivity = const {},
    required this.totalBooksCompleted,
    required this.totalReadingMinutes,
    required this.totalAudiobookMinutes,
    required this.totalTtsMinutes,
    required this.longestStreakDays,
    required this.activeReadingDays,
    this.favoriteGenre,
    this.topAuthor,
    this.firstBookFinished,
    this.lastBookFinished,
    this.longestBookCompleted,
    this.summaryStory,
  });

  int get totalListeningMinutes => totalAudiobookMinutes + totalTtsMinutes;
  int get totalAllMinutes => totalReadingMinutes + totalListeningMinutes;

  factory YearlyWrapUpResponse.fromJson(Map<String, dynamic> json) {
    return YearlyWrapUpResponse(
      year: (json['year'] as num?)?.toInt() ?? DateTime.now().year,
      month: (json['month'] as num?)?.toInt(),
      pagesAdvanced: (json['totalPagesAdvanced'] as num?)?.toInt() ?? 0,
      busiestDay: json['biggestReadingDay'] as String?,
      busiestDayMinutes: (json['biggestDayMinutes'] as num?)?.toInt() ?? 0,
      mostReadBook: json['mostReadBook'] as String?,
      timeline: [
        for (final entry
            in (json['readingTimeline'] as List? ?? const []).whereType<Map>())
          (title: entry['title'].toString(), date: entry['date'].toString()),
      ],
      monthlyActivity: {
        for (final entry
            in (json['monthlyActivity'] as List? ?? const []).whereType<Map>())
          if (entry['month'] is int && entry['minutes'] is int)
            entry['month'] as int: entry['minutes'] as int,
      },
      totalBooksCompleted:
          ((json['totalCompletedBooks'] ?? json['totalBooksCompleted']) as num?)
                  ?.toInt() ??
              0,
      totalReadingMinutes: (json['totalReadingMinutes'] as num?)?.toInt() ?? 0,
      totalAudiobookMinutes:
          (json['totalAudiobookMinutes'] as num?)?.toInt() ?? 0,
      totalTtsMinutes: (json['totalTtsMinutes'] as num?)?.toInt() ?? 0,
      longestStreakDays:
          ((json['longestStreak'] ?? json['longestStreakDays']) as num?)
                  ?.toInt() ??
              0,
      activeReadingDays: (json['activeReadingDays'] as num?)?.toInt() ?? 0,
      favoriteGenre:
          (json['mostReadGenre'] ?? json['favoriteGenre'])?.toString(),
      topAuthor: (json['mostReadAuthor'] ?? json['topAuthor'])?.toString(),
      firstBookFinished: json['firstBookFinished']?.toString(),
      lastBookFinished: json['lastBookFinished']?.toString(),
      longestBookCompleted: json['longestBookCompleted']?.toString(),
      summaryStory: json['summaryStory']?.toString(),
    );
  }
}
