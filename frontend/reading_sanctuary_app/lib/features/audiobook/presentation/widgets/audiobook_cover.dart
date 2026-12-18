import 'package:path_provider/path_provider.dart';
import '../../../../core/widgets/book_cover.dart';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../../app/theme/app_colors.dart';
import '../../services/browser_audiobook_files.dart';

final _documentsProvider = FutureProvider.autoDispose<Directory>(
    (ref) => getApplicationDocumentsDirectory());

final _browserCoverProvider =
    FutureProvider.autoDispose.family<Uint8List?, String>(
  (ref, path) => readBrowserCover(path),
);

class AudiobookCover extends StatefulWidget {
  final String? coverPath;
  final Uint8List? coverBytes;
  final String title;
  final String? author;
  final double width;
  final double height;
  final double borderRadius;
  final BoxFit fit;
  final bool showShadow;

  const AudiobookCover({
    super.key,
    required this.coverPath,
    this.coverBytes,
    required this.title,
    this.author,
    this.width = 120,
    this.height = 120,
    this.borderRadius = 8,
    this.fit = BoxFit.cover,
    this.showShadow = true,
  });

  @override
  State<AudiobookCover> createState() => _AudiobookCoverState();
}

class _AudiobookCoverState extends State<AudiobookCover> {
  Uint8List? _embeddedBytes;

  @override
  void initState() {
    super.initState();
    _decodeEmbeddedCover();
  }

  @override
  void didUpdateWidget(covariant AudiobookCover oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.coverPath != widget.coverPath) _decodeEmbeddedCover();
  }

  void _decodeEmbeddedCover() {
    _embeddedBytes = null;
    final path = widget.coverPath;
    if (path == null || !path.startsWith('data:image/')) return;
    final separator = path.indexOf(',');
    if (separator < 0) return;
    try {
      _embeddedBytes = base64Decode(path.substring(separator + 1));
    } on FormatException {
      // Invalid artwork uses the same fallback as an unavailable file.
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget imageWidget;

    final path = widget.coverPath;
    final bytes = widget.coverBytes ?? _embeddedBytes;
    if (bytes != null) {
      imageWidget = _memoryImage(context, bytes);
    } else if (path != null && path.startsWith(browserCoverPrefix)) {
      imageWidget = Consumer(
        builder: (context, ref, _) {
          final stored = ref.watch(_browserCoverProvider(path)).valueOrNull;
          return stored == null
              ? _buildFallback(context)
              : _memoryImage(context, stored);
        },
      );
    } else if (path != null && path.isNotEmpty && !path.startsWith('data:')) {
      if (path.startsWith('/api/v1/') ||
          path.startsWith('/books/') ||
          isBooklynnCover(path)) {
        imageWidget = SizedBox(
          width: widget.width,
          height: widget.height,
          child: AuthenticatedCoverImage(
            url: resolveCoverUrl(path),
            fit: widget.fit,
            loadingBuilder: _buildFallback,
            fallbackBuilder: _buildFallback,
          ),
        );
      } else if (path.startsWith('http://') || path.startsWith('https://')) {
        imageWidget = Image.network(
          path,
          gaplessPlayback: true,
          width: widget.width,
          height: widget.height,
          fit: widget.fit,
          errorBuilder: (_, __, ___) => _buildFallback(context),
        );
      } else if (!kIsWeb) {
        final file = path.startsWith('file:///')
            ? File.fromUri(Uri.parse(path))
            : File(path);
        if (file.existsSync()) {
          imageWidget = Image.file(
            file,
            gaplessPlayback: true,
            width: widget.width,
            height: widget.height,
            fit: widget.fit,
            errorBuilder: (_, __, ___) => _buildFallback(context),
          );
        } else if (Platform.isIOS &&
            RegExp(r'/Documents/audiobook_covers/(cover|custom)_[a-zA-Z0-9_-]+\.[a-zA-Z0-9]+$')
                .hasMatch(file.path)) {
          // An iOS update may move the entire Documents container.
          imageWidget = Consumer(builder: (context, ref, _) {
            final docs = ref.watch(_documentsProvider).valueOrNull;
            if (docs == null) return _buildFallback(context);
            final name = file.uri.pathSegments.last;
            return Image.file(File('${docs.path}/audiobook_covers/$name'),
                width: widget.width,
                height: widget.height,
                fit: widget.fit,
                errorBuilder: (_, __, ___) => _buildFallback(context));
          });
        } else {
          imageWidget = _buildFallback(context);
        }
      } else {
        imageWidget = _buildFallback(context);
      }
    } else {
      imageWidget = _buildFallback(context);
    }

    return Container(
      width: widget.width,
      height: widget.height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(widget.borderRadius),
        boxShadow: widget.showShadow
            ? [
                BoxShadow(
                  color: Colors.black.withOpacity(0.35),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                )
              ]
            : null,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(widget.borderRadius),
        child: imageWidget,
      ),
    );
  }

  Widget _memoryImage(BuildContext context, Uint8List bytes) => Image.memory(
        bytes,
        gaplessPlayback: true,
        width: widget.width,
        height: widget.height,
        fit: widget.fit,
        errorBuilder: (_, __, ___) => _buildFallback(context),
      );

  Widget _buildFallback(BuildContext context) {
    final effectiveWidth = widget.width.isFinite ? widget.width : 120.0;
    final isCompact = effectiveWidth <= 64.0;
    return Container(
      width: widget.width,
      height: widget.height,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFF2C1810),
            Color(0xFF1E140F),
          ],
        ),
        border: Border.all(
          color: AppColors.gold.withOpacity(0.3),
          width: 1,
        ),
      ),
      padding: EdgeInsets.all(isCompact ? 4 : 8),
      child: isCompact
          ? Center(
              child: Icon(
                Icons.headphones_rounded,
                color: AppColors.gold.withOpacity(0.85),
                size: effectiveWidth * 0.45,
              ),
            )
          : Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.headphones_rounded,
                  color: AppColors.gold.withOpacity(0.8),
                  size: effectiveWidth * 0.28,
                ),
                const SizedBox(height: 6),
                Text(
                  widget.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: GoogleFonts.inter(
                    color: AppColors.ivory,
                    fontSize: (effectiveWidth * 0.09).clamp(10.0, 15.0),
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (widget.author != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    widget.author!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: GoogleFonts.inter(
                      color: AppColors.gold.withOpacity(0.7),
                      fontSize: (effectiveWidth * 0.075).clamp(8.0, 11.0),
                    ),
                  ),
                ],
              ],
            ),
    );
  }
}
