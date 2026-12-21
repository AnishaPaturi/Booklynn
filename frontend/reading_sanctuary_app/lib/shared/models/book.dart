import 'metadata_text.dart';
import 'package:flutter/material.dart';

enum ReadingStatus {
  currentlyReading,
  wantToRead,
  toRead,
  completed,
  onHold,
  dnf,
  deleted;

  static const selectable = [
    currentlyReading,
    wantToRead,
    completed,
    onHold,
    dnf,
    deleted,
  ];
}

extension ReadingStatusX on ReadingStatus {
  ReadingStatus get canonical =>
      this == ReadingStatus.toRead ? ReadingStatus.wantToRead : this;

  String get label => switch (this) {
        ReadingStatus.currentlyReading => 'Currently Reading',
        ReadingStatus.wantToRead => 'TBR',
        ReadingStatus.toRead => 'TBR',
        ReadingStatus.completed => 'Completed',
        ReadingStatus.onHold => 'On Hold',
        ReadingStatus.dnf => 'DNF',
        ReadingStatus.deleted => 'Deleted',
      };

  String get shortLabel => switch (this) {
        ReadingStatus.currentlyReading => 'Reading',
        ReadingStatus.wantToRead => 'TBR',
        ReadingStatus.toRead => 'TBR',
        ReadingStatus.completed => 'Completed',
        ReadingStatus.onHold => 'Paused',
        ReadingStatus.dnf => 'DNF',
        ReadingStatus.deleted => 'Deleted',
      };
}

enum BookFormat { ebook, audiobook }

enum BookFileFormat {
  pdf,
  epub,
  docx,
  txt,
  mp3,
  m4b,
  m4a,
}

extension BookFileFormatX on BookFileFormat {
  String get extensionName => switch (this) {
        BookFileFormat.pdf => 'pdf',
        BookFileFormat.epub => 'epub',
        BookFileFormat.docx => 'docx',
        BookFileFormat.txt => 'txt',
        BookFileFormat.mp3 => 'mp3',
        BookFileFormat.m4b => 'm4b',
        BookFileFormat.m4a => 'm4a',
      };

  String get label => switch (this) {
        BookFileFormat.pdf => 'PDF',
        BookFileFormat.epub => 'EPUB',
        BookFileFormat.docx => 'DOCX',
        BookFileFormat.txt => 'TXT',
        BookFileFormat.mp3 => 'MP3',
        BookFileFormat.m4b => 'M4B',
        BookFileFormat.m4a => 'M4A',
      };

  bool get isAudio =>
      this == BookFileFormat.mp3 ||
      this == BookFileFormat.m4b ||
      this == BookFileFormat.m4a;
}

