import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../../core/widgets/clay_components.dart';
import '../../data/models/reader_settings.dart';
import '../../data/services/system_font_service.dart';

class ReaderSettingsPanel extends StatelessWidget {
  final ReaderSettings settings;
  final ValueChanged<ReaderThemeMode> onThemeChanged;
  final ValueChanged<double> onFontSizeChanged;
  final ValueChanged<double> onLineSpacingChanged;
  final ValueChanged<ReaderMargin> onMarginChanged;
  final ValueChanged<Axis> onPageLayoutChanged;
  final VoidCallback? onResetProgress;
  final VoidCallback? onOpenHistory;
  final Widget? displayControls;
  final ValueChanged<ReaderFont>? onFontChanged;
  final ValueChanged<String?>? onCustomFontChanged;
  final ValueChanged<ReaderWritingSystem>? onWritingSystemChanged;
  final ValueChanged<bool>? onBoldChanged;
  final ValueChanged<TextAlign>? onAlignmentChanged;
  final ValueChanged<double>? onParagraphSpacingChanged;
  final ValueChanged<double>? onParagraphIndentChanged;
  final ValueChanged<bool>? onHyphenationChanged;

  const ReaderSettingsPanel({
    super.key,
    required this.settings,
    required this.onThemeChanged,
    required this.onFontSizeChanged,
    required this.onLineSpacingChanged,
    required this.onMarginChanged,
    required this.onPageLayoutChanged,
    this.onResetProgress,
    this.onOpenHistory,
    this.displayControls,
    this.onFontChanged,
    this.onCustomFontChanged,
    this.onWritingSystemChanged,
    this.onBoldChanged,
    this.onAlignmentChanged,
    this.onParagraphSpacingChanged,
    this.onParagraphIndentChanged,
    this.onHyphenationChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Reading Preferences',
                    style: GoogleFonts.inter(
                      fontWeight: FontWeight.w800,
                      fontSize: 18,
                      color: ClayColors.textDark,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded,
                        color: ClayColors.deepPurple),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const Divider(color: Color(0xFFEDE5F8), height: 20),

              Text('Theme',
                  style: GoogleFonts.inter(fontWeight: FontWeight.w700)),
              Wrap(
                spacing: 8,
                children: [
                  for (final mode in ReaderThemeMode.values)
                    ChoiceChip(
                      label: Text(mode.label),
                      selected: settings.themeMode == mode,
                      onSelected: (selected) {
                        if (selected) onThemeChanged(mode);
                      },
                    ),
                ],
              ),
              const SizedBox(height: 18),

              if (onFontChanged != null) ...[
                DropdownButtonFormField<ReaderFont>(
                  initialValue: settings.font,
                  decoration: const InputDecoration(labelText: 'Font family'),
                  items: [
                    for (final font in ReaderFont.values)
                      DropdownMenuItem(value: font, child: Text(font.label)),
                  ],
                  onChanged: (font) {
                    if (font != null) onFontChanged!(font);
                  },
                ),
                const SizedBox(height: 10),
              ],
              if (onCustomFontChanged != null) ...[
                FutureBuilder<List<String>>(
                  future: SystemFontService().getAvailableSystemFonts(),
                  builder: (context, snapshot) {
                    final fonts = snapshot.data ?? const <String>[];
                    final selectedValue =
                        (settings.customFontFamily != null &&
                                fonts.contains(settings.customFontFamily))
                            ? settings.customFontFamily
                            : '';
                    return DropdownButtonFormField<String>(
                      initialValue: selectedValue ?? '',
                      decoration:
                          const InputDecoration(labelText: 'System font'),
                      items: [
                        const DropdownMenuItem(
                          value: '',
                          child: Text('Preset / Book Default'),
                        ),
                        for (final f in fonts)
                          DropdownMenuItem(value: f, child: Text(f)),
                      ],
                      onChanged: (val) {
                        onCustomFontChanged!(
                            val == null || val.isEmpty ? null : val);
                      },
                    );
                  },
                ),
                const SizedBox(height: 10),
              ],
              if (onWritingSystemChanged != null) ...[
                DropdownButtonFormField<ReaderWritingSystem>(
                  initialValue: settings.writingSystem,
                  decoration:
                      const InputDecoration(labelText: 'Writing system'),
                  items: [
                    for (final ws in ReaderWritingSystem.values)
                      DropdownMenuItem(value: ws, child: Text(ws.label)),
                  ],
                  onChanged: (ws) {
                    if (ws != null) onWritingSystemChanged!(ws);
                  },
                ),
                const SizedBox(height: 10),
              ],
              if (onFontChanged != null) ...[
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Bold text'),
                  value: settings.bold,
                  onChanged: onBoldChanged,
                ),
                DropdownButtonFormField<TextAlign>(
                  initialValue: settings.textAlign,
                  decoration:
                      const InputDecoration(labelText: 'Text alignment'),
                  items: const [
                    DropdownMenuItem(
                        value: TextAlign.left, child: Text('Left')),
                    DropdownMenuItem(
                        value: TextAlign.center, child: Text('Center')),
                    DropdownMenuItem(
                        value: TextAlign.right, child: Text('Right')),
                    DropdownMenuItem(
                        value: TextAlign.justify, child: Text('Justified')),
                  ],
                  onChanged: (alignment) {
                    if (alignment != null) onAlignmentChanged?.call(alignment);
                  },
                ),
                const SizedBox(height: 14),
              ],

              if (onParagraphSpacingChanged != null) ...[
                Text(
                    'Paragraph spacing (${settings.paragraphSpacing.round()} px)'),
                Slider(
                  min: 0,
                  max: 32,
                  divisions: 8,
                  value: settings.paragraphSpacing,
                  onChanged: onParagraphSpacingChanged,
                ),
              ],
              if (onParagraphIndentChanged != null) ...[
                Text(
                    'Paragraph indent (${settings.paragraphIndent.round()} px)'),
                Slider(
                  min: 0,
                  max: 32,
                  divisions: 8,
                  value: settings.paragraphIndent,
                  onChanged: onParagraphIndentChanged,
                ),
              ],
              if (onHyphenationChanged != null)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Automatic hyphenation'),
                  value: settings.hyphenation,
                  onChanged: onHyphenationChanged,
                ),

