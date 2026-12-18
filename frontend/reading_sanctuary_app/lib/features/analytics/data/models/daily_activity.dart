class DailyActivityItem {
  final String date; // yyyy-MM-dd
  final int readingMinutes;
  final int audiobookMinutes;
  final int ttsMinutes;
  final int totalMinutes;
  final int pagesRead;
  final int chaptersRead;
  final int chaptersListened;
  final int booksCompleted;
  final bool active;

  const DailyActivityItem({
    required this.date,
    required this.readingMinutes,
    required this.audiobookMinutes,
    required this.ttsMinutes,
    required this.totalMinutes,
    required this.pagesRead,
    this.chaptersRead = 0,
    this.chaptersListened = 0,
    this.booksCompleted = 0,
    this.active = false,
  });

  int get listeningMinutes => audiobookMinutes + ttsMinutes;

  factory DailyActivityItem.fromJson(Map<String, dynamic> json) {
    final readingMin = (json['readingMinutes'] as num?)?.toInt() ?? 0;
    final audioMin = (json['audiobookMinutes'] as num?)?.toInt() ?? 0;
    final ttsMin = (json['ttsMinutes'] as num?)?.toInt() ?? 0;
    final explicitTotal = (json['totalMinutes'] as num?)?.toInt();
    final pages = ((json['pagesRead'] ?? json['pagesAdvanced']) as num?)?.toInt() ?? 0;
    final total = explicitTotal ?? (readingMin + audioMin + ttsMin);
    return DailyActivityItem(
      date: json['date']?.toString() ?? '',
      readingMinutes: readingMin,
      audiobookMinutes: audioMin,
      ttsMinutes: ttsMin,
      totalMinutes: total,
      pagesRead: pages,
      chaptersRead: (json['chaptersRead'] as num?)?.toInt() ??
          ((json['pagesRead'] ?? json['pagesAdvanced']) == null
              ? (json['chapters'] as num?)?.toInt() ?? 0
              : 0),
      chaptersListened: (json['chaptersListened'] as num?)?.toInt() ??
          ((json['chaptersCompleted'] as num?)?.toInt() ?? 0),
      booksCompleted: (json['booksCompleted'] as num?)?.toInt() ?? 0,
      active: json['active'] as bool? ?? (total >= 5 || pages > 0),
    );
  }
}

class DailyActivityResponse {
  final String period;
  final String startDate;
  final String endDate;
  final int totalReadingMinutes;
  final int totalAudiobookMinutes;
  final int totalTtsMinutes;
  final int totalMinutes;
  final List<DailyActivityItem> dailyBreakdown;

  const DailyActivityResponse({
    required this.period,
    required this.startDate,
    required this.endDate,
    required this.totalReadingMinutes,
    required this.totalAudiobookMinutes,
    required this.totalTtsMinutes,
    required this.totalMinutes,
    required this.dailyBreakdown,
  });

  factory DailyActivityResponse.fromJson(Map<String, dynamic> json) {
    final rawList =
        (json['dailyBreakdown'] ?? json['activities']) as List<dynamic>? ?? [];
    final items = rawList
        .whereType<Map<String, dynamic>>()
        .map(DailyActivityItem.fromJson)
        .toList();

    final sumReading = items.fold<int>(0, (s, d) => s + d.readingMinutes);
    final sumAudio = items.fold<int>(0, (s, d) => s + d.audiobookMinutes);
    final sumTts = items.fold<int>(0, (s, d) => s + d.ttsMinutes);
    final sumTotal = sumReading + sumAudio + sumTts;

    final start = json['startDate']?.toString() ??
        (items.isNotEmpty ? items.first.date : '');
    final end = json['endDate']?.toString() ??
        (items.isNotEmpty ? items.last.date : '');

    return DailyActivityResponse(
      period: json['period']?.toString() ?? 'MONTH',
      startDate: start,
      endDate: end,
      totalReadingMinutes:
          (json['totalReadingMinutes'] as num?)?.toInt() ?? sumReading,
      totalAudiobookMinutes:
          (json['totalAudiobookMinutes'] as num?)?.toInt() ?? sumAudio,
      totalTtsMinutes: (json['totalTtsMinutes'] as num?)?.toInt() ?? sumTts,
      totalMinutes: (json['totalMinutes'] as num?)?.toInt() ?? sumTotal,
      dailyBreakdown: items,
    );
  }
}