String bookEditionTitleKey(String value) => bookEditionKey(value
    .replaceFirst(
        RegExp(r'\s*[\[(](?:unabridged|audiobook)[\])]\s*$',
            caseSensitive: false),
        '')
    .replaceFirst(RegExp(r'\s+(?:ggl|vlbs\d+)\s*

String bookEditionKey(String value) =>
    value.toLowerCase().replaceAll(RegExp(r'[^\p{L}\p{N}]', unicode: true), '');

String? bookEditionIdentity(String title, String author) {
  final name = bookEditionTitleKey(title);
  final parts = author.split(',');
  final normalizedAuthor = parts.length == 2
      ? '${parts[1].trim()} ${parts[0].trim()}'
      : author;
  final writer = bookEditionKey(normalizedAuthor);
  if (name.isEmpty ||
      {
        '',
        'unknown',
        'unknownauthor',
        'localfile',
        'anonymous',
        'variousauthors'
      }.contains(writer)) return null;
  return '$name:$writer';
}

String? editionIsbn(String? raw) {
  final digits = (raw ?? '').toUpperCase().replaceAll(RegExp(r'[\s-]'), '');
  if (RegExp(r'^\d{9}[\dX]$').hasMatch(digits)) {
    var sum = 0;
    for (var i = 0; i < 10; i++) {
      sum += (10 - i) * (int.tryParse(digits[i]) ?? 10);
    }
    if (sum % 11 == 0) return '978' + digits.substring(0, 9);
  }
  if (RegExp(r'^97[89]\d{10}$').hasMatch(digits)) {
    var sum = 0;
    for (var i = 0; i < 13; i++) {
      sum += int.parse(digits[i]) * (i.isEven ? 1 : 3);
    }
    if (sum % 10 == 0) return digits.substring(0, 12);
  }
  return null;
}

bool compatibleEditions(Book a, Book b) {
  if (a.id == b.id) return true;
  if (a.series?.trim().isNotEmpty == true &&
      b.series?.trim().isNotEmpty == true &&
      bookEditionKey(a.series!) != bookEditionKey(b.series!)) return false;
  final overlap = a.files.any((x) => b.files.any((y) => x.format == y.format));
  if (!overlap && a.files.isNotEmpty && b.files.isNotEmpty) return true;
  final first = editionIsbn(a.isbn), second = editionIsbn(b.isbn);
  if (first != null && second != null) return first == second;
  return a.catalogueEditionId == null ||
      b.catalogueEditionId == null ||
      a.catalogueEditionId == b.catalogueEditionId;
}

int bookEditionPriority(Book book) {
  if (book.files.any((file) => file.format == BookFileFormat.pdf)) return 3;
  if (book.files.any((file) => file.format == BookFileFormat.epub)) return 2;
  if (book.files.isNotEmpty || book.formats.contains(BookFormat.audiobook)) {
    return 1;
  }
  return 0;
}

/// Presents matching records as one entry while keeping each file's original
/// owner for authenticated reader, playback, and progress requests.
List<Book> groupBookEditions(List<Book> books) {
  final grouped = <String, Book>{};
  final members = <String, List<Book>>{};
  for (final book in books) {
    final identity =
        book.status == ReadingStatus.deleted || book.deletedAt != null
            ? null
            : bookEditionIdentity(book.title, book.author);
    final base = identity ?? 'id:${book.id}';
    var key = base;
    var suffix = 0;
    while (members[key]?.any((prior) => !compatibleEditions(prior, book)) ==
        true) {
      key = '$base#${++suffix}';
    }
    (members[key] ??= []).add(book);
    final current = grouped[key];
    if (current == null) {
      grouped[key] = book;
      continue;
    }
    final primary = bookEditionPriority(book) > bookEditionPriority(current) ||
            (bookEditionPriority(book) == bookEditionPriority(current) &&
                book.id.compareTo(current.id) < 0)
        ? book
        : current;
    final secondary = identical(primary, current) ? book : current;
    final files = <String, BookFile>{
      for (final source in [secondary, primary])
        for (final item in source.files)
          '${item.ownerBookId ?? source.id}:${item.id}:${item.format.name}':
              item.copyWith(ownerBookId: item.ownerBookId ?? source.id),
    };
    final a = secondary.lastOpenedAt?.millisecondsSinceEpoch ?? 0;
    final b = primary.lastOpenedAt?.millisecondsSinceEpoch ?? 0;
    final latest = a > b || (a == b && secondary.progress > primary.progress)
        ? secondary
        : primary;
    grouped[key] = primary.copyWith(
      lastOpenedAt: latest.lastOpenedAt,
      progress: latest.progress,
      status: latest.status,
      rereadSessions:
          ({...primary.rereadSessions, ...secondary.rereadSessions}.toList()
            ..sort()),
      rereadCompletions: ({
        ...primary.rereadCompletions,
        ...secondary.rereadCompletions
      }.toList()
        ..sort()),
      files: files.values.toList(),
      formats: {...primary.formats, ...secondary.formats}.toList(),
      coverImageUrl: primary.effectiveCoverUrl ?? secondary.effectiveCoverUrl,
      pages: primary.pages > 0 ? primary.pages : secondary.pages,
      audioDurationSeconds:
          primary.audioDurationSeconds ?? secondary.audioDurationSeconds,
    );
  }
  return grouped.values.toList();
}

class BookFile {
  final String id;
  final BookFileFormat format;
  final String fileName;
  final int fileSize;
  final String? storageKey;
  final int? durationSeconds;
  final String? ownerBookId;

  const BookFile({
    required this.id,
    required this.format,
    required this.fileName,
    required this.fileSize,
    this.storageKey,
    this.durationSeconds,
    this.ownerBookId,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'format': format.name,
        'fileName': fileName,
        'fileSize': fileSize,
        'storageKey': storageKey,
        'durationSeconds': durationSeconds,
        if (ownerBookId != null) 'ownerBookId': ownerBookId,
      };

  factory BookFile.fromJson(Map<String, dynamic> json) {
    BookFileFormat parseFormat(dynamic val) {
      if (val == null) return BookFileFormat.epub;
      final str = val.toString().toLowerCase();
      if (str.contains('docx')) return BookFileFormat.docx;
      if (str.contains('txt')) return BookFileFormat.txt;
      if (str.contains('pdf')) return BookFileFormat.pdf;
      if (str.contains('epub')) return BookFileFormat.epub;
      if (str.contains('mp3')) return BookFileFormat.mp3;
      if (str.contains('m4b')) return BookFileFormat.m4b;
      if (str.contains('m4a')) return BookFileFormat.m4a;
      return BookFileFormat.epub;
    }

    return BookFile(
      id: json['id']?.toString() ?? '',
      format: parseFormat(json['format'] ?? json['fileFormat']),
      fileName: json['fileName']?.toString() ??
          json['filename']?.toString() ??
          'untitled',
      fileSize: (json['fileSize'] ?? json['fileSizeBytes'] ?? 0) is num
          ? ((json['fileSize'] ?? json['fileSizeBytes'] ?? 0) as num).toInt()
          : 0,
      storageKey: json['storageKey']?.toString(),
      ownerBookId: json['ownerBookId']?.toString(),
      durationSeconds: json['durationSeconds'] is num
          ? (json['durationSeconds'] as num).toInt()
          : null,
    );
  }

  BookFile copyWith({
    String? id,
    BookFileFormat? format,
    String? fileName,
    int? fileSize,
    String? storageKey,
    int? durationSeconds,
    String? ownerBookId,
  }) {
    return BookFile(
      id: id ?? this.id,
      format: format ?? this.format,
      fileName: fileName ?? this.fileName,
      fileSize: fileSize ?? this.fileSize,
      storageKey: storageKey ?? this.storageKey,
      durationSeconds: durationSeconds ?? this.durationSeconds,
      ownerBookId: ownerBookId ?? this.ownerBookId,
    );
  }
}

class Book {
  const Book({
    required this.id,
    required this.title,
    required this.author,
    required this.genre,
    required this.description,
    required this.status,
    required this.progress,
    required this.pages,
    required this.formats,
    required this.addedAt,
    required this.coverColors,
    this.files = const [],
    this.rating,
    this.lastOpenedAt,
    this.modifiedAt,
    this.tropes = const [],
    this.series,
    this.avgRating,
    this.coverImageUrl,
    this.hasCover = false,
    this.coverUpdatedAt,
    this.dnfDate,
    this.dnfReason,
    this.dnfNotes,
    this.previousStatus,
    this.deletedAt,
    this.ratingOutOf100,
    this.spiceRating,
    this.mood,
    this.recommendation,
    this.purchasePrice,
    this.currency,
    this.acquisitionMethod,
    this.purchaseDate,
    this.startDate,
    this.completionDate,
    this.audioDurationSeconds,
    this.rereadSessions = const [],
    this.rereadCompletions = const [],
    this.publisher,
    this.isbn,
    this.publicationDate,
    this.catalogueEditionId,
    this.originalCoverReferenceUrl,
    this.favorite,
  });

  final String id;
  final String title;
  final String author;
  final String genre;
  final String description;
  final ReadingStatus status;
  final double progress; // 0..1
  final int pages;
  final List<BookFormat> formats; // one record, many formats (ebook/audiobook)
  final List<BookFile> files; // attached physical files (pdf, epub, mp3, m4b)
  final DateTime addedAt;
  final DateTime? lastOpenedAt;
  final DateTime? modifiedAt;
  final double? rating;
  final List<Color> coverColors;
  final List<String> tropes;
  final String? series;
  final double? avgRating; // community rating (sample data for now)
  final String? coverImageUrl;
  final bool hasCover;
  final DateTime? coverUpdatedAt;
  final DateTime? dnfDate;
  final String? dnfReason;
  final String? dnfNotes;
  final ReadingStatus? previousStatus;
  final DateTime? deletedAt;

  // Additional metadata fields (Features.md Module 7 & Table 2.1)
  final int? ratingOutOf100;
  final int? spiceRating;
  final String? mood;
  final String? recommendation;
  final double? purchasePrice;
  final String? currency;
  final String? acquisitionMethod;
  final DateTime? purchaseDate;
  final DateTime? startDate;
  final DateTime? completionDate;
  final int? audioDurationSeconds;
  final List<DateTime> rereadSessions;
  final List<DateTime> rereadCompletions;
  final String? publisher;
  final String? isbn;
  final DateTime? publicationDate;
  final String? catalogueEditionId;
  final String? originalCoverReferenceUrl;
  final bool? favorite;

  bool get isFavorite =>
      favorite ?? ((rating ?? 0) >= 4 || status == ReadingStatus.completed);

  String? get effectiveCoverUrl {
    // If book explicitly has no cover and no cover URL provided, return null for styled fallback
    if (!hasCover && (coverImageUrl == null || coverImageUrl!.trim().isEmpty)) {
      return null;
    }

    String? url = coverImageUrl;
    if ((url == null || url.trim().isEmpty) && hasCover && id.isNotEmpty) {
      url = '/api/v1/books/$id/cover';
    }

    if (url != null && url.trim().isNotEmpty) {
      final trimmed = url.trim();
      if (trimmed.startsWith('data:')) {
        return trimmed;
      }
      if (coverUpdatedAt != null) {
        final separator = trimmed.contains('?') ? '&' : '?';
        return '$trimmed${separator}v=${coverUpdatedAt!.millisecondsSinceEpoch}';
      }
      return trimmed;
    }

    return null;
  }

  static const trashRetention = Duration(days: 30);

  DateTime? get trashExpiresAt => deletedAt?.add(trashRetention);

  bool isTrashExpired(DateTime now) =>
      status == ReadingStatus.deleted &&
      (trashExpiresAt?.isAfter(now) == false);

  bool hasRecord(String recordId) =>
      id == recordId || files.any((f) => f.ownerBookId == recordId);
  bool belongsToShelf(Set<String> records) =>
      records.contains(id) ||
      files
          .any((f) => f.ownerBookId != null && records.contains(f.ownerBookId));

  int get currentPage => progress >= 1
      ? pages
      : (pages <= 0 ? 0 : (pages * progress).round().clamp(0, pages - 1));

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'author': author,
        'genre': genre,
        'description': description,
        'status': status.name,
        'progress': progress,
        'pages': pages,
        'formats': formats.map((f) => f.name).toList(),
        'files': files.map((f) => f.toJson()).toList(),
        'addedAt': addedAt.toIso8601String(),
        'lastOpenedAt': lastOpenedAt?.toIso8601String(),
        'updatedAt': modifiedAt?.toIso8601String(),
        'rating': rating,
        'coverColors': coverColors.map((c) => c.toARGB32()).toList(),
        'tropes': tropes,
        'series': series,
        'avgRating': avgRating,
        if (coverImageUrl != null) 'coverImageUrl': coverImageUrl,
        'hasCover': hasCover,
        if (coverUpdatedAt != null)
          'coverUpdatedAt': coverUpdatedAt!.toIso8601String(),
        if (dnfDate != null) 'dnfDate': dnfDate!.toIso8601String(),
        if (dnfReason != null) 'dnfReason': dnfReason,
        if (dnfNotes != null) 'dnfNotes': dnfNotes,
        if (previousStatus != null) 'previousStatus': previousStatus!.name,
        if (deletedAt != null) 'deletedAt': deletedAt!.toIso8601String(),
        if (ratingOutOf100 != null) 'ratingOutOf100': ratingOutOf100,
        if (spiceRating != null) 'spiceRating': spiceRating,
        if (mood != null) 'mood': mood,
        if (recommendation != null) 'recommendation': recommendation,
        if (purchasePrice != null) 'purchasePrice': purchasePrice,
        if (currency != null) 'currency': currency,
        if (acquisitionMethod != null) 'acquisitionMethod': acquisitionMethod,
        if (purchaseDate != null)
          'purchaseDate': purchaseDate!.toIso8601String(),
        if (startDate != null) 'startDate': startDate!.toIso8601String(),
        if (audioDurationSeconds != null)
          'audioDurationSeconds': audioDurationSeconds,
        if (rereadSessions.isNotEmpty)
          'rereadSessions':
              rereadSessions.map((d) => d.toUtc().toIso8601String()).toList(),
        if (rereadCompletions.isNotEmpty)
          'rereadCompletions': rereadCompletions
              .map((date) => date.toUtc().toIso8601String())
              .toList(),
        if (completionDate != null)
          'completionDate': completionDate!.toIso8601String(),
        if (publisher != null) 'publisher': publisher,
        if (isbn != null) 'isbn': isbn,
        if (publicationDate != null)
          'publicationDate':
              publicationDate!.toIso8601String().split('T').first,
        if (catalogueEditionId != null)
          'catalogueEditionId': catalogueEditionId,
        if (originalCoverReferenceUrl != null)
          'originalCoverReferenceUrl': originalCoverReferenceUrl,
        if (favorite != null) 'favorite': favorite,
      };

  factory Book.fromJson(Map<String, dynamic> json) {
    ReadingStatus parseStatus(dynamic val) {
      if (val == null) return ReadingStatus.wantToRead;
      final str = val.toString().toLowerCase();
      if (str.contains('delete')) return ReadingStatus.deleted;
      if (str.contains('currently') || str.contains('reading')) {
        return ReadingStatus.currentlyReading;
      }
      if (str.contains('completed')) return ReadingStatus.completed;
      if (str.contains('hold')) return ReadingStatus.onHold;
      if (str.contains('dnf')) return ReadingStatus.dnf;
      return ReadingStatus.wantToRead;
    }

    ReadingStatus? parseNullableStatus(dynamic val) {
      if (val == null) return null;
      return parseStatus(val);
    }

    List<BookFormat> parseFormats(dynamic val) {
      if (val is List && val.isNotEmpty) {
        return val
            .map((f) => f.toString().toLowerCase().contains('audio')
                ? BookFormat.audiobook
                : BookFormat.ebook)
            .toList();
      }
      return const [BookFormat.ebook];
    }

    List<BookFile> parseFiles(dynamic val) {
      if (val is List && val.isNotEmpty) {
        return val
            .whereType<Map<String, dynamic>>()
            .map((f) => BookFile.fromJson(f))
            .toList();
      }
      return const [];
    }

    List<Color> parseColors(dynamic val) {
      if (val is List && val.isNotEmpty) {
        return val
            .map((c) => Color(int.tryParse(c.toString()) ?? 0xFF9482E6))
            .toList();
      }
      return const [Color(0xFF6B4A5E), Color(0xFF2A1A26)];
    }

    List<String> parseTropes(dynamic val) {
      if (val is List) {
        return val.map((t) => t.toString()).toList();
      }
      if (val is String && val.trim().isNotEmpty) {
        return val
            .split(',')
            .map((t) => t.trim())
            .where((t) => t.isNotEmpty)
            .toList();
      }
      return const [];
    }

    DateTime? parseDate(dynamic val) {
      if (val == null) return null;
      final str = val.toString().trim();
      if (str.isEmpty) return null;
      return DateTime.tryParse(str);
    }

    final bool hasCover = json['hasCover'] == true ||
        (json['coverStorageKey'] != null &&
            json['coverStorageKey'].toString().isNotEmpty) ||
        (json['coverUrl'] != null &&
            json['coverUrl'].toString().trim().isNotEmpty);

    final DateTime? coverUpdatedAt = json['coverUpdatedAt'] != null
        ? DateTime.tryParse(json['coverUpdatedAt'].toString())
        : (json['cover_updated_at'] != null
            ? DateTime.tryParse(json['cover_updated_at'].toString())
            : null);

    return Book(
      id: json['id']?.toString() ?? '',
      title: json['title']?.toString() ?? 'Untitled',
      author: json['author']?.toString() ??
          json['publisher']?.toString() ??
          'Unknown Author',
      genre: json['genre']?.toString() ?? 'Fiction',
      description: readableMetadata(json['description']?.toString() ?? ''),
      status: parseStatus(json['status'] ?? json['readingStatus']),
      progress: (json['progress'] is num
              ? (json['progress'] as num).toDouble()
              : (json['progressPercentage'] is num
                  ? ((json['progressPercentage'] as num) / 100.0)
                  : 0.0))
          .clamp(0.0, 1.0),
      pages:
          int.tryParse((json['pages'] ?? json['totalPages']).toString()) ?? 0,
      formats: parseFormats(json['formats']),
      files: parseFiles(json['files']),
      addedAt: json['addedAt'] != null
          ? DateTime.tryParse(json['addedAt'].toString()) ?? DateTime.now()
          : (json['createdAt'] != null
              ? DateTime.tryParse(json['createdAt'].toString()) ??
                  DateTime.now()
              : DateTime.now()),
      modifiedAt: DateTime.tryParse(json['updatedAt']?.toString() ?? ''),
      lastOpenedAt: json['lastOpenedAt'] != null
          ? DateTime.tryParse(json['lastOpenedAt'].toString())
          : null,
      rating:
          json['rating'] != null ? (json['rating'] as num).toDouble() : null,
      coverColors: parseColors(json['coverColors']),
      tropes: parseTropes(json['tropes']),
      series: json['series']?.toString(),
      avgRating: json['avgRating'] != null
          ? (json['avgRating'] as num).toDouble()
          : null,
      hasCover: hasCover,
      coverUpdatedAt: coverUpdatedAt,
      coverImageUrl: json['coverUrl']?.toString() ??
          json['coverImageUrl']?.toString() ??
          json['cover_image_url']?.toString() ??
          (hasCover ? '/api/v1/books/${json['id']}/cover' : null),
      dnfDate: json['dnfDate'] != null
          ? DateTime.tryParse(json['dnfDate'].toString())
          : (json['dnfAt'] != null
              ? DateTime.tryParse(json['dnfAt'].toString())
              : null),
      dnfReason: json['dnfReason']?.toString(),
      dnfNotes: json['dnfNotes']?.toString(),
      previousStatus: parseNullableStatus(
          json['previousStatus'] ?? json['previousReadingStatus']),
      deletedAt: json['deletedAt'] != null
          ? DateTime.tryParse(json['deletedAt'].toString())
          : null,
      ratingOutOf100: json['ratingOutOf100'] is num
          ? (json['ratingOutOf100'] as num).toInt()
          : null,
      spiceRating: json['spiceRating'] is num
          ? (json['spiceRating'] as num).toInt()
          : null,
      mood: json['mood']?.toString(),
      recommendation: json['recommendation']?.toString(),
      purchasePrice: json['purchasePrice'] is num
          ? (json['purchasePrice'] as num).toDouble()
          : null,
      currency: json['currency']?.toString() ?? 'INR',
      acquisitionMethod: json['acquisitionMethod']?.toString(),
      purchaseDate: parseDate(json['purchaseDate']),
      startDate: parseDate(json['startDate'] ?? json['startedAt']),
      completionDate: parseDate(json['completionDate'] ?? json['completedAt']),
      rereadCompletions: (json['rereadCompletions'] as List? ?? const [])
          .map(parseDate)
          .whereType<DateTime>()
          .toList(),
      audioDurationSeconds: (json['audioDurationSeconds'] as num?)?.toInt(),
      rereadSessions: (json['rereadSessions'] as List? ?? const [])
          .map(parseDate)
          .whereType<DateTime>()
          .toList(),
      publisher: json['publisher']?.toString(),
      isbn: json['isbn']?.toString(),
      publicationDate:
          DateTime.tryParse(json['publicationDate']?.toString() ?? ''),
      catalogueEditionId: json['catalogueEditionId']?.toString(),
      originalCoverReferenceUrl: json['originalCoverReferenceUrl']?.toString(),
      favorite: json['favorite'] as bool?,
    );
  }

  Book copyWith({
    String? id,
    String? title,
    String? author,
    String? genre,
    String? description,
    ReadingStatus? status,
    double? progress,
    int? pages,
    List<BookFormat>? formats,
    List<BookFile>? files,
    DateTime? addedAt,
    DateTime? lastOpenedAt,
    DateTime? modifiedAt,
    double? rating,
    List<Color>? coverColors,
    List<String>? tropes,
    String? series,
    double? avgRating,
    String? coverImageUrl,
    bool? hasCover,
    DateTime? coverUpdatedAt,
    DateTime? dnfDate,
    String? dnfReason,
    String? dnfNotes,
    bool clearDnf = false,
    ReadingStatus? previousStatus,
    DateTime? deletedAt,
    bool clearDeletedMetadata = false,
    int? ratingOutOf100,
    int? spiceRating,
    String? mood,
    String? recommendation,
    double? purchasePrice,
    String? currency,
    String? acquisitionMethod,
    DateTime? purchaseDate,
    DateTime? startDate,
    DateTime? completionDate,
    int? audioDurationSeconds,
    List<DateTime>? rereadSessions,
    List<DateTime>? rereadCompletions,
    String? publisher,
    String? isbn,
    DateTime? publicationDate,
    String? catalogueEditionId,
    String? originalCoverReferenceUrl,
    bool? favorite,
  }) =>
      Book(
        id: id ?? this.id,
        title: title ?? this.title,
        author: author ?? this.author,
        genre: genre ?? this.genre,
        description: description ?? this.description,
        status: status ?? this.status,
        progress: progress ?? this.progress,
        pages: pages ?? this.pages,
        formats: formats ?? this.formats,
        files: files ?? this.files,
        addedAt: addedAt ?? this.addedAt,
        coverColors: coverColors ?? this.coverColors,
        rating: rating ?? this.rating,
        lastOpenedAt: lastOpenedAt ?? this.lastOpenedAt,
        modifiedAt: modifiedAt ?? this.modifiedAt,
        tropes: tropes ?? this.tropes,
        series: series ?? this.series,
        avgRating: avgRating ?? this.avgRating,
        coverImageUrl: coverImageUrl ?? this.coverImageUrl,
        hasCover: hasCover ?? this.hasCover,
        coverUpdatedAt: coverUpdatedAt ?? this.coverUpdatedAt,
        dnfDate: clearDnf ? null : (dnfDate ?? this.dnfDate),
        dnfReason: clearDnf ? null : (dnfReason ?? this.dnfReason),
        dnfNotes: clearDnf ? null : (dnfNotes ?? this.dnfNotes),
        previousStatus: clearDeletedMetadata
            ? null
            : (previousStatus ?? this.previousStatus),
        deletedAt: clearDeletedMetadata ? null : (deletedAt ?? this.deletedAt),
        ratingOutOf100: ratingOutOf100 ?? this.ratingOutOf100,
        spiceRating: spiceRating ?? this.spiceRating,
        mood: mood ?? this.mood,
        recommendation: recommendation ?? this.recommendation,
        purchasePrice: purchasePrice ?? this.purchasePrice,
        currency: currency ?? this.currency,
        acquisitionMethod: acquisitionMethod ?? this.acquisitionMethod,
        purchaseDate: purchaseDate ?? this.purchaseDate,
        startDate: startDate ?? this.startDate,
        completionDate: completionDate ?? this.completionDate,
        audioDurationSeconds: audioDurationSeconds ?? this.audioDurationSeconds,
        rereadSessions: rereadSessions ?? this.rereadSessions,
        rereadCompletions: rereadCompletions ?? this.rereadCompletions,
        publisher: publisher ?? this.publisher,
        isbn: isbn ?? this.isbn,
        publicationDate: publicationDate ?? this.publicationDate,
        catalogueEditionId: catalogueEditionId ?? this.catalogueEditionId,
        originalCoverReferenceUrl:
            originalCoverReferenceUrl ?? this.originalCoverReferenceUrl,
        favorite: favorite ?? this.favorite,
      );
}
, caseSensitive: false), '')
    .replaceFirst(RegExp(r'\s*:\s*an enemies to lovers romance\s*

String bookEditionKey(String value) =>
    value.toLowerCase().replaceAll(RegExp(r'[^\p{L}\p{N}]', unicode: true), '');

String? bookEditionIdentity(String title, String author) {
  final name = bookEditionTitleKey(title);
  final parts = author.split(',');
  final normalizedAuthor = parts.length == 2
      ? '${parts[1].trim()} ${parts[0].trim()}'
      : author;
  final writer = bookEditionKey(normalizedAuthor);
  if (name.isEmpty ||
      {
        '',
        'unknown',
        'unknownauthor',
        'localfile',
        'anonymous',
        'variousauthors'
      }.contains(writer)) return null;
  return '$name:$writer';
}

String? editionIsbn(String? raw) {
  final digits = (raw ?? '').toUpperCase().replaceAll(RegExp(r'[\s-]'), '');
  if (RegExp(r'^\d{9}[\dX]$').hasMatch(digits)) {
    var sum = 0;
    for (var i = 0; i < 10; i++) {
      sum += (10 - i) * (int.tryParse(digits[i]) ?? 10);
    }
    if (sum % 11 == 0) return '978' + digits.substring(0, 9);
  }
  if (RegExp(r'^97[89]\d{10}$').hasMatch(digits)) {
    var sum = 0;
    for (var i = 0; i < 13; i++) {
      sum += int.parse(digits[i]) * (i.isEven ? 1 : 3);
    }
    if (sum % 10 == 0) return digits.substring(0, 12);
  }
  return null;
}

bool compatibleEditions(Book a, Book b) {
  if (a.id == b.id) return true;
  if (a.series?.trim().isNotEmpty == true &&
      b.series?.trim().isNotEmpty == true &&
      bookEditionKey(a.series!) != bookEditionKey(b.series!)) return false;
  final overlap = a.files.any((x) => b.files.any((y) => x.format == y.format));
  if (!overlap && a.files.isNotEmpty && b.files.isNotEmpty) return true;
  final first = editionIsbn(a.isbn), second = editionIsbn(b.isbn);
  if (first != null && second != null) return first == second;
  return a.catalogueEditionId == null ||
      b.catalogueEditionId == null ||
      a.catalogueEditionId == b.catalogueEditionId;
}

int bookEditionPriority(Book book) {
  if (book.files.any((file) => file.format == BookFileFormat.pdf)) return 3;
  if (book.files.any((file) => file.format == BookFileFormat.epub)) return 2;
  if (book.files.isNotEmpty || book.formats.contains(BookFormat.audiobook)) {
    return 1;
  }
  return 0;
}

/// Presents matching records as one entry while keeping each file's original
/// owner for authenticated reader, playback, and progress requests.
List<Book> groupBookEditions(List<Book> books) {
  final grouped = <String, Book>{};
  final members = <String, List<Book>>{};
  for (final book in books) {
    final identity =
        book.status == ReadingStatus.deleted || book.deletedAt != null
            ? null
            : bookEditionIdentity(book.title, book.author);
    final base = identity ?? 'id:${book.id}';
    var key = base;
    var suffix = 0;
    while (members[key]?.any((prior) => !compatibleEditions(prior, book)) ==
        true) {
      key = '$base#${++suffix}';
    }
    (members[key] ??= []).add(book);
    final current = grouped[key];
    if (current == null) {
      grouped[key] = book;
      continue;
    }
    final primary = bookEditionPriority(book) > bookEditionPriority(current) ||
            (bookEditionPriority(book) == bookEditionPriority(current) &&
                book.id.compareTo(current.id) < 0)
        ? book
        : current;
    final secondary = identical(primary, current) ? book : current;
    final files = <String, BookFile>{
      for (final source in [secondary, primary])
        for (final item in source.files)
          '${item.ownerBookId ?? source.id}:${item.id}:${item.format.name}':
              item.copyWith(ownerBookId: item.ownerBookId ?? source.id),
    };
    final a = secondary.lastOpenedAt?.millisecondsSinceEpoch ?? 0;
    final b = primary.lastOpenedAt?.millisecondsSinceEpoch ?? 0;
    final latest = a > b || (a == b && secondary.progress > primary.progress)
        ? secondary
        : primary;
    grouped[key] = primary.copyWith(
      lastOpenedAt: latest.lastOpenedAt,
      progress: latest.progress,
      status: latest.status,
      rereadSessions:
          ({...primary.rereadSessions, ...secondary.rereadSessions}.toList()
            ..sort()),
      rereadCompletions: ({
        ...primary.rereadCompletions,
        ...secondary.rereadCompletions
      }.toList()
        ..sort()),
      files: files.values.toList(),
      formats: {...primary.formats, ...secondary.formats}.toList(),
      coverImageUrl: primary.effectiveCoverUrl ?? secondary.effectiveCoverUrl,
      pages: primary.pages > 0 ? primary.pages : secondary.pages,
      audioDurationSeconds:
          primary.audioDurationSeconds ?? secondary.audioDurationSeconds,
    );
  }
  return grouped.values.toList();
}

class BookFile {
  final String id;
  final BookFileFormat format;
  final String fileName;
  final int fileSize;
  final String? storageKey;
  final int? durationSeconds;
  final String? ownerBookId;

  const BookFile({
    required this.id,
    required this.format,
    required this.fileName,
    required this.fileSize,
    this.storageKey,
    this.durationSeconds,
    this.ownerBookId,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'format': format.name,
        'fileName': fileName,
        'fileSize': fileSize,
        'storageKey': storageKey,
        'durationSeconds': durationSeconds,
        if (ownerBookId != null) 'ownerBookId': ownerBookId,
      };

  factory BookFile.fromJson(Map<String, dynamic> json) {
    BookFileFormat parseFormat(dynamic val) {
      if (val == null) return BookFileFormat.epub;
      final str = val.toString().toLowerCase();
      if (str.contains('docx')) return BookFileFormat.docx;
      if (str.contains('txt')) return BookFileFormat.txt;
      if (str.contains('pdf')) return BookFileFormat.pdf;
      if (str.contains('epub')) return BookFileFormat.epub;
      if (str.contains('mp3')) return BookFileFormat.mp3;
      if (str.contains('m4b')) return BookFileFormat.m4b;
      if (str.contains('m4a')) return BookFileFormat.m4a;
      return BookFileFormat.epub;
    }

    return BookFile(
      id: json['id']?.toString() ?? '',
      format: parseFormat(json['format'] ?? json['fileFormat']),
      fileName: json['fileName']?.toString() ??
          json['filename']?.toString() ??
          'untitled',
      fileSize: (json['fileSize'] ?? json['fileSizeBytes'] ?? 0) is num
          ? ((json['fileSize'] ?? json['fileSizeBytes'] ?? 0) as num).toInt()
          : 0,
      storageKey: json['storageKey']?.toString(),
      ownerBookId: json['ownerBookId']?.toString(),
      durationSeconds: json['durationSeconds'] is num
          ? (json['durationSeconds'] as num).toInt()
          : null,
    );
  }

  BookFile copyWith({
    String? id,
    BookFileFormat? format,
    String? fileName,
    int? fileSize,
    String? storageKey,
    int? durationSeconds,
    String? ownerBookId,
  }) {
    return BookFile(
      id: id ?? this.id,
      format: format ?? this.format,
      fileName: fileName ?? this.fileName,
      fileSize: fileSize ?? this.fileSize,
      storageKey: storageKey ?? this.storageKey,
      durationSeconds: durationSeconds ?? this.durationSeconds,
      ownerBookId: ownerBookId ?? this.ownerBookId,
    );
  }
}

class Book {
  const Book({
    required this.id,
    required this.title,
    required this.author,
    required this.genre,
    required this.description,
    required this.status,
    required this.progress,
    required this.pages,
    required this.formats,
    required this.addedAt,
    required this.coverColors,
    this.files = const [],
    this.rating,
    this.lastOpenedAt,
    this.modifiedAt,
    this.tropes = const [],
    this.series,
    this.avgRating,
    this.coverImageUrl,
    this.hasCover = false,
    this.coverUpdatedAt,
    this.dnfDate,
    this.dnfReason,
    this.dnfNotes,
    this.previousStatus,
    this.deletedAt,
    this.ratingOutOf100,
    this.spiceRating,
    this.mood,
    this.recommendation,
    this.purchasePrice,
    this.currency,
    this.acquisitionMethod,
    this.purchaseDate,
    this.startDate,
    this.completionDate,
    this.audioDurationSeconds,
    this.rereadSessions = const [],
    this.rereadCompletions = const [],
    this.publisher,
    this.isbn,
    this.publicationDate,
    this.catalogueEditionId,
    this.originalCoverReferenceUrl,
    this.favorite,
  });

  final String id;
  final String title;
  final String author;
  final String genre;
  final String description;
  final ReadingStatus status;
  final double progress; // 0..1
  final int pages;
  final List<BookFormat> formats; // one record, many formats (ebook/audiobook)
  final List<BookFile> files; // attached physical files (pdf, epub, mp3, m4b)
  final DateTime addedAt;
  final DateTime? lastOpenedAt;
  final DateTime? modifiedAt;
  final double? rating;
  final List<Color> coverColors;
  final List<String> tropes;
  final String? series;
  final double? avgRating; // community rating (sample data for now)
  final String? coverImageUrl;
  final bool hasCover;
  final DateTime? coverUpdatedAt;
  final DateTime? dnfDate;
  final String? dnfReason;
  final String? dnfNotes;
  final ReadingStatus? previousStatus;
  final DateTime? deletedAt;

  // Additional metadata fields (Features.md Module 7 & Table 2.1)
  final int? ratingOutOf100;
  final int? spiceRating;
  final String? mood;
  final String? recommendation;
  final double? purchasePrice;
  final String? currency;
  final String? acquisitionMethod;
  final DateTime? purchaseDate;
  final DateTime? startDate;
  final DateTime? completionDate;
  final int? audioDurationSeconds;
  final List<DateTime> rereadSessions;
  final List<DateTime> rereadCompletions;
  final String? publisher;
  final String? isbn;
  final DateTime? publicationDate;
  final String? catalogueEditionId;
  final String? originalCoverReferenceUrl;
  final bool? favorite;

  bool get isFavorite =>
      favorite ?? ((rating ?? 0) >= 4 || status == ReadingStatus.completed);

  String? get effectiveCoverUrl {
    // If book explicitly has no cover and no cover URL provided, return null for styled fallback
    if (!hasCover && (coverImageUrl == null || coverImageUrl!.trim().isEmpty)) {
      return null;
    }

    String? url = coverImageUrl;
    if ((url == null || url.trim().isEmpty) && hasCover && id.isNotEmpty) {
      url = '/api/v1/books/$id/cover';
    }

    if (url != null && url.trim().isNotEmpty) {
      final trimmed = url.trim();
      if (trimmed.startsWith('data:')) {
        return trimmed;
      }
      if (coverUpdatedAt != null) {
        final separator = trimmed.contains('?') ? '&' : '?';
        return '$trimmed${separator}v=${coverUpdatedAt!.millisecondsSinceEpoch}';
      }
      return trimmed;
    }

    return null;
  }

  static const trashRetention = Duration(days: 30);

  DateTime? get trashExpiresAt => deletedAt?.add(trashRetention);

  bool isTrashExpired(DateTime now) =>
      status == ReadingStatus.deleted &&
      (trashExpiresAt?.isAfter(now) == false);

  bool hasRecord(String recordId) =>
      id == recordId || files.any((f) => f.ownerBookId == recordId);
  bool belongsToShelf(Set<String> records) =>
      records.contains(id) ||
      files
          .any((f) => f.ownerBookId != null && records.contains(f.ownerBookId));

  int get currentPage => progress >= 1
      ? pages
      : (pages <= 0 ? 0 : (pages * progress).round().clamp(0, pages - 1));

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'author': author,
        'genre': genre,
        'description': description,
        'status': status.name,
        'progress': progress,
        'pages': pages,
        'formats': formats.map((f) => f.name).toList(),
        'files': files.map((f) => f.toJson()).toList(),
        'addedAt': addedAt.toIso8601String(),
        'lastOpenedAt': lastOpenedAt?.toIso8601String(),
        'updatedAt': modifiedAt?.toIso8601String(),
        'rating': rating,
        'coverColors': coverColors.map((c) => c.toARGB32()).toList(),
        'tropes': tropes,
        'series': series,
        'avgRating': avgRating,
        if (coverImageUrl != null) 'coverImageUrl': coverImageUrl,
        'hasCover': hasCover,
        if (coverUpdatedAt != null)
          'coverUpdatedAt': coverUpdatedAt!.toIso8601String(),
        if (dnfDate != null) 'dnfDate': dnfDate!.toIso8601String(),
        if (dnfReason != null) 'dnfReason': dnfReason,
        if (dnfNotes != null) 'dnfNotes': dnfNotes,
        if (previousStatus != null) 'previousStatus': previousStatus!.name,
        if (deletedAt != null) 'deletedAt': deletedAt!.toIso8601String(),
        if (ratingOutOf100 != null) 'ratingOutOf100': ratingOutOf100,
        if (spiceRating != null) 'spiceRating': spiceRating,
        if (mood != null) 'mood': mood,
        if (recommendation != null) 'recommendation': recommendation,
        if (purchasePrice != null) 'purchasePrice': purchasePrice,
        if (currency != null) 'currency': currency,
        if (acquisitionMethod != null) 'acquisitionMethod': acquisitionMethod,
        if (purchaseDate != null)
          'purchaseDate': purchaseDate!.toIso8601String(),
        if (startDate != null) 'startDate': startDate!.toIso8601String(),
        if (audioDurationSeconds != null)
          'audioDurationSeconds': audioDurationSeconds,
        if (rereadSessions.isNotEmpty)
          'rereadSessions':
              rereadSessions.map((d) => d.toUtc().toIso8601String()).toList(),
        if (rereadCompletions.isNotEmpty)
          'rereadCompletions': rereadCompletions
              .map((date) => date.toUtc().toIso8601String())
              .toList(),
        if (completionDate != null)
          'completionDate': completionDate!.toIso8601String(),
        if (publisher != null) 'publisher': publisher,
        if (isbn != null) 'isbn': isbn,
        if (publicationDate != null)
          'publicationDate':
              publicationDate!.toIso8601String().split('T').first,
        if (catalogueEditionId != null)
          'catalogueEditionId': catalogueEditionId,
        if (originalCoverReferenceUrl != null)
          'originalCoverReferenceUrl': originalCoverReferenceUrl,
        if (favorite != null) 'favorite': favorite,
      };

  factory Book.fromJson(Map<String, dynamic> json) {
    ReadingStatus parseStatus(dynamic val) {
      if (val == null) return ReadingStatus.wantToRead;
      final str = val.toString().toLowerCase();
      if (str.contains('delete')) return ReadingStatus.deleted;
      if (str.contains('currently') || str.contains('reading')) {
        return ReadingStatus.currentlyReading;
      }
      if (str.contains('completed')) return ReadingStatus.completed;
      if (str.contains('hold')) return ReadingStatus.onHold;
      if (str.contains('dnf')) return ReadingStatus.dnf;
      return ReadingStatus.wantToRead;
    }

    ReadingStatus? parseNullableStatus(dynamic val) {
      if (val == null) return null;
      return parseStatus(val);
    }

    List<BookFormat> parseFormats(dynamic val) {
      if (val is List && val.isNotEmpty) {
        return val
            .map((f) => f.toString().toLowerCase().contains('audio')
                ? BookFormat.audiobook
                : BookFormat.ebook)
            .toList();
      }
      return const [BookFormat.ebook];
    }

    List<BookFile> parseFiles(dynamic val) {
      if (val is List && val.isNotEmpty) {
        return val
            .whereType<Map<String, dynamic>>()
            .map((f) => BookFile.fromJson(f))
            .toList();
      }
      return const [];
    }

    List<Color> parseColors(dynamic val) {
      if (val is List && val.isNotEmpty) {
        return val
            .map((c) => Color(int.tryParse(c.toString()) ?? 0xFF9482E6))
            .toList();
      }
      return const [Color(0xFF6B4A5E), Color(0xFF2A1A26)];
    }

    List<String> parseTropes(dynamic val) {
      if (val is List) {
        return val.map((t) => t.toString()).toList();
      }
      if (val is String && val.trim().isNotEmpty) {
        return val
            .split(',')
            .map((t) => t.trim())
            .where((t) => t.isNotEmpty)
            .toList();
      }
      return const [];
    }

    DateTime? parseDate(dynamic val) {
      if (val == null) return null;
      final str = val.toString().trim();
      if (str.isEmpty) return null;
      return DateTime.tryParse(str);
    }

    final bool hasCover = json['hasCover'] == true ||
        (json['coverStorageKey'] != null &&
            json['coverStorageKey'].toString().isNotEmpty) ||
        (json['coverUrl'] != null &&
            json['coverUrl'].toString().trim().isNotEmpty);

    final DateTime? coverUpdatedAt = json['coverUpdatedAt'] != null
        ? DateTime.tryParse(json['coverUpdatedAt'].toString())
        : (json['cover_updated_at'] != null
            ? DateTime.tryParse(json['cover_updated_at'].toString())
            : null);

    return Book(
      id: json['id']?.toString() ?? '',
      title: json['title']?.toString() ?? 'Untitled',
      author: json['author']?.toString() ??
          json['publisher']?.toString() ??
          'Unknown Author',
      genre: json['genre']?.toString() ?? 'Fiction',
      description: readableMetadata(json['description']?.toString() ?? ''),
      status: parseStatus(json['status'] ?? json['readingStatus']),
      progress: (json['progress'] is num
              ? (json['progress'] as num).toDouble()
              : (json['progressPercentage'] is num
                  ? ((json['progressPercentage'] as num) / 100.0)
                  : 0.0))
          .clamp(0.0, 1.0),
      pages:
          int.tryParse((json['pages'] ?? json['totalPages']).toString()) ?? 0,
      formats: parseFormats(json['formats']),
      files: parseFiles(json['files']),
      addedAt: json['addedAt'] != null
          ? DateTime.tryParse(json['addedAt'].toString()) ?? DateTime.now()
          : (json['createdAt'] != null
              ? DateTime.tryParse(json['createdAt'].toString()) ??
                  DateTime.now()
              : DateTime.now()),
      modifiedAt: DateTime.tryParse(json['updatedAt']?.toString() ?? ''),
      lastOpenedAt: json['lastOpenedAt'] != null
          ? DateTime.tryParse(json['lastOpenedAt'].toString())
          : null,
      rating:
          json['rating'] != null ? (json['rating'] as num).toDouble() : null,
      coverColors: parseColors(json['coverColors']),
      tropes: parseTropes(json['tropes']),
      series: json['series']?.toString(),
      avgRating: json['avgRating'] != null
          ? (json['avgRating'] as num).toDouble()
          : null,
      hasCover: hasCover,
      coverUpdatedAt: coverUpdatedAt,
      coverImageUrl: json['coverUrl']?.toString() ??
          json['coverImageUrl']?.toString() ??
          json['cover_image_url']?.toString() ??
          (hasCover ? '/api/v1/books/${json['id']}/cover' : null),
      dnfDate: json['dnfDate'] != null
          ? DateTime.tryParse(json['dnfDate'].toString())
          : (json['dnfAt'] != null
              ? DateTime.tryParse(json['dnfAt'].toString())
              : null),
      dnfReason: json['dnfReason']?.toString(),
      dnfNotes: json['dnfNotes']?.toString(),
      previousStatus: parseNullableStatus(
          json['previousStatus'] ?? json['previousReadingStatus']),
      deletedAt: json['deletedAt'] != null
          ? DateTime.tryParse(json['deletedAt'].toString())
          : null,
      ratingOutOf100: json['ratingOutOf100'] is num
          ? (json['ratingOutOf100'] as num).toInt()
          : null,
      spiceRating: json['spiceRating'] is num
          ? (json['spiceRating'] as num).toInt()
          : null,
      mood: json['mood']?.toString(),
      recommendation: json['recommendation']?.toString(),
      purchasePrice: json['purchasePrice'] is num
          ? (json['purchasePrice'] as num).toDouble()
          : null,
      currency: json['currency']?.toString() ?? 'INR',
      acquisitionMethod: json['acquisitionMethod']?.toString(),
      purchaseDate: parseDate(json['purchaseDate']),
      startDate: parseDate(json['startDate'] ?? json['startedAt']),
      completionDate: parseDate(json['completionDate'] ?? json['completedAt']),
      rereadCompletions: (json['rereadCompletions'] as List? ?? const [])
          .map(parseDate)
          .whereType<DateTime>()
          .toList(),
      audioDurationSeconds: (json['audioDurationSeconds'] as num?)?.toInt(),
      rereadSessions: (json['rereadSessions'] as List? ?? const [])
          .map(parseDate)
          .whereType<DateTime>()
          .toList(),
      publisher: json['publisher']?.toString(),
      isbn: json['isbn']?.toString(),
      publicationDate:
          DateTime.tryParse(json['publicationDate']?.toString() ?? ''),
      catalogueEditionId: json['catalogueEditionId']?.toString(),
      originalCoverReferenceUrl: json['originalCoverReferenceUrl']?.toString(),
      favorite: json['favorite'] as bool?,
    );
  }

  Book copyWith({
    String? id,
    String? title,
    String? author,
    String? genre,
    String? description,
    ReadingStatus? status,
    double? progress,
    int? pages,
    List<BookFormat>? formats,
    List<BookFile>? files,
    DateTime? addedAt,
    DateTime? lastOpenedAt,
    DateTime? modifiedAt,
    double? rating,
    List<Color>? coverColors,
    List<String>? tropes,
    String? series,
    double? avgRating,
    String? coverImageUrl,
    bool? hasCover,
    DateTime? coverUpdatedAt,
    DateTime? dnfDate,
    String? dnfReason,
    String? dnfNotes,
    bool clearDnf = false,
    ReadingStatus? previousStatus,
    DateTime? deletedAt,
    bool clearDeletedMetadata = false,
    int? ratingOutOf100,
    int? spiceRating,
    String? mood,
    String? recommendation,
    double? purchasePrice,
    String? currency,
    String? acquisitionMethod,
    DateTime? purchaseDate,
    DateTime? startDate,
    DateTime? completionDate,
    int? audioDurationSeconds,
    List<DateTime>? rereadSessions,
    List<DateTime>? rereadCompletions,
    String? publisher,
    String? isbn,
    DateTime? publicationDate,
    String? catalogueEditionId,
    String? originalCoverReferenceUrl,
    bool? favorite,
  }) =>
      Book(
        id: id ?? this.id,
        title: title ?? this.title,
        author: author ?? this.author,
        genre: genre ?? this.genre,
        description: description ?? this.description,
        status: status ?? this.status,
        progress: progress ?? this.progress,
        pages: pages ?? this.pages,
        formats: formats ?? this.formats,
        files: files ?? this.files,
        addedAt: addedAt ?? this.addedAt,
        coverColors: coverColors ?? this.coverColors,
        rating: rating ?? this.rating,
        lastOpenedAt: lastOpenedAt ?? this.lastOpenedAt,
        modifiedAt: modifiedAt ?? this.modifiedAt,
        tropes: tropes ?? this.tropes,
        series: series ?? this.series,
        avgRating: avgRating ?? this.avgRating,
        coverImageUrl: coverImageUrl ?? this.coverImageUrl,
        hasCover: hasCover ?? this.hasCover,
        coverUpdatedAt: coverUpdatedAt ?? this.coverUpdatedAt,
        dnfDate: clearDnf ? null : (dnfDate ?? this.dnfDate),
        dnfReason: clearDnf ? null : (dnfReason ?? this.dnfReason),
        dnfNotes: clearDnf ? null : (dnfNotes ?? this.dnfNotes),
        previousStatus: clearDeletedMetadata
            ? null
            : (previousStatus ?? this.previousStatus),
        deletedAt: clearDeletedMetadata ? null : (deletedAt ?? this.deletedAt),
        ratingOutOf100: ratingOutOf100 ?? this.ratingOutOf100,
        spiceRating: spiceRating ?? this.spiceRating,
        mood: mood ?? this.mood,
        recommendation: recommendation ?? this.recommendation,
        purchasePrice: purchasePrice ?? this.purchasePrice,
        currency: currency ?? this.currency,
        acquisitionMethod: acquisitionMethod ?? this.acquisitionMethod,
        purchaseDate: purchaseDate ?? this.purchaseDate,
        startDate: startDate ?? this.startDate,
        completionDate: completionDate ?? this.completionDate,
        audioDurationSeconds: audioDurationSeconds ?? this.audioDurationSeconds,
        rereadSessions: rereadSessions ?? this.rereadSessions,
        rereadCompletions: rereadCompletions ?? this.rereadCompletions,
        publisher: publisher ?? this.publisher,
        isbn: isbn ?? this.isbn,
        publicationDate: publicationDate ?? this.publicationDate,
        catalogueEditionId: catalogueEditionId ?? this.catalogueEditionId,
        originalCoverReferenceUrl:
            originalCoverReferenceUrl ?? this.originalCoverReferenceUrl,
        favorite: favorite ?? this.favorite,
      );
}
,
        caseSensitive: false), '')
    .trim()
    .replaceFirst(RegExp(r'^the\s+', caseSensitive: false), ''));

