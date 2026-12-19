import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'audio_metadata_result.dart';

typedef ReadAudioRange = Future<Uint8List> Function(int start, int end);

const _tagLimit = 16 * 1024 * 1024;

/// Reads tag ranges without copying the audio payload into memory.
Future<AudioMetadataResult> readBrowserAudioTags(
  ReadAudioRange read,
  int length,
  String filename,
) async {
  final tags = _Tags();
  final extension = filename.split('.').last.toLowerCase();
  try {
    if (extension == 'mp3') {
      final header = await read(0, min(10, length));
      if (header.length == 10 && _code(header, 0, 3) == 'ID3') {
        final size = _sync(header, 6);
        if (size <= _tagLimit && size <= length - 10) {
          _id3(await read(10, 10 + size), header[3], header[5], tags);
        }
      }
      if (length >= 128) {
        final tail = await read(length - 128, length);
        if (_code(tail, 0, 3) == 'TAG') {
          tags.put('Title', _code(tail, 3, 30));
          tags.put('Author', _code(tail, 33, 30));
          tags.put('Album', _code(tail, 63, 30));
          tags.put('Year', _code(tail, 93, 4));
          tags.put('Description', _code(tail, 97, tail[125] == 0 ? 28 : 30));
          if (tail[125] == 0 && tail[126] != 0) {
            tags.put('Track', '${tail[126]}');
          }
        }
      }
    } else if (extension == 'm4a' || extension == 'm4b') {
      for (var offset = 0; offset + 8 <= length;) {
        final header = await read(offset, min(offset + 16, length));
        final atom = _atom(header, 0, length - offset);
        if (atom == null) break;
        if (atom.type == 'moov') {
          if (atom.size <= _tagLimit) {
            final movie = await read(offset + atom.header, offset + atom.size);
            _mp4(movie, tags);
            if (tags.chapters.isEmpty) {
              tags.chapters
                  .addAll(await _quickTimeChapters(movie, read, length));
            }
          }
          break;
        }
        offset += atom.size;
      }
    } else if (const {'ogg', 'oga', 'opus'}.contains(extension)) {
      await _ogg(read, length, tags);
    }
  } on RangeError {
    // Keep tags decoded before a truncated field.
  } on FormatException {
    // Keep tags decoded before an invalid field.
  }
  return tags.result;
}

class _Tags {
  final values = <String, String>{};
  final chapters = <EmbeddedAudioChapter>[];
  Uint8List? image;
  String? mime;
  bool _front = false;

  void put(String key, String value) {
    final text = value.replaceAll('\u0000', '').trim();
    if (text.isNotEmpty) values.putIfAbsent(key, () => text);
  }

  void picture(Uint8List bytes, bool front) {
    if (bytes.length < 8 || (image != null && (_front || !front))) return;
    final type = switch (bytes) {
      [0xff, 0xd8, ...] => 'image/jpeg',
      [0x89, 0x50, 0x4e, 0x47, ...] => 'image/png',
      [0x47, 0x49, 0x46, ...] => 'image/gif',
      _ => null,
    };
    if (type == null) return;
    image = bytes;
    mime = type;
    _front = front;
  }

  AudioMetadataResult get result => AudioMetadataResult(
        chapters: List.unmodifiable(chapters),
        title: values['Title'],
        artist: values['Author'] ?? values['Album artist'] ?? values['Artist'],
        album: values['Album'],
        narrator: values['Narrator'],
        description: values['Description'],
        trackNumber: int.tryParse(values['Track']?.split('/').first ?? ''),
        durationMs: int.tryParse(values['Duration'] ?? ''),
        pictureBytes: image,
        mimeType: mime,
        tags: Map.unmodifiable(values),
      );
}

String _code(Uint8List b, int start, int length) =>
    latin1.decode(Uint8List.sublistView(b, start, start + length));
int _u32(Uint8List b, int start, [Endian endian = Endian.big]) =>
    ByteData.sublistView(b).getUint32(start, endian);
