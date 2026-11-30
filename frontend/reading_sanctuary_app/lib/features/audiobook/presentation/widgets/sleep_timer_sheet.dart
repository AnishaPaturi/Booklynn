import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../../core/widgets/clay_components.dart';
import '../../services/audiobook_sleep_timer_service.dart';
import '../../utils/audiobook_duration_utils.dart';

class SleepTimerSheet extends StatefulWidget {
  final AudiobookSleepTimerService sleepTimer;
  final VoidCallback onTimerStarted;

  const SleepTimerSheet({
    super.key,
    required this.sleepTimer,
    required this.onTimerStarted,
  });

  @override
  State<SleepTimerSheet> createState() => _SleepTimerSheetState();
}

class _SleepTimerSheetState extends State<SleepTimerSheet> {
  static const Color _inkDark = Color(0xFF1E1533);
  static const Color _inkMuted = Color(0xFF7D7496);

  bool _fadeOut = true;
  bool _shakeToExtend = true;
  bool _nightAppearance = true;

  @override
  Widget build(BuildContext context) {
    final isActive = widget.sleepTimer.isActive;
    final remaining = widget.sleepTimer.remaining;

    return Container(
      decoration: BoxDecoration(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFFFAF9FE),
            Color(0xFFF0EBF9),
          ],
        ),
        border: Border(
          top: BorderSide(
            color: Colors.white.withValues(alpha: 0.95),
            width: 1.4,
          ),
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF4C3978).withValues(alpha: 0.22),
            blurRadius: 24,
            offset: const Offset(0, -6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
        child: Stack(
          children: [
            SafeArea(
              top: false,
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(22, 12, 22, 22),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // 3D Clay Drag Handle
                    Center(
                      child: Container(
                        width: 48,
                        height: 8,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(999),
                          gradient: const LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Color(0xFFFFFFFF),
                              Color(0xFFE1DAEF),
                            ],
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF7B67AB)
                                  .withValues(alpha: 0.22),
                              blurRadius: 5,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Title + Cancel
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Sleep Timer',
                          style: GoogleFonts.inter(
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.3,
                            color: _inkDark,
                          ),
                        ),
                        if (isActive)
                          TextButton.icon(
                            icon: const Icon(Icons.close_rounded, size: 16),
                            label: const Text('Cancel'),
                            style: TextButton.styleFrom(
                              foregroundColor: ClayColors.coralDark,
                            ),
                            onPressed: () {
                              widget.sleepTimer.cancel();
                              setState(() {});
                            },
                          ),
                      ],
                    ),

                    if (isActive && remaining != null) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 12),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(18),
                          gradient: const LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              Color(0xFFEDE8FC),
                              Color(0xFFE0D7F9),
                            ],
                          ),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.85),
                          ),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              children: [
                                const Icon(Icons.bedtime_rounded,
                                    color: ClayColors.deepPurple, size: 20),
                                const SizedBox(width: 8),
                                Text(
                                  'Time remaining:',
                                  style: GoogleFonts.inter(
                                    fontWeight: FontWeight.w600,
                                    color: _inkDark,
                                  ),
                                ),
                              ],
                            ),
                            Text(
                              AudiobookDurationUtils.formatDuration(remaining),
                              style: GoogleFonts.inter(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                color: ClayColors.deepPurple,
                                fontFeatures: const [
                                  FontFeature.tabularFigures()
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: _ClayBoundaryPillButton(
                              label: '+5 min',
                              onTap: () {
                                widget.sleepTimer
                                    .extend(amount: const Duration(minutes: 5));
                                setState(() {});
                              },
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _ClayBoundaryPillButton(
                              label: '+15 min',
                              onTap: () {
                                widget.sleepTimer.extend(
                                    amount: const Duration(minutes: 15));
                                setState(() {});
                              },
                            ),
                          ),
                        ],
                      ),
                    ],

                    const SizedBox(height: 16),
                    Text(
                      'Duration',
                      style: GoogleFonts.inter(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: _inkMuted,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        for (final minutes in const [15, 30, 45, 60])
                          _ClayDurationPill(
                            label: '$minutes min',
                            onTap: () {
                              widget.sleepTimer.startDurationTimer(
                                Duration(minutes: minutes),
                                fadeOut: _fadeOut,
                                enableShake: _shakeToExtend,
                                enableNightAppearance: _nightAppearance,
                              );
                              widget.onTimerStarted();
                              Navigator.pop(context);
                            },
                          ),
                      ],
                    ),

                    const SizedBox(height: 18),
                    Text(
                      'Stops at boundary',
                      style: GoogleFonts.inter(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: _inkMuted,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: _ClayBoundaryPillButton(
                            icon: Icons.bookmark_border_rounded,
                            label: 'End of chapter',
                            onTap: () {
                              widget.sleepTimer.startChapterEndTimer(
                                enableNightAppearance: _nightAppearance,
                              );
                              widget.onTimerStarted();
                              Navigator.pop(context);
                            },
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _ClayBoundaryPillButton(
                            icon: Icons.skip_next_rounded,
                            label: 'End of track',
                            onTap: () {
                              widget.sleepTimer.startTrackEndTimer(
                                enableNightAppearance: _nightAppearance,
                              );
                              widget.onTimerStarted();
                              Navigator.pop(context);
                            },
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 20),
                    // Recessed clay groove divider
                    Container(
                      height: 6,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(999),
                        gradient: const LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Color(0xFFDDD5EE),
                            Color(0xFFF8F5FD),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),

                    _ClaySettingSwitchRow(
                      title: 'Fade-out volume smoothly',
                      subtitle: 'Lowers volume over final 20s',
                      value: _fadeOut,
                      onChanged: (val) => setState(() => _fadeOut = val),
                    ),
                    _ClaySettingSwitchRow(
                      title: 'Shake to extend',
                      subtitle: 'Shake phone to add 5 minutes',
                      value: _shakeToExtend,
                      onChanged: (val) => setState(() => _shakeToExtend = val),
                    ),
                    _ClaySettingSwitchRow(
                      title: 'Night appearance',
                      subtitle: 'Ultra-dim warm player interface',
                      value: _nightAppearance,
                      onChanged: (val) =>
                          setState(() => _nightAppearance = val),
                    ),
                  ],
                ),
              ),
            ),
            const _SleepSheetSparklesOverlay(),
          ],
        ),
      ),
    );
  }
}