              // Font Size
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Font Size',
                      style: GoogleFonts.inter(
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                          color: ClayColors.textDark)),
                  Text('${settings.fontSize.round()} pt',
                      style: GoogleFonts.inter(
                          fontWeight: FontWeight.w700,
                          color: ClayColors.deepPurple)),
                ],
              ),
              SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 4,
                  thumbShape:
                      const RoundSliderThumbShape(enabledThumbRadius: 6),
                  activeTrackColor: ClayColors.deepPurple,
                  inactiveTrackColor: const Color(0xFFDDD2F5),
                  thumbColor: ClayColors.deepPurple,
                ),
                child: Slider(
                  value: settings.fontSize,
                  min: 12,
                  max: 32,
                  divisions: 20,
                  onChanged: onFontSizeChanged,
                ),
              ),
              const SizedBox(height: 10),

              // Line Spacing
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Line Spacing',
                      style: GoogleFonts.inter(
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                          color: ClayColors.textDark)),
                  Text(settings.lineSpacing.toStringAsFixed(1),
                      style: GoogleFonts.inter(
                          fontWeight: FontWeight.w700,
                          color: ClayColors.deepPurple)),
                ],
              ),
              SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 4,
                  thumbShape:
                      const RoundSliderThumbShape(enabledThumbRadius: 6),
                  activeTrackColor: ClayColors.deepPurple,
                  inactiveTrackColor: const Color(0xFFDDD2F5),
                  thumbColor: ClayColors.deepPurple,
                ),
                child: Slider(
                  value: settings.lineSpacing,
                  min: 1.0,
                  max: 2.5,
                  divisions: 15,
                  onChanged: onLineSpacingChanged,
                ),
              ),
              const SizedBox(height: 12),

              // Margins
              Text('Margins',
                  style: GoogleFonts.inter(
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                      color: ClayColors.textDark)),
              const SizedBox(height: 8),
              SegmentedButton<ReaderMargin>(
                segments: const [
                  ButtonSegment(
                      value: ReaderMargin.narrow, label: Text('Narrow')),
                  ButtonSegment(
                      value: ReaderMargin.medium, label: Text('Medium')),
                  ButtonSegment(value: ReaderMargin.wide, label: Text('Wide')),
                ],
                selected: {settings.margin},
                onSelectionChanged: (set) => onMarginChanged(set.first),
              ),
              const SizedBox(height: 12),

              // Page Layout
              Text('Scroll Direction',
                  style: GoogleFonts.inter(
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                      color: ClayColors.textDark)),
              const SizedBox(height: 8),
              SegmentedButton<Axis>(
                segments: const [
                  ButtonSegment(value: Axis.vertical, label: Text('Vertical')),
                  ButtonSegment(
                      value: Axis.horizontal, label: Text('Horizontal')),
                ],
                selected: {settings.pageLayout},
                onSelectionChanged: (set) => onPageLayoutChanged(set.first),
              ),

              if (displayControls != null) displayControls!,
              if (onOpenHistory != null)
                TextButton.icon(
                  icon: const Icon(Icons.history_rounded),
                  label: const Text('Reading History'),
                  onPressed: onOpenHistory,
                ),
              if (onResetProgress != null) ...[
                const Divider(color: Color(0xFFEDE5F8), height: 28),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Reading Progress',
                          style: GoogleFonts.inter(
                              fontWeight: FontWeight.w700,
                              fontSize: 13.5,
                              color: ClayColors.textDark),
                        ),
                        Text(
                          'Clear saved position and return to start',
                          style: GoogleFonts.inter(
                              fontSize: 11, color: ClayColors.textMuted),
                        ),
                      ],
                    ),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.redAccent,
                        side: const BorderSide(color: Colors.redAccent),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12)),
                      ),
                      icon: const Icon(Icons.restart_alt_rounded, size: 16),
                      label: const Text('Reset'),
                      onPressed: onResetProgress,
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
