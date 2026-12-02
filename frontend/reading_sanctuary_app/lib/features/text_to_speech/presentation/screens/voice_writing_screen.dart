import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/widgets/clay_components.dart';
import '../../../home/presentation/widgets/reader_sidebar.dart';
import '../../data/services/narration_import_service.dart';
import '../../data/services/reading_assistant_client.dart';
import '../providers/tts_provider.dart';
import '../widgets/tts_clay_widgets.dart';

class VoiceWritingScreen extends ConsumerStatefulWidget {
  const VoiceWritingScreen({super.key});

  @override
  ConsumerState<VoiceWritingScreen> createState() => _VoiceWritingScreenState();
}

class _VoiceWritingScreenState extends ConsumerState<VoiceWritingScreen> {
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  final _draft = TextEditingController();
  final _title = TextEditingController();
  final _client = ReadingAssistantClient();
  final _sources = NarrationImportService();
  var _format = 'Note';
  var _busy = false;
  String? _previous;

  static const _formats = [
    'Note',
    'Structured notes',
    'Email',
    'Document',
    'Message',
  ];

  Future<void> _run(Future<void> Function() operation) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await operation();
    } catch (error) {
      if (mounted) {
        _notify(error is PlatformException
            ? error.message ?? 'Speech recognition is unavailable.'
            : 'Could not complete the action. Check the local AI service if editing and try again.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _notify(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  void _replace(String value) {
    _previous = _draft.text;
    _draft.value = TextEditingValue(
      text: value,
      selection: TextSelection.collapsed(offset: value.length),
    );
  }

  Future<String?> _recognize() =>
      ref.read(ttsServiceProvider).dictateQuestion();

  Future<void> _dictate() => _run(() async {
        final spoken = (await _recognize())?.trim();
        if (!mounted || spoken == null || spoken.isEmpty) return;
        final draft = _draft.text.trimRight();
        _replace(draft.isEmpty ? spoken : '$draft\n$spoken');
      });

  Future<void> _edit({bool spoken = false}) => _run(() async {
        final draft = _draft.text.trim();
        final instruction = spoken
            ? (await _recognize())?.trim()
            : 'Correct punctuation, spelling and grammar, remove filler words, and format as a $_format. Preserve meaning and facts.';
        if (!mounted || instruction == null || instruction.isEmpty) return;
        // Edit one selection at a time so the model can return the entire revision.
        final selection = _draft.selection;
        final hasSelection = selection.isValid && !selection.isCollapsed;
        final original = _draft.text;
        final selected = hasSelection ? selection.textInside(original) : draft;
        if (selected.length > 1000) {
          _notify('Select up to 1,000 characters to edit at a time.');
          return;
        }
        final result = await _client.answer(
          title: 'Dictation draft',
          excerpt: selected,
          history: const [],
          question:
              'You are editing the quoted draft. Follow this editing request: '
              '$instruction Return only the revised text, without commentary or quotation marks.',
        );
        if (!mounted) return;
        _replace(hasSelection
            ? original.replaceRange(selection.start, selection.end, result)
            : result);
      });

  Future<void> _save() => _run(() async {
        await _sources.add(
            title: _title.text, text: _draft.text, type: 'Voice note');
        if (mounted) _notify('Saved to Read-aloud sources.');
      });

  @override
  void dispose() {
    _client.close();
    _draft.dispose();
    _title.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hasDraft = _draft.text.trim().isNotEmpty;

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 850;

        return Scaffold(
          key: _scaffoldKey,
          backgroundColor: const Color(0xFFF3EFF4),
          drawer: isWide
              ? null
              : Drawer(
                  width: 220,
                  backgroundColor: Colors.transparent,
                  elevation: 0,
                  child: ReaderSidebar(
                    width: 220,
                    activeRoute: '/audiobooks',
                    onItemTapped: () => Navigator.of(context).pop(),
                  ),
                ),
          bottomNavigationBar: isWide
              ? null
              : SafeArea(
                  top: false,
                  child: Center(
                    heightFactor: 1,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 500),
                      child: const ClayBottomNav(activeRoute: '/audiobooks'),
                    ),
                  ),
                ),
          body: DecoratedBox(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0xFFF6F3F6),
                  Color(0xFFF1EDF3),
                  Color(0xFFECE7EF),
                ],
                stops: [0.0, 0.55, 1.0],
              ),
            ),
            child: SafeArea(
              bottom: false,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (isWide) const ReaderSidebar(activeRoute: '/audiobooks'),
                  Expanded(
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 640),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _VoiceWritingHeader(
                              showMenuButton: !isWide,
                              onMenu: () =>
                                  _scaffoldKey.currentState?.openDrawer(),
                              onBack: () => Navigator.maybePop(context),
                            ),
                            if (_busy)
                              Padding(
                                padding:
                                    const EdgeInsets.fromLTRB(22, 0, 22, 8),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(99),
                                  child: const LinearProgressIndicator(
                                    minHeight: 4,
                                    color: Color(0xFF5644A8),
                                    backgroundColor:
                                        ClayColors.pastelMutedViolet,
                                  ),
                                ),
                              ),
                            Expanded(
                              child: ListView(
                                physics: const BouncingScrollPhysics(),
                                padding:
                                    const EdgeInsets.fromLTRB(22, 4, 22, 20),
                                children: [
                                  const _ClayFieldLabel('Draft format'),
                                  const SizedBox(height: 6),
                                  _ClayFormatDropdown(
                                    value: _format,
                                    items: _formats,
                                    onChanged: _busy
                                        ? null
                                        : (value) {
                                            if (value != null) {
                                              setState(() => _format = value);
                                            }
                                          },
                                  ),
                                  const SizedBox(height: 16),
                                  const _ClayFieldLabel('Title'),
                                  const SizedBox(height: 6),
                                  _ClayRaisedTextField(
                                    controller: _title,
                                    enabled: !_busy,
                                    hintText: 'Title',
                                  ),
                                  const SizedBox(height: 18),
                                  _ClayRecessedDraftField(
                                    controller: _draft,
                                    readOnly: _busy,
                                    onChanged: (_) =>
                                        setState(() => _previous = null),
                                  ),
                                  const SizedBox(height: 18),
                                  Row(
                                    children: [
                                      _VoiceClayButton(
                                        label: 'Dictate',
                                        icon: Icons.mic_rounded,
                                        primary: true,
                                        onPressed: _busy ? null : _dictate,
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: _VoiceClayButton(
                                          label: 'Clean up and format',
                                          onPressed: _busy || !hasDraft
                                              ? null
                                              : _edit,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 12),
                                  Row(
                                    children: [
                                      Expanded(
                                        flex: 5,
                                        child: _VoiceClayButton(
                                          label: 'Speak to edit',
                                          onPressed: _busy || !hasDraft
                                              ? null
                                              : () => _edit(spoken: true),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        flex: 3,
                                        child: _VoiceClayButton(
                                          label: 'Undo',
                                          onPressed:
                                              _busy || _previous == null
                                                  ? null
                                                  : () => setState(() {
                                                        _draft.text =
                                                            _previous!;
                                                        _previous = null;
                                                      }),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        flex: 3,
                                        child: _VoiceClayButton(
                                          label: 'Copy',
                                          onPressed: _busy || !hasDraft
                                              ? null
                                              : () => _run(() async {
                                                    await Clipboard.setData(
                                                        ClipboardData(
                                                            text: _draft.text));
                                                    if (mounted) {
                                                      _notify('Copied draft.');
                                                    }
                                                  }),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 14),
                                  Align(
                                    alignment: Alignment.centerLeft,
                                    child: TextButton(
                                      onPressed:
                                          _busy || !hasDraft ? null : _save,
                                      style: TextButton.styleFrom(
                                        foregroundColor:
                                            const Color(0xFF4A3899),
                                        disabledForegroundColor:
                                            const Color(0xFF837B92),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 8,
                                        ),
                                        textStyle: GoogleFonts.inter(
                                          fontSize: 14.5,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                      child: const Text('Save as note'),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _VoiceWritingHeader extends StatelessWidget {
  const _VoiceWritingHeader({
    required this.showMenuButton,
    required this.onMenu,
    required this.onBack,
  });

  final bool showMenuButton;
  final VoidCallback onMenu;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (showMenuButton) ...[
            _SoftPorcelainCircleButton(
              icon: Icons.menu_rounded,
              iconColor: const Color(0xFF413579),
              tooltip: 'Open menu',
              onTap: onMenu,
            ),
            const SizedBox(height: 16),
          ],
          Row(
            children: [
              _SoftPorcelainCircleButton(
                icon: Icons.arrow_back_rounded,
                iconColor: const Color(0xFF564B8F),
                tooltip: 'Back',
                onTap: onBack,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  'Voice writing',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.nunito(
                    fontSize: 23,
                    fontWeight: FontWeight.w900,
                    color: const Color(0xFF231A3C),
                    letterSpacing: -0.4,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SoftPorcelainCircleButton extends StatelessWidget {
  const _SoftPorcelainCircleButton({
    required this.icon,
    required this.iconColor,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final Color iconColor;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.transparent,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xFFFFFFFF),
                  Color(0xFFF3EFF6),
                  Color(0xFFE7E1ED),
                ],
              ),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.9),
                width: 1,
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF5D4E7A).withValues(alpha: 0.2),
                  blurRadius: 10,
                  offset: const Offset(2, 4),
                ),
                BoxShadow(
                  color: Colors.white.withValues(alpha: 0.9),
                  blurRadius: 4,
                  offset: const Offset(-2, -2),
                ),
              ],
            ),
            child: Icon(icon, size: 20, color: iconColor),
          ),
        ),
      ),
    );
  }
}

class _ClayFieldLabel extends StatelessWidget {
  const _ClayFieldLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 8),
      child: Text(
        text,
        style: GoogleFonts.inter(
          fontSize: 13,
          fontWeight: FontWeight.w500,
          color: const Color(0xFF4A4260),
        ),
      ),
    );
  }
}

BoxDecoration _softClayPillDecoration({double borderRadius = 18}) {
  return clayPorcelainDecoration(
    borderRadius: borderRadius,
    gradientColors: const [
      Color(0xFFFCFBFD),
      Color(0xFFF4F0F6),
      Color(0xFFEAE5EE),
    ],
    shadowColor: const Color(0xFF695A82),
    shadowAlpha: 0.18,
    borderAlpha: 0.9,
  );
}

class _ClayFormatDropdown extends StatelessWidget {
  const _ClayFormatDropdown({
    required this.value,
    required this.items,
    required this.onChanged,
  });

  final String value;
  final List<String> items;
  final ValueChanged<String?>? onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: _softClayPillDecoration(borderRadius: 18),
      padding: const EdgeInsets.fromLTRB(18, 8, 12, 8),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: value,
          isExpanded: true,
          isDense: true,
          dropdownColor: const Color(0xFFFAF8FF),
          borderRadius: BorderRadius.circular(18),
          icon: Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xFFFFFFFF),
                  Color(0xFFF0EBF5),
                  Color(0xFFE1DBE8),
                ],
              ),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.9),
                width: 1,
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF5E4E7E).withValues(alpha: 0.2),
                  blurRadius: 6,
                  offset: const Offset(1, 2),
                ),
                BoxShadow(
                  color: Colors.white.withValues(alpha: 0.9),
                  blurRadius: 2,
                  offset: const Offset(-1, -1),
                ),
              ],
            ),
            child: const Icon(
              Icons.keyboard_arrow_down_rounded,
              size: 20,
              color: Color(0xFF4F3E9E),
            ),
          ),
          style: GoogleFonts.inter(
            fontSize: 16,
            fontWeight: FontWeight.w500,
            color: const Color(0xFF2B234A),
          ),
          items: [
            for (final format in items)
              DropdownMenuItem(value: format, child: Text(format)),
          ],
          onChanged: onChanged,
        ),
      ),
    );
  }
}

