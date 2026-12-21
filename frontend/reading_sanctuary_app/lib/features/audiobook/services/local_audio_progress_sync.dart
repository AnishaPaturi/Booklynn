import '../../../core/account_preferences.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../data/models/audio_track.dart';
import '../data/models/playback_progress.dart';

class LocalAudioProgressSync {
  LocalAudioProgressSync(this._api);
  final ApiClient _api;

  Future<PlaybackProgress?> synchronize(
    AccountPreferences owner,
    PlaybackProgress local,
    List<AudioTrack> tracks, {
    bool upload = false,
    void Function()? acknowledged,
  }) async {
    final token = _api.tokenProvider();
    if (owner.accountId == null || token == null || token.isEmpty) return null;
    if ((await AccountPreferences.getInstance()).accountId != owner.accountId ||
        _api.tokenProvider() != token) return null;
    final cloudId =
        owner.getString('standalone_audio_cloud_id.' + local.audiobookId);
    if (cloudId == null || cloudId.isEmpty) return null;
    final api = _api.boundToCurrentSession();
    final endpoint = '/books/$cloudId/local-audio-progress';
    dynamic result;
    try {
      if (upload) {
        final matches =
            tracks.where((t) => t.id == local.currentTrackId).toList();
        if (matches.length != 1) return null;
        final hash = matches.single.sha256Fingerprint;
        if (hash == null ||
            hash.length != 64 ||
            RegExp('[^a-f0-9]').hasMatch(hash)) return null;
        result = await api.put(endpoint, body: {
          'trackSha256': hash,
          'positionMs': local.positionMs,
          'playbackSpeed': local.playbackSpeed,
          'completed': local.completed,
          'listenedAt': local.lastListenedAt.toUtc().toIso8601String(),
        });
      } else {
        result = await api.get(endpoint);
      }
    } on NotFoundException {
      return null;
    }
    if (_api.tokenProvider() != token ||
        (await AccountPreferences.getInstance()).accountId != owner.accountId)
      return null;
    if (result is! Map) return null;
    final timestamp = DateTime.tryParse(result['listenedAt']?.toString() ?? '');
    if (timestamp == null) return null;
    if (upload &&
        !timestamp.isBefore(
            local.lastListenedAt.subtract(const Duration(milliseconds: 1)))) {
      acknowledged?.call();
    }
    if (!timestamp.isAfter(local.lastListenedAt)) return null;
    final indices = <int>[
      for (var i = 0; i < tracks.length; i++)
        if (tracks[i].sha256Fingerprint != null &&
            tracks[i].sha256Fingerprint == result['trackSha256'])
          i,
    ];
    if (indices.length != 1) return null;
    final index = indices.single;
    final position = result['positionMs'];
    final speed = result['playbackSpeed'];
    if (position is! num ||
        position < 0 ||
        speed is! num ||
        !speed.isFinite ||
        speed < 0.25 ||
        speed > 4) return null;
    final duration = tracks[index].durationMs;
    return local.copyWith(
      currentTrackId: tracks[index].id,
      trackIndex: index,
      positionMs: duration > 0
          ? position.toInt().clamp(0, duration).toInt()
          : position.toInt(),
      playbackSpeed: speed.toDouble(),
      completed: result['completed'] == true,
      lastListenedAt: timestamp,
    );
  }
}
