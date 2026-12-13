class AuthorItem {
  final String author;
  final int bookCount;
  final int completedCount;
  final int readingMinutes;

  const AuthorItem({
    required this.author,
    required this.bookCount,
    required this.completedCount,
    required this.readingMinutes,
  });

  factory AuthorItem.fromJson(Map<String, dynamic> json) {
    final completed =
        ((json['completedCount'] ?? json['booksCompleted']) as num?)?.toInt() ??
            0;
    final count =
        ((json['bookCount'] ?? json['booksCompleted']) as num?)?.toInt() ??
            completed;
    return AuthorItem(
      author: json['author']?.toString() ?? 'Unknown',
      bookCount: count,
      completedCount: completed,
      readingMinutes: (json['readingMinutes'] as num?)?.toInt() ?? 0,
    );
  }
}

class AuthorAnalyticsResponse {
  final int totalAuthors;
  final List<AuthorItem> topAuthors;

  const AuthorAnalyticsResponse({
    required this.totalAuthors,
    required this.topAuthors,
  });

  factory AuthorAnalyticsResponse.fromJson(Map<String, dynamic> json) {
    final rawList =
        (json['topAuthors'] ?? json['authors']) as List<dynamic>? ?? [];
    final items = rawList
        .whereType<Map<String, dynamic>>()
        .map(AuthorItem.fromJson)
        .toList();
    return AuthorAnalyticsResponse(
      totalAuthors:
          (json['totalAuthors'] as num?)?.toInt() ?? items.length,
      topAuthors: items,
    );
  }
}
