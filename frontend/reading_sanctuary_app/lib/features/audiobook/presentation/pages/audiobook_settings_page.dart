import '../../../../core/widgets/clay_components.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../home/presentation/widgets/reader_sidebar.dart';
import '../../data/models/audio_settings.dart';
import '../providers/audiobook_library_provider.dart';
import '../providers/audiobook_providers.dart';

class AudiobookSettingsPage extends ConsumerStatefulWidget {
  const AudiobookSettingsPage({super.key});

  @override
  ConsumerState<AudiobookSettingsPage> createState() =>
      _AudiobookSettingsPageState();
}

class _AudiobookSettingsPageState extends ConsumerState<AudiobookSettingsPage> {
  static const List<double> _speedOptions = [0.75, 1.0, 1.25, 1.5, 1.75, 2.0];
  static const List<int> _rewindOptions = [0, 3, 5, 10];

  Future<void> _showHiddenAudiobooks() async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (_) => Consumer(
        builder: (context, ref, _) {
          final hidden = ref
              .watch(audiobookLibraryProvider)
              .allBooks
              .where((book) => book.metadata['hidden'] == 'true')
              .toList();
          return SafeArea(
            child: ListView(
              shrinkWrap: true,
              children: [
                const ListTile(title: Text('Hidden audiobooks')),
                if (hidden.isEmpty)
                  const ListTile(title: Text('No hidden audiobooks')),
                for (final book in hidden)
                  ListTile(
                    title: Text(book.title),
                    subtitle: Text(book.author),
                    trailing: TextButton(
                      child: const Text('Show'),
                      onPressed: () async {
                        final metadata = {...book.metadata}..remove('hidden');
                        await ref
                            .read(audiobookLocalDatasourceProvider)
                            .updateAudiobook(book.copyWith(metadata: metadata));
                        await ref
                            .read(audiobookLibraryProvider.notifier)
                            .refresh();
                      },
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final playbackService = ref.watch(audiobookPlaybackServiceProvider);
    final localDb = ref.watch(audiobookLocalDatasourceProvider);
    final settings = localDb.getSettings();

    final speedItems = _speedOptions.contains(settings.playbackSpeed)
        ? _speedOptions
        : ([..._speedOptions, settings.playbackSpeed]..sort());
    final rewindItems = _rewindOptions.contains(settings.autoRewindSeconds)
        ? _rewindOptions
        : ([..._rewindOptions, settings.autoRewindSeconds]..sort());

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 850;

        return Scaffold(
          backgroundColor: const Color(0xFFF4F0FA),
          extendBody: true,
          bottomNavigationBar: ShellNavigation.present(context) || isWide
              ? null
              : const SafeArea(
                  top: false,
                  child: ClayBottomNav(activeRoute: '/audiobooks'),
                ),
          body: Stack(
            children: [
              // Soft pastel lavender gradient canvas
              Positioned.fill(
                child: Container(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Color(0xFFF5F0FD),
                        Color(0xFFEEE6FA),
                        Color(0xFFEAE1F9),
                      ],
                    ),
                  ),
                ),
              ),

              // Decorative pastel 4-point clay sparkles
              const Positioned.fill(
                child: IgnorePointer(
                  child: _SettingsDecorations(),
                ),
              ),

              SafeArea(
                bottom: false,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (isWide) const ReaderSidebar(activeRoute: '/audiobooks'),
                    Expanded(
                      child: Column(
                        children: [
                          // 3D Clay Header Bar
                          Padding(
                            padding: const EdgeInsets.fromLTRB(18, 14, 18, 8),
                            child: Row(
                              children: [
                                _ClayBackCircleButton(
                                  onTap: () {
                                    if (Navigator.of(context).canPop()) {
                                      Navigator.of(context).pop();
                                    } else {
                                      context.go('/audiobooks');
                                    }
                                  },
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Text(
                                    'Audiobook Settings',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: GoogleFonts.nunito(
                                      fontWeight: FontWeight.w900,
                                      fontSize: 25,
                                      color: const Color(0xFF3E1F6B),
                                      letterSpacing: -0.3,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),

                          Expanded(
                            child: ListView(
                              physics: const BouncingScrollPhysics(),
                              padding: EdgeInsets.fromLTRB(
                                18,
                                8,
                                18,
                                isWide ? 40 : 108,
                              ),
                              children: [
                                _buildSectionHeader('Playback Preferences'),
                                _ClaySettingsGroupCard(
                                  children: [
                                    _SettingsControlRow(
                                      title: 'Default Speed',
                                      subtitle:
                                          'Preferred playback speed for new books',
                                      trailing: _ClayPillDropdown<double>(
                                        label: '${settings.playbackSpeed}x',
                                        value: settings.playbackSpeed,
                                        items: speedItems,
                                        itemLabel: (v) => '${v}x',
                                        onSelected: (val) async {
                                          await playbackService.updateSettings(
                                            settings.copyWith(
                                                playbackSpeed: val),
                                          );
                                          await playbackService.setSpeed(val);
                                          if (mounted) setState(() {});
                                        },
                                      ),
                                    ),
                                    const _ClayRowDivider(),
                                    _SettingsControlRow(
                                      title: 'Auto Rewind on Resume',
                                      subtitle:
                                          'Rewinds a few seconds after being paused',
                                      trailing: _ClayPillDropdown<int>(
                                        label: settings.autoRewindSeconds == 0
                                            ? 'Off'
                                            : '${settings.autoRewindSeconds} sec',
                                        value: settings.autoRewindSeconds,
                                        items: rewindItems,
                                        itemLabel: (v) =>
                                            v == 0 ? 'Off' : '$v sec',
                                        onSelected: (val) async {
                                          await playbackService.updateSettings(
                                            settings.copyWith(
                                                autoRewindSeconds: val),
                                          );
                                          if (mounted) setState(() {});
                                        },
                                      ),
                                    ),
                                    const _ClayRowDivider(),
                                    _SettingsControlRow(
                                      title: 'Skip Silence',
                                      subtitle:
                                          'Skip sustained quiet portions between sections',
                                      trailing: _ClaySettingsSwitch(
                                        value: settings.silenceSkipping,
                                        onChanged: (val) async {
                                          await playbackService.updateSettings(
                                            settings.copyWith(
                                                silenceSkipping: val),
                                          );
                                          await playbackService
                                              .setSilenceSkipping(val);
                                          if (mounted) setState(() {});
                                        },
                                      ),
                                    ),
                                    const _ClayRowDivider(),
                                    _SettingsControlRow(
                                      title: 'Volume Boost',
                                      subtitle:
                                          'Amplifies low-volume audiobook recordings safely',
                                      trailing: _ClaySettingsSwitch(
                                        value: settings.volumeBoost,
                                        onChanged: (val) async {
                                          await playbackService.updateSettings(
                                            settings.copyWith(volumeBoost: val),
                                          );
                                          await playbackService
                                              .setVolumeBoost(val);
                                          if (mounted) setState(() {});
                                        },
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 20),
                                _buildSectionHeader('Sleep & Night Mode'),
                                _ClaySettingsGroupCard(
                                  children: [
                                    _SettingsControlRow(
                                      title: 'Shake to Extend',
                                      subtitle:
                                          'Shake your phone when timer ends to add 5 minutes',
                                      trailing: _ClaySettingsSwitch(
                                        value: settings.shakeToExtend,
                                        onChanged: (val) async {
                                          await playbackService.updateSettings(
                                            settings.copyWith(
                                                shakeToExtend: val),
                                          );
                                          if (mounted) setState(() {});
                                        },
                                      ),
                                    ),
                                    const _ClayRowDivider(),
                                    _SettingsControlRow(
                                      title: 'Night Appearance Default',
                                      subtitle:
                                          'Use ultra-dim warm appearance while sleep timer is active',
                                      trailing: _ClaySettingsSwitch(
                                        value: settings.nightAppearance,
                                        onChanged: (val) async {
                                          await playbackService.updateSettings(
                                            settings.copyWith(
                                                nightAppearance: val),
                                          );
                                          if (mounted) setState(() {});
                                        },
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 20),
                                _buildSectionHeader('Appearance & Accent'),
                                _ClaySettingsGroupCard(
                                  children: [
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 18,
                                        vertical: 16,
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'Player Accent Color',
                                            style: GoogleFonts.inter(
                                              fontSize: 15,
                                              fontWeight: FontWeight.w800,
                                              color: const Color(0xFF23173D),
                                            ),
                                          ),
                                          const SizedBox(height: 3),
                                          Text(
                                            'Select a fixed accent color or choose dynamic cover palette (default).',
                                            style: GoogleFonts.inter(
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w500,
                                              color: const Color(0xFF4F4663),
                                              height: 1.35,
                                            ),
                                          ),
                                          const SizedBox(height: 14),
                                          Wrap(
                                            spacing: 8,
                                            runSpacing: 8,
                                            children: [
                                              _buildColorChoice(
                                                settings: settings,
                                                colorVal: null,
                                                label: 'Dynamic',
                                                color: const Color(0xFF8C7AB8),
                                                selected: settings
                                                        .customAccentColor ==
                                                    null,
                                              ),
                                              _buildColorChoice(
                                                settings: settings,
                                                colorVal: 0xFFD4AF37,
                                                label: 'Gold',
                                                color: const Color(0xFFD4AF37),
                                                selected: settings
                                                        .customAccentColor ==
                                                    0xFFD4AF37,
                                              ),
                                              _buildColorChoice(
                                                settings: settings,
                                                colorVal: 0xFF8B5A2B,
                                                label: 'Bronze',
                                                color: const Color(0xFF8B5A2B),
                                                selected: settings
                                                        .customAccentColor ==
                                                    0xFF8B5A2B,
                                              ),
                                              _buildColorChoice(
                                                settings: settings,
                                                colorVal: 0xFF4A7C59,
                                                label: 'Sage',
                                                color: const Color(0xFF4A7C59),
                                                selected: settings
                                                        .customAccentColor ==
                                                    0xFF4A7C59,
                                              ),
                                              _buildColorChoice(
                                                settings: settings,
                                                colorVal: 0xFF8B0000,
                                                label: 'Crimson',
                                                color: const Color(0xFF8B0000),
                                                selected: settings
                                                        .customAccentColor ==
                                                    0xFF8B0000,
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                ListTile(
                                  leading:
                                      const Icon(Icons.visibility_off_outlined),
                                  title: const Text('Hidden audiobooks'),
                                  onTap: _showHiddenAudiobooks,
                                ),
                              ],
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
      },
    );
  }

  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.only(left: 2, bottom: 10),
      child: Text(
        title.toUpperCase(),
        style: GoogleFonts.nunito(
          fontSize: 12.5,
          fontWeight: FontWeight.w900,
          color: const Color(0xFF3E3A8A),
          letterSpacing: 0.5,
        ),
      ),
    );
  }

  Widget _buildColorChoice({
    required AudioSettings settings,
    required int? colorVal,
    required String label,
    required Color color,
    required bool selected,
  }) {
    return GestureDetector(
      onTap: () async {
        final playback = ref.read(audiobookPlaybackServiceProvider);
        final updated = settings.copyWith(
          customAccentColor: colorVal,
          clearCustomAccentColor: colorVal == null,
        );
        await playback.updateSettings(updated);
        if (mounted) setState(() {});
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: selected
                ? const [Color(0xFF6948B5), Color(0xFF4B2E94)]
                : const [
                    Color(0xFFFFFEF7),
                    Color(0xFFF7EED1),
                    Color(0xFFEBDFBA),
                  ],
          ),
          border: Border.all(
            color: selected
                ? Colors.white.withValues(alpha: 0.35)
                : Colors.white.withValues(alpha: 0.9),
            width: 1.1,
          ),
          boxShadow: [
            BoxShadow(
              color:
                  (selected ? const Color(0xFF4B2E94) : const Color(0xFF8C7AB8))
                      .withValues(alpha: 0.22),
              blurRadius: 8,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.8),
                  width: 1,
                ),
              ),
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: GoogleFonts.inter(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: selected ? Colors.white : const Color(0xFF2B2044),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ClaySettingsGroupCard extends StatelessWidget {
  final List<Widget> children;

  const _ClaySettingsGroupCard({required this.children});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFFFFFDF2),
            Color(0xFFFCF6DD),
            Color(0xFFF3E8C6),
          ],
        ),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.94),
          width: 1.4,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF8C7AB8).withValues(alpha: 0.24),
            blurRadius: 16,
            offset: const Offset(0, 7),
          ),
          BoxShadow(
            color: const Color(0xFFD9CBA2).withValues(alpha: 0.25),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    );
  }
}

class _SettingsControlRow extends StatelessWidget {
  final String title;
  final String subtitle;
  final Widget trailing;

  const _SettingsControlRow({
    required this.title,
    required this.subtitle,
    required this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: GoogleFonts.inter(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: const Color(0xFF23173D),
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  style: GoogleFonts.inter(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                    color: const Color(0xFF4F4663),
                    height: 1.32,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 14),
          trailing,
        ],
      ),
    );
  }
}

class _ClayRowDivider extends StatelessWidget {
  const _ClayRowDivider();

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 1,
      margin: const EdgeInsets.symmetric(horizontal: 16),
      color: const Color(0xFFE5DCB9),
    );
  }
}

class _ClayPillDropdown<T> extends StatelessWidget {
  final String label;
  final T value;
  final List<T> items;
  final String Function(T) itemLabel;
  final ValueChanged<T> onSelected;

  const _ClayPillDropdown({
    required this.label,
    required this.value,
    required this.items,
    required this.itemLabel,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<T>(
      initialValue: value,
      onSelected: onSelected,
      color: const Color(0xFFFCF7E2),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      itemBuilder: (context) => items
          .map(
            (item) => PopupMenuItem<T>(
              value: item,
              child: Text(
                itemLabel(item),
                style: GoogleFonts.inter(
                  fontWeight: item == value ? FontWeight.w800 : FontWeight.w600,
                  color: const Color(0xFF2D194B),
                ),
              ),
            ),
          )
          .toList(),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color(0xFFFFFEF8),
              Color(0xFFF6EDD0),
              Color(0xFFEADCB5),
            ],
          ),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.92),
            width: 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF8C7AB8).withValues(alpha: 0.24),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: GoogleFonts.inter(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: const Color(0xFF23173D),
              ),
            ),
            const SizedBox(width: 4),
            const Icon(
              Icons.keyboard_arrow_down_rounded,
              size: 18,
              color: Color(0xFF7053B8),
            ),
          ],
        ),
      ),
    );
  }
}

class _ClaySettingsSwitch extends StatelessWidget {
  final bool value;
  final ValueChanged<bool> onChanged;

  const _ClaySettingsSwitch({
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
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          width: 58,
          height: 32,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: value
                  ? const [
                      Color(0xFFB378F6),
                      Color(0xFF9454E8),
                    ]
                  : const [
                      Color(0xFFECE6F5),
                      Color(0xFFFFFFFF),
                    ],
            ),
            border: Border.all(
              color: value ? const Color(0xFFC596FA) : const Color(0xFF3E1F5E),
              width: value ? 1.2 : 2.2,
            ),
            boxShadow: [
              BoxShadow(
                color:
                    (value ? const Color(0xFF9454E8) : const Color(0xFF8C7AB8))
                        .withValues(alpha: value ? 0.36 : 0.22),
                blurRadius: value ? 10 : 6,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: AnimatedAlign(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            alignment: value ? Alignment.centerRight : Alignment.centerLeft,
            child: Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  center: const Alignment(-0.35, -0.35),
                  radius: 0.9,
                  colors: value
                      ? const [
                          Color(0xFFE0C5FF),
                          Color(0xFFA76CF2),
                          Color(0xFF8446D9),
                        ]
                      : const [
                          Color(0xFF6B489E),
                          Color(0xFF47256E),
                          Color(0xFF321652),
                        ],
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.22),
                    blurRadius: 3,
                    offset: const Offset(0, 1.5),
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

class _ClayBackCircleButton extends StatelessWidget {
  final VoidCallback onTap;

  const _ClayBackCircleButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Back',
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color(0xFFF6F2FD),
                Color(0xFFD8CDF3),
                Color(0xFFC0AFE8),
              ],
            ),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.88),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF8C7AB8).withValues(alpha: 0.30),
                blurRadius: 12,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          child: const Icon(
            Icons.arrow_back_rounded,
            color: Color(0xFF472B7A),
            size: 21,
          ),
        ),
      ),
    );
  }
}

class _SettingsDecorations extends StatelessWidget {
  const _SettingsDecorations();

  @override
  Widget build(BuildContext context) {
    return const Stack(
      children: [
        Positioned(
          top: 98,
          right: 40,
          child: _SettingsSparkle(size: 10, color: Color(0xFFF5C75B)),
        ),
        Positioned(
          top: 106,
          right: 18,
          child: _SettingsSparkle(size: 14, color: Color(0xFFE98B76)),
        ),
        Positioned(
          top: 472,
          left: 14,
          child: _SettingsSparkle(size: 16, color: Color(0xFFE98B76)),
        ),
        Positioned(
          bottom: 132,
          right: 54,
          child: _SettingsSparkle(size: 11, color: Color(0xFFF5C75B)),
        ),
        Positioned(
          bottom: 102,
          right: 26,
          child: _SettingsSparkle(size: 22, color: Color(0xFFE98B76)),
        ),
        Positioned(
          bottom: 64,
          right: 14,
          child: _SettingsSparkle(size: 24, color: Color(0xFFFFFFFF)),
        ),
      ],
    );
  }
}

class _SettingsSparkle extends StatelessWidget {
  final double size;
  final Color color;

  const _SettingsSparkle({required this.size, required this.color});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _SettingsSparklePainter(color: color),
    );
  }
}

class _SettingsSparklePainter extends CustomPainter {
  final Color color;

  _SettingsSparklePainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final path = Path()
      ..moveTo(cx, 0)
      ..quadraticBezierTo(cx, cy, size.width, cy)
      ..quadraticBezierTo(cx, cy, cx, size.height)
      ..quadraticBezierTo(cx, cy, 0, cy)
      ..quadraticBezierTo(cx, cy, cx, 0)
      ..close();

    canvas.drawShadow(
      path.shift(const Offset(0, 1.5)),
      const Color(0xFF7B64A8).withValues(alpha: 0.25),
      3,
      false,
    );
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _SettingsSparklePainter oldDelegate) =>
      oldDelegate.color != color;
}
