import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';
import '../../core/account_preferences.dart';
import '../book_discovery/services/local_device_books_service.dart';

typedef MediaEntry = ({String title, String hash, File file});

/// Private on-device snapshots. The system file picker only exports a path-free
/// manifest. Never interpret an external manifest as a list of write targets.
class LocalLibraryRecovery {
  LocalLibraryRecovery(this.owner, this.documents, this.books, this.snapshots);
  final AccountPreferences owner;
  final Directory documents, books, snapshots;
  static const catalog = 'sanctuary_local_device_books_v1';
  static const voices = 'booklynn_voice_recordings_v1';
  static const stores = {
    'sanctuary_audiobooks.json',
    'sanctuary_audio_tracks.json',
    'sanctuary_audio_chapters.json',
    'sanctuary_playback_progress.json',
    'sanctuary_audiobook_bookmarks.json',
    'sanctuary_listening_sessions.json',
    'sanctuary_listening_events.json',
    'sanctuary_audiobook_settings.json',
  };
  static Future<LocalLibraryRecovery> open() async {
    final owner = await AccountPreferences.getInstance();
    final id = owner.accountId;
    if (id == null || !AccountPreferences.isScoped)
      throw StateError('Sign in on this device first.');
    final docs = await getApplicationDocumentsDirectory();
    final support = await getApplicationSupportDirectory();
    return LocalLibraryRecovery(
        owner,
        Directory('${docs.path}/booklynn-accounts/$id'),
        Directory('${support.path}/accounts/$id/booklynn-books'),
        Directory('${support.path}/accounts/$id/snapshots'));
  }

  Future<void> check() async {
    if (owner.accountId == null ||
        (await AccountPreferences.getInstance()).accountId != owner.accountId)
      throw StateError('Account changed.');
  }

  static Future<String> digest(File file) async =>
      (await sha256.bind(file.openRead()).first).toString();
  static bool inside(Directory root, File file) {
    final path = file.absolute.uri.normalizePath();
    return path
            .toString()
            .startsWith(root.absolute.uri.normalizePath().toString()) &&
        !path.pathSegments.any((s) => s == '..' || s.contains('\\'));
  }

  Future<List<MediaEntry>> inventory() async {
    final result = <MediaEntry>[];
    final local = LocalDeviceBooksService(preferences: () async => owner);
    for (final book in await local.getAllStoredLocalBooks()) {
      for (final file in book.files) {
        final key = file.storageKey ?? '';
        final resolved = File(await owner.resolveMediaPath(file.id));
        if (key.startsWith('sha256:') && inside(books, resolved)) {
          result
              .add((title: book.title, hash: key.substring(7), file: resolved));
        }
      }
    }
    final audio = File('${documents.path}/sanctuary_audio_tracks.json');
    if (await audio.exists()) {
      for (final row in jsonDecode(await audio.readAsString()) as List) {
        final file = File(
            await owner.resolveMediaPath(row['filePath'] as String? ?? ''));
        final hash = row['sha256Fingerprint'] as String?;
        if (hash != null &&
            inside(Directory('${documents.path}/audiobook-media'), file)) {
          result.add((
            title: row['title'] as String? ?? 'Audio track',
            hash: hash,
            file: file
          ));
        }
      }
    }
    await check();
    return result;
  }

  Future<void> relink(MediaEntry entry, File source) async {
    if (!inside(books, entry.file) &&
        !inside(Directory('${documents.path}/audiobook-media'), entry.file))
      throw StateError('Invalid media location.');
    await copyMissing(source, entry.file, entry.hash);
  }

  Future<void> copyMissing(File source, File target, String hash) async {
    await check();
    if (await target.exists()) return;
    await target.parent.create(recursive: true);
    final staged = File('${target.path}.${const Uuid().v4()}.partial');
    try {
      await source.copy(staged.path);
      if (await digest(staged) != hash)
        throw StateError('This file does not match the original fingerprint.');
      await check();
      if (!await target.exists()) await staged.rename(target.path);
    } finally {
      if (await staged.exists()) await staged.delete();
    }
  }

