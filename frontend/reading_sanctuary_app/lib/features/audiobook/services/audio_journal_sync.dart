import '../../../core/account_preferences.dart';
import '../../../core/network/api_client.dart';
import '../data/datasources/audiobook_local_datasource.dart';
import '../data/models/audiobook_bookmark.dart';
import '../data/models/listening_event.dart';

class AudioJournalSync {
  AudioJournalSync(this.owner, this.db, this.active);
  final AccountPreferences owner;
  final AudiobookLocalDatasource db;
  final bool Function() active;
  String prefix(String book) => 'audio.journal.v1.$book.';
  Future<void> changed(String book, String id, bool deleted) async {
    final stamp = DateTime.now().toUtc().toIso8601String();
    await owner.setString(prefix(book) + id, deleted ? '-$stamp' : '+$stamp');
  }

  Future<void> exchange(ApiClient client, String book, String remote) async {
    final path = '/books/$remote/local-audio-progress/journal';
    final base = prefix(book);
    final tracks = db.getTracksForBook(book);
    final pending = <Map<String, dynamic>>[];
    final versions = <String, String>{};
    void check() {
      if (!active()) throw StateError('Account changed');
    }

    String? version(String id, DateTime date) {
      final value =
          owner.getString(base + id) ?? '+${date.toUtc().toIso8601String()}';
      if (!value.startsWith('+')) return null;
      versions[id] = value;
      return value.substring(1);
    }

    for (final b in db.getBookmarks(book)) {
      final stamp = version(b.id, b.createdAt);
      if (stamp == null) continue;
      final track = b.trackId == null
          ? tracks.elementAtOrNull(b.trackIndex)
          : tracks.where((t) => t.id == b.trackId).firstOrNull;
      if (track?.sha256Fingerprint == null) continue;
      pending.add({
        'kind': 'bookmark',
        'id': b.id,
        'changedAt': stamp,
        'deleted': false,
        'createdAt': b.createdAt.toUtc().toIso8601String(),
        'trackSha256': track!.sha256Fingerprint,
        'positionMs': b.positionMs,
        'title': b.title,
        'note': b.note,
        'category': b.category,
        'favorite': b.isFavorite
      });
    }
    for (final s in db.getSessionsForBook(book)) {
      final stamp = version(s.id, s.endedAt ?? s.startedAt);
      if (stamp == null) continue;
      pending.add({
        'kind': 'session',
        'id': s.id,
        'changedAt': stamp,
        'deleted': false,
        'favorite': false,
        'createdAt': s.startedAt.toUtc().toIso8601String(),
        'endedAt': s.endedAt?.toUtc().toIso8601String(),
        'listenedMs': s.actualListeningMs
      });
    }
    for (final key in owner.getKeys().where((k) => k.startsWith(base))) {
      final value = owner.getString(key)!;
      if (!value.startsWith('-')) continue;
      final id = key.substring(base.length);
      versions[id] = value;
      pending.add({
        'kind': 'bookmark',
        'id': id,
        'changedAt': value.substring(1),
        'deleted': true,
        'favorite': false,
        'createdAt': value.substring(1)
      });
    }
    for (var i = 0; i < pending.length; i += 50) {
      check();
      final batch = pending.skip(i).take(50).toList();
      await client.put(path, body: {'entries': batch});
      for (final item in batch) {
        check();
        final id = item['id'] as String;
        final current = owner.getString(base + id);
        if (current == null || current == versions[id])
          await owner.setString(base + id, item['changedAt'] as String);
      }
    }
    String? cursor;
    while (true) {
      check();
      final rows = await client
          .get(path, queryParameters: {if (cursor != null) 'after': cursor});
      if (rows is! List) throw FormatException('Invalid journal');
      for (final row in rows) {
        check();
        final id = row['id'] as String;
        final key = base + id;
        final current = owner.getString(key);
        if (current != null &&
            (current.startsWith('+') || current.startsWith('-'))) continue;
        final stamp = row['changedAt'] as String;
        if (current == stamp) continue;
        final date = DateTime.parse(row['createdAt'] as String).toLocal();
        if (row['deleted'] == true) {
          await db.deleteBookmark(book, id, fromCloud: true);
        } else if (row['kind'] == 'session') {
          await db.recordSession(
              ListeningSession(
                  id: id,
                  audiobookId: book,
                  startedAt: date,
                  endedAt: DateTime.tryParse(row['endedAt'] as String? ?? '')
                      ?.toLocal(),
                  actualListeningMs: row['listenedMs'] as int),
              fromCloud: true);
        } else {
          final index = tracks
              .indexWhere((t) => t.sha256Fingerprint == row['trackSha256']);
          if (index < 0) continue;
          await db.saveBookmark(
              AudiobookBookmark(
                  id: id,
                  audiobookId: book,
                  trackIndex: index,
                  trackId: tracks[index].id,
                  positionMs: row['positionMs'] as int,
                  createdAt: date,
                  title: row['title'] as String? ?? 'Bookmark',
                  note: row['note'] as String?,
                  category: row['category'] as String? ?? 'note',
                  isFavorite: row['favorite'] == true),
              fromCloud: true);
        }
        if (owner.getString(key) == current) await owner.setString(key, stamp);
      }
      if (rows.length < 100) break;
      final next = rows.last['id'] as String;
      if (next == cursor) throw FormatException('Non-advancing journal cursor');
      cursor = next;
    }
  }
}
