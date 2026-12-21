import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../core/account_preferences.dart';
import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';
import '../../core/network/network_providers.dart';
import '../authentication/presentation/providers/auth_provider.dart';
import '../notifications/notification_service.dart';
import '../reader/presentation/providers/reader_provider.dart'
    show authTokenProvider;

final readingActivityProvider = Provider<ReadingActivityStore?>((ref) {
  ref.watch(authTokenProvider);
  final owner =
      ref.watch(authNotifierProvider.select((state) => state.user?.id));
  if (owner == null ||
      kIsWeb ||
      ![TargetPlatform.android, TargetPlatform.iOS]
          .contains(defaultTargetPlatform)) {
    return null;
  }
  final store = ReadingActivityStore(
    owner,
    ref.read(apiClientProvider).boundToCurrentSession(),
    () => ref.read(authNotifierProvider).user?.id == owner,
    onSynced: () => ref
        .read(notificationsControllerProvider.notifier)
        .notifyReadingSynced(),
  );
  ref.onDispose(store.dispose);
  unawaited(store.sync());
  return store;
});

final activityChangesProvider = StreamProvider.autoDispose<void>((ref) {
  return ref.watch(readingActivityProvider)?.changes ?? const Stream.empty();
});

String activityDate(DateTime value) {
  final local = value.toLocal();
  return '${local.year.toString().padLeft(4, '0')}-'
      '${local.month.toString().padLeft(2, '0')}-'
      '${local.day.toString().padLeft(2, '0')}';
}

String _offset(DateTime value) {
  final minutes = value.timeZoneOffset.inMinutes;
  final absolute = minutes.abs();
  return '${minutes < 0 ? '-' : '+'}'
      '${(absolute ~/ 60).toString().padLeft(2, '0')}:'
      '${(absolute % 60).toString().padLeft(2, '0')}';
}

final _uuidPattern = RegExp(r'^[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}$',
    caseSensitive: false);

class ReadingActivityStore {
  ReadingActivityStore(this._owner, this._api, this._isCurrent,
      {this.onSynced}) {
    _retry = Timer.periodic(const Duration(minutes: 2), (_) => sync());
  }

  static Future<Database>? _opening;
  static const _uuid = Uuid();
  final String _owner;
  final ApiClient _api;
  final bool Function() _isCurrent;
  final Future<void> Function()? onSynced;
  final _changes = StreamController<void>.broadcast();
  Stream<void> get changes => _changes.stream;
  late final Timer _retry;
  bool _syncing = false;
  bool _disposed = false;

  static Future<Database> _open() async {
    final root = await getDatabasesPath();
    return openDatabase('$root/booklynn-reading-activity.db', version: 1,
        onCreate: (db, _) async {
      await db.execute('''
          CREATE TABLE activity (
            owner TEXT NOT NULL, id TEXT NOT NULL, day TEXT NOT NULL,
            kind TEXT NOT NULL, book TEXT NOT NULL, label TEXT NOT NULL,
            stamp TEXT NOT NULL, seconds INTEGER NOT NULL DEFAULT 0,
            zone TEXT NOT NULL, payload TEXT, uploaded INTEGER NOT NULL DEFAULT 0, retry_at INTEGER NOT NULL DEFAULT 0,
            PRIMARY KEY(owner, id))
        ''');
      await db.execute('CREATE INDEX activity_day ON activity(owner, day)');
      await db.execute('''
          CREATE TABLE chapter_ranges (
            owner TEXT NOT NULL, chapter TEXT NOT NULL,
            start_ms INTEGER NOT NULL, end_ms INTEGER NOT NULL)
        ''');
      await db.execute(
          'CREATE INDEX chapter_owner ON chapter_ranges(owner, chapter)');
    });
  }

  Future<Database> get _db => _opening ??= _open().onError((error, stack) {
        _opening = null;
        Error.throwWithStackTrace(
            error ?? StateError('Activity database failed to open'), stack);
      });

  Future<List<Map<String, Object?>>> between(
      DateTime first, DateTime last) async {
    return (await _db).query('activity',
        where: 'owner = ? AND day >= ? AND day <= ?',
        whereArgs: [_owner, activityDate(first), activityDate(last)],
        orderBy: 'day DESC, stamp ASC');
  }

  Future<void> page(
      {required String book,
      required String file,
      required String title,
      required String format,
      required String location,
      required DateTime observed}) async {
    final id =
        jsonEncode([format, book, file, location, activityDate(observed)]);
    final cloud = _uuidPattern.hasMatch(book) && _uuidPattern.hasMatch(file);
    await _insert(
        await _db,
        id,
        format,
        book,
        title,
        observed,
        0,
        cloud
            ? {
                'eventId': _uuid.v4(),
                'bookId': book,
                'fileId': file,
                'format': format,
                'location': location,
                'observedAt': observed.toUtc().toIso8601String(),
                'activeSeconds': 5,
              }
            : null);
    _notify();
  }