String bookEditionKey(String value) =>
    value.toLowerCase().replaceAll(RegExp(r'[^\p{L}\p{N}]', unicode: true), '');

String? bookEditionIdentity(String title, String author) {
  final name = bookEditionTitleKey(title);
  final parts = author.split(',');
  final normalizedAuthor = parts.length == 2
      ? '${parts[1].trim()} ${parts[0].trim()}'
      : author;
  final writer = bookEditionKey(normalizedAuthor);
  if (name.isEmpty ||
      {
        '',
        'unknown',
        'unknownauthor',
        'localfile',
        'anonymous',
        'variousauthors'
      }.contains(writer)) return null;
  return '$name:$writer';
}

String? editionIsbn(String? raw) {
  final digits = (raw ?? '').toUpperCase().replaceAll(RegExp(r'[\s-]'), '');
  if (RegExp(r'^\d{9}[\dX]$').hasMatch(digits)) {
    var sum = 0;
    for (var i = 0; i < 10; i++) {
      sum += (10 - i) * (int.tryParse(digits[i]) ?? 10);
    }
    if (sum % 11 == 0) return '978' + digits.substring(0, 9);
  }
  if (RegExp(r'^97[89]\d{10}$').hasMatch(digits)) {
    var sum = 0;
    for (var i = 0; i < 13; i++) {
      sum += int.parse(digits[i]) * (i.isEven ? 1 : 3);
    }
    if (sum % 10 == 0) return digits.substring(0, 12);
  }
  return null;
}

