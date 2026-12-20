import '../../../core/network/api_client.dart';

/// Sends book-linked voice note metadata only. Audio paths and bytes are
/// deliberately excluded from the network contract.
class LocalVoiceNoteApi {
  LocalVoiceNoteApi(this._client);
  final ApiClient _client;

  Future<Map<String, dynamic>> register({
    required String bookId,
    required String clientId,
    required int durationMs,
    String? title,
    String? chapterTitle,
    String? locationType,
    String? locationValue,
    int? pageNumber,
    String? transcript,
  }) async {
    final result = await _client.post('/books/$bookId/voice-notes', body: {
      'clientId': clientId,
      'durationMs': durationMs,
      if (title != null) 'title': title,
      if (chapterTitle != null) 'chapterTitle': chapterTitle,
      if (locationType != null) 'locationType': locationType,
      if (locationValue != null) 'locationValue': locationValue,
      if (pageNumber != null) 'pageNumber': pageNumber,
      if (transcript != null) 'transcript': transcript,
    });
    if (result is! Map<String, dynamic> || result['id'] == null) {
      throw StateError('Invalid voice note registration response.');
    }
    return result;
  }

  Future<void> update(String bookId, String noteId,
      {String? title, String? transcript}) async {
    await _client.patch('/books/$bookId/voice-notes/$noteId', body: {
      if (title != null) 'title': title,
      if (transcript != null) 'transcript': transcript,
    });
  }

  Future<void> delete(String bookId, String noteId) async {
    await _client.delete('/books/$bookId/voice-notes/$noteId');
  }
}