int _sync(Uint8List b, int start) =>
    (b[start] << 21) |
    (b[start + 1] << 14) |
    (b[start + 2] << 7) |
    b[start + 3];

String _id3Text(Uint8List b, int encoding) {
  if (encoding == 0) return latin1.decode(b);
  if (encoding == 3) return utf8.decode(b, allowMalformed: true);
  final little = encoding == 1 && b.length >= 2 && b[0] == 255 && b[1] == 254;
  final bom = b.length >= 2 &&
      ((b[0] == 255 && b[1] == 254) || (b[0] == 254 && b[1] == 255));
  final data = ByteData.sublistView(b);
  return String.fromCharCodes([
    for (var i = bom ? 2 : 0; i + 1 < b.length; i += 2)
      data.getUint16(i, little ? Endian.little : Endian.big),
  ]);
}

(int, int) _terminated(Uint8List bytes, int start, int encoding) {
  final step = encoding == 1 || encoding == 2 ? 2 : 1;
  for (var end = start; end + step <= bytes.length; end += step) {
    if (bytes[end] == 0 && (step == 1 || bytes[end + 1] == 0)) {
      return (end, end + step);
    }
  }
  return (bytes.length, bytes.length);
}

Uint8List _deunsync(Uint8List b) => Uint8List.fromList([
      for (var i = 0; i < b.length; i++)
        if (i == 0 || b[i] != 0 || b[i - 1] != 255) b[i],
    ]);

const _id3Fields = {
  'TIT2': 'Title',
  'TT2': 'Title',
  'TALB': 'Album',
  'TAL': 'Album',
  'TPE1': 'Artist',
  'TP1': 'Artist',
  'TPE2': 'Album artist',
  'TP2': 'Album artist',
  'TCOM': 'Composer',
  'TCM': 'Composer',
  'TRCK': 'Track',
  'TRK': 'Track',
  'TPOS': 'Disc',
  'TCON': 'Genre',
  'TCO': 'Genre',
  'TDRC': 'Year',
  'TYER': 'Year',
  'TYE': 'Year',
  'TPUB': 'Publisher',
  'TLAN': 'Language',
  'TCOP': 'Copyright',
  'TSER': 'Series',
  'TLEN': 'Duration',
};

void _id3(Uint8List data, int version, int flags, _Tags tags,
    {bool chapters = true}) {
  if (version < 2 || version > 4 || (version == 2 && flags & 64 != 0)) return;
  final unsync = flags & 128 != 0;
  if (unsync && version < 4) data = _deunsync(data);
  var pos = 0;
  if (version > 2 && flags & 64 != 0) {
    pos = version == 4 ? _sync(data, 0) : 4 + _u32(data, 0);
  }
  final header = version == 2 ? 6 : 10;
  while (pos + header <= data.length && data[pos] != 0) {
    final id = _code(data, pos, version == 2 ? 3 : 4);
    final size = version == 2
        ? (data[pos + 3] << 16) + (data[pos + 4] << 8) + data[pos + 5]
        : version == 4
            ? _sync(data, pos + 4)
            : _u32(data, pos + 4);
    final format = version == 2 ? 0 : data[pos + 9];
    final start = pos + header;
    pos = start + size;
    if (pos > data.length) break;
    if (size == 0 ||
        (version == 4 && format & 12 != 0) ||
        (version == 3 && format & 192 != 0)) continue;
    final extra = version == 4
        ? (format & 64 != 0 ? 1 : 0) + (format & 1 != 0 ? 4 : 0)
        : (format & 32 != 0 ? 1 : 0);
    if (extra >= size) continue;
    var frame = Uint8List.sublistView(data, start + extra, pos);
    if (version == 4 && (unsync || format & 2 != 0)) frame = _deunsync(frame);
    if (frame.isEmpty) continue;
    final encoding = frame[0];
    final field = _id3Fields[id];
    if (field != null) {
      tags.put(field, _id3Text(Uint8List.sublistView(frame, 1), encoding));
    } else if (chapters && id == 'CHAP') {
      final elementIdEnd = frame.indexOf(0);
      final timing = elementIdEnd + 1;
      if (elementIdEnd < 0 || timing + 16 > frame.length) continue;
      final nested = _Tags();
      _id3(Uint8List.sublistView(frame, timing + 16), version, 0, nested,
          chapters: false);
      final end = _u32(frame, timing + 4);
      tags.chapters.add(EmbeddedAudioChapter(
        _u32(frame, timing),
        title: nested.values['Title'],
        endMs: end == 0xffffffff ? null : end,
      ));
    } else if (id == 'APIC' || id == 'PIC') {
      final typeIndex = id == 'PIC' ? 4 : _terminated(frame, 1, 0).$2;
      if (typeIndex >= frame.length) continue;
      final start = _terminated(frame, typeIndex + 1, encoding).$2;
      tags.picture(Uint8List.sublistView(frame, start), frame[typeIndex] == 3);
    } else if (id == 'COMM' || id == 'COM' || id == 'TXXX' || id == 'TXX') {
      final comment = id == 'COMM' || id == 'COM';
      final start = comment ? 4 : 1;
      if (start >= frame.length) continue;
      final (end, value) = _terminated(frame, start, encoding);
      final key = _id3Text(Uint8List.sublistView(frame, start, end), encoding);
      final text = _id3Text(Uint8List.sublistView(frame, value), encoding);
      final field = _namedFields[key.trim().toUpperCase()];
      if (field != null || comment) tags.put(field ?? 'Description', text);
    }
  }
}

