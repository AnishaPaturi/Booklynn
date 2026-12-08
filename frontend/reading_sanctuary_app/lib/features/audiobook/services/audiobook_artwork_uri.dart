import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../../../core/network/api_config.dart';

Future<Uri?> audiobookArtworkUri(String? cover) async {
  if (cover == null || cover.isEmpty) return null;
  if (cover.startsWith('http://') ||
      cover.startsWith('https://') ||
      cover.startsWith('content://')) return Uri.tryParse(cover);
  if (cover.startsWith('/api/')) {
    final base = ApiConfig.baseUrl.replaceAll(RegExp(r'/$'), '');
    final rootBase = base.replaceAll(RegExp(r'/api/v1$'), '');
    return Uri.tryParse('$rootBase$cover');
  }
  if (kIsWeb) return null;
  if (!cover.startsWith('data:image/')) return Uri.file(cover);
  if (cover.length > 12 * 1024 * 1024) return null;
  try {
    final bytes = base64Decode(cover.substring(cover.indexOf(',') + 1));
    final cache = await getTemporaryDirectory();
    final file = File('${cache.path}/booklynn-art-${sha256.convert(bytes)}');
    if (!await file.exists()) {
      final temporary = await cache.createTemp('booklynn-art-');
      try {
        await File('${temporary.path}/cover')
            .writeAsBytes(bytes, flush: true)
            .then((value) => value.rename(file.path));
      } finally {
        await temporary.delete(recursive: true);
      }
    }
    return file.uri;
  } catch (_) {
    return null;
  }
}
