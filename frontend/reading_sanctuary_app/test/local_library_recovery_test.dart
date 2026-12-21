import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:reading_sanctuary_app/core/account_preferences.dart';
import 'package:reading_sanctuary_app/features/settings/local_library_recovery.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('container changes retain media suffixes and reject another owner', () {
    String resolve(String path) => AccountPreferences.relocateMedia(
        path, 'reader', '/new/support', '/new/docs');
    expect(resolve('/old/accounts/reader/booklynn-books/a.epub'),
        '/new/support/accounts/reader/booklynn-books/a.epub');
    expect(resolve('/old/booklynn-accounts/reader/audiobook-media/a/b.mp3'),
        '/new/docs/booklynn-accounts/reader/audiobook-media/a/b.mp3');
    expect(() => resolve('/old/accounts/other/booklynn-books/a.epub'),
        throwsStateError);
    expect(() => resolve('/old/accounts/reader/booklynn-books/../a.epub'),
        throwsStateError);
  });
  late Directory root;
  late LocalLibraryRecovery recovery;
  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'sanctuary_auth_token': 'fixture',
      'sanctuary_auth_user': '{"id":"reader"}'
    });
    root = await Directory.systemTemp.createTemp('booklynn-recovery');
    recovery = LocalLibraryRecovery(
        await AccountPreferences.getInstance(),
        Directory('${root.path}/docs'),
        await Directory('${root.path}/books').create(),
        Directory('${root.path}/backup'));
  });
  tearDown(() async {
    await root.delete(recursive: true);
  });
  test('restore repairs missing books and skips newer files', () async {
    final missing =
        await File('${root.path}/books/one.pdf').writeAsString('one');
    final kept = await File('${root.path}/books/two.pdf').writeAsString('two');
    expect(await recovery.backup(), 2);
    await missing.delete();
    await kept.writeAsString('new');
    expect(await recovery.restore(), 1);
    expect(await missing.readAsString(), 'one');
    expect(await kept.readAsString(), 'new');
    expect(await recovery.restore(), 0);
  });
  test('mismatched files, traversal and switched accounts cannot restore',
      () async {
    final target = File('${root.path}/books/one.pdf');
    final source = await File('${root.path}/other').writeAsString('wrong');
    expect(
        LocalLibraryRecovery.inside(
            recovery.books, File('${root.path}/books/../escape')),
        false);
    await expectLater(
        recovery.relink((title: 'One', hash: 'invalid', file: target), source),
        throwsStateError);
    expect(await target.exists(), false);
    await (await SharedPreferences.getInstance())
        .setString('sanctuary_auth_user', '{"id":"other"}');
    await expectLater(recovery.backup(), throwsStateError);
  });
}