bool compatibleEditions(Book a, Book b) {
  if (a.id == b.id) return true;
  if (a.series?.trim().isNotEmpty == true &&
      b.series?.trim().isNotEmpty == true &&
      bookEditionKey(a.series!) != bookEditionKey(b.series!)) return false;
  final overlap = a.files.any((x) => b.files.any((y) => x.format == y.format));
  if (!overlap && a.files.isNotEmpty && b.files.isNotEmpty) return true;
  final first = editionIsbn(a.isbn), second = editionIsbn(b.isbn);
  if (first != null && second != null) return first == second;
  return a.catalogueEditionId == null ||
      b.catalogueEditionId == null ||
      a.catalogueEditionId == b.catalogueEditionId;
}

int bookEditionPriority(Book book) {
  if (book.files.any((file) => file.format == BookFileFormat.pdf)) return 3;
  if (book.files.any((file) => file.format == BookFileFormat.epub)) return 2;
  if (book.files.isNotEmpty || book.formats.contains(BookFormat.audiobook)) {
    return 1;
  }
  return 0;
}

/// Presents matching records as one entry while keeping each file's original
/// owner for authenticated reader, playback, and progress requests.
List<Book> groupBookEditions(List<Book> books) {
  final grouped = <String, Book>{};
  final members = <String, List<Book>>{};
  for (final book in books) {
    final identity =
        book.status == ReadingStatus.deleted || book.deletedAt != null
            ? null
            : bookEditionIdentity(book.title, book.author);
    final base = identity ?? 'id:${book.id}';
    var key = base;
    var suffix = 0;
    while (members[key]?.any((prior) => !compatibleEditions(prior, book)) ==
        true) {
      key = '$base#${++suffix}';
    }
    (members[key] ??= []).add(book);
    final current = grouped[key];
    if (current == null) {
      grouped[key] = book;
      continue;
    }
    final primary = bookEditionPriority(book) > bookEditionPriority(current) ||
            (bookEditionPriority(book) == bookEditionPriority(current) &&
                book.id.compareTo(current.id) < 0)
        ? book
        : current;
    final secondary = identical(primary, current) ? book : current;
    final files = <String, BookFile>{
      for (final source in [secondary, primary])
        for (final item in source.files)
          '${item.ownerBookId ?? source.id}:${item.id}:${item.format.name}':
              item.copyWith(ownerBookId: item.ownerBookId ?? source.id),
    };
    final a = secondary.lastOpenedAt?.millisecondsSinceEpoch ?? 0;
    final b = primary.lastOpenedAt?.millisecondsSinceEpoch ?? 0;
    final latest = a > b || (a == b && secondary.progress > primary.progress)
        ? secondary
        : primary;
    grouped[key] = primary.copyWith(
      lastOpenedAt: latest.lastOpenedAt,
      progress: latest.progress,
      status: latest.status,
      rereadSessions:
          ({...primary.rereadSessions, ...secondary.rereadSessions}.toList()
            ..sort()),
      rereadCompletions: ({
        ...primary.rereadCompletions,
        ...secondary.rereadCompletions
      }.toList()
        ..sort()),
      files: files.values.toList(),
      formats: {...primary.formats, ...secondary.formats}.toList(),
      coverImageUrl: primary.effectiveCoverUrl ?? secondary.effectiveCoverUrl,
      pages: primary.pages > 0 ? primary.pages : secondary.pages,
      audioDurationSeconds:
          primary.audioDurationSeconds ?? secondary.audioDurationSeconds,
    );
  }
  return grouped.values.toList();
}

