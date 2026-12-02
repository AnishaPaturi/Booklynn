import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/widgets/clay_components.dart';

/// Shared 3D pastel clay scaffold backdrop with decorative edge sparkles.
class TtsClayScaffold extends StatelessWidget {
  const TtsClayScaffold({
    super.key,
    required this.title,
    required this.onBack,
    required this.body,
    this.actions = const [],
    this.busy = false,
  });

  final String title;
  final VoidCallback onBack;
  final Widget body;
  final List<Widget> actions;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ClayColors.background,
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color(0xFFF6F2FD),
              Color(0xFFEDE6FA),
              Color(0xFFF4F0FA),
            ],
            stops: [0.0, 0.55, 1.0],
          ),
        ),
        child: Stack(
          children: [
            const _TtsDecorativeSparkles(),
            SafeArea(
              bottom: false,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 680),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _TtsClayHeader(
                        title: title,
                        onBack: onBack,
                        actions: actions,
                      ),
                      if (busy)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(99),
                            child: const LinearProgressIndicator(
                              minHeight: 4,
                              color: ClayColors.royalLilac,
                              backgroundColor: ClayColors.pastelMutedViolet,
                            ),
                          ),
                        ),
                      Expanded(child: body),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TtsClayHeader extends StatelessWidget {
  const _TtsClayHeader({
    required this.title,
    required this.onBack,
    required this.actions,
  });

  final String title;
  final VoidCallback onBack;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClayCircleIconButton(
            icon: Icons.menu_rounded,
            tooltip: 'Open menu',
            size: 38,
            iconSize: 20,
            onTap: () => Scaffold.maybeOf(context)?.openDrawer(),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              ClayCircleIconButton(
                icon: Icons.arrow_back_rounded,
                tooltip: 'Back',
                size: 36,
                iconSize: 19,
                onTap: onBack,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.nunito(
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                    color: const Color(0xFF1F1933),
                    letterSpacing: -0.4,
                  ),
                ),
              ),
              ...actions,
            ],
          ),
        ],
      ),
    );
  }
}

/// Raised 3D circular clay button used in the TTS feature headers.
class ClayCircleIconButton extends StatelessWidget {
  const ClayCircleIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.size = 38,
    this.iconSize = 20,
    this.accentTint = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final double size;
  final double iconSize;
  final bool accentTint;

  @override
  Widget build(BuildContext context) {
    final gradientColors = accentTint
        ? const [Color(0xFFC9BEF3), Color(0xFFB3A4EB), Color(0xFF9D8CDF)]
        : const [Color(0xFFF0ECFD), Color(0xFFDDD5F7), Color(0xFFCBC0EE)];

    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.transparent,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: gradientColors,
              ),
              border: Border.all(
                color: Colors.white.withValues(alpha: accentTint ? 0.45 : 0.7),
                width: 1,
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF5D4D9B)
                      .withValues(alpha: accentTint ? 0.28 : 0.2),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
                BoxShadow(
                  color: Colors.white.withValues(alpha: 0.75),
                  blurRadius: 3,
                  offset: const Offset(-1, -1),
                ),
              ],
            ),
            child: Icon(
              icon,
              size: iconSize,
              color: const Color(0xFF231C38),
            ),
          ),
        ),
      ),
    );
  }
}

/// Soft porcelain 3D clay surface decoration shared across cards and pills.
BoxDecoration clayPorcelainDecoration({
  double borderRadius = 20,
  List<Color>? gradientColors,
  Color shadowColor = const Color(0xFF7D6CB0),
  double shadowAlpha = 0.17,
  Color borderColor = Colors.white,
  double borderAlpha = 0.9,
}) {
  return BoxDecoration(
    borderRadius: BorderRadius.circular(borderRadius),
    gradient: LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: gradientColors ??
          const [
            Color(0xFFFFFFFF),
            Color(0xFFFAF8FF),
            Color(0xFFF0EBF9),
          ],
      stops: (gradientColors == null || gradientColors.length == 3)
          ? const [0.0, 0.55, 1.0]
          : null,
    ),
    border: Border.all(
      color: borderColor.withValues(alpha: borderAlpha),
      width: 1.2,
    ),
    boxShadow: [
      BoxShadow(
        color: shadowColor.withValues(alpha: shadowAlpha),
        blurRadius: 14,
        offset: const Offset(0, 6),
      ),
      BoxShadow(
        color: const Color(0xFF3E3166).withValues(alpha: 0.06),
        blurRadius: 4,
        offset: const Offset(0, 2),
      ),
      BoxShadow(
        color: Colors.white.withValues(alpha: 0.9),
        blurRadius: 4,
        offset: const Offset(0, -2),
      ),
    ],
  );
}

