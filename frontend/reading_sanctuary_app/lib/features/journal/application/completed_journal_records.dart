import '../../../shared/models/book.dart';

/// A reading completion, independent of the presence of a local book file.
/// Unknown completion dates remain unknown rather than being invented.
class CompletedJournalRecord {
  const CompletedJournalRecord(this.book, this.completedAt);
  final Book book;
  final DateTime? completedAt;

  String get id => '${book.id}:${completedAt?.toUtc().toIso8601String() ?? 'undated'}';
  int? get year => completedAt?.year;
  double? get rating => book.rating;
}

/// Projects existing library history without mutating books or creating
/// duplicate journal records on refresh. Personal notes remain separate.
List<CompletedJournalRecord> completedJournalRecords(Iterable<Book> books) {
  final records = <String, CompletedJournalRecord>{};
  for (final book in books) {
    if (book.status == ReadingStatus.deleted || book.deletedAt != null) continue;
    final dates = <DateTime>[
      if (book.completionDate != null) book.completionDate!,
      ...book.rereadCompletions,
    ];
    if (dates.isEmpty && book.status == ReadingStatus.completed) {
      final record = CompletedJournalRecord(book, null);
      records[record.id] = record;
    }
    for (final date in dates) {
      final record = CompletedJournalRecord(book, date);
      records[record.id] = record;
    }
  }
  return records.values.toList()
    ..sort((a, b) {
      final ad = a.completedAt;
      final bd = b.completedAt;
      if (ad == null && bd != null) return 1;
      if (ad != null && bd == null) return -1;
      final byDate = ad == null || bd == null ? 0 : ad.compareTo(bd);
      return byDate != 0 ? byDate : a.id.compareTo(b.id);
    });
}
