import 'dart:typed_data';

import 'audio_metadata_result.dart';

/// Collects book-level fields and artwork across tracks in listening order.
class BrowserBookMetadata {
  String? album;
  String? title;
  String? author;
  String? narrator;
  String? description;
  Uint8List? cover;
  final tags = <String, String>{};

  void add(AudioMetadataResult track) {
    album ??= track.album;
    title ??= track.title;
    author ??= track.artist;
    narrator ??= track.narrator;
    description ??= track.description;
    cover ??= track.pictureBytes;
    for (final entry in track.tags.entries) {
      if (entry.key != 'Title' && entry.key != 'Track' && entry.key != 'Disc') {
        tags.putIfAbsent(entry.key, () => entry.value);
      }
    }
  }
}