/// Plump 3D clay action pill button with neutral, primary, and disabled states.
class ClayActionPillButton extends StatelessWidget {
  const ClayActionPillButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.primary = false,
    this.borderRadius = 20,
    this.horizontalPadding = 20,
    this.verticalPadding = 12,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool primary;
  final double borderRadius;
  final double horizontalPadding;
  final double verticalPadding;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final List<Color> gradientColors;
    final Color textColor;
    final Color shadowColor;
    final double shadowAlpha;
    final double borderAlpha;

    if (primary && enabled) {
      gradientColors = const [
        Color(0xFF9485F1),
        Color(0xFF7867E6),
        Color(0xFF604FD1),
      ];
      textColor = Colors.white;
      shadowColor = const Color(0xFF5E4BCE);
      shadowAlpha = 0.34;
      borderAlpha = 0.35;
    } else if (primary && !enabled) {
      gradientColors = const [
        Color(0xFFD6CFF0),
        Color(0xFFC5BCE5),
        Color(0xFFB5ABD8),
      ];
      textColor = const Color(0xFF6D6585);
      shadowColor = const Color(0xFF6B59A8);
      shadowAlpha = 0.22;
      borderAlpha = 0.55;
    } else {
      gradientColors = const [
        Color(0xFFFFFFFF),
        Color(0xFFFAF8FF),
        Color(0xFFEEE9F8),
      ];
      textColor =
          enabled ? const Color(0xFF1F1933) : const Color(0xFF7A7292);
      shadowColor = const Color(0xFF7D6CB0);
      shadowAlpha = 0.18;
      borderAlpha = 0.9;
    }

    return AnimatedOpacity(
      duration: const Duration(milliseconds: 150),
      opacity: !primary && !enabled ? 0.65 : 1.0,
      child: DecoratedBox(
        decoration: clayPorcelainDecoration(
          borderRadius: borderRadius,
          gradientColors: gradientColors,
          shadowColor: shadowColor,
          shadowAlpha: shadowAlpha,
          borderAlpha: borderAlpha,
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(borderRadius),
            onTap: onPressed,
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: horizontalPadding,
                vertical: verticalPadding,
              ),
              child: Text(
                label,
                style: GoogleFonts.inter(
                  fontSize: 15,
                  fontWeight: primary ? FontWeight.w600 : FontWeight.w500,
                  color: textColor,
                  letterSpacing: -0.15,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Outlined purple-bordered input decoration matching the clay dialog style.
InputDecoration clayDialogInputDecoration({
  String? labelText,
  String? hintText,
}) {
  const borderColor = Color(0xFF7B67D9);
  const border = OutlineInputBorder(
    borderRadius: BorderRadius.all(Radius.circular(14)),
    borderSide: BorderSide(color: borderColor, width: 2.0),
  );
  final labelStyle = GoogleFonts.inter(
    fontSize: 13.5,
    fontWeight: FontWeight.w500,
    color: const Color(0xFF241B3B),
  );
  return InputDecoration(
    labelText: labelText,
    hintText: hintText,
    labelStyle: labelStyle,
    floatingLabelStyle: labelStyle,
    floatingLabelBehavior: FloatingLabelBehavior.always,
    hintStyle: GoogleFonts.inter(
      fontSize: 14,
      color: const Color(0xFF7A7292),
    ),
    filled: true,
    fillColor: const Color(0xFFFDFCFF),
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    border: border,
    enabledBorder: border,
    focusedBorder: border,
  );
}

/// 3D porcelain clay modal dialog with title, body, Cancel, and primary CTA.
class ClayDialog extends StatelessWidget {
  const ClayDialog({
    super.key,
    required this.title,
    required this.content,
    required this.confirmLabel,
    required this.onConfirm,
    this.onCancel,
    this.maxWidth = 340,
  });

  final String title;
  final Widget content;
  final String confirmLabel;
  final VoidCallback onConfirm;
  final VoidCallback? onCancel;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Container(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 22),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            gradient: const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color(0xFFFFFFFF),
                Color(0xFFFAF8FF),
                Color(0xFFF0EBF9),
              ],
              stops: [0.0, 0.55, 1.0],
            ),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.95),
              width: 1.4,
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF4F3E8C).withValues(alpha: 0.24),
                blurRadius: 28,
                offset: const Offset(0, 14),
              ),
              BoxShadow(
                color: const Color(0xFF2B234A).withValues(alpha: 0.12),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
              BoxShadow(
                color: Colors.white.withValues(alpha: 0.9),
                blurRadius: 4,
                offset: const Offset(0, -2),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                title,
                style: GoogleFonts.nunito(
                  fontSize: 22.5,
                  fontWeight: FontWeight.w900,
                  color: const Color(0xFF241B3B),
                  letterSpacing: -0.35,
                ),
              ),
              const SizedBox(height: 16),
              content,
              const SizedBox(height: 22),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: onCancel ?? () => Navigator.pop(context),
                    style: TextButton.styleFrom(
                      foregroundColor: const Color(0xFF241B3B),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      textStyle: GoogleFonts.inter(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: 12),
                  ClayActionPillButton(
                    label: confirmLabel,
                    primary: true,
                    borderRadius: 16,
                    horizontalPadding: 24,
                    verticalPadding: 12,
                    onPressed: onConfirm,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Soft lavender-tinted clay pill for status and empty-state notices.
class ClayTintedPill extends StatelessWidget {
  const ClayTintedPill({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFFEBE4FC),
            Color(0xFFDAD1F5),
            Color(0xFFCABEEB),
          ],
        ),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.65),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF6B59A8).withValues(alpha: 0.2),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
          BoxShadow(
            color: Colors.white.withValues(alpha: 0.8),
            blurRadius: 3,
            offset: const Offset(0, -1),
          ),
        ],
      ),
      child: Text(
        text,
        style: GoogleFonts.inter(
          fontSize: 13.8,
          fontWeight: FontWeight.w500,
          color: const Color(0xFF1F1933),
        ),
      ),
    );
  }
}

