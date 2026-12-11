import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../../../core/network/api_config.dart';
import '../../../features/authentication/presentation/providers/auth_provider.dart';

const _maxCoverBytes = 5 * 1024 * 1024;

final bookFrontTextureProvider =
    FutureProvider.autoDispose.family<String?, String>((ref, reference) async {
  final token = ref.watch(
    authNotifierProvider.select((state) => state.user?.token),
  );
  try {
    final Uint8List bytes;
    if (reference.startsWith('data:image/') && reference.contains(';base64,')) {
      final encoded = reference.substring(reference.indexOf(',') + 1);
      if (encoded.length > _maxCoverBytes * 4 ~/ 3 + 4) return null;
      bytes = base64Decode(encoded);
    } else {
      final api = Uri.parse(ApiConfig.baseUrl);
      final uri = api.resolve(reference);
      final ownCover = uri.origin == api.origin &&
          RegExp(r'^/api/v1/books/[^/]+/cover$').hasMatch(uri.path);
      final editionCover = uri.scheme == 'https' &&
          uri.host == 'covers.openlibrary.org' &&
          !uri.hasPort &&
          uri.userInfo.isEmpty &&
          RegExp(r'^/b/olid/OL[0-9]{1,16}M-L\.jpg$').hasMatch(uri.path);
      if (!ownCover && !editionCover) return null;
      final client = http.Client();
      ref.onDispose(client.close);
      try {
        final request = http.Request('GET', uri)..followRedirects = false;
        if (ownCover && token != null && token.isNotEmpty) {
          request.headers['Authorization'] = 'Bearer $token';
        }
        final response =
            await client.send(request).timeout(const Duration(seconds: 5));
        if (response.statusCode != 200 ||
            response.contentLength != null &&
                response.contentLength! > _maxCoverBytes) {
          return null;
        }
        final buffer = BytesBuilder(copy: false);
        await for (final chunk
            in response.stream.timeout(const Duration(seconds: 5))) {
          if (buffer.length + chunk.length > _maxCoverBytes) return null;
          buffer.add(chunk);
        }
        bytes = buffer.takeBytes();
      } finally {
        client.close();
      }
    }
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    try {
      final info = await ui.ImageDescriptor.encoded(buffer);
      try {
        if (info.width < 80 ||
            info.height < 100 ||
            info.width * info.height > 16000000) {
          return null;
        }
        final width = info.width.clamp(1, 384);
        final height = (info.height * width / info.width).round().clamp(1, 576);
        final scaledWidth =
            (info.width * height / info.height).round().clamp(1, 384);
        final codec = await info.instantiateCodec(
            targetWidth: scaledWidth, targetHeight: height);
        try {
          final frame = await codec.getNextFrame();
          try {
            final png =
                await frame.image.toByteData(format: ui.ImageByteFormat.png);
            if (png == null) return null;
            return 'data:image/png;base64,${base64Encode(png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes))}';
          } finally {
            frame.image.dispose();
          }
        } finally {
          codec.dispose();
        }
      } finally {
        info.dispose();
      }
    } finally {
      buffer.dispose();
    }
  } catch (_) {
    return null;
  }
});