const _namedFields = {
  'TITLE': 'Title',
  'ALBUM': 'Album',
  'ARTIST': 'Artist',
  'AUTHOR': 'Author',
  'ALBUMARTIST': 'Album artist',
  'ALBUM ARTIST': 'Album artist',
  'NARRATOR': 'Narrator',
  'PERFORMER': 'Narrator',
  'READ BY': 'Narrator',
  'DESCRIPTION': 'Description',
  'COMMENT': 'Description',
  'SUMMARY': 'Description',
  'GENRE': 'Genre',
  'DATE': 'Year',
  'YEAR': 'Year',
  'TRACKNUMBER': 'Track',
  'DISCNUMBER': 'Disc',
  'PUBLISHER': 'Publisher',
  'COMPOSER': 'Composer',
  'COPYRIGHT': 'Copyright',
  'LANGUAGE': 'Language',
  'SERIES': 'Series',
  'SERIES-PART': 'Series number',
};

({String type, int size, int header})? _atom(
    Uint8List b, int pos, int available) {
  if (pos + 8 > b.length) return null;
  var size = _u32(b, pos);
  var header = 8;
  if (size == 1) {
    if (pos + 16 > b.length) return null;
    size = _u32(b, pos + 8) * 4294967296 + _u32(b, pos + 12);
    header = 16;
  } else if (size == 0) {
    size = available;
  }
  if (size < header || size > available) return null;
  return (type: _code(b, pos + 4, 4), size: size, header: header);
}

const _mp4Fields = {
  '©nam': 'Title',
  '©ART': 'Artist',
  'aART': 'Album artist',
  '©alb': 'Album',
  '©wrt': 'Composer',
  '©gen': 'Genre',
  '©day': 'Year',
  '©pub': 'Publisher',
  'cprt': 'Copyright',
  '©cpy': 'Copyright',
  'desc': 'Description',
  'ldes': 'Description',
  '©cmt': 'Description',
  '©nrt': 'Narrator',
};

