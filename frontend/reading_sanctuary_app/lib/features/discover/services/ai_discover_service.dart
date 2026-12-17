import 'dart:convert';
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
  });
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
        entryType: j['entryType']?.toString() ??
            j['entry_type']?.toString() ??
            'MAIN',
        seriesPosition: ((j['seriesPosition'] ?? j['series_position']) as num?)
            ?.toDouble(),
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

  /// Queries Google Books + Open Library with pagination for verified catalogue matches.
  Future<List<DiscoveredCatalogBook>> searchCatalogue({
    required String query,
    String mode = 'TITLE_AUTHOR',
    String? language,
    int maxResults = 24,
  }) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return const [];

    final formattedQuery = switch (mode) {
      'ISBN' => 'isbn:${trimmed.replaceAll(RegExp(r'[^0-9Xx]'), '')}',
      'AUTHOR' => 'inauthor:$trimmed',
      'GENRE_TROPE' => 'subject:$trimmed',
      _ => trimmed,
    };
    final langParam = (language != null && language.isNotEmpty)
        ? '&langRestrict=${Uri.encodeQueryComponent(language)}'
        : '';

    final results = <DiscoveredCatalogBook>[];
    final uri = Uri.parse(
      'https://www.googleapis.com/books/v1/volumes?q=${Uri.encodeQueryComponent(formattedQuery)}&maxResults=${maxResults.clamp(1, 40)}&printType=books$langParam',
    );
    try {
      final resp = await _http.get(uri).timeout(const Duration(seconds: 12));
      if (resp.statusCode == 200) {
        final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
        final items = (decoded['items'] as List?) ?? const [];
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
              isbn = idObj['identifier'].toString();
              if (idObj['type'] == 'ISBN_13') break;
            }
          }
          final imageLinks = (info['imageLinks'] as Map?) ?? const {};
          var cover = (imageLinks['thumbnail'] ?? imageLinks['smallThumbnail'])
              ?.toString();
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
      }
    } catch (_) {}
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
