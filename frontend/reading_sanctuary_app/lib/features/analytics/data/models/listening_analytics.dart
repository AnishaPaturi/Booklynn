class ListeningAnalyticsResponse {
  final int totalListeningMinutes;
  final int audiobookMinutes;
  final int ttsMinutes;
  final double audiobookPercentage;
  final double ttsPercentage;
  final int audiobooksCompleted;
  final int totalAudiobookSessions;
  final int totalTtsSessions;
  final double averageListeningSpeed;

  const ListeningAnalyticsResponse({
    required this.totalListeningMinutes,
    required this.audiobookMinutes,
    required this.ttsMinutes,
    required this.audiobookPercentage,
    required this.ttsPercentage,
    required this.audiobooksCompleted,
    required this.totalAudiobookSessions,
    required this.totalTtsSessions,
    required this.averageListeningSpeed,
  });

  factory ListeningAnalyticsResponse.fromJson(Map<String, dynamic> json) {
    final audiobookMap = json['audiobook'] as Map<String, dynamic>?;
    final ttsMap = json['tts'] as Map<String, dynamic>?;

    final audioMins = (json['audiobookMinutes'] as num?)?.toInt() ??
        (audiobookMap?['totalMinutes'] as num?)?.toInt() ??
        0;
    final ttsMins = (json['ttsMinutes'] as num?)?.toInt() ??
        (ttsMap?['totalMinutes'] as num?)?.toInt() ??
        0;
    final totalMins = ((json['totalListeningMinutes'] ??
                json['combinedListeningMinutes']) as num?)
            ?.toInt() ??
        (audioMins + ttsMins);
    final audioPct = (json['audiobookPercentage'] as num?)?.toDouble() ??
        (totalMins > 0 ? (audioMins / totalMins) * 100.0 : 0.0);
    final ttsPct = (json['ttsPercentage'] as num?)?.toDouble() ??
        (totalMins > 0 ? (ttsMins / totalMins) * 100.0 : 0.0);

    return ListeningAnalyticsResponse(
      totalListeningMinutes: totalMins,
      audiobookMinutes: audioMins,
      ttsMinutes: ttsMins,
      audiobookPercentage: (audioPct * 10.0).roundToDouble() / 10.0,
      ttsPercentage: (ttsPct * 10.0).roundToDouble() / 10.0,
      audiobooksCompleted:
          (json['audiobooksCompleted'] as num?)?.toInt() ?? 0,
      totalAudiobookSessions: (json['totalAudiobookSessions'] as num?)?.toInt() ??
          (audiobookMap?['sessions'] as num?)?.toInt() ??
          0,
      totalTtsSessions: (json['totalTtsSessions'] as num?)?.toInt() ??
          (ttsMap?['sessions'] as num?)?.toInt() ??
          0,
      averageListeningSpeed:
          (json['averageListeningSpeed'] as num?)?.toDouble() ?? 1.0,
    );
  }
}