void _mp4(Uint8List b, _Tags tags, {bool items = false, int depth = 0}) {
  if (depth > 8) return;
  for (var offset = 0; offset + 8 <= b.length;) {
    final atom = _atom(b, offset, b.length - offset);
    if (atom == null) break;
    final start = offset + atom.header;
    offset += atom.size;
    if (atom.type == 'mvhd') {
      final payload = Uint8List.sublistView(b, start, offset);
      if (payload.length >= 20 && payload[0] == 0) {
        final scale = _u32(payload, 12);
        final duration = _u32(payload, 16);
        if (scale > 0 && duration > 0 && duration != 0xffffffff) {
          tags.put('Duration', '${(duration * 1000 / scale).round()}');
        }
      } else if (payload.length >= 32 && payload[0] == 1) {
        final scale = _u32(payload, 20);
        final high = _u32(payload, 24);
        final low = _u32(payload, 28);
        if (scale > 0 && high <= 0x1fffff && (high != 0 || low != 0)) {
          final duration = high * 4294967296 + low;
          tags.put('Duration', '${(duration * 1000 / scale).round()}');
        }
      }
    } else if (atom.type == 'chpl') {
      _neroChapters(Uint8List.sublistView(b, start, offset), tags.chapters);
    } else if (const {'udta', 'meta', 'ilst'}.contains(atom.type)) {
      final payload = start + (atom.type == 'meta' ? 4 : 0);
      if (payload <= offset) {
        _mp4(Uint8List.sublistView(b, payload, offset), tags,
            items: atom.type == 'ilst', depth: depth + 1);
      }
    } else if (items) {
      String? freeform;
      Uint8List? value;
      for (var child = start; child + 8 <= offset;) {
        final part = _atom(b, child, offset - child);
        if (part == null) break;
        final base = child + part.header;
        child += part.size;
        if (part.type == 'name' && child >= base + 4) {
          freeform = utf8.decode(Uint8List.sublistView(b, base + 4, child),
              allowMalformed: true);
        } else if (part.type == 'data' && child >= base + 8) {
          value = Uint8List.sublistView(b, base + 8, child);
        }
      }
      if (value == null || value.isEmpty) continue;
      if (atom.type == 'covr') {
        tags.picture(value, true);
      } else if ((atom.type == 'trkn' || atom.type == 'disk') &&
          value.length >= 6) {
        final data = ByteData.sublistView(value);
        final number = data.getUint16(2);
        final total = data.getUint16(4);
        if (number > 0)
          tags.put(atom.type == 'trkn' ? 'Track' : 'Disc',
              total > 0 ? '$number/$total' : '$number');
      } else {
        final key =
            _mp4Fields[atom.type] ?? _namedFields[freeform?.toUpperCase()];
        if (key != null)
          tags.put(key, utf8.decode(value, allowMalformed: true));
      }
    }
  }
}

Future<void> _ogg(ReadAudioRange read, int length, _Tags tags) async {
  var packet = BytesBuilder(copy: false);
  for (var offset = 0; offset + 27 <= length && offset < _tagLimit;) {
    final header = await read(offset, offset + 27);
    if (_code(header, 0, 4) != 'OggS') return;
    final count = header[26];
    offset += 27;
    if (offset + count > length) return;
    final lacing = await read(offset, offset + count);
    offset += count;
    final size = lacing.fold<int>(0, (sum, value) => sum + value);
    if (offset + size > length) return;
    final body = await read(offset, offset + size);
    offset += size;
    var start = 0;
    for (final segment in lacing) {
      packet.add(Uint8List.sublistView(body, start, start + segment));
      start += segment;
      if (segment == 255) continue;
      final data = packet.takeBytes();
      if (data.length >= 8 && _code(data, 0, 8) == 'OpusTags') {
        _comments(data, 8, tags);
        return;
      }
      if (data.length >= 7 && data[0] == 3 && _code(data, 1, 6) == 'vorbis') {
        _comments(data, 7, tags);
        return;
      }
    }
  }
}