  Future<void> time(
      {required String book,
      required String title,
      required bool audio,
      required DateTime from,
      required DateTime to}) async {
    final db = await _db;
    var start = from;
    while (start.isBefore(to)) {
      final midnight = DateTime(start.year, start.month, start.day + 1);
      final end = to.isBefore(midnight) ? to : midnight;
      final seconds = end.difference(start).inSeconds;
      if (seconds > 0) {
        final id = _uuid.v4();
        await _insert(
            db,
            id,
            audio ? 'LISTENING' : 'READING',
            book,
            title,
            start,
            seconds,
            _uuidPattern.hasMatch(book)
                ? {
                    'eventId': id,
                    'bookId': book,
                    'kind': audio ? 'LISTENING' : 'READING',
                    'startedAt': start.toUtc().toIso8601String(),
                    'endedAt': end.toUtc().toIso8601String(),
                    'durationSeconds': seconds,
                  }
                : null);
      }
      start = end;
    }
    _notify();
  }

  Future<void> listen(
      {required String book,
      required String title,
      required String chapter,
      required String chapterTitle,
      required int start,
      required int end,
      required int duration,
      required DateTime observed,
      required String? cloudChapter}) async {
    if (end <= start || duration <= 0) return;
    final db = await _db;
    final key = jsonEncode([book, chapter]);
    final day = activityDate(observed);
    final id = jsonEncode(['CHAPTER', key, day]);
    await db.transaction((txn) async {
      if ((await txn.query('activity',
              columns: ['id'],
              where: 'owner = ? AND id = ?',
              whereArgs: [_owner, id],
              limit: 1))
          .isNotEmpty) return;
      var left = start;
      var right = end;
      final overlaps = await txn.query('chapter_ranges',
          where: 'owner = ? AND chapter = ? AND end_ms >= ? AND start_ms <= ?',
          whereArgs: [_owner, key, left, right]);
      for (final range in overlaps) {
        left = math.min(left, range['start_ms'] as int);
        right = math.max(right, range['end_ms'] as int);
      }
      await txn.delete('chapter_ranges',
          where: 'owner = ? AND chapter = ? AND end_ms >= ? AND start_ms <= ?',
          whereArgs: [_owner, key, start, end]);
      await txn.insert('chapter_ranges',
          {'owner': _owner, 'chapter': key, 'start_ms': left, 'end_ms': right});
      final sum = await txn.rawQuery(
          'SELECT SUM(end_ms - start_ms) AS coverage FROM chapter_ranges WHERE owner = ? AND chapter = ?',
          [_owner, key]);
      final covered = (sum.single['coverage'] as int).clamp(0, duration);
      if (covered * 10 < duration * 9) return;
      final cloud = _uuidPattern.hasMatch(book) &&
          cloudChapter != null &&
          _uuidPattern.hasMatch(cloudChapter);
      await _insert(
          txn,
          id,
          'CHAPTER',
          book,
          '$title · $chapterTitle',
          observed,
          (covered * 100 ~/ duration),
          cloud
              ? {
                  'eventId': _uuid.v4(),
                  'audiobookId': book,
                  'chapterId': cloudChapter,
                  'completedAt': observed.toUtc().toIso8601String(),
                  'coveredContentMillis': covered,
                }
              : null);
      await txn.delete('chapter_ranges',
          where: 'owner = ? AND chapter = ?', whereArgs: [_owner, key]);
    });
    _notify();
  }

  Future<void> _insert(
      DatabaseExecutor db,
      String id,
      String kind,
      String book,
      String label,
      DateTime stamp,
      int seconds,
      Map<String, Object?>? payload) async {
    await db.insert(
        'activity',
        {
          'owner': _owner,
          'id': id,
          'kind': kind,
          'day': activityDate(stamp),
          'book': book,
          'label': label,
          'seconds': seconds,
          'stamp': stamp.toUtc().toIso8601String(),
          'zone': _offset(stamp),
          if (payload != null) 'payload': jsonEncode(payload),
        },
        conflictAlgorithm: ConflictAlgorithm.ignore);
  }

  void _notify() {
    if (!_disposed) _changes.add(null);
  }

  Future<void> pull(DateTime first, DateTime last) async {
    if (_disposed || !_isCurrent()) return;
    final db = await _db;
    for (var offset = 0; !_disposed && _isCurrent(); offset += 250) {
      final result =
          await _api.get('/reading-activity/events', queryParameters: {
        'from': activityDate(first),
        'through': activityDate(last),
        'offset': '$offset',
      });
      if (_disposed || !_isCurrent() || result is! List || result.isEmpty)
        break;
      final batch = db.batch();
      for (final entry in result.cast<Map<String, dynamic>>()) {
        final kind = entry['kind'] as String;
        final book = entry['bookId'] as String;
        final day = entry['day'] as String;
        final id = switch (kind) {
          'PDF' ||
          'EPUB' =>
            jsonEncode([kind, book, entry['fileId'], entry['location'], day]),
          'CHAPTER' => jsonEncode([
              'CHAPTER',
              jsonEncode([book, entry['fileId']]),
              day
            ]),
          _ => entry['eventId'] as String,
        };
        final label = entry['label'] as String?;
        batch.insert(
            'activity',
            {
              'owner': _owner,
              'id': id,
              'day': day,
              'kind': kind,
              'book': book,
              'label': label == null || label.isEmpty ? 'Book' : label,
              'stamp': entry['timestamp'] as String,
              'seconds': (entry['coveragePercent'] ?? entry['seconds']) as int,
              'zone': '+00:00',
              'uploaded': 1,
            },
            conflictAlgorithm: ConflictAlgorithm.ignore);
      }
      final results = await batch.commit();
      if (results.any((value) => value is int && value > 0)) _notify();
      if (result.length < 250) break;
    }
  }

