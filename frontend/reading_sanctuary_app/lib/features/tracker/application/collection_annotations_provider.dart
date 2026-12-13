import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../shared/models/book.dart';
import '../../../shared/services/providers.dart';
import '../../annotations/domain/annotation_type.dart';
import '../../annotations/domain/book_annotation.dart';
import '../../annotations/providers/annotation_providers.dart';
import '../../authentication/presentation/providers/auth_provider.dart';
import 'quotes_highlights_provider.dart';

class HighlightEntry {
  const HighlightEntry({
    required this.id,
    required this.text,
    required this.bookTitle,
    required this.author,
    required this.createdAt,
    required this.color,
    this.bookId,
    this.bookFileId,
    this.pageNumber,
    this.chapterOrLocator,
    this.epubCfi,
    this.noteText,
    this.colorHex,
    this.book,
    this.annotation,
    this.legacyItem,
  });

  final String id;
  final String text;
  final String bookTitle;
  final String author;
  final DateTime createdAt;
  final Color color;
  final String? bookId;
  final String? bookFileId;
  final int? pageNumber;
  final String? chapterOrLocator;
  final String? epubCfi;
  final String? noteText;
  final String? colorHex;
  final Book? book;
  final BookAnnotation? annotation;
  final QuoteOrHighlightItem? legacyItem;

  bool get isSyncedAnnotation => annotation != null;
}

class QuoteEntry {
  const QuoteEntry({
    required this.id,
    required this.text,
    required this.bookTitle,
    required this.author,
    required this.createdAt,
    this.bookId,
    this.bookFileId,
    this.pageNumber,
    this.chapterOrLocator,
    this.noteText,
    this.tags = const [],
    this.book,
    this.annotation,
    this.legacyItem,
  });

  final String id;
  final String text;
  final String bookTitle;
  final String author;
  final DateTime createdAt;
  final String? bookId;
  final String? bookFileId;
  final int? pageNumber;
  final String? chapterOrLocator;
  final String? noteText;
  final List<String> tags;
  final Book? book;
  final BookAnnotation? annotation;
  final QuoteOrHighlightItem? legacyItem;

  bool get isSyncedAnnotation => annotation != null;
}

/// Aggregates synced reader highlights across all owned books + locally queued
/// manual highlights while preserving distinct book/file identity.
final aggregatedHighlightsProvider =
    FutureProvider.autoDispose<List<HighlightEntry>>((ref) async {
  final books = ref.watch(booksProvider).valueOrNull ?? const [];
  final legacy = ref
      .watch(quotesHighlightsProvider)
      .where((item) => !item.isQuote)
      .toList();
  final repo = ref.watch(annotationRepositoryProvider);

  final bookById = {for (final b in books) b.id: b};
  final seenFileIds = <String>{};
  final entries = <HighlightEntry>[];

  for (final book in books) {
    for (final file in book.files) {
      if (file.format.isAudio || file.id.isEmpty || !seenFileIds.add(file.id)) {
        continue;
      }
      try {
        final anns = await repo.getAnnotations(file.id);
        for (final ann in anns) {
          if (ann.type != AnnotationType.highlight) continue;
          final targetBook = bookById[ann.bookId] ?? book;
          entries.add(
            HighlightEntry(
              id: ann.id,
              text: ann.selectedText ?? ann.noteText ?? '',
              bookTitle: targetBook.title,
              author: targetBook.author,
              createdAt: ann.createdAt,
              color: ann.displayColor,
              colorHex: ann.color ?? '#F5E7A8',
              bookId: targetBook.id,
              bookFileId: file.id,
              pageNumber: ann.pageNumber,
              chapterOrLocator: ann.locationData['chapter']?.toString(),
              epubCfi: ann.epubCfi,
              noteText: ann.noteText,
              book: targetBook,
              annotation: ann,
            ),
          );
        }
      } catch (_) {}
    }
  }

  for (final item in legacy) {
    final matched = books
        .where((b) =>
            b.title.toLowerCase() == item.source.toLowerCase() ||
            b.author.toLowerCase() == item.source.toLowerCase())
        .firstOrNull;
    entries.add(
      HighlightEntry(
        id: 'legacy:${item.id}',
        text: item.text,
        bookTitle: matched?.title ?? item.source,
        author: matched?.author ?? '',
        createdAt: item.createdAt,
        color: const Color(0xFFF5E7A8),
        colorHex: '#F5E7A8',
        bookId: matched?.id,
        chapterOrLocator: item.chapter.isEmpty ? null : item.chapter,
        book: matched,
        legacyItem: item,
      ),
    );
  }

  entries.sort((a, b) => b.createdAt.compareTo(a.createdAt));
  return entries;
});

