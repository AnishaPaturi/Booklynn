import 'package:reading_sanctuary_app/features/audiobook/services/browser_audio_mime.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reading_sanctuary_app/core/network/api_config.dart';
import 'package:reading_sanctuary_app/core/widgets/book_cover.dart';

void main() {
  test('browser can label audiobook blobs with absent or generic MIME types',
      () {
    expect(playableAudioMime('Part 1.M4B', ''), 'audio/mp4');
    expect(playableAudioMime('Part 2.m4a', 'video/mp4'), 'audio/mp4');
    expect(
        playableAudioMime('a.mp3', 'application/octet-stream'), 'audio/mpeg');
    expect(playableAudioMime('a.webm', 'audio/webm'), 'audio/webm');
  });
  test('Audio resolves versioned book artwork once and keeps revision', () {
    final expected = '${ApiConfig.baseUrl}/books/123/cover?v=456';
    expect(resolveCoverUrl('/api/v1/books/123/cover?v=456'), expected);
    expect(resolveCoverUrl('/books/123/cover?v=456'), expected);
    expect(resolveCoverUrl(expected), expected);
    expect(isBooklynnCover(expected), isTrue);
  });
  test('Only the configured origin can receive cover authorization', () {
    expect(
        isBooklynnCover('https://covers.openlibrary.org/b/id/1.jpg'), isFalse);
    expect(isBooklynnCover('/private/Documents/cover.jpg'), isFalse);
    expect(isBooklynnCover('https://localhost.evil.example/api/v1/'), isFalse);
  });
}