  // A local import may not have a cloud ID until a later registration.
  // Preserve the original owner, event UUID, time and offset during recovery.
  Future<void> _bindPendingReading(Database db) async {
    final prefs = await AccountPreferences.forAccount(_owner);
    final links =
        jsonDecode(prefs.getString('booklynn_cloud_attachments_v1') ?? '{}');
    if (links is! Map || links.isEmpty) return;
    final books = await db.rawQuery(
        "SELECT DISTINCT book FROM activity WHERE owner=? AND uploaded=0 AND payload IS NULL AND kind='READING'",
        [_owner]);
    for (final book in books) {
      final remote = links[book['book']];
      if (remote is! String || !_uuidPattern.hasMatch(remote)) continue;
      final entries = await db.query('activity',
          where:
              "owner=? AND book=? AND uploaded=0 AND payload IS NULL AND kind='READING'",
          whereArgs: [_owner, book['book']],
          limit: 100);
      final updates = db.batch();
      for (final entry in entries) {
        final id = entry['id'] as String;
        final start = DateTime.parse(entry['stamp'] as String).toUtc();
        final seconds = entry['seconds'] as int;
        if (!_uuidPattern.hasMatch(id) || seconds <= 0) continue;
        updates.update(
            'activity',
            {
              'payload': jsonEncode({
                'eventId': id,
                'bookId': remote,
                'kind': 'READING',
                'startedAt': start.toIso8601String(),
                'endedAt':
                    start.add(Duration(seconds: seconds)).toIso8601String(),
                'durationSeconds': seconds,
              })
            },
            where: 'owner=? AND id=? AND payload IS NULL',
            whereArgs: [_owner, id]);
      }
      await updates.commit(noResult: true);
    }
  }

  Future<void> sync() async {
    if (_disposed || _syncing || !_isCurrent()) return;
    _syncing = true;
    try {
      final db = await _db;
      try {
        await _bindPendingReading(db);
      } catch (_) {
        // Already-bound activity can still be sent if the mapping is unavailable.
      }
      if (_disposed || !_isCurrent()) return;
      final rows = await db.query('activity',
          where:
              'owner = ? AND uploaded = 0 AND payload IS NOT NULL AND retry_at <= ?',
          whereArgs: [_owner, DateTime.now().millisecondsSinceEpoch],
          orderBy: 'stamp',
          limit: 100);
      if (rows.isEmpty) return;
      final groups = <String, List<Map<String, Object?>>>{};
      for (final row in rows) {
        (groups[row['zone'] as String] ??= []).add(row);
      }
      for (final group in groups.entries) {
        if (_disposed || !_isCurrent()) return;
        await _upload(db, group.key, group.value);
      }
      if (onSynced != null) {
        unawaited(onSynced!());
      }
    } catch (_) {
      // Leave events pending when connectivity or the server is unavailable.
    } finally {
      _syncing = false;
    }
  }

  Future<void> _upload(
      Database db, String zone, List<Map<String, Object?>> rows) async {
    if (_disposed || !_isCurrent()) return;
    final body = <String, Object?>{'timezone': zone};
    final items = <String, List<Object?>>{};
    for (final row in rows) {
      final key = switch (row['kind']) {
        'PDF' || 'EPUB' => 'pages',
        'CHAPTER' => 'chapters',
        _ => 'sessions',
      };
      (items[key] ??= []).add(jsonDecode(row['payload'] as String));
    }
    body.addAll(items);
    try {
      await _api.post('/reading-activity/sync', body: body);
    } on ApiException catch (error) {
      if (error.statusCode != 400) rethrow;
      if (rows.length > 1) {
        final middle = rows.length ~/ 2;
        await _upload(db, zone, rows.sublist(0, middle));
        await _upload(db, zone, rows.sublist(middle));
      } else {
        await db.update(
            'activity',
            {
              'retry_at': DateTime.now()
                  .add(const Duration(hours: 6))
                  .millisecondsSinceEpoch
            },
            where: 'owner = ? AND id = ?',
            whereArgs: [_owner, rows.single['id']]);
      }
      return;
    }
    final updates = db.batch();
    for (final row in rows) {
      updates.update('activity', {'uploaded': 1},
          where: 'owner = ? AND id = ?', whereArgs: [_owner, row['id']]);
    }
    await updates.commit(noResult: true);
  }

  void dispose() {
    _disposed = true;
    _retry.cancel();
    _changes.close();
  }
}
