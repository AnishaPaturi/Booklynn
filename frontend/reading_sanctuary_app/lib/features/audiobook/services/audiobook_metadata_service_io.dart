import 'dart:io';

import 'package:audio_metadata_reader/audio_metadata_reader.dart' as reader;
import 'package:flutter/foundation.dart';

import 'audio_metadata_result.dart';
import 'browser_audio_tags.dart';

class AudiobookMetadataService {
  Future<void> initialize() async {}

  Future<AudioMetadataResult> readMetadata(String filePath) =>
      compute(_readMetadata, filePath);
}

Future<AudioMetadataResult> _readMetadata(String path) async {
  final file = File(path);
  var embedded = const AudioMetadataResult();
  try {
    final handle = await file.open();
    try {
      embedded = await readBrowserAudioTags((start, end) async {
        await handle.setPosition(start);
        return handle.read(end - start);
      }, await handle.length(), path);
    } finally {
      await handle.close();
    }
  } catch (error) {
    debugPrint('Could not read audiobook tags: $error');
  }

  try {
    final metadata =
        reader.readMetadata(file, getImage: embedded.pictureBytes == null);
    final picture = metadata.pictures
            .where(
                (image) => image.pictureType == reader.PictureType.coverFront)
            .firstOrNull ??
        metadata.pictures.firstOrNull;
    return AudioMetadataResult(
      title: embedded.title ?? metadata.title,
      artist: embedded.artist ?? metadata.artist,
      albumArtist: metadata.albumArtist,
      trackTotal: metadata.trackTotal,
      discNumber: metadata.discNumber,
      discTotal: metadata.totalDisc,
      album: embedded.album ?? metadata.album,
      narrator: embedded.narrator,
      description: embedded.description,
      tags: {
        if (metadata.year != null) 'Year': '${metadata.year!.year}',
        if (metadata.genres.isNotEmpty) 'Genre': metadata.genres.join(', '),
        ...embedded.tags,
      },
      chapters: embedded.chapters.isNotEmpty
          ? embedded.chapters
          : [
              for (final chapter in metadata.chapters)
                EmbeddedAudioChapter(chapter.start.inMilliseconds,
                    title: chapter.title),
            ],
      trackNumber: embedded.trackNumber ?? metadata.trackNumber,
      durationMs: metadata.duration?.inMilliseconds ?? embedded.durationMs,
      pictureBytes: embedded.pictureBytes ?? picture?.bytes,
      mimeType: embedded.mimeType ?? picture?.mimetype,
    );
  } catch (error) {
    debugPrint('Could not read full audiobook metadata: $error');
    return embedded;
  }
}
