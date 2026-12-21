import 'dart:convert';

class ReadingProgress {
  final String bookFileId;
  final String format;

  final int? currentPage;
  final int? totalPages;

  final String? chapterHref;
  final String? epubCfi;

  final int? audioPositionMs;
  final int? audioDurationMs;

  final double progressPercentage;

  final Map<String, dynamic> positionData;

  final DateTime? lastOpenedAt;
  final DateTime? updatedAt;

  const ReadingProgress({
    required this.bookFileId,
    required this.format,
    this.currentPage,
    this.totalPages,
    this.chapterHref,
    this.epubCfi,
    this.audioPositionMs,
    this.audioDurationMs,
    this.progressPercentage = 0,
    this.positionData = const {},
    this.lastOpenedAt,
    this.updatedAt,
  });

  bool get isListeningInProgress {
    if (progressPercentage >= 100) return false;
    final position = audioPositionMs ?? 0;
    final duration = audioDurationMs ?? 0;
    if (duration > 0 && position >= duration) return false;
    return position > 0 || progressPercentage > 0;
  }

  factory ReadingProgress.fromJson(Map<String, dynamic> json) {
    int? parseOptionalInt(dynamic value) {
      if (value == null) return null;
      if (value is int) return value;
      if (value is num) return value.toInt();
      return int.tryParse(value.toString());
    }

    double parseDouble(dynamic value, {double defaultValue = 0.0}) {
      if (value == null) return defaultValue;
      if (value is num) return value.toDouble();
      return double.tryParse(value.toString()) ?? defaultValue;
    }

    DateTime? parseDateTime(dynamic value) {
      if (value == null) return null;
      return DateTime.tryParse(value.toString());
    }

    Map<String, dynamic> parsePositionData(dynamic value) {
      if (value == null) return {};
      if (value is Map<String, dynamic>)
        return Map<String, dynamic>.from(value);
      if (value is Map) return Map<String, dynamic>.from(value);
      if (value is String) {
        try {
          final decoded = jsonDecode(value);
          if (decoded is Map) {
            return Map<String, dynamic>.from(decoded);
          }
          return {};
        } catch (_) {
          return {};
        }
      }
      return {};
    }

    final page = parseOptionalInt(json['currentPage']);
    final total = parseOptionalInt(json['totalPages']);
    var percentage = parseDouble(json['progressPercentage']);
    if (json['format']?.toString().toUpperCase() == 'PDF' &&
        page != null &&
        total != null &&
        page > 0 &&
        page <= total) {
      final calculated = page / total * 100;
      // Preserve a valid serialized percentage rounded to three decimals,
      // but repair missing or materially inconsistent PDF progress.
      if (json['progressPercentage'] == null ||
          !percentage.isFinite ||
          percentage < 0 ||
          percentage > 100 ||
          (percentage - calculated).abs() > 0.0005 ||
          (page == total && percentage != 100)) {
        percentage = calculated;
      }
    }
    return ReadingProgress(
      bookFileId: json['bookFileId']?.toString() ?? '',
      format: json['format']?.toString() ?? 'PDF',
      currentPage: page,
      totalPages: total,
      chapterHref: json['chapterHref']?.toString(),
      epubCfi: json['epubCfi']?.toString(),
      audioPositionMs: parseOptionalInt(json['audioPositionMs']),
      audioDurationMs: parseOptionalInt(json['audioDurationMs']),
      progressPercentage: percentage,
      positionData: parsePositionData(json['positionData']),
      lastOpenedAt: parseDateTime(json['lastOpenedAt']),
      updatedAt: parseDateTime(json['updatedAt'] ?? json['clientUpdatedAt']),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'format': format,
      'currentPage': currentPage,
      'totalPages': totalPages,
      'chapterHref': chapterHref,
      'epubCfi': epubCfi,
      'audioPositionMs': audioPositionMs,
      'audioDurationMs': audioDurationMs,
      'progressPercentage': progressPercentage,
      'positionData': positionData.isNotEmpty ? jsonEncode(positionData) : '{}',
      'clientUpdatedAt':
          (updatedAt ?? DateTime.now()).toUtc().toIso8601String(),
    };
  }

  ReadingProgress copyWith({
    String? bookFileId,
    String? format,
    int? currentPage,
    int? totalPages,
    String? chapterHref,
    String? epubCfi,
    int? audioPositionMs,
    int? audioDurationMs,
    double? progressPercentage,
    Map<String, dynamic>? positionData,
    DateTime? lastOpenedAt,
    DateTime? updatedAt,
  }) {
    return ReadingProgress(
      bookFileId: bookFileId ?? this.bookFileId,
      format: format ?? this.format,
      currentPage: currentPage ?? this.currentPage,
      totalPages: totalPages ?? this.totalPages,
      chapterHref: chapterHref ?? this.chapterHref,
      epubCfi: epubCfi ?? this.epubCfi,
      audioPositionMs: audioPositionMs ?? this.audioPositionMs,
      audioDurationMs: audioDurationMs ?? this.audioDurationMs,
      progressPercentage: progressPercentage ?? this.progressPercentage,
      positionData: positionData ?? this.positionData,
      lastOpenedAt: lastOpenedAt ?? this.lastOpenedAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