class _ClayDurationPill extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _ClayDurationPill({
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            gradient: const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color(0xFFD5D1FB),
                Color(0xFFB9BDF3),
              ],
            ),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.80),
              width: 1.0,
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF6B65B8).withValues(alpha: 0.28),
                blurRadius: 8,
                offset: const Offset(0, 4),
              ),
              BoxShadow(
                color: Colors.white.withValues(alpha: 0.85),
                blurRadius: 3,
                offset: const Offset(0, -1.5),
              ),
            ],
          ),
          child: Text(
            label,
            style: GoogleFonts.inter(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: const Color(0xFF1E1533),
            ),
          ),
        ),
      ),
    );
  }
}

class _ClayBoundaryPillButton extends StatelessWidget {
  final IconData? icon;
  final String label;
  final VoidCallback onTap;

  const _ClayBoundaryPillButton({
    this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            gradient: const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color(0xFFFFFEFB),
                Color(0xFFF2EDF9),
              ],
            ),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.95),
              width: 1.1,
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF7B67AB).withValues(alpha: 0.22),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
              BoxShadow(
                color: Colors.white.withValues(alpha: 0.90),
                blurRadius: 3,
                offset: const Offset(0, -1.5),
              ),
            ],
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 18, color: const Color(0xFF1E1533)),
                  const SizedBox(width: 7),
                ],
                Text(
                  label,
                  style: GoogleFonts.inter(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF1E1533),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ClaySettingSwitchRow extends StatelessWidget {
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  const _ClaySettingSwitchRow({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => onChanged(!value),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: GoogleFonts.inter(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      color: const Color(0xFF1E1533),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: GoogleFonts.inter(
                      fontSize: 12,
                      color: const Color(0xFF6B6284),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            _ClayPurpleSwitch(value: value, onChanged: onChanged),
          ],
        ),
      ),
    );
  }
}