class BookFile {
  final String id;
  final BookFileFormat format;
  final String fileName;
  final int fileSize;
  final String? storageKey;
  final int? durationSeconds;
  final String? ownerBookId;

  const BookFile({
    required this.id,
    required this.format,
    required this.fileName,
    required this.fileSize,
    this.storageKey,
    this.durationSeconds,
    this.ownerBookId,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'format': format.name,
        'fileName': fileName,
        'fileSize': fileSize,
        'storageKey': storageKey,
        'durationSeconds': durationSeconds,
        if (ownerBookId != null) 'ownerBookId': ownerBookId,
      };

  factory BookFile.fromJson(Map<String, dynamic> json) {
    BookFileFormat parseFormat(dynamic val) {
      if (val == null) return BookFileFormat.epub;
      final str = val.toString().toLowerCase();
      if (str.contains('docx')) return BookFileFormat.docx;
      if (str.contains('txt')) return BookFileFormat.txt;
      if (str.contains('pdf')) return BookFileFormat.pdf;
      if (str.contains('epub')) return BookFileFormat.epub;
      if (str.contains('mp3')) return BookFileFormat.mp3;
      if (str.contains('m4b')) return BookFileFormat.m4b;
      if (str.contains('m4a')) return BookFileFormat.m4a;
      return BookFileFormat.epub;
    }

    return BookFile(
      id: json['id']?.toString() ?? '',
      format: parseFormat(json['format'] ?? json['fileFormat']),
      fileName: json['fileName']?.toString() ??
          json['filename']?.toString() ??
          'untitled',
      fileSize: (json['fileSize'] ?? json['fileSizeBytes'] ?? 0) is num
          ? ((json['fileSize'] ?? json['fileSizeBytes'] ?? 0) as num).toInt()
          : 0,
      storageKey: json['storageKey']?.toString(),
      ownerBookId: json['ownerBookId']?.toString(),
      durationSeconds: json['durationSeconds'] is num
          ? (json['durationSeconds'] as num).toInt()
          : null,
    );
  }

  BookFile copyWith({
    String? id,
    BookFileFormat? format,
    String? fileName,
    int? fileSize,
    String? storageKey,
    int? durationSeconds,
    String? ownerBookId,
  }) {
    return BookFile(
      id: id ?? this.id,
      format: format ?? this.format,
      fileName: fileName ?? this.fileName,
      fileSize: fileSize ?? this.fileSize,
      storageKey: storageKey ?? this.storageKey,
      durationSeconds: durationSeconds ?? this.durationSeconds,
      ownerBookId: ownerBookId ?? this.ownerBookId,
    );
  }
}

class Book {
  const Book({
    required this.id,
    required this.title,
    required this.author,
    required this.genre,
    required this.description,
    required this.status,
    required this.progress,
    required this.pages,
    required this.formats,
    required this.addedAt,
    required this.coverColors,
    this.files = const [],
    this.rating,
    this.lastOpenedAt,
    this.modifiedAt,
    this.tropes = const [],
    this.series,
    this.avgRating,
    this.coverImageUrl,
    this.hasCover = false,
    this.coverUpdatedAt,
    this.dnfDate,
    this.dnfReason,
    this.dnfNotes,
    this.previousStatus,
    this.deletedAt,
    this.ratingOutOf100,
    this.spiceRating,
    this.mood,
    this.recommendation,
    this.purchasePrice,
    this.currency,
    this.acquisitionMethod,
    this.purchaseDate,
    this.startDate,
    this.completionDate,
    this.audioDurationSeconds,
    this.rereadSessions = const [],
    this.rereadCompletions = const [],
    this.publisher,
    this.isbn,
    this.publicationDate,
    this.catalogueEditionId,
    this.originalCoverReferenceUrl,
    this.favorite,
  });