void _comments(Uint8List b, int pos, _Tags tags) {
  pos += 4 + _u32(b, pos, Endian.little);
  final count = _u32(b, pos, Endian.little);
  final chapterTimes = <String, int>{};
  final chapterNames = <String, String>{};
  pos += 4;
  for (var i = 0; i < count && pos + 4 <= b.length; i++) {
    final size = _u32(b, pos, Endian.little);
    pos += 4;
    if (pos + size > b.length) break;
    final text = utf8.decode(Uint8List.sublistView(b, pos, pos + size),
        allowMalformed: true);
    pos += size;
    final equal = text.indexOf('=');
    if (equal < 0) continue;
    final key = text.substring(0, equal).toUpperCase();
    final value = text.substring(equal + 1);
    final field = _namedFields[key];
    if (field != null) tags.put(field, value);
    final chapterKey = RegExp(r'^CHAPTER([0-9]+)(NAME)?$').firstMatch(key);
    if (chapterKey != null) {
      final id = chapterKey[1]!;
      if (chapterKey[2] != null) {
        chapterNames[id] = value.trim();
      } else {
        final time = RegExp(r'^(\d+):([0-5]\d):([0-5]\d)(?:[.,](\d{1,3}))?$')
            .firstMatch(value.trim());
        if (time != null && time[1]!.length <= 6) {
          chapterTimes[id] = (int.parse(time[1]!) * 3600 +
                      int.parse(time[2]!) * 60 +
                      int.parse(time[3]!)) *
                  1000 +
              int.parse((time[4] ?? '').padRight(3, '0'));
        }
      }
    }
    if (key == 'METADATA_BLOCK_PICTURE') {
      try {
        final bytes = base64.decode(value);
        final front = _u32(bytes, 0) == 3;
        var start = 8 + _u32(bytes, 4);
        start += 4 + _u32(bytes, start) + 16;
        final size = _u32(bytes, start);
        tags.picture(
            Uint8List.sublistView(bytes, start + 4, start + 4 + size), front);
      } on ArgumentError {
        continue;
      } on FormatException {
        continue;
      }
    }
  }
  for (final entry in chapterTimes.entries) {
    tags.chapters
        .add(EmbeddedAudioChapter(entry.value, title: chapterNames[entry.key]));
  }
}

int _u64(Uint8List bytes, int offset) =>
    _u32(bytes, offset) * 4294967296 + _u32(bytes, offset + 4);

void _neroChapters(Uint8List bytes, List<EmbeddedAudioChapter> chapters) {
  if (bytes.length < 5 || bytes[0] > 1) return;
  var offset = bytes[0] == 1 ? 8 : 4;
  if (offset >= bytes.length) return;
  final count = bytes[offset++];
  for (var i = 0; i < count && offset + 9 <= bytes.length; i++) {
    final startMs = (_u64(bytes, offset) / 10000).round();
    final nameLength = bytes[offset + 8];
    offset += 9;
    if (offset + nameLength > bytes.length) break;
    final title = utf8.decode(
        Uint8List.sublistView(bytes, offset, offset + nameLength),
        allowMalformed: true);
    chapters.add(EmbeddedAudioChapter(startMs, title: title));
    offset += nameLength;
  }
}

Iterable<({String type, Uint8List payload})> _children(Uint8List bytes) sync* {
  for (var offset = 0; offset + 8 <= bytes.length;) {
    final atom = _atom(bytes, offset, bytes.length - offset);
    if (atom == null) return;
    yield (
      type: atom.type,
      payload: Uint8List.sublistView(
          bytes, offset + atom.header, offset + atom.size),
    );
    offset += atom.size;
  }
}

Uint8List? _child(Uint8List? bytes, String type) {
  if (bytes == null) return null;
  return _children(bytes)
      .where((atom) => atom.type == type)
      .firstOrNull
      ?.payload;
}

Future<List<EmbeddedAudioChapter>> _quickTimeChapters(
    Uint8List movie, ReadAudioRange read, int fileLength) async {
  final tracks = _children(movie)
      .where((atom) => atom.type == 'trak')
      .map((atom) => atom.payload)
      .toList();
  final reference = tracks
      .map((track) => _child(_child(track, 'tref'), 'chap'))
      .whereType<Uint8List>()
      .where((value) => value.length >= 4)
      .firstOrNull;
  if (reference == null) return const [];
  final id = _u32(reference, 0);
  for (final track in tracks) {
    final header = _child(track, 'tkhd');
    if (header == null || header.length < 16) continue;
    final offset = header[0] == 1 ? 20 : 12;
    if (header.length < offset + 4 || _u32(header, offset) != id) continue;
    final media = _child(track, 'mdia');
    final mediaHeader = _child(media, 'mdhd');
    final table = _child(_child(media, 'minf'), 'stbl');
    if (mediaHeader == null || mediaHeader.length < 16 || table == null) break;
    final timescaleOffset = mediaHeader[0] == 1 ? 20 : 12;
    if (mediaHeader.length < timescaleOffset + 4) break;
    final timescale = _u32(mediaHeader, timescaleOffset);
    if (timescale == 0) break;
    return _readChapterSamples(table, timescale, read, fileLength);
  }
  return const [];
}

