import '../../../../core/widgets/book_cover.dart';
import '../../../../shared/models/book.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../data/models/audiobook.dart';
import '../../data/models/playback_progress.dart';
import 'audiobook_cover.dart';

class AudiobookGridCard extends StatelessWidget {
  final Audiobook audiobook;
  final Book? libraryBook;
  final PlaybackProgress? progress;
  final VoidCallback onTap;
  final VoidCallback? onMoreOptions;

  const AudiobookGridCard({
    super.key,
    required this.audiobook,
    this.libraryBook,
    required this.progress,
    required this.onTap,
    this.onMoreOptions,
  });

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final ink = dark ? const Color(0xFFF5E9FF) : const Color(0xFF281744);
    final subtitle = dark ? const Color(0xFFDBBFF4) : const Color(0xFF725883);
    final total = audiobook.totalDurationMs;
    final ratio = progress?.completed == true
        ? 1.0
        : total > 0
            ? ((progress?.positionMs ?? 0) / total).clamp(0.0, 1.0)
            : 0.0;
    final radius = BorderRadius.circular(22);

    return Stack(
      clipBehavior: Clip.none,
      fit: StackFit.expand,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: radius,
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: dark
                  ? const [Color(0xFF59426A), Color(0xFF3D2E4C)]
                  : const [
                      Color(0xFFFFF6DE),
                      Color(0xFFF6E5C7),
                      Color(0xFFFFF1D7)
                    ],
            ),
            border: Border.all(color: const Color(0x70FFFFFF)),
            boxShadow: const [
              BoxShadow(
                color: Color(0x77553A65),
                blurRadius: 17,
                offset: Offset(-4, 8),
              ),
              BoxShadow(
                color: Color(0x60FFF7EA),
                blurRadius: 8,
                offset: Offset(1, -2),
              ),
            ],
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: onTap,
              borderRadius: radius,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final compact = constraints.maxWidth < 160;
                  return Padding(
                    padding: EdgeInsets.all(compact ? 10 : 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(12),
                              color: const Color(0xFF9176B1),
                              boxShadow: const [
                                BoxShadow(
                                  color: Color(0x6C543459),
                                  offset: Offset(0, 5),
                                  blurRadius: 9,
                                ),
                              ],
                            ),
                            child: Padding(
                              padding: const EdgeInsets.only(left: 7),
                              child: libraryBook != null
                                  ? BookCover(
                                      book: libraryBook!,
                                      borderRadius: 11,
                                      fit: BoxFit.cover)
                                  : AudiobookCover(
                                      coverPath: audiobook.coverPath,
                                      title: audiobook.title,
                                      author: audiobook.author,
                                      width: double.infinity,
                                      height: double.infinity,
                                      borderRadius: 11,
                                      showShadow: false,
                                    ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          audiobook.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.nunito(
                            fontSize: compact ? 15 : 21,
                            fontWeight: FontWeight.w900,
                            color: ink,
                          ),
                        ),
                        Text(
                          audiobook.author,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: compact ? 12 : 15,
                            color: subtitle,
                          ),
                        ),
                        const SizedBox(height: 7),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: LinearProgressIndicator(
                            value: ratio,
                            minHeight: 6,
                            backgroundColor: dark
                                ? const Color(0xFF69527E)
                                : const Color(0xFFE6DAEC),
                            color: dark
                                ? const Color(0xFFCEB2F3)
                                : const Color(0xFF9C77C2),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ),
        if (onMoreOptions != null)
          Positioned(
            top: 4,
            right: 4,
            child: Material(
              color: dark ? const Color(0xCC3D2E4C) : const Color(0xDDFBF3FF),
              shape: const CircleBorder(),
              child: IconButton(
                icon: const Icon(Icons.more_vert_rounded),
                iconSize: 19,
                tooltip: 'Audiobook options',
                onPressed: onMoreOptions,
              ),
            ),
          ),
        const Positioned(
          right: -13,
          top: -7,
          child: IgnorePointer(
            child: ExcludeSemantics(
              child: Icon(Icons.auto_awesome_rounded,
                  size: 19, color: Color(0xFFE6AA94)),
            ),
          ),
        ),
      ],
    );
  }
}