  final String id;
  final String title;
  final String author;
  final String genre;
  final String description;
  final ReadingStatus status;
  final double progress; // 0..1
  final int pages;
  final List<BookFormat> formats; // one record, many formats (ebook/audiobook)
  final List<BookFile> files; // attached physical files (pdf, epub, mp3, m4b)
  final DateTime addedAt;
  final DateTime? lastOpenedAt;
  final DateTime? modifiedAt;
  final double? rating;
  final List<Color> coverColors;
  final List<String> tropes;
  final String? series;
  final double? avgRating; // community rating (sample data for now)
  final String? coverImageUrl;
  final bool hasCover;
  final DateTime? coverUpdatedAt;
  final DateTime? dnfDate;
  final String? dnfReason;
  final String? dnfNotes;
  final ReadingStatus? previousStatus;
  final DateTime? deletedAt;

  // Additional metadata fields (Features.md Module 7 & Table 2.1)
  final int? ratingOutOf100;
  final int? spiceRating;
  final String? mood;
  final String? recommendation;
  final double? purchasePrice;
  final String? currency;
  final String? acquisitionMethod;
  final DateTime? purchaseDate;
  final DateTime? startDate;
  final DateTime? completionDate;
  final int? audioDurationSeconds;
  final List<DateTime> rereadSessions;
  final List<DateTime> rereadCompletions;
  final String? publisher;
  final String? isbn;
  final DateTime? publicationDate;
  final String? catalogueEditionId;
  final String? originalCoverReferenceUrl;
  final bool? favorite;

