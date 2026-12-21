import 'dart:convert';
import '../../../shared/models/book.dart' show editionIsbn, bookEditionIdentity;
import 'package:http/http.dart' as http;
import '../../../core/network/api_client.dart';

class DiscoveredCatalogBook {
  final String title;
  final String author;
  final String? isbn;
  final String? publisher;
  final String? publishedDate;
  final String? description;
  final String? coverUrl;
  final String? genre;
  final String? seriesName;
  final double? seriesPosition;
  final int? pageCount;
  final String? language;
  final String? matchReason;
  final bool isVerifiedCatalogue;

  const DiscoveredCatalogBook({
    required this.title,
    required this.author,
    this.isbn,
    this.publisher,
    this.publishedDate,
    this.description,
    this.coverUrl,
    this.genre,
    this.seriesName,
    this.seriesPosition,
    this.pageCount,
    this.language,
    this.matchReason,
    this.isVerifiedCatalogue = true,
  });

  factory DiscoveredCatalogBook.fromMap(Map<String, dynamic> m) {
    var cover = m['coverUrl']?.toString();
    if (cover != null && cover.startsWith('http://')) {
      cover = cover.replaceFirst('http://', 'https://');
    }
    return DiscoveredCatalogBook(
      title: m['title']?.toString() ?? '',
      author: m['author']?.toString() ?? 'Unknown Author',
      isbn: m['isbn']?.toString(),
      publisher: m['publisher']?.toString(),
      publishedDate: m['publishedDate']?.toString(),
      description: m['description']?.toString(),
      coverUrl: cover,
      genre: m['genre']?.toString(),
      seriesName: m['seriesName']?.toString(),
      seriesPosition: (m['seriesPosition'] as num?)?.toDouble(),
      pageCount: (m['pageCount'] as num?)?.toInt(),
      language: m['language']?.toString(),
      matchReason: m['matchReason']?.toString(),
      isVerifiedCatalogue: true,
    );
  }
}

class SeriesEntryItem {
  final String title;
  final String author;
  final String? isbn;
  final String entryType;
  final double? seriesPosition;
  final int publicationOrder;
  final int recommendedOrder;
  final int chronologicalOrder;
  final String? publicationDate;
  final String? coverUrl;
  final bool isUpcoming;

  const SeriesEntryItem({
    required this.title,
    required this.author,
    this.isbn,
    required this.entryType,
    this.seriesPosition,
    required this.publicationOrder,
    required this.recommendedOrder,
    required this.chronologicalOrder,
    this.publicationDate,
    this.coverUrl,
    this.isUpcoming = false,
  });

  factory SeriesEntryItem.fromJson(Map<String, dynamic> j) => SeriesEntryItem(
        title: j['title']?.toString() ?? '',
        author: j['author']?.toString() ?? '',
        isbn: j['isbn']?.toString(),
        entryType:
            j['entryType']?.toString() ?? j['entry_type']?.toString() ?? 'MAIN',
        seriesPosition:
            ((j['seriesPosition'] ?? j['series_position']) as num?)?.toDouble(),
        publicationOrder:
            ((j['publicationOrder'] ?? j['publication_order']) as num?)
                    ?.toInt() ??
                0,
        recommendedOrder:
            ((j['recommendedOrder'] ?? j['recommended_order']) as num?)
                    ?.toInt() ??
                0,
        chronologicalOrder:
            ((j['chronologicalOrder'] ?? j['chronological_order']) as num?)
                    ?.toInt() ??
                0,
        publicationDate:
            (j['publicationDate'] ?? j['publication_date'])?.toString(),
        coverUrl: (j['coverUrl'] ?? j['cover_url'])?.toString(),
        isUpcoming: (j['isUpcoming'] ?? j['is_upcoming']) == true,
      );
}

class SeriesResolutionResult {
  final bool belongsToSeries;
  final String seriesName;
  final String primaryAuthor;
  final String status;
  final List<SeriesEntryItem> entries;

  const SeriesResolutionResult({
    required this.belongsToSeries,
    required this.seriesName,
    required this.primaryAuthor,
    required this.status,
    required this.entries,
  });
}

