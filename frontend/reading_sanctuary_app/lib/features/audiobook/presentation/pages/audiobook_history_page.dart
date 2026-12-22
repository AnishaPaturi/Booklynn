import '../../../../core/widgets/clay_components.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../../home/presentation/widgets/reader_sidebar.dart';
import '../../utils/audiobook_duration_utils.dart';
import '../providers/audiobook_providers.dart';
import '../widgets/audiobook_cover.dart';

class AudiobookHistoryPage extends ConsumerWidget {
  const AudiobookHistoryPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final historyService = ref.watch(audiobookHistoryServiceProvider);
    final localDb = ref.watch(audiobookLocalDatasourceProvider);
    final sessions = historyService.getAllHistory();

    int totalListeningMs = 0;
    for (final s in sessions) {
      totalListeningMs += s.actualListeningMs;
    }

    final totalListeningHours =
        (totalListeningMs / (1000 * 60 * 60)).toStringAsFixed(1);
    final sessionLabel = sessions.length == 1 ? 'session' : 'sessions';

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 850;

        return Scaffold(
          backgroundColor: const Color(0xFFF4F0FA),
          extendBody: true,
          bottomNavigationBar: ShellNavigation.present(context) || isWide
              ? null
              : const SafeArea(
                  top: false,
                  child: ClayBottomNav(activeRoute: '/audiobooks'),
                ),
          body: Stack(
            children: [
              // Soft pastel lavender gradient canvas
              Positioned.fill(
                child: Container(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Color(0xFFF5F0FD),
                        Color(0xFFEEE6FA),
                        Color(0xFFEAE1F9),
                      ],
                    ),
                  ),
                ),
              ),

              // Decorative pastel 4-point clay sparkles
              const Positioned.fill(
                child: IgnorePointer(
                  child: _HistoryDecorations(),
                ),
              ),

