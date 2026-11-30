import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../../core/widgets/clay_components.dart';

class ReaderLoadingView extends StatelessWidget {
  final String title;

  const ReaderLoadingView({
    super.key,
    required this.title,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: ClayColors.backgroundGradient,
      ),
      child: Center(
        child: ClayCard(
          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(
                width: 44,
                height: 44,
                child: CircularProgressIndicator(
                  strokeWidth: 3,
                  color: ClayColors.royalLilac,
                ),
              ),
              const SizedBox(height: 20),
              Text(
                'Opening $title...',
                style: GoogleFonts.inter(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: ClayColors.textDark,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 6),
              Text(
                'Preparing reading experience',
                style: GoogleFonts.inter(
                  fontSize: 12.5,
                  color: ClayColors.textMuted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