class _ClayRaisedTextField extends StatelessWidget {
  const _ClayRaisedTextField({
    required this.controller,
    required this.enabled,
    required this.hintText,
  });

  final TextEditingController controller;
  final bool enabled;
  final String hintText;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: _softClayPillDecoration(borderRadius: 18),
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 2),
      child: TextField(
        controller: controller,
        enabled: enabled,
        style: GoogleFonts.inter(
          fontSize: 16,
          fontWeight: FontWeight.w500,
          color: const Color(0xFF2B234A),
        ),
        decoration: InputDecoration(
          hintText: hintText,
          hintStyle: GoogleFonts.inter(
            fontSize: 16,
            fontWeight: FontWeight.w400,
            color: const Color(0xFF3E3557),
          ),
          filled: false,
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          disabledBorder: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(vertical: 12),
        ),
      ),
    );
  }
}

class _ClayRecessedDraftField extends StatelessWidget {
  const _ClayRecessedDraftField({
    required this.controller,
    required this.readOnly,
    required this.onChanged,
  });

  final TextEditingController controller;
  final bool readOnly;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: const _RecessedWellPainter(borderRadius: 20),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFFECE8F0),
              Color(0xFFF4F1F6),
              Color(0xFFFAF8FB),
            ],
          ),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.75),
            width: 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF695A82).withValues(alpha: 0.14),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 14),
        child: TextField(
          controller: controller,
          readOnly: readOnly,
          minLines: 7,
          maxLines: 14,
          onChanged: onChanged,
          style: GoogleFonts.inter(
            fontSize: 15.5,
            fontWeight: FontWeight.w400,
            color: const Color(0xFF261E40),
            height: 1.45,
          ),
          decoration: InputDecoration(
            hintText: 'Draft',
            hintStyle: GoogleFonts.inter(
              fontSize: 16,
              fontWeight: FontWeight.w400,
              color: const Color(0xFF3E3557),
            ),
            filled: false,
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
            disabledBorder: InputBorder.none,
            contentPadding: EdgeInsets.zero,
          ),
        ),
      ),
    );
  }
}

