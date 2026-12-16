import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/design/booklynn_tokens.dart';

/// Shared 2D analytics stage card for statistics, goals, calendar, and
/// reading-activity screens, pairing clean 2D visual summaries with an
/// accessible verified figures table toggle.
class AnalyticsSummaryStage extends StatefulWidget {
  const AnalyticsSummaryStage({
    super.key,
    required this.title,
    required this.subtitle,
    required this.child,
    this.height = 170,
    this.badgeText,
    this.accessibleSummaryRows = const [],
  });

  final String title;
  final String subtitle;
  final Widget child;
  final double height;
  final String? badgeText;
  final List<({String label, String value})> accessibleSummaryRows;

  @override
  State<AnalyticsSummaryStage> createState() => _AnalyticsSummaryStageState();
}

class _AnalyticsSummaryStageState extends State<AnalyticsSummaryStage> {
  bool _showDataTable = false;

  @override
  Widget build(BuildContext context) {
    final palette = BooklynnPalette.of(context);
    final isDark = palette.brightness == Brightness.dark;

    return Container(
      decoration: BoxDecoration(
        color: isDark ? palette.surface : const Color(0xFFFAF7FE),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: palette.border, width: 1.4),
        boxShadow: [
          BoxShadow(
            color: palette.shadow,
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 12, 10),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.title,
                        style: GoogleFonts.lora(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: palette.ink,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        widget.subtitle,
                        style: GoogleFonts.inter(
                          fontSize: 11.5,
                          color: palette.inkMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                if (widget.badgeText != null)
                  Container(
                    margin: const EdgeInsets.only(right: 6),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: palette.accentSoft.withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      widget.badgeText!,
                      style: GoogleFonts.inter(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: palette.accent,
                      ),
                    ),
                  ),
                if (widget.accessibleSummaryRows.isNotEmpty)
                  IconButton(
                    tooltip: _showDataTable
                        ? 'Hide data table'
                        : 'Accessible data table',
                    icon: Icon(
                      Icons.table_chart_outlined,
                      size: 19,
                      color: _showDataTable ? palette.accent : palette.inkMuted,
                    ),
                    onPressed: () =>
                        setState(() => _showDataTable = !_showDataTable),
                  ),
              ],
            ),
          ),
          SizedBox(
            height: widget.height,
            child: widget.child,
          ),
          if (_showDataTable && widget.accessibleSummaryRows.isNotEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
              decoration: BoxDecoration(
                color: isDark
                    ? palette.surfaceMuted
                    : palette.accentSoft.withValues(alpha: 0.20),
                border: Border(top: BorderSide(color: palette.border)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Verified Figures',
                    style: GoogleFonts.inter(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      color: palette.ink,
                    ),
                  ),
                  const SizedBox(height: 6),
                  for (final row in widget.accessibleSummaryRows)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2.5),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            row.label,
                            style: GoogleFonts.inter(
                              fontSize: 12,
                              color: palette.inkMuted,
                            ),
                          ),
                          Text(
                            row.value,
                            style: GoogleFonts.inter(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: palette.ink,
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
  }
}
