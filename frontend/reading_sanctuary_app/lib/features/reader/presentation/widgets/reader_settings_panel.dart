import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../../core/widgets/clay_components.dart';
import '../../data/models/reader_settings.dart';
import '../../data/services/system_font_service.dart';

class ReaderSettingsPanel extends StatefulWidget {
  final ReaderSettings settings;
  final ValueChanged<double> onFontSizeChanged;
  final ValueChanged<double> onLineSpacingChanged;
  final ValueChanged<ReaderMargin> onMarginChanged;
  final ValueChanged<Axis> onPageLayoutChanged;
  final VoidCallback? onResetProgress;
  final VoidCallback? onOpenHistory;
  final VoidCallback? onToggleEpubDayNight;
  final Widget? displayControls;
  final ValueChanged<bool>? onReadingPreset;
  final ValueChanged<ReaderFont>? onFontChanged;
  final ValueChanged<String?>? onCustomFontChanged;
  final ValueChanged<ReaderWritingSystem>? onWritingSystemChanged;
  final ValueChanged<bool>? onBoldChanged;
  final ValueChanged<int>? onFontWeightChanged;
  final ValueChanged<TextAlign>? onAlignmentChanged;
  final ValueChanged<ReaderTextAlignment>? onTextAlignmentChanged;
  final ValueChanged<double>? onParagraphSpacingChanged;
  final ValueChanged<double>? onParagraphIndentChanged;
  final ValueChanged<bool>? onHyphenationChanged;
  final ValueChanged<bool>? onPageMarginsEnabledChanged;
  final ValueChanged<bool>? onTwoPageLandscapeChanged;
  final ValueChanged<bool>? onFlipAnimationChanged;
  final ValueChanged<bool>? onVolumeButtonsFlipChanged;
  final ValueChanged<ReaderPageIndicator>? onHorizontalIndicatorChanged;
  final ValueChanged<ReaderTouchFlipScheme>? onHorizontalTouchSchemeChanged;
  final ValueChanged<ReaderPageIndicator>? onVerticalIndicatorChanged;
  final ValueChanged<ReaderTouchFlipScheme>? onVerticalTouchSchemeChanged;
  final ValueChanged<bool>? onFullScreenChanged;
  final ValueChanged<bool>? onKeepScreenOnChanged;
  final VoidCallback? onOpenTranslator;
  final VoidCallback? onOpenDictionary;
  final VoidCallback? onOpenWebSearch;
  final String? detectedLanguage;

  const ReaderSettingsPanel({
    super.key,
    required this.settings,
    required this.onFontSizeChanged,
    required this.onLineSpacingChanged,
    required this.onMarginChanged,
    required this.onPageLayoutChanged,
    this.onResetProgress,
    this.onOpenHistory,
    this.onToggleEpubDayNight,
    this.displayControls,
    this.onReadingPreset,
    this.onFontChanged,
    this.onCustomFontChanged,
    this.onWritingSystemChanged,
    this.onBoldChanged,
    this.onFontWeightChanged,
    this.onAlignmentChanged,
    this.onTextAlignmentChanged,
    this.onParagraphSpacingChanged,
    this.onParagraphIndentChanged,
    this.onHyphenationChanged,
    this.onPageMarginsEnabledChanged,
    this.onTwoPageLandscapeChanged,
    this.onFlipAnimationChanged,
    this.onVolumeButtonsFlipChanged,
    this.onHorizontalIndicatorChanged,
    this.onHorizontalTouchSchemeChanged,
    this.onVerticalIndicatorChanged,
    this.onVerticalTouchSchemeChanged,
    this.onFullScreenChanged,
    this.onKeepScreenOnChanged,
    this.onOpenTranslator,
    this.onOpenDictionary,
    this.onOpenWebSearch,
    this.detectedLanguage,
  });

  @override
  State<ReaderSettingsPanel> createState() => _ReaderSettingsPanelState();
}

class _ReaderSettingsPanelState extends State<ReaderSettingsPanel> {
  final _fontService = SystemFontService();
  late Future<List<String>> _systemFontsFuture;
  late Future<List<CustomFontEntry>> _customFontsFuture;

  @override
  void initState() {
    super.initState();
    _reloadFonts();
  }

  void _reloadFonts() {
    _systemFontsFuture = _fontService.getAvailableSystemFonts();
    _customFontsFuture = _fontService.getCustomFonts();
  }

