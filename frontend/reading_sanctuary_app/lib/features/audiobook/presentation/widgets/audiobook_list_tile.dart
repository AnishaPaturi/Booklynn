import '../../../../core/widgets/book_cover.dart';
import '../../../../shared/models/book.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../data/models/audiobook.dart';
import '../../data/models/playback_progress.dart';
import '../../utils/audiobook_duration_utils.dart';
import 'audiobook_cover.dart';

class AudiobookListTile extends StatelessWidget {
  final Audiobook audiobook;
  final Book? libraryBook;
  final PlaybackProgress? progress;
  final VoidCallback onTap;
  final VoidCallback? onMoreOptions;

  const AudiobookListTile({
    super.key,
    required this.audiobook,
    this.libraryBook,
    this.progress,
    required this.onTap,
    this.onMoreOptions,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = isDark ? const Color(0xFFD2B6F4) : const Color(0xFF78559A);

    final posMs = progress?.positionMs ?? 0;
    final totalMs = audiobook.totalDurationMs;
    final ratio = totalMs > 0 ? (posMs / totalMs).clamp(0.0, 1.0) : 0.0;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: isDark
                ? const [Color(0xFF59426A), Color(0xFF3D2E4C)]
                : const [Color(0xFFFFF6DE), Color(0xFFF6E6CC)],
          ),
          boxShadow: const [
            BoxShadow(
                color: Color(0x51553A65),
                blurRadius: 10,
                offset: Offset(-2, 4)),
          ],
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: isDark
                ? Colors.white.withValues(alpha: 0.06)
                : Colors.black.withValues(alpha: 0.06),
          ),
        ),
        child: Row(
          children: [
            libraryBook != null
                ? SizedBox(
                    width: 54,
                    height: 54,
                    child: BookCover(
                      book: libraryBook!,
                      borderRadius: 8,
                      fit: BoxFit.cover,
                    ),
                  )
                : AudiobookCover(
                    coverPath: audiobook.coverPath,
                    title: audiobook.title,
                    author: audiobook.author,
                    width: 54,
                    height: 54,
                    borderRadius: 8,
                  ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    audiobook.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.inter(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: isDark
                          ? const Color(0xFFF5E9FF)
                          : const Color(0xFF281744),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    audiobook.author,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.inter(
                      fontSize: 12,
                      color: primary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(3),
                          child: LinearProgressIndicator(
                            value: ratio,
                            minHeight: 4,
                            backgroundColor: isDark
                                ? Colors.white.withValues(alpha: 0.1)
                                : Colors.black.withValues(alpha: 0.1),
                            valueColor: AlwaysStoppedAnimation<Color>(primary),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        AudiobookDurationUtils.formatDurationHuman(
                          Duration(milliseconds: audiobook.totalDurationMs),
                        ),
                        style: GoogleFonts.inter(
                          fontSize: 11,
                          color: Colors.grey,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (onMoreOptions != null)
              IconButton(
                icon: const Icon(Icons.more_vert_rounded,
                    size: 20, color: Colors.grey),
                tooltip: 'Audiobook options',
                onPressed: onMoreOptions,
              ),
          ],
        ),
      ),
    );
  }
}