class _ClayPurpleSwitch extends StatelessWidget {
  final bool value;
  final ValueChanged<bool> onChanged;

  const _ClayPurpleSwitch({
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      toggled: value,
      child: GestureDetector(
        onTap: () => onChanged(!value),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          width: 54,
          height: 30,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            gradient: value
                ? const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color(0xFF937CF5),
                      Color(0xFF7961EA),
                    ],
                  )
                : const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color(0xFFD9D2EA),
                      Color(0xFFE7E1F5),
                    ],
                  ),
            boxShadow: [
              BoxShadow(
                color: (value
                        ? const Color(0xFF6B53DC)
                        : const Color(0xFF7B67AB))
                    .withValues(alpha: 0.25),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: AnimatedAlign(
            duration: const Duration(milliseconds: 180),
            alignment: value ? Alignment.centerRight : Alignment.centerLeft,
            child: Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: value
                    ? const RadialGradient(
                        center: Alignment(-0.3, -0.35),
                        radius: 0.9,
                        colors: [
                          Color(0xFF9882F8),
                          Color(0xFF6B52DE),
                          Color(0xFF533AC0),
                        ],
                      )
                    : const RadialGradient(
                        center: Alignment(-0.3, -0.35),
                        radius: 0.9,
                        colors: [
                          Color(0xFFFFFFFF),
                          Color(0xFFEDE8F8),
                        ],
                      ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.18),
                    blurRadius: 4,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SleepSheetSparklesOverlay extends StatelessWidget {
  const _SleepSheetSparklesOverlay();

  @override
  Widget build(BuildContext context) {
    return const IgnorePointer(
      child: Stack(
        children: [
          Positioned(
            right: 26,
            top: 26,
            child: _SheetSparkle(size: 16, color: Color(0xFFEDD077)),
          ),
          Positioned(
            right: 54,
            top: 52,
            child: _SheetSparkle(size: 13, color: Color(0xFFF1A682)),
          ),
          Positioned(
            right: 22,
            top: 72,
            child: _SheetSparkle(size: 10, color: Color(0xFFEDD077)),
          ),
          Positioned(
            right: 36,
            top: 196,
            child: _SheetSparkle(size: 12, color: Color(0xFFF1A682)),
          ),
          Positioned(
            left: 16,
            bottom: 106,
            child: _SheetSparkle(size: 13, color: Color(0xFFF1A682)),
          ),
          Positioned(
            right: 112,
            bottom: 94,
            child: _SheetSparkle(size: 15, color: Color(0xFFEDD077)),
          ),
          Positioned(
            right: 116,
            bottom: 34,
            child: _SheetSparkle(size: 12, color: Color(0xFFEDD077)),
          ),
        ],
      ),
    );
  }
}

class _SheetSparkle extends StatelessWidget {
  final double size;
  final Color color;

  const _SheetSparkle({
    required this.size,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _SheetSparklePainter(color),
    );
  }
}

class _SheetSparklePainter extends CustomPainter {
  final Color color;

  const _SheetSparklePainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final inner = (size.width / 2) * 0.24;

    final path = Path()
      ..moveTo(cx, 0)
      ..quadraticBezierTo(cx + inner * 0.6, cy - inner * 0.6, size.width, cy)
      ..quadraticBezierTo(cx + inner * 0.6, cy + inner * 0.6, cx, size.height)
      ..quadraticBezierTo(cx - inner * 0.6, cy + inner * 0.6, 0, cy)
      ..quadraticBezierTo(cx - inner * 0.6, cy - inner * 0.6, cx, 0)
      ..close();

    canvas.drawPath(
      path,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.lerp(color, Colors.white, 0.35)!,
            color,
            Color.lerp(color, const Color(0xFF9C5E45), 0.25)!,
          ],
        ).createShader(Offset.zero & size),
    );
  }

  @override
  bool shouldRepaint(_SheetSparklePainter oldDelegate) =>
      oldDelegate.color != color;
}