class AiDiscoverService {
  final ApiClient? apiClient;
  final http.Client _http;

  AiDiscoverService({this.apiClient, http.Client? httpClient})
      : _http = httpClient ?? http.Client();

  static const _aiModes = {
    'NATURAL',
    'SIMILAR',
    'THEME_MOOD',
    'GENRE_TROPE',
  };

  /// Queries AI Gateway (for natural description, similarity, mood, trope)
  /// verified against catalogue records, or direct Google Books + Open Library
  /// for Title/Author and ISBN searches. Throws on catalogue/network failure.
  Future<List<DiscoveredCatalogBook>> searchCatalogue({
    required String query,
    String mode = 'TITLE_AUTHOR',
    String? language,
    bool spoilerFree = true,
    bool includeNovellas = true,
    String seriesPreference = 'ANY',
    List<String> ownedTitles = const [],
    int maxResults = 24,
  }) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return const [];

    // Route semantic/similarity/mood/natural queries through Railway Gemini AI Gateway
    final client = apiClient;
    if (client != null && _aiModes.contains(mode)) {
      final token = client.tokenProvider();
      if (token != null && token.isNotEmpty) {
        try {
          final res =
              await client.post('/ai-gateway/discover/recommend', body: {
            'query': trimmed,
            'mode': mode,
            'spoilerFree': spoilerFree,
            'includeNovellas': includeNovellas,
            'seriesPreference': seriesPreference,
            if (ownedTitles.isNotEmpty)
              'ownedTitles': ownedTitles.take(20).toList(),
          });
          if (res is Map<String, dynamic> && res['books'] is List) {
            final parsed = (res['books'] as List)
                .whereType<Map<String, dynamic>>()
                .map(DiscoveredCatalogBook.fromMap)
                .where((b) => b.title.isNotEmpty)
                .toList();
            if (parsed.isNotEmpty) return parsed;
          }
        } catch (e) {
          // If AI gateway returned an explicit error and direct catalogue also fails,
          // surface the error below rather than returning an empty list.
        }
      }
    }

    final queryCode = trimmed
        .replaceFirst(
            RegExp(r'^ISBN(?:-1[03])?[: ]*', caseSensitive: false), '')
        .replaceAll(RegExp(r'[\s-]'), '')
        .toUpperCase();
    final requested = mode == 'ISBN' ? editionIsbn(queryCode) : null;
    if (mode == 'ISBN' && requested == null)
      throw const FormatException('Enter a valid ISBN-10 or ISBN-13.');
    final formattedQuery = switch (mode) {
      'ISBN' => 'isbn:$queryCode',
      'AUTHOR' => 'inauthor:$trimmed',
      'GENRE_TROPE' => 'subject:$trimmed',
      _ => trimmed,
    };
    final langParam = (language != null && language.isNotEmpty)
        ? '&langRestrict=${Uri.encodeQueryComponent(language)}'
        : '';

    final uri = Uri.parse(
      'https://www.googleapis.com/books/v1/volumes?q=${Uri.encodeQueryComponent(formattedQuery)}&maxResults=${maxResults.clamp(1, 40)}&printType=books$langParam',
    );

    final resp = await _http.get(uri).timeout(const Duration(seconds: 12));
    if (resp.statusCode != 200) {
      throw StateError(
          'Catalogue search failed (HTTP ${resp.statusCode}). Please retry.');
    }