              SafeArea(
                bottom: false,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (isWide) const ReaderSidebar(activeRoute: '/audiobooks'),
                    Expanded(
                      child: Column(
                        children: [
                          // 3D Clay Header Bar
                          Padding(
                            padding: const EdgeInsets.fromLTRB(18, 14, 18, 10),
                            child: Row(
                              children: [
                                _ClayBackCircleButton(
                                  onTap: () {
                                    if (Navigator.of(context).canPop()) {
                                      Navigator.of(context).pop();
                                    } else {
                                      context.go('/audiobooks');
                                    }
                                  },
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Text(
                                    'Listening History',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: GoogleFonts.nunito(
                                      fontWeight: FontWeight.w900,
                                      fontSize: 25,
                                      color: const Color(0xFF3E1F6B),
                                      letterSpacing: -0.3,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),

                          Expanded(
                            child: sessions.isEmpty
                                ? _buildEmptyState()
                                : ListView(
                                    physics: const BouncingScrollPhysics(),
                                    padding: EdgeInsets.fromLTRB(
                                      18,
                                      8,
                                      18,
                                      isWide ? 32 : 108,
                                    ),
                                    children: [
                                      // 3D Cream Summary Card
                                      _ClayCreamCard(
                                        borderRadius: 24,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 18,
                                          vertical: 16,
                                        ),
                                        child: Row(
                                          children: [
                                            const _ClayHeadphonesMedallion(),
                                            const SizedBox(width: 16),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    '$totalListeningHours Hours',
                                                    style: GoogleFonts.nunito(
                                                      fontSize: 23,
                                                      fontWeight:
                                                          FontWeight.w900,
                                                      color: const Color(
                                                          0xFF2D194B),
                                                      height: 1.1,
                                                    ),
                                                  ),
                                                  const SizedBox(height: 3),
                                                  Text(
                                                    'Total active listening time across ${sessions.length} $sessionLabel',
                                                    style: GoogleFonts.inter(
                                                      fontSize: 12.5,
                                                      fontWeight:
                                                          FontWeight.w500,
                                                      color: const Color(
                                                          0xFF4F4663),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),

                                      const SizedBox(height: 22),
                                      Text(
                                        'Recent Sessions',
                                        style: GoogleFonts.nunito(
                                          fontSize: 17,
                                          fontWeight: FontWeight.w900,
                                          color: const Color(0xFF392878),
                                        ),
                                      ),
                                      const SizedBox(height: 12),

                                      ...sessions.map((s) {
                                        final book =
                                            localDb.getAudiobook(s.audiobookId);
                                        final duration = Duration(
                                            milliseconds: s.actualListeningMs);
                                        final timeFormatter =
                                            DateFormat.yMMMd().add_jm();

                                        return Padding(
                                          padding:
                                              const EdgeInsets.only(bottom: 12),
                                          child: _ClayCreamCard(
                                            borderRadius: 20,
                                            onTap: book != null
                                                ? () => context
                                                    .push('/audiobooks/${book.id}')
                                                : null,
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 14,
                                              vertical: 12,
                                            ),
                                            child: Row(
                                              children: [
                                                AudiobookCover(
                                                  coverPath: book?.coverPath,
                                                  title: book?.title ??
                                                      'Audiobook',
                                                  author: book?.author,
                                                  width: 48,
                                                  height: 48,
                                                  borderRadius: 10,
                                                ),
                                                const SizedBox(width: 14),
                                                Expanded(
                                                  child: Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .start,
                                                    children: [
                                                      Text(
                                                        book?.title ??
                                                            'Audiobook Session',
                                                        maxLines: 1,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style:
                                                            GoogleFonts.inter(
                                                          fontWeight:
                                                              FontWeight.w800,
                                                          fontSize: 14.5,
                                                          color: const Color(
                                                              0xFF23173D),
                                                        ),
                                                      ),
                                                      const SizedBox(height: 3),
                                                      Text(
                                                        '${timeFormatter.format(s.startedAt)} · Listened for ${AudiobookDurationUtils.formatDurationHuman(duration)}',
                                                        maxLines: 1,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style:
                                                            GoogleFonts.inter(
                                                          fontSize: 11.5,
                                                          fontWeight:
                                                              FontWeight.w500,
                                                          color: const Color(
                                                              0xFF5A516E),
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                                const SizedBox(width: 8),
                                                const Icon(
                                                  Icons.chevron_right_rounded,
                                                  color: Color(0xFFA78CE2),
                                                  size: 26,
                                                ),
                                              ],
                                            ),
                                          ),
                                        );
                                      }),
                                    ],
                                  ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(32, 24, 32, 108),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const _ClayHeadphonesMedallion(size: 104, iconSize: 48),
            const SizedBox(height: 20),
            Text(
              'No listening sessions recorded yet',
              textAlign: TextAlign.center,
              style: GoogleFonts.nunito(
                fontSize: 20,
                fontWeight: FontWeight.w900,
                color: const Color(0xFF3E246C),
              ),
            ),
            const SizedBox(height: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 290),
              child: Text(
                'Start listening to any audiobook to track your sessions and listening time automatically.',
                textAlign: TextAlign.center,
                style: GoogleFonts.inter(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w500,
                  color: const Color(0xFF4F4663),
                  height: 1.45,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ClayCreamCard extends StatelessWidget {
  final Widget child;
  final double borderRadius;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;

  const _ClayCreamCard({
    required this.child,
    this.borderRadius = 22,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(borderRadius),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFFFFFDF2),
            Color(0xFFFCF6DD),
            Color(0xFFF3E8C6),
          ],
        ),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.94),
          width: 1.4,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF8C7AB8).withValues(alpha: 0.24),
            blurRadius: 16,
            offset: const Offset(0, 7),
          ),
          BoxShadow(
            color: const Color(0xFFD9CBA2).withValues(alpha: 0.25),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(borderRadius),
        child: InkWell(
          borderRadius: BorderRadius.circular(borderRadius),
          onTap: onTap,
          child: Padding(
            padding: padding,
            child: child,
          ),
        ),
      ),
    );
  }
}

class _ClayHeadphonesMedallion extends StatelessWidget {
  final double size;
  final double iconSize;

  const _ClayHeadphonesMedallion({
    this.size = 62,
    this.iconSize = 30,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(size * 0.09),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFFF1ECFD),
            Color(0xFFD5C7F3),
            Color(0xFFBCA7E7),
          ],
        ),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.88),
          width: 1.3,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF8C7AB8).withValues(alpha: 0.28),
            blurRadius: 12,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Container(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFFCBB8EE),
              Color(0xFFE7DFFA),
            ],
          ),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.55),
            width: 0.9,
          ),
        ),
        child: Center(
          child: Icon(
            Icons.headphones_rounded,
            color: const Color(0xFF6948B5),
            size: iconSize,
            shadows: const [
              Shadow(
                color: Color(0x40331C57),
                blurRadius: 4,
                offset: Offset(0, 2),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ClayBackCircleButton extends StatelessWidget {
  final VoidCallback onTap;

  const _ClayBackCircleButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Back',
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color(0xFFF6F2FD),
                Color(0xFFD8CDF3),
                Color(0xFFC0AFE8),
              ],
            ),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.88),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF8C7AB8).withValues(alpha: 0.30),
                blurRadius: 12,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          child: const Icon(
            Icons.arrow_back_rounded,
            color: Color(0xFF472B7A),
            size: 21,
          ),
        ),
      ),
    );
  }
}

class _HistoryDecorations extends StatelessWidget {
  const _HistoryDecorations();

  @override
  Widget build(BuildContext context) {
    return const Stack(
      children: [
        Positioned(
          top: 112,
          right: 14,
          child: _HistorySparkle(size: 15, color: Color(0xFFE98B76)),
        ),
        Positioned(
          top: 236,
          right: 16,
          child: _HistorySparkle(size: 14, color: Color(0xFFF5C75B)),
        ),
        Positioned(
          top: 382,
          left: 16,
          child: _HistorySparkle(size: 13, color: Color(0xFFE98B76)),
        ),
        Positioned(
          top: 528,
          left: 18,
          child: _HistorySparkle(size: 15, color: Color(0xFFE98B76)),
        ),
        Positioned(
          bottom: 142,
          right: 54,
          child: _HistorySparkle(size: 10, color: Color(0xFFF5C75B)),
        ),
        Positioned(
          bottom: 112,
          right: 32,
          child: _HistorySparkle(size: 22, color: Color(0xFFE98B76)),
        ),
        Positioned(
          bottom: 66,
          right: 16,
          child: _HistorySparkle(size: 24, color: Color(0xFFFFFFFF)),
        ),
      ],
    );
  }
}

class _HistorySparkle extends StatelessWidget {
  final double size;
  final Color color;

  const _HistorySparkle({required this.size, required this.color});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _HistorySparklePainter(color: color),
    );
  }
}

class _HistorySparklePainter extends CustomPainter {
  final Color color;

  _HistorySparklePainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final path = Path()
      ..moveTo(cx, 0)
      ..quadraticBezierTo(cx, cy, size.width, cy)
      ..quadraticBezierTo(cx, cy, cx, size.height)
      ..quadraticBezierTo(cx, cy, 0, cy)
      ..quadraticBezierTo(cx, cy, cx, 0)
      ..close();

    canvas.drawShadow(
      path.shift(const Offset(0, 1.5)),
      const Color(0xFF7B64A8).withValues(alpha: 0.25),
      3,
      false,
    );
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _HistorySparklePainter oldDelegate) =>
      oldDelegate.color != color;
}
