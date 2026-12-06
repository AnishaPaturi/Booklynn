import 'dart:io';

import 'package:audio_metadata_reader/audio_metadata_reader.dart' as reader;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'audio_metadata_result.dart';
import 'browser_audio_tags.dart';

class AudiobookMetadataService {
  Future<void> initialize() async {}

  Future<AudioMetadataResult> readMetadata(String filePath) async {
    final tags = filePath.startsWith('content://')
        ? const AudioMetadataResult()
        : await compute(_readMetadata, filePath);
    if ((defaultTargetPlatform != TargetPlatform.android &&
            defaultTargetPlatform != TargetPlatform.iOS) ||
        (tags.title != null &&
            tags.artist != null &&
            tags.durationMs != null &&
            tags.pictureBytes != null)) return tags;

    try {
      final native = await const MethodChannel('booklynn/launcher_widgets')
          .invokeMapMethod<String, dynamic>('audioMetadata',
              {'path': filePath}).timeout(const Duration(seconds: 8));
      if (native == null) return tags;
      final picture = native['picture'] as Uint8List?;
      return AudioMetadataResult(
        title: tags.title ?? native['title'] as String?,
        artist: tags.artist ?? native['artist'] as String?,
        albumArtist: tags.albumArtist ?? native['albumArtist'] as String?,
        album: tags.album ?? native['album'] as String?,
        durationMs: tags.durationMs ?? native['duration'] as int?,
        pictureBytes: tags.pictureBytes ?? picture,
        mimeType: tags.mimeType ??
            (picture == null
                ? null
                : picture.firstOrNull == 0x89
                    ? 'image/png'
                    : 'image/jpeg'),
        chapters: tags.chapters,
        narrator: tags.narrator,
        description: tags.description,
        tags: tags.tags,
        trackNumber: tags.trackNumber,
        trackTotal: tags.trackTotal,
        discNumber: tags.discNumber,
        discTotal: tags.discTotal,
      );
    } catch (error) {
      debugPrint('Android metadata fallback: $error');
      return tags;
    }
  }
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
      albumArtist: embedded.tags['Album artist'] ?? metadata.albumArtist,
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