  bool get isFavorite =>
      favorite ?? ((rating ?? 0) >= 4 || status == ReadingStatus.completed);

  String? get effectiveCoverUrl {
    // If book explicitly has no cover and no cover URL provided, return null for styled fallback
    if (!hasCover && (coverImageUrl == null || coverImageUrl!.trim().isEmpty)) {
      return null;
    }

    String? url = coverImageUrl;
    if ((url == null || url.trim().isEmpty) && hasCover && id.isNotEmpty) {
      url = '/api/v1/books/$id/cover';
    }

    if (url != null && url.trim().isNotEmpty) {
      final trimmed = url.trim();
      if (trimmed.startsWith('data:')) {
        return trimmed;
      }
      if (coverUpdatedAt != null) {
        final separator = trimmed.contains('?') ? '&' : '?';
        return '$trimmed${separator}v=${coverUpdatedAt!.millisecondsSinceEpoch}';
      }
      return trimmed;
    }

    return null;
  }

  static const trashRetention = Duration(days: 30);

  DateTime? get trashExpiresAt => deletedAt?.add(trashRetention);

  bool isTrashExpired(DateTime now) =>
      status == ReadingStatus.deleted &&
      (trashExpiresAt?.isAfter(now) == false);

  bool hasRecord(String recordId) =>
      id == recordId || files.any((f) => f.ownerBookId == recordId);
  bool belongsToShelf(Set<String> records) =>
      records.contains(id) ||
      files
          .any((f) => f.ownerBookId != null && records.contains(f.ownerBookId));

  int get currentPage => progress >= 1
      ? pages
      : (pages <= 0 ? 0 : (pages * progress).round().clamp(0, pages - 1));

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'author': author,
        'genre': genre,
        'description': description,
        'status': status.name,
        'progress': progress,
        'pages': pages,
        'formats': formats.map((f) => f.name).toList(),
        'files': files.map((f) => f.toJson()).toList(),
        'addedAt': addedAt.toIso8601String(),
        'lastOpenedAt': lastOpenedAt?.toIso8601String(),
        'updatedAt': modifiedAt?.toIso8601String(),
        'rating': rating,
        'coverColors': coverColors.map((c) => c.toARGB32()).toList(),
        'tropes': tropes,
        'series': series,
        'avgRating': avgRating,
        if (coverImageUrl != null) 'coverImageUrl': coverImageUrl,
        'hasCover': hasCover,
        if (coverUpdatedAt != null)
          'coverUpdatedAt': coverUpdatedAt!.toIso8601String(),
        if (dnfDate != null) 'dnfDate': dnfDate!.toIso8601String(),
        if (dnfReason != null) 'dnfReason': dnfReason,
        if (dnfNotes != null) 'dnfNotes': dnfNotes,
        if (previousStatus != null) 'previousStatus': previousStatus!.name,
        if (deletedAt != null) 'deletedAt': deletedAt!.toIso8601String(),
        if (ratingOutOf100 != null) 'ratingOutOf100': ratingOutOf100,
        if (spiceRating != null) 'spiceRating': spiceRating,
        if (mood != null) 'mood': mood,
        if (recommendation != null) 'recommendation': recommendation,
        if (purchasePrice != null) 'purchasePrice': purchasePrice,
        if (currency != null) 'currency': currency,
        if (acquisitionMethod != null) 'acquisitionMethod': acquisitionMethod,
        if (purchaseDate != null)
          'purchaseDate': purchaseDate!.toIso8601String(),
        if (startDate != null) 'startDate': startDate!.toIso8601String(),
        if (audioDurationSeconds != null)
          'audioDurationSeconds': audioDurationSeconds,
        if (rereadSessions.isNotEmpty)
          'rereadSessions':
              rereadSessions.map((d) => d.toUtc().toIso8601String()).toList(),
        if (rereadCompletions.isNotEmpty)
          'rereadCompletions': rereadCompletions
              .map((date) => date.toUtc().toIso8601String())
              .toList(),
        if (completionDate != null)
          'completionDate': completionDate!.toIso8601String(),
        if (publisher != null) 'publisher': publisher,
        if (isbn != null) 'isbn': isbn,
        if (publicationDate != null)
          'publicationDate':
              publicationDate!.toIso8601String().split('T').first,
        if (catalogueEditionId != null)
          'catalogueEditionId': catalogueEditionId,
        if (originalCoverReferenceUrl != null)
          'originalCoverReferenceUrl': originalCoverReferenceUrl,
        if (favorite != null) 'favorite': favorite,
      };

