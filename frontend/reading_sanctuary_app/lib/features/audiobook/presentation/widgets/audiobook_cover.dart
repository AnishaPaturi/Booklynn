import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../../app/theme/app_colors.dart';
import '../../services/browser_audiobook_files.dart';

final _browserCoverProvider =
    FutureProvider.autoDispose.family<Uint8List?, String>(
  (ref, path) => readBrowserCover(path),
);

class AudiobookCover extends StatelessWidget {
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
  Widget build(BuildContext context) {
    Widget imageWidget;

    final path = coverPath;
    final bytes = coverBytes;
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
    } else if (path != null && path.isNotEmpty) {
      if (coverPath!.startsWith('http://') ||
          coverPath!.startsWith('https://')) {
        imageWidget = Image.network(
          coverPath!,
          width: width,
          height: height,
          fit: fit,
          errorBuilder: (_, __, ___) => _buildFallback(context),
        );
      } else if (!kIsWeb) {
        final file = File(path);
        if (file.existsSync()) {
          imageWidget = Image.file(
            file,
            width: width,
            height: height,
            fit: fit,
            errorBuilder: (_, __, ___) => _buildFallback(context),
          );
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
      width: width,
      height: height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(borderRadius),
        boxShadow: showShadow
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
        borderRadius: BorderRadius.circular(borderRadius),
        child: imageWidget,
      ),
    );
  }

  Widget _memoryImage(BuildContext context, Uint8List bytes) => Image.memory(
        bytes,
        width: width,
        height: height,
        fit: fit,
        errorBuilder: (_, __, ___) => _buildFallback(context),
      );

  Widget _buildFallback(BuildContext context) {
    final effectiveWidth = width.isFinite ? width : 120.0;
    final isCompact = effectiveWidth <= 64.0;
    return Container(
      width: width,
      height: height,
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
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: GoogleFonts.inter(
                    color: AppColors.ivory,
                    fontSize: (effectiveWidth * 0.09).clamp(10.0, 15.0),
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (author != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    author!,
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
