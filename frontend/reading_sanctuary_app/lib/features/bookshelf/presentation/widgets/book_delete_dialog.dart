import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/widgets/book_cover.dart';
import '../../../../shared/models/book.dart';

Future<bool> showBookDeleteDialog(BuildContext context, Book book) async {
  final result = await BookDeleteDialog.show(context, book);
  return result == true;
}

class BookDeleteDialog extends StatefulWidget {
  final Book book;

  const BookDeleteDialog({super.key, required this.book});

  static Future<bool?> show(BuildContext context, Book book) {
    return showDialog<bool>(
      context: context,
      barrierDismissible: true,
      barrierColor: Colors.black.withValues(alpha: 0.48),
      builder: (_) => BookDeleteDialog(book: book),
    );
  }

  @override
  State<BookDeleteDialog> createState() => _BookDeleteDialogState();
}

class _BookDeleteDialogState extends State<BookDeleteDialog>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _scaleAnimation;
  late final Animation<double> _fadeAnimation;
  late final Animation<double> _particleProgress;

  bool _isAnimating = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 750),
    );

    _scaleAnimation = Tween<double>(begin: 1.0, end: 0.1).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.0, 0.7, curve: Curves.easeInOutCubic),
      ),
    );

    _fadeAnimation = Tween<double>(begin: 1.0, end: 0.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.2, 0.8, curve: Curves.easeOut),
      ),
    );

    _particleProgress = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.1, 1.0, curve: Curves.easeOutQuad),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _handleConfirm() async {
    setState(() => _isAnimating = true);
    await _controller.forward();
    if (mounted) {
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.topCenter,
            children: [
              // Main 3D Warm Cream Clay Card
              Container(
                margin: const EdgeInsets.only(top: 44),
                padding: const EdgeInsets.fromLTRB(24, 134, 24, 24),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(30),
                  gradient: const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color(0xFFFEFBF0),
                      Color(0xFFFAF3DA),
                      Color(0xFFF3E9C9),
                    ],
                  ),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.94),
                    width: 1.6,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.3),
                      blurRadius: 30,
                      offset: const Offset(0, 16),
                    ),
                    BoxShadow(
                      color: const Color(0xFFD5CBB5).withValues(alpha: 0.45),
                      blurRadius: 4,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Two-tone 3D Title: MOVE TO DELETED?
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: 'MOVE TO ',
                            style: GoogleFonts.inter(
                              fontSize: 23,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.3,
                              color: const Color(0xFF4F3187),
                              shadows: [
                                Shadow(
                                  color: const Color(0xFF3E266B).withValues(alpha: 0.22),
                                  offset: const Offset(0, 2),
                                  blurRadius: 5,
                                ),
                              ],
                            ),
                          ),
                          TextSpan(
                            text: 'DELETED?',
                            style: GoogleFonts.inter(
                              fontSize: 23,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.3,
                              color: const Color(0xFFD75A67),
                              shadows: [
                                Shadow(
                                  color: const Color(0xFF912734).withValues(alpha: 0.22),
                                  offset: const Offset(0, 2),
                                  blurRadius: 5,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      textAlign: TextAlign.center,
                    ),

                    const SizedBox(height: 10),

                    Text(
                      '"${widget.book.title}" will be placed on the Forgotten Shelf. You can restore it or permanently delete it later.',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.inter(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w500,
                        color: const Color(0xFF201A2B),
                        height: 1.42,
                      ),
                    ),

                    const SizedBox(height: 24),

                    // 3D Clay Action Buttons
                    Row(
                      children: [
                        Expanded(
                          child: GestureDetector(
                            onTap: _isAnimating ? null : () => Navigator.of(context).pop(false),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 13),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(999),
                                gradient: const LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    Color(0xFFFFFFFF),
                                    Color(0xFFEDE6FB),
                                    Color(0xFFDFD4F5),
                                  ],
                                ),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.95),
                                  width: 1.3,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: const Color(0xFF8C7AB8).withValues(alpha: 0.3),
                                    blurRadius: 12,
                                    offset: const Offset(0, 6),
                                  ),
                                ],
                              ),
                              child: Center(
                                child: Text(
                                  'Cancel',
                                  style: GoogleFonts.inter(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 15,
                                    color: const Color(0xFF1F1634),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: GestureDetector(
                            onTap: _isAnimating ? null : _handleConfirm,
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 13),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(999),
                                gradient: const LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    Color(0xFFA82835),
                                    Color(0xFF8A1A25),
                                    Color(0xFF6E111A),
                                  ],
                                ),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.28),
                                  width: 1.0,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: const Color(0xFF6E111A).withValues(alpha: 0.44),
                                    blurRadius: 14,
                                    offset: const Offset(0, 6),
                                  ),
                                ],
                              ),
                              child: Center(
                                child: _isAnimating
                                    ? const SizedBox(
                                        height: 19,
                                        width: 19,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2.2,
                                          color: Colors.white,
                                        ),
                                      )
                                    : Row(
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        children: [
                                          const Icon(
                                            Icons.delete_outline_rounded,
                                            size: 18,
                                            color: Color(0xFFFAD0D4),
                                          ),
                                          const SizedBox(width: 6),
                                          Text(
                                            'Delete',
                                            style: GoogleFonts.inter(
                                              fontWeight: FontWeight.w700,
                                              fontSize: 15,
                                              color: Colors.white,
                                            ),
                                          ),
                                        ],
                                      ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              // Overhanging 3D Peach-Framed Book & Dissolve Particles
              Positioned(
                top: 0,
                child: SizedBox(
                  height: 170,
                  width: 220,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      if (_isAnimating)
                        AnimatedBuilder(
                          animation: _particleProgress,
                          builder: (context, _) {
                            return CustomPaint(
                              size: const Size(220, 170),
                              painter: _ParticlePainter(
                                progress: _particleProgress.value,
                              ),
                            );
                          },
                        ),
                      FadeTransition(
                        opacity: _fadeAnimation,
                        child: ScaleTransition(
                          scale: _scaleAnimation,
                          child: Container(
                            width: 112,
                            height: 158,
                            padding: const EdgeInsets.fromLTRB(5, 5, 5, 8),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(16),
                              gradient: const LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [
                                  Color(0xFFFAD7BB),
                                  Color(0xFFF1B891),
                                  Color(0xFFE29E72),
                                ],
                              ),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.7),
                                width: 1.0,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.28),
                                  blurRadius: 16,
                                  offset: const Offset(0, 8),
                                ),
                              ],
                            ),
                            child: Container(
                              padding: const EdgeInsets.only(bottom: 4),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(11),
                                color: const Color(0xFFF5E6D8),
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(10),
                                child: BookCover(
                                  book: widget.book,
                                  borderRadius: 10,
                                  elevation: 0,
                                  aspectRatio: null,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ParticlePainter extends CustomPainter {
  final double progress;
  static final List<_ParticleData> _particles = _generateParticles(36);

  _ParticlePainter({required this.progress});

  static List<_ParticleData> _generateParticles(int count) {
    final list = <_ParticleData>[];
    final random = math.Random(42);
    for (int i = 0; i < count; i++) {
      final angle = random.nextDouble() * 2 * math.pi;
      final speed = 40.0 + random.nextDouble() * 70.0;
      final size = 2.5 + random.nextDouble() * 4.0;
      final isGold = random.nextBool();
      list.add(_ParticleData(
        angle: angle,
        speed: speed,
        size: size,
        color: isGold
            ? const Color(0xFFD4AF37) // Antique Gold
            : const Color(0xFF7B3FA0), // Mystical Deep Purple
      ));
    }
    return list;
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0.0) return;

    final center = Offset(size.width / 2, size.height / 2);
    final paint = Paint()..style = PaintingStyle.fill;

    for (final p in _particles) {
      final currentDist = p.speed * progress;
      final x = center.dx + currentDist * math.cos(p.angle);
      final y = center.dy + currentDist * math.sin(p.angle);

      final currentAlpha = (1.0 - progress).clamp(0.0, 1.0);
      paint.color = p.color.withValues(alpha: currentAlpha);

      final currentRadius = p.size * (1.0 - progress * 0.4);
      canvas.drawCircle(Offset(x, y), currentRadius, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _ParticlePainter oldDelegate) {
    return oldDelegate.progress != progress;
  }
}

class _ParticleData {
  final double angle;
  final double speed;
  final double size;
  final Color color;

  _ParticleData({
    required this.angle,
    required this.speed,
    required this.size,
    required this.color,
  });
}