  Future<void> _importCustomFont() async {
    final entry = await _fontService.importCustomFont();
    if (!mounted || entry == null) return;
    setState(_reloadFonts);
    widget.onCustomFontChanged?.call(entry.family);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Added font "${entry.family}" as active font')),
    );
  }

  Widget _sectionTitle(String title) => Padding(
        padding: const EdgeInsets.only(top: 16, bottom: 8),
        child: Text(
          title,
          style: GoogleFonts.inter(
            fontWeight: FontWeight.w800,
            fontSize: 14,
            color: ClayColors.deepPurple,
          ),
        ),
      );

  Widget _fieldLabel(String label) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(
          label,
          style: GoogleFonts.inter(
            fontWeight: FontWeight.w600,
            fontSize: 13,
            color: ClayColors.textDark,
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final settings = widget.settings;
    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.88,
      ),
      decoration: const BoxDecoration(
        color: Color(0xFFFAF7FE),
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 18),
      child: Material(
        type: MaterialType.transparency,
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
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Book Settings',
                          style: GoogleFonts.inter(
                            fontWeight: FontWeight.w800,
                            fontSize: 18,
                            color: ClayColors.textDark,
                          ),
                        ),
                        Text(
                          'Saved for this book only',
                          style: GoogleFonts.inter(
                            fontSize: 11.5,
                            color: ClayColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded,
                          color: ClayColors.deepPurple),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
                const Divider(color: Color(0xFFEDE5F8), height: 18),
                if (widget.onReadingPreset case final apply?) ...[
                  _fieldLabel('Reading presets'),
                  Wrap(spacing: 8, runSpacing: 6, children: [
                    OutlinedButton(
                      onPressed: () => apply(false),
                      child: const Text('Spaced text'),
                    ),
                    OutlinedButton(
                      onPressed: () => apply(true),
                      child: const Text('Large text'),
                    ),
                  ]),
                  const SizedBox(height: 10),
                ],
                if (widget.onToggleEpubDayNight case final toggle?) ...[
                  OutlinedButton.icon(
                    onPressed: toggle,
                    icon: Icon(settings.themeMode.isDark
                        ? Icons.light_mode_outlined
                        : Icons.dark_mode_outlined),
                    label: Text(settings.themeMode.isDark
                        ? 'Switch to day mode'
                        : 'Switch to night mode'),
                  ),
                  const SizedBox(height: 12),
                ],
                _sectionTitle('Page Layout'),
                _fieldLabel('Page Flipping'),
                SegmentedButton<Axis>(
                  segments: const [
                    ButtonSegment(
                        value: Axis.vertical,
                        icon: Icon(Icons.swap_vert_rounded, size: 18),
                        label: Text('Vertical')),
                    ButtonSegment(
                        value: Axis.horizontal,
                        icon: Icon(Icons.swap_horiz_rounded, size: 18),
                        label: Text('Horizontal')),
                  ],
                  selected: {settings.pageLayout},
                  onSelectionChanged: (set) =>
                      widget.onPageLayoutChanged(set.first),
                ),
                const SizedBox(height: 10),
                if (widget.onTwoPageLandscapeChanged != null)
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Two pages in landscape'),
                    value: settings.twoPageLandscape,
                    onChanged: widget.onTwoPageLandscapeChanged,
                  ),
                if (widget.onPageMarginsEnabledChanged != null)
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Page margins'),
                    value: settings.pageMarginsEnabled,
                    onChanged: widget.onPageMarginsEnabledChanged,
                  ),
                if (settings.pageMarginsEnabled) ...[
                  _fieldLabel('Margin width'),
                  SegmentedButton<ReaderMargin>(
                    segments: const [
                      ButtonSegment(
                          value: ReaderMargin.narrow, label: Text('Narrow')),
                      ButtonSegment(
                          value: ReaderMargin.medium, label: Text('Medium')),
                      ButtonSegment(
                          value: ReaderMargin.wide, label: Text('Wide')),
                    ],
                    selected: {settings.margin},
                    onSelectionChanged: (set) =>
                        widget.onMarginChanged(set.first),
                  ),
                ],
                _sectionTitle('Font Face & Language'),
                if (widget.detectedLanguage != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEDE5F8),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.translate_rounded,
                              size: 16, color: ClayColors.deepPurple),
                          const SizedBox(width: 8),
                          Text(
                            'Detected language: ${widget.detectedLanguage}',
                            style: GoogleFonts.inter(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: ClayColors.textDark,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                if (widget.onFontChanged != null) ...[
                  _fieldLabel('Font presets (Embedded & Downloadable)'),
                  GridView.count(
                    crossAxisCount: 3,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                    childAspectRatio: 2.5,
                    children: [
                      for (final font in ReaderFont.values)
                        _FontGridTile(
                          label: font.label,
                          selected: settings.customFontFamily == null &&
                              settings.font == font,
                          onTap: () => widget.onFontChanged!(font),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                ],
                if (widget.onCustomFontChanged != null) ...[
                  FutureBuilder<List<String>>(
                    future: _systemFontsFuture,
                    builder: (context, snapshot) {
                      final fonts = snapshot.data ?? const <String>[];
                      final selectedValue =
                          (settings.customFontFamily != null &&
                                  fonts.contains(settings.customFontFamily))
                              ? settings.customFontFamily!
                              : '';
                      return DropdownButtonFormField<String>(
                        initialValue: selectedValue,
                        decoration: const InputDecoration(
                          labelText: 'Word, Google & System Fonts',
                        ),
                        items: [
                          const DropdownMenuItem(
                            value: '',
                            child: Text('Use preset font above'),
                          ),
                          for (final f in fonts)
                            DropdownMenuItem(value: f, child: Text(f)),
                        ],
                        onChanged: (val) {
                          widget.onCustomFontChanged!(
                              val == null || val.isEmpty ? null : val);
                        },
                      );
                    },
                  ),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _fieldLabel('My Fonts (Custom .ttf / .otf)'),
                      TextButton.icon(
                        onPressed: _importCustomFont,
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: const Text('Add Font'),
                      ),
                    ],
                  ),
                  FutureBuilder<List<CustomFontEntry>>(
                    future: _customFontsFuture,
                    builder: (context, snapshot) {
                      final custom = snapshot.data ?? const <CustomFontEntry>[];
                      if (custom.isEmpty) {
                        return Text(
                          'Import any .ttf or .otf font file to use as your reading font.',
                          style: GoogleFonts.inter(
                              fontSize: 12, color: ClayColors.textMuted),
                        );
                      }
                      return Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          for (final entry in custom)
                            InputChip(
                              label: Text(entry.family),
                              selected:
                                  settings.customFontFamily == entry.family,
                              onSelected: (_) =>
                                  widget.onCustomFontChanged!(entry.family),
                              onDeleted: () async {
                                await _fontService
                                    .removeCustomFont(entry.family);
                                if (settings.customFontFamily == entry.family) {
                                  widget.onCustomFontChanged!(null);
                                }
                                if (mounted) setState(_reloadFonts);
                              },
                            ),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 10),
                ],
                if (widget.onWritingSystemChanged != null) ...[
                  DropdownButtonFormField<ReaderWritingSystem>(
                    initialValue: settings.writingSystem,
                    decoration:
                        const InputDecoration(labelText: 'Writing system'),
                    items: [
                      for (final ws in ReaderWritingSystem.values)
                        DropdownMenuItem(value: ws, child: Text(ws.label)),
                    ],
                    onChanged: (ws) {
                      if (ws != null) widget.onWritingSystemChanged!(ws);
                    },
                  ),
                  const SizedBox(height: 10),
                ],
                _sectionTitle('Size, Thickness & Paragraph'),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _fieldLabel('Font Size'),
                    Row(
                      children: [
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          onPressed: settings.fontSize > 10
                              ? () => widget
                                  .onFontSizeChanged(settings.fontSize - 1)
                              : null,
                          icon: const Icon(Icons.remove_circle_outline_rounded),
                        ),
                        Text('${settings.fontSize.round()} pt',
                            style: GoogleFonts.inter(
                                fontWeight: FontWeight.w700,
                                color: ClayColors.deepPurple)),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          onPressed: settings.fontSize < 36
                              ? () => widget
                                  .onFontSizeChanged(settings.fontSize + 1)
                              : null,
                          icon: const Icon(Icons.add_circle_outline_rounded),
                        ),
                      ],
                    ),
                  ],
                ),
                Slider(
                  value: settings.fontSize.clamp(12, 32),
                  min: 12,
                  max: 32,
                  divisions: 20,
                  onChanged: widget.onFontSizeChanged,
                ),
                if (widget.onFontWeightChanged != null ||
                    widget.onBoldChanged != null) ...[
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _fieldLabel('Font Thickness'),
                      Text('${settings.effectiveFontWeightValue}',
                          style: GoogleFonts.inter(
                              fontWeight: FontWeight.w700,
                              color: ClayColors.deepPurple)),
                    ],
                  ),
                  Slider(
                    value: settings.effectiveFontWeightValue.toDouble(),
                    min: 300,
                    max: 800,
                    divisions: 5,
                    onChanged: (val) {
                      final w = val.round();
                      if (widget.onFontWeightChanged != null) {
                        widget.onFontWeightChanged!(w);
                      } else {
                        widget.onBoldChanged?.call(w >= 600);
                      }
                    },
                  ),
                ],
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _fieldLabel('Line Spacing'),
                    Text(settings.lineSpacing.toStringAsFixed(1),
                        style: GoogleFonts.inter(
                            fontWeight: FontWeight.w700,
                            color: ClayColors.deepPurple)),
                  ],
                ),
                Slider(
                  value: settings.lineSpacing,
                  min: 1.0,
                  max: 2.5,
                  divisions: 15,
                  onChanged: widget.onLineSpacingChanged,
                ),
                if (widget.onHyphenationChanged != null)
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Hyphenation'),
                    value: settings.hyphenation,
                    onChanged: widget.onHyphenationChanged,
                  ),
                if (widget.onTextAlignmentChanged != null ||
                    widget.onAlignmentChanged != null) ...[
                  _fieldLabel('Text Alignment'),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final align in ReaderTextAlignment.values)
                        ChoiceChip(
                          label: Text(align.label),
                          selected: settings.activeTextAlignment == align,
                          onSelected: (selected) {
                            if (!selected) return;
                            if (widget.onTextAlignmentChanged != null) {
                              widget.onTextAlignmentChanged!(align);
                            } else if (align != ReaderTextAlignment.original) {
                              widget.onAlignmentChanged!(switch (align) {
                                ReaderTextAlignment.justify =>
                                  TextAlign.justify,
                                ReaderTextAlignment.center => TextAlign.center,
                                ReaderTextAlignment.right => TextAlign.right,
                                _ => TextAlign.left,
                              });
                            }
                          },
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                ],
                if (widget.onParagraphSpacingChanged != null) ...[
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _fieldLabel('Paragraph Spacing'),
                      Row(
                        children: [
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            onPressed: settings.paragraphSpacing > 0
                                ? () => widget.onParagraphSpacingChanged!(
                                    (settings.paragraphSpacing - 2)
                                        .clamp(0, 32))
                                : null,
                            icon:
                                const Icon(Icons.remove_circle_outline_rounded),
                          ),
                          Text('${settings.paragraphSpacing.round()} px',
                              style: GoogleFonts.inter(
                                  fontWeight: FontWeight.w700,
                                  color: ClayColors.deepPurple)),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            onPressed: settings.paragraphSpacing < 32
                                ? () => widget.onParagraphSpacingChanged!(
                                    (settings.paragraphSpacing + 2)
                                        .clamp(0, 32))
                                : null,
                            icon: const Icon(Icons.add_circle_outline_rounded),
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
                if (widget.onParagraphIndentChanged != null)
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Paragraph Indentation'),
                    value: settings.paragraphIndent > 0,
                    onChanged: (enabled) =>
                        widget.onParagraphIndentChanged!(enabled ? 20 : 0),
                  ),
                _sectionTitle('Reading & Flipping'),
                if (widget.onFlipAnimationChanged != null)
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Flipping Animation'),
                    subtitle: const Text('Animate touch and volume page turns'),
                    value: settings.flipAnimation,
                    onChanged: widget.onFlipAnimationChanged,
                  ),
                if (widget.onVolumeButtonsFlipChanged != null)
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Volume Buttons Flip Pages'),
                    subtitle:
                        const Text('Use hardware volume keys to turn pages'),
                    value: settings.volumeButtonsFlip,
                    onChanged: widget.onVolumeButtonsFlipChanged,
                  ),
                if (widget.onHorizontalIndicatorChanged != null) ...[
                  const SizedBox(height: 6),
                  _fieldLabel('Horizontal: Indicator of Pages'),
                  SegmentedButton<ReaderPageIndicator>(
                    segments: [
                      for (final item in ReaderPageIndicator.values)
                        ButtonSegment(value: item, label: Text(item.label)),
                    ],
                    selected: {settings.horizontalIndicator},
                    onSelectionChanged: (set) =>
                        widget.onHorizontalIndicatorChanged!(set.first),
                  ),
                  const SizedBox(height: 8),
                ],
                if (widget.onHorizontalTouchSchemeChanged != null) ...[
                  DropdownButtonFormField<ReaderTouchFlipScheme>(
                    initialValue: settings.horizontalTouchScheme,
                    decoration: const InputDecoration(
                      labelText: 'Horizontal: Flipping by Touch',
                    ),
                    items: [
                      for (final s in ReaderTouchFlipScheme.values)
                        DropdownMenuItem(value: s, child: Text(s.label)),
                    ],
                    onChanged: (s) {
                      if (s != null) widget.onHorizontalTouchSchemeChanged!(s);
                    },
                  ),
                  const SizedBox(height: 10),
                ],
                if (widget.onVerticalIndicatorChanged != null) ...[
                  _fieldLabel('Vertical: Indicator of Pages'),
                  SegmentedButton<ReaderPageIndicator>(
                    segments: [
                      for (final item in ReaderPageIndicator.values)
                        ButtonSegment(value: item, label: Text(item.label)),
                    ],
                    selected: {settings.verticalIndicator},
                    onSelectionChanged: (set) =>
                        widget.onVerticalIndicatorChanged!(set.first),
                  ),
                  const SizedBox(height: 8),
                ],
                if (widget.onVerticalTouchSchemeChanged != null) ...[
                  DropdownButtonFormField<ReaderTouchFlipScheme>(
                    initialValue: settings.verticalTouchScheme,
                    decoration: const InputDecoration(
                      labelText: 'Vertical: Flipping by Touch',
                    ),
                    items: [
                      for (final s in ReaderTouchFlipScheme.values)
                        DropdownMenuItem(value: s, child: Text(s.label)),
                    ],
                    onChanged: (s) {
                      if (s != null) widget.onVerticalTouchSchemeChanged!(s);
                    },
                  ),
                  const SizedBox(height: 10),
                ],
                if (widget.onFullScreenChanged != null)
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Full-screen mode'),
                    value: settings.fullScreenMode,
                    onChanged: widget.onFullScreenChanged,
                  ),
                if (widget.onKeepScreenOnChanged != null)
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Keep screen on (+10 min)'),
                    value: settings.keepScreenOn,
                    onChanged: widget.onKeepScreenOnChanged,
                  ),
                if (widget.displayControls != null) widget.displayControls!,
                if (widget.onOpenTranslator != null ||
                    widget.onOpenDictionary != null ||
                    widget.onOpenWebSearch != null ||
                    widget.onOpenHistory != null) ...[
                  _sectionTitle('Tools'),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (widget.onOpenTranslator != null)
                        OutlinedButton.icon(
                          onPressed: () {
                            Navigator.of(context).pop();
                            widget.onOpenTranslator!();
                          },
                          icon: const Icon(Icons.translate_rounded, size: 17),
                          label: const Text('Translator'),
                        ),
                      if (widget.onOpenDictionary != null)
                        OutlinedButton.icon(
                          onPressed: () {
                            Navigator.of(context).pop();
                            widget.onOpenDictionary!();
                          },
                          icon: const Icon(Icons.menu_book_rounded, size: 17),
                          label: const Text('Dictionary'),
                        ),
                      if (widget.onOpenWebSearch != null)
                        OutlinedButton.icon(
                          onPressed: () {
                            Navigator.of(context).pop();
                            widget.onOpenWebSearch!();
                          },
                          icon: const Icon(Icons.travel_explore_rounded,
                              size: 17),
                          label: const Text('Web Search'),
                        ),
                      if (widget.onOpenHistory != null)
                        OutlinedButton.icon(
                          onPressed: widget.onOpenHistory,
                          icon: const Icon(Icons.history_rounded, size: 17),
                          label: const Text('Reading History'),
                        ),
                    ],
                  ),
                ],
                if (widget.onResetProgress != null) ...[
                  const Divider(color: Color(0xFFEDE5F8), height: 28),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Column(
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
                        onPressed: widget.onResetProgress,
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _FontGridTile extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _FontGridTile({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        decoration: BoxDecoration(
          color: selected ? ClayColors.deepPurple : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? ClayColors.deepPurple : const Color(0xFFDDD2F5),
          ),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: GoogleFonts.inter(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: selected ? Colors.white : ClayColors.textDark,
          ),
        ),
      ),
    );
  }
}
