String playableAudioMime(String? filename, String original) {
  final extension = filename?.split('.').last.toLowerCase();
  return switch (extension) {
    'm4a' || 'm4b' => 'audio/mp4',
    'mp3' => 'audio/mpeg',
    'wav' => 'audio/wav',
    'flac' => 'audio/flac',
    'ogg' || 'opus' => 'audio/ogg',
    _ => original,
  };
}
