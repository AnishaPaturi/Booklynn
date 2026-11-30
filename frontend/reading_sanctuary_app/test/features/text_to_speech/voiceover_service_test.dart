import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:reading_sanctuary_app/features/text_to_speech/data/services/voiceover_service.dart';

Uint8List pcm16(int rate, List<int> samples) {
  final bytes = Uint8List(44 + samples.length * 2);
  final data = ByteData.sublistView(bytes);
  bytes.setRange(0, 4, 'RIFF'.codeUnits);
  data.setUint32(4, bytes.length - 8, Endian.little);
  bytes.setRange(8, 16, 'WAVEfmt '.codeUnits);
  data.setUint32(16, 16, Endian.little);
  data.setUint16(20, 1, Endian.little);
  data.setUint16(22, 1, Endian.little);
  data.setUint32(24, rate, Endian.little);
  data.setUint32(28, rate * 2, Endian.little);
  data.setUint16(32, 2, Endian.little);
  data.setUint16(34, 16, Endian.little);
  bytes.setRange(36, 40, 'data'.codeUnits);
  data.setUint32(40, samples.length * 2, Endian.little);
  for (var index = 0; index < samples.length; index++) {
    data.setInt16(44 + index * 2, samples[index], Endian.little);
  }
  return bytes;
}

void main() {
  test('export resamples, applies gain, inserts silence and keeps block order',
      () {
    final result = VoiceoverWave()
      ..add(pcm16(12000, [1000, 2000]), gain: 0.5, pause: 2 / 24000)
      ..add(pcm16(24000, [-1000]), gain: 1, pause: 0);
    final output = result.build();
    final data = ByteData.sublistView(output);
    expect(data.getUint32(24, Endian.little), 24000);
    expect(data.getUint32(40, Endian.little), 14);
    expect([
      for (var index = 44; index < output.length; index += 2)
        data.getInt16(index, Endian.little),
    ], [
      500,
      750,
      1000,
      1000,
      0,
      0,
      -1000
    ]);
  });

  test('rejects incompatible audio instead of saving a broken output', () {
    expect(() => VoiceoverWave().add(Uint8List(44), gain: 1, pause: 0),
        throwsFormatException);
  });
}