  factory Book.fromJson(Map<String, dynamic> json) {
    ReadingStatus parseStatus(dynamic val) {
      if (val == null) return ReadingStatus.wantToRead;
      final str = val.toString().toLowerCase();
      if (str.contains('delete')) return ReadingStatus.deleted;
      if (str.contains('currently') || str.contains('reading')) {
        return ReadingStatus.currentlyReading;
      }
      if (str.contains('completed')) return ReadingStatus.completed;
      if (str.contains('hold')) return ReadingStatus.onHold;
      if (str.contains('dnf')) return ReadingStatus.dnf;
      return ReadingStatus.wantToRead;
    }

    ReadingStatus? parseNullableStatus(dynamic val) {
      if (val == null) return null;
      return parseStatus(val);
    }

    List<BookFormat> parseFormats(dynamic val) {
      if (val is List && val.isNotEmpty) {
        return val
            .map((f) => f.toString().toLowerCase().contains('audio')
                ? BookFormat.audiobook
                : BookFormat.ebook)
            .toList();
      }
      return const [BookFormat.ebook];
    }

    List<BookFile> parseFiles(dynamic val) {
      if (val is List && val.isNotEmpty) {
        return val
            .whereType<Map<String, dynamic>>()
            .map((f) => BookFile.fromJson(f))
            .toList();
      }
      return const [];
    }

    List<Color> parseColors(dynamic val) {
      if (val is List && val.isNotEmpty) {
        return val
            .map((c) => Color(int.tryParse(c.toString()) ?? 0xFF9482E6))
            .toList();
      }
      return const [Color(0xFF6B4A5E), Color(0xFF2A1A26)];
    }

    List<String> parseTropes(dynamic val) {
      if (val is List) {
        return val.map((t) => t.toString()).toList();
      }
      if (val is String && val.trim().isNotEmpty) {
        return val
            .split(',')
            .map((t) => t.trim())
            .where((t) => t.isNotEmpty)
            .toList();
      }
      return const [];
    }

    DateTime? parseDate(dynamic val) {
      if (val == null) return null;
      final str = val.toString().trim();
      if (str.isEmpty) return null;
      return DateTime.tryParse(str);
    }

    final bool hasCover = json['hasCover'] == true ||
        (json['coverStorageKey'] != null &&
            json['coverStorageKey'].toString().isNotEmpty) ||
        (json['coverUrl'] != null &&
            json['coverUrl'].toString().trim().isNotEmpty);

    final DateTime? coverUpdatedAt = json['coverUpdatedAt'] != null
        ? DateTime.tryParse(json['coverUpdatedAt'].toString())
        : (json['cover_updated_at'] != null
            ? DateTime.tryParse(json['cover_updated_at'].toString())
            : null);

    return Book(
      id: json['id']?.toString() ?? '',
      title: json['title']?.toString() ?? 'Untitled',
      author: json['author']?.toString() ??
          json['publisher']?.toString() ??
          'Unknown Author',
      genre: json['genre']?.toString() ?? 'Fiction',
      description: readableMetadata(json['description']?.toString() ?? ''),
      status: parseStatus(json['status'] ?? json['readingStatus']),
      progress: (json['progress'] is num
              ? (json['progress'] as num).toDouble()
              : (json['progressPercentage'] is num
                  ? ((json['progressPercentage'] as num) / 100.0)
                  : 0.0))
          .clamp(0.0, 1.0),
      pages:
          int.tryParse((json['pages'] ?? json['totalPages']).toString()) ?? 0,
      formats: parseFormats(json['formats']),
      files: parseFiles(json['files']),
      addedAt: json['addedAt'] != null
          ? DateTime.tryParse(json['addedAt'].toString()) ?? DateTime.now()
          : (json['createdAt'] != null
              ? DateTime.tryParse(json['createdAt'].toString()) ??
                  DateTime.now()
              : DateTime.now()),
      modifiedAt: DateTime.tryParse(json['updatedAt']?.toString() ?? ''),
      lastOpenedAt: json['lastOpenedAt'] != null
          ? DateTime.tryParse(json['lastOpenedAt'].toString())
          : null,
      rating:
          json['rating'] != null ? (json['rating'] as num).toDouble() : null,
      coverColors: parseColors(json['coverColors']),
      tropes: parseTropes(json['tropes']),
      series: json['series']?.toString(),
      avgRating: json['avgRating'] != null
          ? (json['avgRating'] as num).toDouble()
          : null,
      hasCover: hasCover,
      coverUpdatedAt: coverUpdatedAt,
      coverImageUrl: json['coverUrl']?.toString() ??
          json['coverImageUrl']?.toString() ??
          json['cover_image_url']?.toString() ??
          (hasCover ? '/api/v1/books/${json['id']}/cover' : null),
      dnfDate: json['dnfDate'] != null
          ? DateTime.tryParse(json['dnfDate'].toString())
          : (json['dnfAt'] != null
              ? DateTime.tryParse(json['dnfAt'].toString())
              : null),
      dnfReason: json['dnfReason']?.toString(),
      dnfNotes: json['dnfNotes']?.toString(),
      previousStatus: parseNullableStatus(
          json['previousStatus'] ?? json['previousReadingStatus']),
      deletedAt: json['deletedAt'] != null
          ? DateTime.tryParse(json['deletedAt'].toString())
          : null,
      ratingOutOf100: json['ratingOutOf100'] is num
          ? (json['ratingOutOf100'] as num).toInt()
          : null,
      spiceRating: json['spiceRating'] is num
          ? (json['spiceRating'] as num).toInt()
          : null,
      mood: json['mood']?.toString(),
      recommendation: json['recommendation']?.toString(),
      purchasePrice: json['purchasePrice'] is num
          ? (json['purchasePrice'] as num).toDouble()
          : null,
      currency: json['currency']?.toString() ?? 'INR',
      acquisitionMethod: json['acquisitionMethod']?.toString(),
      purchaseDate: parseDate(json['purchaseDate']),
      startDate: parseDate(json['startDate'] ?? json['startedAt']),
      completionDate: parseDate(json['completionDate'] ?? json['completedAt']),
      rereadCompletions: (json['rereadCompletions'] as List? ?? const [])
          .map(parseDate)
          .whereType<DateTime>()
          .toList(),
      audioDurationSeconds: (json['audioDurationSeconds'] as num?)?.toInt(),
      rereadSessions: (json['rereadSessions'] as List? ?? const [])
          .map(parseDate)
          .whereType<DateTime>()
          .toList(),
      publisher: json['publisher']?.toString(),
      isbn: json['isbn']?.toString(),
      publicationDate:
          DateTime.tryParse(json['publicationDate']?.toString() ?? ''),
      catalogueEditionId: json['catalogueEditionId']?.toString(),
      originalCoverReferenceUrl: json['originalCoverReferenceUrl']?.toString(),
      favorite: json['favorite'] as bool?,
    );
  }

  Book copyWith({
    String? id,
    String? title,
    String? author,
    String? genre,
    String? description,
    ReadingStatus? status,
    double? progress,
    int? pages,
    List<BookFormat>? formats,
    List<BookFile>? files,
    DateTime? addedAt,
    DateTime? lastOpenedAt,
    DateTime? modifiedAt,
    double? rating,
    List<Color>? coverColors,
    List<String>? tropes,
    String? series,
    double? avgRating,
    String? coverImageUrl,
    bool? hasCover,
    DateTime? coverUpdatedAt,
    DateTime? dnfDate,
    String? dnfReason,
    String? dnfNotes,
    bool clearDnf = false,
    ReadingStatus? previousStatus,
    DateTime? deletedAt,
    bool clearDeletedMetadata = false,
    int? ratingOutOf100,
    int? spiceRating,
    String? mood,
    String? recommendation,
    double? purchasePrice,
    String? currency,
    String? acquisitionMethod,
    DateTime? purchaseDate,
    DateTime? startDate,
    DateTime? completionDate,
    int? audioDurationSeconds,
    List<DateTime>? rereadSessions,
    List<DateTime>? rereadCompletions,
    String? publisher,
    String? isbn,
    DateTime? publicationDate,
    String? catalogueEditionId,
    String? originalCoverReferenceUrl,
    bool? favorite,
  }) =>
      Book(
        id: id ?? this.id,
        title: title ?? this.title,
        author: author ?? this.author,
        genre: genre ?? this.genre,
        description: description ?? this.description,
        status: status ?? this.status,
        progress: progress ?? this.progress,
        pages: pages ?? this.pages,
        formats: formats ?? this.formats,
        files: files ?? this.files,
        addedAt: addedAt ?? this.addedAt,
        coverColors: coverColors ?? this.coverColors,
        rating: rating ?? this.rating,
        lastOpenedAt: lastOpenedAt ?? this.lastOpenedAt,
        modifiedAt: modifiedAt ?? this.modifiedAt,
        tropes: tropes ?? this.tropes,
        series: series ?? this.series,
        avgRating: avgRating ?? this.avgRating,
        coverImageUrl: coverImageUrl ?? this.coverImageUrl,
        hasCover: hasCover ?? this.hasCover,
        coverUpdatedAt: coverUpdatedAt ?? this.coverUpdatedAt,
        dnfDate: clearDnf ? null : (dnfDate ?? this.dnfDate),
        dnfReason: clearDnf ? null : (dnfReason ?? this.dnfReason),
        dnfNotes: clearDnf ? null : (dnfNotes ?? this.dnfNotes),
        previousStatus: clearDeletedMetadata
            ? null
            : (previousStatus ?? this.previousStatus),
        deletedAt: clearDeletedMetadata ? null : (deletedAt ?? this.deletedAt),
        ratingOutOf100: ratingOutOf100 ?? this.ratingOutOf100,
        spiceRating: spiceRating ?? this.spiceRating,
        mood: mood ?? this.mood,
        recommendation: recommendation ?? this.recommendation,
        purchasePrice: purchasePrice ?? this.purchasePrice,
        currency: currency ?? this.currency,
        acquisitionMethod: acquisitionMethod ?? this.acquisitionMethod,
        purchaseDate: purchaseDate ?? this.purchaseDate,
        startDate: startDate ?? this.startDate,
        completionDate: completionDate ?? this.completionDate,
        audioDurationSeconds: audioDurationSeconds ?? this.audioDurationSeconds,
        rereadSessions: rereadSessions ?? this.rereadSessions,
        rereadCompletions: rereadCompletions ?? this.rereadCompletions,
        publisher: publisher ?? this.publisher,
        isbn: isbn ?? this.isbn,
        publicationDate: publicationDate ?? this.publicationDate,
        catalogueEditionId: catalogueEditionId ?? this.catalogueEditionId,
        originalCoverReferenceUrl:
            originalCoverReferenceUrl ?? this.originalCoverReferenceUrl,
        favorite: favorite ?? this.favorite,
      );
}