  Map<String, Directory> get roots => {
        'books': books,
        'audio': Directory('${documents.path}/audiobook-media'),
        'voice': Directory('${documents.path}/voice-recordings'),
        'stores': documents
      };
  Future<int> backup() async {
    await check();
    final id = const Uuid().v4();
    final folder =
        await Directory('${snapshots.path}/$id').create(recursive: true);
    final entries = <Map<String, String>>[];
    for (final root in roots.entries) {
      if (!await root.value.exists()) continue;
      await for (final item in root.value
          .list(recursive: root.key != 'stores', followLinks: false)) {
        if (item is! File || item.path.endsWith('.partial')) continue;
        final relative = item.path.substring(root.value.path.length + 1);
        if (root.key == 'stores' && !stores.contains(relative)) continue;
        await check();
        final copy = await item.copy('${folder.path}/${entries.length}');
        entries.add(
            {'root': root.key, 'file': relative, 'hash': await digest(copy)});
      }
    }
    await check();
    final index = File('${folder.path}/index.json');
    await index.writeAsString(
        jsonEncode({
          'account': owner.accountId,
          'entries': entries,
          'catalog': owner.getString(catalog),
          'voices': owner.getStringList(voices)
        }),
        flush: true);
    if (!await owner.setString('recovery.latest', id))
      throw StateError('Backup index could not be saved.');
    return entries.length;
  }

  Future<int> cleanOlderBackups() async {
    await check();
    final current = owner.getString('recovery.latest');
    if (current == null || !RegExp(r'^[a-f0-9-]{36}$').hasMatch(current))
      return 0;
    final latest = File('${snapshots.path}/$current/index.json');
    if (!await latest.exists()) return 0;
    final metadata = jsonDecode(await latest.readAsString()) as Map;
    if (metadata['account'] != owner.accountId) return 0;
    var count = 0;
    await for (final dir in snapshots.list(followLinks: false)) {
      if (dir is! Directory) continue;
      final name = dir.path.substring(snapshots.path.length + 1);
      if (name == current || !RegExp(r'^[a-f0-9-]{36}$').hasMatch(name))
        continue;
      final index = File('${dir.path}/index.json');
      if (!await index.exists() ||
          !(await index.lastModified()).isBefore(await latest.lastModified()))
        continue;
      final old = jsonDecode(await index.readAsString()) as Map;
      if (old['account'] != owner.accountId) continue;
      await check();
      if (owner.getString('recovery.latest') != current) break;
      await dir.delete(recursive: true);
      count++;
    }
    return count;
  }

  Future<int> restore() async {
    await check();
    final id = owner.getString('recovery.latest');
    if (id == null || !RegExp(r'^[a-f0-9-]{36}$').hasMatch(id))
      throw StateError('No local backup yet.');
    final folder = Directory('${snapshots.path}/$id');
    final data =
        jsonDecode(await File('${folder.path}/index.json').readAsString())
            as Map;
    if (data['account'] != owner.accountId)
      throw StateError('Backup belongs to another account.');
    final entries = data['entries'] as List;
    var count = 0;
    for (var i = 0; i < entries.length; i++) {
      final row = entries[i] as Map;
      final root = roots[row['root']]!;
      final relative = row['file'] as String;
      final file = File('${root.path}/$relative');
      if (!inside(root, file) ||
          (row['root'] == 'stores' && !stores.contains(relative)))
        throw FormatException('Invalid backup path');
      if (!await file.exists()) {
        await copyMissing(
            File('${folder.path}/$i'), file, row['hash'] as String);
        count++;
      }
    }
    await check();
    if (data['catalog'] != null && owner.getString(catalog) == null)
      await owner.setString(catalog, data['catalog'] as String);
    if (data['voices'] != null && owner.getStringList(voices) == null)
      await owner.setStringList(
          voices, List<String>.from(data['voices'] as List));
    return count;
  }
}