class _TtsDecorativeSparkles extends StatelessWidget {
  const _TtsDecorativeSparkles();

  @override
  Widget build(BuildContext context) {
    return const Positioned.fill(
      child: IgnorePointer(
        child: ExcludeSemantics(
          child: CustomPaint(
            painter: _TtsSparklePainter(),
          ),
        ),
      ),
    );
  }
}

class _TtsSparklePainter extends CustomPainter {
  const _TtsSparklePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    _drawFourPointSparkle(
        canvas, Offset(12, h * 0.22), 6, const Color(0xFFF6B5B9));
    _drawFivePointStar(
        canvas, Offset(w - 14, h * 0.24), 7.5, const Color(0xFFF7BC9E));
    _drawFivePointStar(
        canvas, Offset(w - 13, h * 0.42), 7.5, const Color(0xFFFBE18C));
    _drawFourPointSparkle(
        canvas, Offset(16, h * 0.45), 6.5, const Color(0xFFF4A98E));
    _drawFivePointStar(
        canvas, Offset(11, h * 0.48), 6.5, const Color(0xFFA8DDD0));
    _drawFourPointSparkle(
        canvas, Offset(w - 14, h * 0.66), 6.5, const Color(0xFFF5BFC9));
    _drawFourPointSparkle(
        canvas, Offset(w - 38, h * 0.88), 5.5, const Color(0xFFFAD87C));
    _drawFivePointStar(
        canvas, Offset(w - 20, h * 0.90), 8, const Color(0xFFF3AC92));
  }

  void _drawFourPointSparkle(
      Canvas canvas, Offset center, double radius, Color color) {
    final path = Path()
      ..moveTo(center.dx, center.dy - radius)
      ..quadraticBezierTo(center.dx + radius * 0.22, center.dy - radius * 0.22,
          center.dx + radius, center.dy)
      ..quadraticBezierTo(center.dx + radius * 0.22, center.dy + radius * 0.22,
          center.dx, center.dy + radius)
      ..quadraticBezierTo(center.dx - radius * 0.22, center.dy + radius * 0.22,
          center.dx - radius, center.dy)
      ..quadraticBezierTo(center.dx - radius * 0.22, center.dy - radius * 0.22,
          center.dx, center.dy - radius)
      ..close();
    canvas.drawPath(path, Paint()..color = color.withValues(alpha: 0.88));
  }

  void _drawFivePointStar(
      Canvas canvas, Offset center, double outerRadius, Color color) {
    final innerRadius = outerRadius * 0.48;
    final path = Path();
    for (var i = 0; i < 10; i++) {
      final radius = i.isEven ? outerRadius : innerRadius;
      final angle = -math.pi / 2 + i * math.pi / 5;
      final point = Offset(
        center.dx + radius * math.cos(angle),
        center.dy + radius * math.sin(angle),
      );
      if (i == 0) {
        path.moveTo(point.dx, point.dy);
      } else {
        path.lineTo(point.dx, point.dy);
      }
    }
    path.close();
    canvas.drawPath(
      path,
      Paint()
        ..color = color.withValues(alpha: 0.9)
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(covariant _TtsSparklePainter oldDelegate) => false;
}
