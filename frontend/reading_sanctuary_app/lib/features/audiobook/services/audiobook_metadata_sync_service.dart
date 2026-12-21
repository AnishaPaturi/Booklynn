import '../../../core/network/api_client.dart';
import '../data/models/audiobook.dart';
import '../data/models/audio_track.dart';

/// Registers local audio identities without transmitting paths or media bytes.
class AudiobookMetadataSyncService {
  AudiobookMetadataSyncService(this._client);
  final ApiClient _client;

  Future<String> register(Audiobook book, List<AudioTrack> tracks, {
    String? existingBookId,
  }) async {
    final token = _client.tokenProvider();
    if (token == null || token.isEmpty) throw StateError('Sign in to sync.');
    if (book.deletedAt != null) throw StateError('Cannot register a deleted audiobook.');
    final hashes = <String>{};
    for (final track in tracks) {
      final hash = track.sha256Fingerprint?.toLowerCase();
      if (hash == null || hash.length != 64 ||
          RegExp('[^a-f0-9]').hasMatch(hash)) {
        throw StateError('Every audio track needs a valid fingerprint.');
      }
      hashes.add(hash);
    }
    if (hashes.isEmpty) throw StateError('No audio tracks to register.');
    String? remoteId = existingBookId;
    for (final hash in hashes) {
      if (_client.tokenProvider() != token) throw StateError('Account changed.');
      final result = await _client.post('/books/local-fingerprints', body: {
        'sha256': hash,
        if (remoteId != null) 'existingBookId': remoteId,
        if (remoteId == null) 'book': {
          'title': book.title,
          'author': book.author,
          'publisher': book.author,
          if (book.description != null) 'description': book.description,
          'audioDurationSeconds': book.totalDurationMs ~/ 1000,
        },
      });
      if (_client.tokenProvider() != token) throw StateError('Account changed.');
      if (result is! Map || result['id'] == null) {
        throw StateError('Invalid audiobook metadata response.');
      }
      final returnedId = result['id'].toString();
      if (remoteId != null && returnedId != remoteId) {
        throw StateError('Audiobook identity conflict.');
      }
      remoteId = returnedId;
    }
    return remoteId!;
  }
}
