import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:reading_sanctuary_app/core/account_preferences.dart';
import 'package:reading_sanctuary_app/features/audiobook/services/audio_outbox.dart';

void main() {
  late AccountPreferences owner;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    owner = AccountPreferences(await SharedPreferences.getInstance(), 'first');
  });
  test('failed registration survives reopening and is isolated by account',
      () async {
    final offline = AudioOutbox(
        owner, (id, kind) async => throw StateError('offline'), () => true);
    await offline.mark('track.1', 'metadata');
    await offline.flush();
    offline.close();
    final other =
        AccountPreferences(await SharedPreferences.getInstance(), 'second');
    expect(other.getKeys(), isEmpty);
    final sent = <String>[];
    final retry = AudioOutbox(
        AccountPreferences(await SharedPreferences.getInstance(), 'first'),
        (id, kind) async {
      sent.add('$kind/$id');
    }, () => true);
    await retry.flush();
    retry.close();
    expect(sent, ['metadata/track.1']);
    expect(owner.getKeys(), isEmpty);
  });
  test('acknowledging an earlier revision cannot drop a later seek', () async {
    final gate = Completer<void>();
    var active = true;
    var calls = 0;
    final queue = AudioOutbox(owner, (id, kind) async {
      calls++;
      await gate.future;
    }, () => active);
    await queue.mark('a', 'progress');
    final pending = queue.flush();
    await queue.mark('a', 'progress');
    gate.complete();
    await pending;
    active = false;
    await queue.flush();
    expect(calls, 1);
    expect(owner.getKeys(), hasLength(1));
    active = true;
    await queue.flush();
    expect(calls, 2);
    expect(owner.getKeys(), isEmpty);
    queue.close();
  });
}
