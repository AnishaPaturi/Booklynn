import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../design/booklynn_tokens.dart';
import '../rendering3d/sanctuary_viewport.dart';
import 'analytics_scene_controller.dart';

/// Shared real-time 3D exhibition stage for Phase F screens (`40..47`),
/// pairing the genuine WebGL2 Three.js viewport with quantitative inspection
/// controls (`Ortho` flat comparison toggle, camera reset, accessible table
/// toggle, and native fallback surface).
class Analytics3DStage extends StatefulWidget {
  const Analytics3DStage({
    super.key,
    required this.controller,
    required this.title,
    required this.subtitle,
    required this.fallbackChild,
    this.height = 240,
    this.supportsOrtho = true,
    this.badgeText,
    this.accessibleSummaryRows = const [],
  });

  final Analytics3DSceneController controller;
  final String title;
  final String subtitle;
  final Widget fallbackChild;
  final double height;
  final bool supportsOrtho;
  final String? badgeText;
  final List<({String label, String value})> accessibleSummaryRows;

  @override
  State<Analytics3DStage> createState() => _Analytics3DStageState();
}

class _Analytics3DStageState extends State<Analytics3DStage> {
  bool _ortho = false;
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
          // Top control bar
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
                if (widget.supportsOrtho)
                  IconButton(
                    tooltip: _ortho
                        ? 'Switch to 3D perspective'
                        : 'Front orthographic inspect',
                    icon: Icon(
                      _ortho
                          ? Icons.view_in_ar_rounded
                          : Icons.straighten_rounded,
                      size: 19,
                      color: _ortho ? palette.accent : palette.inkMuted,
                    ),
                    onPressed: () {
                      setState(() => _ortho = !_ortho);
                      widget.controller.setOrthoInspection(_ortho);
                    },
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
                IconButton(
                  tooltip: 'Reset 3D camera',
                  icon: Icon(
                    Icons.center_focus_strong_rounded,
                    size: 19,
                    color: palette.inkMuted,
                  ),
                  onPressed: () {
                    setState(() => _ortho = false);
                    widget.controller.resetCamera();
                  },
                ),
              ],
            ),
          ),

          // Live Three.js WebGL2 Viewport + Native Fallback
          SizedBox(
            height: widget.height,
            child: Stack(
              fit: StackFit.expand,
              children: [
                SanctuaryViewport(
                  controller: widget.controller,
                  enablePicking: true,
                  fallbackBuilder: (context, status) => widget.fallbackChild,
                ),
                Positioned(
                  left: 12,
                  bottom: 10,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: (isDark ? Colors.black : Colors.white)
                          .withValues(alpha: 0.72),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: palette.border.withValues(alpha: 0.6),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.touch_app_rounded,
                            size: 13, color: palette.accent),
                        const SizedBox(width: 5),
                        Text(
                          _ortho
                              ? 'Front inspection · Drag or tap item'
                              : '3D Orbit · Drag, pinch or tap element',
                          style: GoogleFonts.inter(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            color: palette.inkMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Accessible Quantitative Data Table (opt-in overlay, screen-reader ready)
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
