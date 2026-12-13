class ReadingPaceResponse {
  final double averageMinutesPerDay;
  final double averagePagesPerDay;
  final double averageMinutesPerSession;
  final int totalSessions;
  final int activeDaysCount;
  final int totalPagesAdvanced;
  final int totalReadingMinutes;
  final int? estimatedCompletionDaysCurrentBook;

  const ReadingPaceResponse({
    required this.averageMinutesPerDay,
    required this.averagePagesPerDay,
    required this.averageMinutesPerSession,
    required this.totalSessions,
    this.activeDaysCount = 0,
    this.totalPagesAdvanced = 0,
    this.totalReadingMinutes = 0,
    this.estimatedCompletionDaysCurrentBook,
  });

  factory ReadingPaceResponse.fromJson(Map<String, dynamic> json) {
    final activeDays = (json['activeDaysCount'] as num?)?.toInt() ?? 0;
    final totalPages = (json['totalPagesAdvanced'] as num?)?.toInt() ?? 0;
    final totalMins = (json['totalReadingMinutes'] as num?)?.toInt() ?? 0;
    final avgMinDay =
        ((json['averageMinutesPerDay'] ?? json['minutesPerDay']) as num?)
                ?.toDouble() ??
            0.0;
    final avgPagesDay =
        ((json['averagePagesPerDay'] ?? json['pagesPerDay']) as num?)
                ?.toDouble() ??
            0.0;
    final explicitSessions = (json['totalSessions'] as num?)?.toInt();
    final sessions = explicitSessions ?? activeDays;
    final avgMinSession = (json['averageMinutesPerSession'] as num?)
            ?.toDouble() ??
        (sessions > 0 ? totalMins / sessions : avgMinDay);

    return ReadingPaceResponse(
      averageMinutesPerDay: avgMinDay,
      averagePagesPerDay: avgPagesDay,
      averageMinutesPerSession:
          (avgMinSession * 10.0).roundToDouble() / 10.0,
      totalSessions: sessions,
      activeDaysCount: activeDays,
      totalPagesAdvanced: totalPages,
      totalReadingMinutes: totalMins,
      estimatedCompletionDaysCurrentBook:
          (json['estimatedCompletionDaysCurrentBook'] as num?)?.toInt(),
    );
  }
}
