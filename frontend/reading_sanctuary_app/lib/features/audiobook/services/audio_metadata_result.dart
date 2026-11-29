import 'dart:typed_data';

class EmbeddedAudioChapter {
  final String? title;
  final int startMs;
  final int? endMs;

  const EmbeddedAudioChapter(this.startMs, {this.title, this.endMs});
}

class AudioMetadataResult {
  final List<EmbeddedAudioChapter> chapters;
  final String? title;
  final String? artist;
  final String? albumArtist;
  final int? trackTotal;
  final int? discNumber;
  final int? discTotal;
  final String? album;
  final String? narrator;
  final String? description;
  final Map<String, String> tags;
  final int? trackNumber;
  final int? durationMs;
  final Uint8List? pictureBytes;
  final String? mimeType;

  const AudioMetadataResult({
    this.chapters = const [],
    this.title,
    this.artist,
    this.albumArtist,
    this.trackTotal,
    this.discNumber,
    this.discTotal,
    this.album,
    this.narrator,
    this.description,
    this.tags = const {},
    this.trackNumber,
    this.durationMs,
    this.pictureBytes,
    this.mimeType,
  });
}