/// Aggregates synced quote annotations via `/annotations/quotes` + manual quotes.
final aggregatedQuotesProvider =
    FutureProvider.autoDispose<List<QuoteEntry>>((ref) async {
  final books = ref.watch(booksProvider).valueOrNull ?? const [];
  final isAuth =
      ref.watch(authNotifierProvider.select((s) => s.isAuthenticated));
  final legacy = ref
      .watch(quotesHighlightsProvider)
      .where((item) => item.isQuote)
      .toList();
  final api = ref.watch(annotationApiProvider);
  final bookById = {for (final b in books) b.id: b};

  final entries = <QuoteEntry>[];
  final seenIds = <String>{};

  if (isAuth) {
    final remoteQuotes = await api.getQuotes();
    for (final q in remoteQuotes) {
      if (!seenIds.add(q.id)) continue;
      final b = bookById[q.bookId];
      final rawTags = q.locationData['tags'];
      final tags = rawTags is List
          ? rawTags.map((e) => e.toString()).toList()
          : const <String>[];
      entries.add(
        QuoteEntry(
          id: q.id,
          text: q.selectedText ?? q.noteText ?? '',
          bookTitle: b?.title ??
              (q.locationData['bookTitle']?.toString() ?? 'Library Book'),
          author: b?.author ?? (q.locationData['author']?.toString() ?? ''),
          createdAt: q.createdAt,
          bookId: q.bookId,
          bookFileId: q.bookFileId,
          pageNumber: q.pageNumber,
          chapterOrLocator: q.locationData['chapter']?.toString(),
          noteText: q.noteText,
          tags: tags,
          book: b,
          annotation: q,
        ),
      );
    }
  }

  for (final item in legacy) {
    final matched = books
        .where((b) =>
            b.title.toLowerCase() == item.source.toLowerCase() ||
            b.author.toLowerCase() == item.source.toLowerCase())
        .firstOrNull;
    entries.add(
      QuoteEntry(
        id: 'legacy:${item.id}',
        text: item.text,
        bookTitle: matched?.title ?? item.source,
        author: matched?.author ?? '',
        createdAt: item.createdAt,
        bookId: matched?.id,
        chapterOrLocator: item.chapter.isEmpty ? null : item.chapter,
        book: matched,
        legacyItem: item,
      ),
    );
  }

  entries.sort((a, b) => b.createdAt.compareTo(a.createdAt));
  return entries;
});

/// Opens the reader to the associated book/location when available, otherwise
/// opens Book Details safely without fabricating page numbers.
void navigateToAnnotationSource(
  BuildContext context, {
  required Book? book,
  String? bookId,
  String? bookFileId,
  int? pageNumber,
}) {
  final targetBookId = book?.id ?? bookId;
  if (targetBookId == null || targetBookId.isEmpty) return;

  final docFile = book?.files
          .where((f) =>
              f.id == bookFileId || (!f.format.isAudio && f.id.isNotEmpty))
          .firstOrNull;

  if (docFile != null && docFile.id.isNotEmpty) {
    final uri = Uri(
      path:
          '/reader/${Uri.encodeComponent(docFile.ownerBookId ?? targetBookId)}/${Uri.encodeComponent(docFile.id)}',
      queryParameters: {
        if (book != null) 'title': book.title,
        'format': docFile.format.label,
        if (pageNumber != null && pageNumber > 0) 'page': '$pageNumber',
      },
    );
    context.push(uri.toString());
    return;
  }

  context.push('/book/${Uri.encodeComponent(targetBookId)}');
}