class _RecessedWellPainter extends CustomPainter {
  const _RecessedWellPainter({required this.borderRadius});

  final double borderRadius;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(rect, Radius.circular(borderRadius));
    canvas.save();
    canvas.clipRRect(rrect);

    // Soft top-left inner shadow to create a debossed clay tray look.
    final topShadowPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0x285B4D76), Color(0x005B4D76)],
      ).createShader(Rect.fromLTWH(0, 0, size.width, 16));
    canvas.drawRect(
        Rect.fromLTWH(0, 0, size.width, 16), topShadowPaint);

    final leftShadowPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        colors: [Color(0x205B4D76), Color(0x005B4D76)],
      ).createShader(Rect.fromLTWH(0, 0, 14, size.height));
    canvas.drawRect(
        Rect.fromLTWH(0, 0, 14, size.height), leftShadowPaint);

    // Subtle bottom-right inner catchlight.
    final bottomHighlightPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.bottomCenter,
        end: Alignment.topCenter,
        colors: [Color(0x88FFFFFF), Color(0x00FFFFFF)],
      ).createShader(Rect.fromLTWH(0, size.height - 14, size.width, 14));
    canvas.drawRect(
        Rect.fromLTWH(0, size.height - 14, size.width, 14),
        bottomHighlightPaint);

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _RecessedWellPainter oldDelegate) =>
      oldDelegate.borderRadius != borderRadius;
}

