/// Bridge used by the audiobook playback service to pause document narration
/// when original audiobook playback starts (only one primary session).
typedef PauseNarrationCallback = Future<void> Function();

PauseNarrationCallback? pauseActiveNarration;
