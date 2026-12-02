import 'package:flutter_test/flutter_test.dart';
import 'package:reading_sanctuary_app/core/account_preferences.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('new accounts see neither legacy data nor another account’s data',
      () async {
    const library = 'sanctuary_local_device_books_v1';
    const progress = 'sanctuary_reader_pos_local_book';
    SharedPreferences.setMockInitialValues({library: 'unowned legacy library'});
    final prefs = await SharedPreferences.getInstance();
    final original = AccountPreferences(prefs, 'account-a');
    final newcomer = AccountPreferences(prefs, 'account-b');
    final signedOut = AccountPreferences(prefs, null);

    await original.setString(library, 'first library');
    await original.setString(progress, 'first position');
    expect(newcomer.getString(library), isNull);
    expect(newcomer.getString(progress), isNull);
    expect(signedOut.getKeys(), isEmpty);

    await newcomer.setString(library, 'second library');
    await original.setString(progress, 'first position updated');
    final backInFirstAccount = AccountPreferences(prefs, 'account-a');
    expect(backInFirstAccount.getString(library), 'first library');
    expect(backInFirstAccount.getString(progress), 'first position updated');
    expect(newcomer.getKeys(), {library});
    expect(newcomer.getString(library), 'second library');
    expect(prefs.getString(library), 'unowned legacy library');
  });
}