    final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
    final items = (decoded['items'] as List?) ?? const [];
    final seen = <String>{};
    final results = <DiscoveredCatalogBook>[];
    for (final raw in items) {
      if (raw is! Map) continue;
      final info = (raw['volumeInfo'] as Map?) ?? const {};
      final title = info['title']?.toString().trim() ?? '';
      if (title.isEmpty) continue;
      final authors = (info['authors'] as List?)
              ?.map((e) => e.toString())
              .where((e) => e.isNotEmpty)
              .toList() ??
          const ['Unknown Author'];
      final identifiers = (info['industryIdentifiers'] as List?) ?? const [];
      String? isbn;
      for (final idObj in identifiers) {
        if (idObj is Map && idObj['identifier'] != null) {
          final candidate = idObj['identifier'].toString();
          final key = editionIsbn(candidate);
          if (key == null || (requested != null && key != requested)) continue;
          isbn = candidate;
          if (idObj['type'] == 'ISBN_13') break;
        }
      }
      if (requested != null && isbn == null) continue;
      final identity = bookEditionIdentity(title, authors.join(', '));
      final edition = editionIsbn(isbn);
      final key = edition != null
          ? 'isbn:$edition'
          : identity == null
              ? null
              : jsonEncode([
                  identity,
                  info['subtitle'],
                  info['publisher'],
                  info['publishedDate'],
                  info['language'],
                  info['pageCount']
                ]);
      if (key != null && !seen.add(key)) continue;
      final imageLinks = (info['imageLinks'] as Map?) ?? const {};
      var cover =
          (imageLinks['thumbnail'] ?? imageLinks['smallThumbnail'])?.toString();
      if (cover != null && cover.startsWith('http://')) {
        cover = cover.replaceFirst('http://', 'https://');
      }
      final cats = (info['categories'] as List?) ?? const [];
      results.add(DiscoveredCatalogBook(
        title: title,
        author: authors.join(', '),
        isbn: isbn,
        publisher: info['publisher']?.toString(),
        publishedDate: info['publishedDate']?.toString(),
        description: info['description']?.toString(),
        coverUrl: cover,
        genre: cats.isNotEmpty ? cats.first.toString() : null,
        pageCount: (info['pageCount'] as num?)?.toInt(),
        language: info['language']?.toString(),
      ));
    }
    return results;
  }

  /// Calls the Railway Gemini + verified catalogue series identification endpoint.
  Future<SeriesResolutionResult?> identifySeries({
    required String title,
    required String author,
    String? isbn,
    bool persist = true,
  }) async {
    final client = apiClient;
    if (client != null) {
      try {
        final res = await client.post('/ai-gateway/series/identify', body: {
          'title': title,
          'author': author,
          'isbn': isbn,
          'persist': persist,
        });
        if (res is Map<String, dynamic> && res['seriesJson'] != null) {
          final parsed =
              jsonDecode(res['seriesJson'].toString()) as Map<String, dynamic>;
          final entriesRaw = (parsed['entries'] as List?) ?? const [];
          return SeriesResolutionResult(
            belongsToSeries: parsed['belongsToSeries'] == true,
            seriesName: parsed['seriesName']?.toString() ?? title,
            primaryAuthor: parsed['primaryAuthor']?.toString() ?? author,
            status: parsed['status']?.toString() ?? 'ONGOING',
            entries: [
              for (final e in entriesRaw)
                if (e is Map<String, dynamic>) SeriesEntryItem.fromJson(e),
            ],
          );
        }
      } catch (_) {}
    }

    // Read persisted series details fallback
    if (client != null) {
      try {
        final res = await client.get(
          '/series/details?name=${Uri.encodeQueryComponent(title)}&author=${Uri.encodeQueryComponent(author)}',
        );
        if (res is Map<String, dynamic> && res['found'] == true) {
          final meta = (res['series'] as Map?) ?? const {};
          final entriesRaw = (res['entries'] as List?) ?? const [];
          return SeriesResolutionResult(
            belongsToSeries: true,
            seriesName: meta['series_name']?.toString() ?? title,
            primaryAuthor: meta['primary_author']?.toString() ?? author,
            status: meta['status']?.toString() ?? 'ONGOING',
            entries: [
              for (final e in entriesRaw)
                if (e is Map<String, dynamic>) SeriesEntryItem.fromJson(e),
            ],
          );
        }
      } catch (_) {}
    }
    return null;
  }

  Future<bool> followTarget({
    required String followType,
    required String targetKey,
    required String displayName,
    bool notifyReleases = true,
  }) async {
    final client = apiClient;
    if (client == null) return false;
    try {
      await client.post('/series/follows', body: {
        'followType': followType,
        'targetKey': targetKey,
        'displayName': displayName,
        'notifyReleases': notifyReleases,
      });
      return true;
    } catch (_) {
      return false;
    }
  }
}
