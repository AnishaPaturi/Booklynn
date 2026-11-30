import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../../core/widgets/clay_components.dart';

class ReaderErrorView extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;

  const ReaderErrorView({
    super.key,
    required this.message,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: ClayColors.backgroundGradient,
      ),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: ClayCard(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.menu_book_outlined,
                  size: 52,
                  color: ClayColors.coralDark,
                ),
                const SizedBox(height: 16),
                Text(
                  'Unable to Open Document',
                  style: GoogleFonts.inter(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: ClayColors.textDark,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  message,
                  style: GoogleFonts.inter(
                    fontSize: 13.5,
                    color: ClayColors.textMuted,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 22),
                ClayPillButton(
                  text: 'Retry',
                  icon: Icons.refresh,
                  onTap: onRetry,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