Future<List<EmbeddedAudioChapter>> _readChapterSamples(
    Uint8List table, int timescale, ReadAudioRange read, int fileLength) async {
  final timing = _child(table, 'stts');
  final sizes = _child(table, 'stsz');
  final sampleMap = _child(table, 'stsc');
  final standardOffsets = _child(table, 'stco');
  final offsets = standardOffsets ?? _child(table, 'co64');
  final stride = standardOffsets == null ? 8 : 4;
  if (timing == null ||
      timing.length < 8 ||
      sizes == null ||
      sizes.length < 12 ||
      sampleMap == null ||
      sampleMap.length < 20 ||
      offsets == null ||
      offsets.length < 8) {
    return const [];
  }
  final count = _u32(sizes, 8);
  final sizeDefault = _u32(sizes, 4);
  final chunkCount = _u32(offsets, 4);
  final mapCount = _u32(sampleMap, 4);
  final timeCount = _u32(timing, 4);
  if (count > 10000 ||
      count == 0 ||
      (sizeDefault == 0 && count > (sizes.length - 12) ~/ 4) ||
      chunkCount > (offsets.length - 8) ~/ stride ||
      mapCount == 0 ||
      mapCount > (sampleMap.length - 8) ~/ 12 ||
      timeCount == 0 ||
      timeCount > (timing.length - 8) ~/ 8 ||
      _u32(sampleMap, 8) != 1) {
    return const [];
  }

  final chapters = <EmbeddedAudioChapter>[];
  var sample = 0;
  var mapEntry = 0;
  var timeEntry = 0;
  var timeRemaining = _u32(timing, 8);
  var time = 0;
  for (var chunk = 1; chunk <= chunkCount && sample < count; chunk++) {
    while (mapEntry + 1 < mapCount &&
        chunk >= _u32(sampleMap, 20 + mapEntry * 12)) {
      mapEntry++;
    }
    final perChunk = _u32(sampleMap, 12 + mapEntry * 12);
    final address = 8 + (chunk - 1) * stride;
    var offset = stride == 4 ? _u32(offsets, address) : _u64(offsets, address);
    for (var i = 0; i < perChunk && sample < count; i++, sample++) {
      while (timeRemaining == 0 && timeEntry + 1 < timeCount) {
        timeEntry++;
        timeRemaining = _u32(timing, 8 + timeEntry * 8);
      }
      if (timeRemaining == 0) return chapters;
      final delta = _u32(timing, 12 + timeEntry * 8);
      final size =
          sizeDefault == 0 ? _u32(sizes, 12 + sample * 4) : sizeDefault;
      if (size >= 2 && offset <= fileLength - size) {
        // Timed text uses a two-byte byte count before the title. Extra sample
        // data can include styling, which is irrelevant to the chapter list.
        final prefix = await read(offset, offset + 2);
        final textSize = prefix[0] * 256 + prefix[1];
        if (textSize <= size - 2) {
          final text = await read(offset + 2, offset + 2 + textSize);
          final utf16 = text.length >= 2 &&
              ((text[0] == 255 && text[1] == 254) ||
                  (text[0] == 254 && text[1] == 255));
          chapters.add(EmbeddedAudioChapter(
            (time * 1000 / timescale).round(),
            title: utf16
                ? _id3Text(text, 1)
                : utf8.decode(text, allowMalformed: true),
            endMs: ((time + delta) * 1000 / timescale).round(),
          ));
        }
      }
      offset += size;
      time += delta;
      timeRemaining--;
    }
  }
  return chapters;
}
