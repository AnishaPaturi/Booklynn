class ReaderPosition {
  final String locationType;
  final String locationValue;
  final int? pageNumber;
  final int? totalPages;
  final String? pageLabel;
  final String? textAnchor;
  final int? spineIndex;
  final String? chapterHref;
  final double? chapterFraction;
  final double progressPercentage;

  const ReaderPosition({
    required this.locationType,
    required this.locationValue,
    this.pageNumber,
    this.totalPages,
    this.pageLabel,
    this.textAnchor,
    this.spineIndex,
    this.chapterHref,
    this.chapterFraction,
    required this.progressPercentage,
  });

  factory ReaderPosition.fromJson(Map<String, dynamic> json) {
    return ReaderPosition(
      locationType: json['locationType'] as String,
      locationValue: json['locationValue'] as String,
      pageNumber: json['pageNumber'] as int?,
      totalPages: json['totalPages'] as int?,
      pageLabel: json['pageLabel'] as String?,
      textAnchor: json['textAnchor'] as String?,
      spineIndex: json['spineIndex'] as int?,
      chapterHref: json['chapterHref'] as String?,
      chapterFraction: (json['chapterFraction'] as num?)?.toDouble(),
      progressPercentage: (json['progressPercentage'] as num).toDouble(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'locationType': locationType,
      'locationValue': locationValue,
      'pageNumber': pageNumber,
      'totalPages': totalPages,
      if (pageLabel != null) 'pageLabel': pageLabel,
      if (textAnchor != null) 'textAnchor': textAnchor,
      if (chapterFraction != null) 'chapterFraction': chapterFraction,
      if (chapterHref != null) 'chapterHref': chapterHref,
      if (spineIndex != null) 'spineIndex': spineIndex,
      'progressPercentage': progressPercentage,
    };
  }

  ReaderPosition copyWith({
    String? locationType,
    String? locationValue,
    int? pageNumber,
    int? totalPages,
    String? pageLabel,
    String? textAnchor,
    int? spineIndex,
    String? chapterHref,
    double? chapterFraction,
    double? progressPercentage,
  }) {
    return ReaderPosition(
      locationType: locationType ?? this.locationType,
      locationValue: locationValue ?? this.locationValue,
      pageNumber: pageNumber ?? this.pageNumber,
      totalPages: totalPages ?? this.totalPages,
      pageLabel: pageLabel ?? this.pageLabel,
      textAnchor: textAnchor ?? this.textAnchor,
      spineIndex: spineIndex ?? this.spineIndex,
      chapterHref: chapterHref ?? this.chapterHref,
      chapterFraction: chapterFraction ?? this.chapterFraction,
      progressPercentage: progressPercentage ?? this.progressPercentage,
    );
  }
}
