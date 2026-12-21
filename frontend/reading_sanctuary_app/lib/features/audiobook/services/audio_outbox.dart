import 'dart:async';
import '../../../core/account_preferences.dart';

/// The local database holds the payload. Each dirty key records one revision,
/// so repeated seeks coalesce and a slow acknowledgement cannot erase a new seek.
class AudioOutbox {
  AudioOutbox(this.owner, this.send, this.active);
  final AccountPreferences owner;
  final Future<void> Function(String id, String kind) send;
  final bool Function() active;
  static const prefix = 'audio.outbox.v1.';
  Timer? _timer;
  bool _running = false;
  bool _again = false;
  bool _closed = false;
  int _delay = 10;
  static int _serial = 0;
  bool get _ready => !_closed && owner.accountId != null && active();

  Future<void> mark(String id, String kind) async {
    if (_closed || owner.accountId == null || id.isEmpty) return;
    final key = '$prefix$kind.$id';
    final revision = '${DateTime.now().microsecondsSinceEpoch}.${_serial++}';
    if (!await owner.setString(key, revision))
      throw StateError('Audio queue write failed');
    if (!_closed && _timer == null) {
      _timer = Timer(const Duration(seconds: 1), flush);
    }
  }

  Future<void> flush() async {
    if (_closed) return;
    _timer?.cancel();
    _timer = null;
    if (_running) {
      _again = true;
      return;
    }
    _running = true;
    try {
      final keys = owner.getKeys().where((k) => k.startsWith(prefix)).toList()
        ..sort();
      for (final key in keys) {
        if (!_ready) break;
        final revision = owner.getString(key);
        final split = key.indexOf('.', prefix.length);
        if (revision == null || split < 0) continue;
        try {
          await send(
              key.substring(split + 1), key.substring(prefix.length, split));
          if (_ready && owner.getString(key) == revision)
            await owner.remove(key);
        } catch (_) {
          // Keep the marker for a later authenticated retry.
        }
      }
    } finally {
      _running = false;
      if (!_closed && owner.getKeys().any((k) => k.startsWith(prefix))) {
        _timer ??= Timer(Duration(seconds: _again ? 1 : _delay), flush);
        _delay = (_delay * 2).clamp(10, 600).toInt();
      } else {
        _delay = 10;
      }
      _again = false;
    }
  }

  void close() {
    _closed = true;
    _timer?.cancel();
  }
}