class _VoiceClayButton extends StatelessWidget {
  const _VoiceClayButton({
    required this.label,
    required this.onPressed,
    this.icon,
    this.primary = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool primary;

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
        Color(0xFF6B59C2),
        Color(0xFF5442AC),
        Color(0xFF423192),
      ];
      textColor = Colors.white;
      shadowColor = const Color(0xFF453498);
      shadowAlpha = 0.36;
      borderAlpha = 0.25;
    } else if (primary && !enabled) {
      gradientColors = const [
        Color(0xFFC5BCE5),
        Color(0xFFB3A9D8),
        Color(0xFFA297CA),
      ];
      textColor = Colors.white.withValues(alpha: 0.85);
      shadowColor = const Color(0xFF5E4E90);
      shadowAlpha = 0.2;
      borderAlpha = 0.45;
    } else {
      gradientColors = const [
        Color(0xFFFCFBFD),
        Color(0xFFF3EFF6),
        Color(0xFFE9E4EE),
      ];
      textColor =
          enabled ? const Color(0xFF2B234A) : const Color(0xFF8C859C);
      shadowColor = const Color(0xFF6A5B85);
      shadowAlpha = enabled ? 0.18 : 0.13;
      borderAlpha = 0.9;
    }

    return DecoratedBox(
      decoration: clayPorcelainDecoration(
        borderRadius: 999,
        gradientColors: gradientColors,
        shadowColor: shadowColor,
        shadowAlpha: shadowAlpha,
        borderAlpha: borderAlpha,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: onPressed,
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: primary ? 22 : 16,
              vertical: 13,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 18, color: textColor),
                  const SizedBox(width: 8),
                ],
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.inter(
                      fontSize: 14.5,
                      fontWeight: primary ? FontWeight.w600 : FontWeight.w500,
                      color: textColor,
                      letterSpacing: -0.15,
                    ),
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
