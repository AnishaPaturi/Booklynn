import 'package:flutter_test/flutter_test.dart';
import 'package:reading_sanctuary_app/core/account_preferences.dart';

void main() {
  test('relocates audiobook after iOS container changes', () {
    expect(AccountPreferences.relocateMedia(
      '/old/Documents/booklynn-accounts/user1/audiobook-media/book/chapter.mp3',
      'user1', '/new/Support', '/new/Documents'),
      '/new/Documents/booklynn-accounts/user1/audiobook-media/book/chapter.mp3');
  });
  test('never resolves another account audiobook', () {
    expect(() => AccountPreferences.relocateMedia(
      '/old/Documents/booklynn-accounts/user2/audiobook-media/chapter.mp3',
      'user1', '/new/Support', '/new/Documents'), throwsStateError);
  });
  test('preserves Android content URI', () {
    expect(AccountPreferences.relocateMedia(
      'content://media/audio/123', 'user1', '/support', '/docs'),
      'content://media/audio/123');
  });
}
