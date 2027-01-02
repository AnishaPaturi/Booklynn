class ReaderPosition {
  final String locationType;
  final String locationValue;
  final int? pageNumber;
  final int? totalPages;
  final String? pageLabel;
  final String? sectionHref;
  final String? textAnchor;
  final int? spineIndex;
  final double progressPercentage;

  const ReaderPosition({
    required this.locationType,
    required this.locationValue,
    this.pageNumber,
    this.totalPages,
    this.pageLabel,
    this.sectionHref,
    this.textAnchor,
    this.spineIndex,
    required this.progressPercentage,
  });

  factory ReaderPosition.fromJson(Map<String, dynamic> json) {
    return ReaderPosition(
      locationType: json['locationType'] as String,
      locationValue: json['locationValue'] as String,
      pageNumber: json['pageNumber'] as int?,
      totalPages: json['totalPages'] as int?,
      pageLabel: json['pageLabel'] as String?,
      sectionHref: json['sectionHref'] as String?,
      textAnchor: json['textAnchor'] as String?,
      spineIndex: json['spineIndex'] as int?,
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
      if (sectionHref != null) 'sectionHref': sectionHref,
      if (textAnchor != null) 'textAnchor': textAnchor,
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
    String? sectionHref,
    String? textAnchor,
    int? spineIndex,
    double? progressPercentage,
  }) {
    return ReaderPosition(
      locationType: locationType ?? this.locationType,
      locationValue: locationValue ?? this.locationValue,
      pageNumber: pageNumber ?? this.pageNumber,
      totalPages: totalPages ?? this.totalPages,
      pageLabel: pageLabel ?? this.pageLabel,
      sectionHref: sectionHref ?? this.sectionHref,
      textAnchor: textAnchor ?? this.textAnchor,
      spineIndex: spineIndex ?? this.spineIndex,
      progressPercentage: progressPercentage ?? this.progressPercentage,
    );
  }
}
