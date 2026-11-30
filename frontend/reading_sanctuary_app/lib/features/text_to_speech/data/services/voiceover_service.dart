import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/services.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:xml/xml.dart';

class VoiceoverService {
  static const _channel = MethodChannel('reading_sanctuary/voiceover');
  static const maxScriptLength = 24000;

  Future<List<Map<String, dynamic>>> voices() async {
    final entries = await _channel.invokeListMethod<Map>('voices') ?? [];
    return entries.map((entry) => Map<String, dynamic>.from(entry)).toList();
  }

  Future<void> cancel() => _channel.invokeMethod<void>('cancel');

  Future<Uint8List> render(
    String text, {
    required String? voice,
    required double pitch,
    required double speed,
  }) async {
    final path = await _channel.invokeMethod<String>('render', {
      'text': text,
      'voice': voice,
      'pitch': pitch,
      'speed': speed,
    });
    if (path == null) throw const FormatException('No narration was produced.');
    final file = File(path);
    try {
      return await file.readAsBytes();
    } finally {
      await file.delete();
    }
  }

  Future<String> importScript(String extension, Uint8List bytes,
      {int characterLimit = maxScriptLength}) async {
    if (extension == 'txt') return utf8.decode(bytes);
    if (extension == 'docx') {
      final archive = ZipDecoder().decodeBytes(bytes);
      final document = archive.findFile('word/document.xml');
      if (document == null || document.size > 8 * 1024 * 1024) {
        throw const FormatException('Could not open the Word script.');
      }
      final xml = XmlDocument.parse(utf8.decode(document.content));
      return xml.descendants
          .whereType<XmlElement>()
          .where((element) => element.name.local == 'p')
          .map((paragraph) => paragraph.descendants
              .whereType<XmlElement>()
              .where((element) => element.name.local == 't')
              .map((element) => element.innerText)
              .join())
          .join('\n\n');
    }
    await pdfrxFlutterInitialize();
    final pdf = await PdfDocument.openData(bytes);
    try {
      final pages = <String>[];
      var length = 0;
      for (final page in pdf.pages) {
        final text = (await page.loadText())?.fullText ?? '';
        pages.add(text);
        length += text.length;
        if (length > characterLimit) break;
      }
      return pages.join('\n\n');
    } finally {
      await pdf.dispose();
    }
  }
}

/// Converts Android PCM WAV files to mono at a consistent rate for export.
class VoiceoverWave {
  static const sampleRate = 24000;
  final BytesBuilder _pcm = BytesBuilder(copy: false);

  void add(Uint8List wav, {required double gain, required double pause}) {
    final data = ByteData.sublistView(wav);
    bool signature(int offset, String expected) =>
        offset + expected.length <= wav.length &&
        wav.sublist(offset, offset + expected.length).join(',') ==
            expected.codeUnits.join(',');
    if (!signature(0, 'RIFF') || !signature(8, 'WAVE')) {
      throw const FormatException(
          'The voice returned an unsupported WAV file.');
    }
    int? format;
    var channels = 0;
    var rate = 0;
    var frameSize = 0;
    var bits = 0;
    var audioOffset = 0;
    var audioLength = 0;
    for (var offset = 12; offset + 8 <= wav.length;) {
      final size = data.getUint32(offset + 4, Endian.little);
      final body = offset + 8;
      if (body + size > wav.length) break;
      if (signature(offset, 'fmt ') && size >= 16) {
        format = data.getUint16(body, Endian.little);
        channels = data.getUint16(body + 2, Endian.little);
        rate = data.getUint32(body + 4, Endian.little);
        frameSize = data.getUint16(body + 12, Endian.little);
        bits = data.getUint16(body + 14, Endian.little);
      } else if (signature(offset, 'data')) {
        audioOffset = body;
        audioLength = size;
      }
      offset = body + size + (size.isOdd ? 1 : 0);
    }
    if (format != 1 ||
        bits != 16 ||
        channels < 1 ||
        channels > 2 ||
        rate < 8000 ||
        rate > 192000 ||
        frameSize != 2 * channels ||
        audioLength < frameSize) {
      throw const FormatException(
          'Choose a voice that produces 16-bit PCM audio.');
    }
    final inputFrames = audioLength ~/ frameSize;
    final outputFrames = (inputFrames * sampleRate / rate).round();
    final output = ByteData((outputFrames + (pause * sampleRate).round()) * 2);
    double sample(int frame) {
      var sum = 0;
      final offset = audioOffset + frame * frameSize;
      for (var channel = 0; channel < channels; channel++) {
        sum += data.getInt16(offset + channel * 2, Endian.little);
      }
      return sum / channels;
    }

    for (var frame = 0; frame < outputFrames; frame++) {
      final position = frame * rate / sampleRate;
      final left = position.floor().clamp(0, inputFrames - 1);
      final right = (left + 1).clamp(0, inputFrames - 1);
      final a = sample(left);
      final value = ((a + (sample(right) - a) * (position - left)) * gain)
          .round()
          .clamp(-32768, 32767);
      output.setInt16(frame * 2, value, Endian.little);
    }
    _pcm.add(output.buffer.asUint8List());
  }

  Uint8List build() {
    final output = Uint8List(44 + _pcm.length);
    final header = ByteData.sublistView(output);
    void label(int offset, String text) =>
        output.setRange(offset, offset + text.length, text.codeUnits);
    label(0, 'RIFF');
    header.setUint32(4, output.length - 8, Endian.little);
    label(8, 'WAVEfmt ');
    header.setUint32(16, 16, Endian.little);
    header.setUint16(20, 1, Endian.little);
    header.setUint16(22, 1, Endian.little);
    header.setUint32(24, sampleRate, Endian.little);
    header.setUint32(28, sampleRate * 2, Endian.little);
    header.setUint16(32, 2, Endian.little);
    header.setUint16(34, 16, Endian.little);
    label(36, 'data');
    header.setUint32(40, _pcm.length, Endian.little);
    output.setRange(44, output.length, _pcm.takeBytes());
    return output;
  }
}
