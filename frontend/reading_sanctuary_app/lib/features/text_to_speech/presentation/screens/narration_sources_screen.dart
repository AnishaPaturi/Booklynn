import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/widgets/clay_components.dart';
import '../../data/services/narration_import_service.dart';
import '../widgets/tts_clay_widgets.dart';
import 'document_workspace_screen.dart';
import 'meeting_notes_screen.dart';
import 'podcast_studio_screen.dart';
import 'voice_writing_screen.dart';
import 'voiceover_studio_screen.dart';

class NarrationSourcesScreen extends StatefulWidget {
  const NarrationSourcesScreen({super.key});

  @override
  State<NarrationSourcesScreen> createState() => _NarrationSourcesScreenState();
}

class _NarrationSourcesScreenState extends State<NarrationSourcesScreen> {
  final _service = NarrationImportService();
  late Future<List<SavedNarrationSource>> _sources = _service.list();
  bool _busy = false;

  bool get _isAndroid =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  Future<void> _import(Future<SavedNarrationSource?> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final source = await action();
      if (!mounted || source == null) return;
      setState(() => _sources = _service.list());
      context.push('/audiobooks/read-aloud/${source.id}');
    } catch (error) {
      if (mounted) {
        final message = error is FormatException
            ? error.message
            : 'Could not import this source. Check the file or link and try again.';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(message)),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<SavedNarrationSource?> _pickFile() async {
    final selection = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['txt', 'xlsx'],
      withData: true,
    );
    if (selection == null) return null;
    final file = selection.files.single;
    final bytes = file.bytes;
    if (bytes == null) throw const FormatException('Could not read the file.');
    return _service.importFile(file.name, bytes);
  }

  Future<void> _showInput({required bool link}) async {
    var title = '';
    var content = '';
    final input = await showDialog<(String, String)>(
      context: context,
      barrierColor: const Color(0xFF2B234A).withValues(alpha: 0.28),
      builder: (dialogContext) => ClayDialog(
        title: link ? 'Import a webpage' : 'Paste notes or email',
        confirmLabel: 'Import',
        onCancel: () => Navigator.pop(dialogContext),
        onConfirm: () => Navigator.pop(dialogContext, (title, content)),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!link) ...[
                TextField(
                  onChanged: (value) => title = value,
                  decoration: clayDialogInputDecoration(labelText: 'Title'),
                ),
                const SizedBox(height: 14),
              ],
              TextField(
                onChanged: (value) => content = value,
                autofocus: true,
                keyboardType:
                    link ? TextInputType.url : TextInputType.multiline,
                minLines: link ? 1 : 4,
                maxLines: link ? 1 : 8,
                decoration: clayDialogInputDecoration(
                  labelText:
                      link ? 'HTTP or HTTPS link' : 'Text to read aloud',
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted || input == null) return;
    await _import(() => link
        ? _service.importLink(input.$2)
        : _service.add(title: input.$1, text: input.$2, type: 'Pasted text'));
  }

  void _handleBack() {
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      if (router.canPop()) {
        router.pop();
      } else {
        router.go('/audiobooks');
      }
      return;
    }
    Navigator.maybePop(context);
  }

  Future<void> _openScreen(Widget screen, {bool refreshOnReturn = false}) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => screen),
    );
    if (refreshOnReturn && mounted) {
      setState(() => _sources = _service.list());
    }
  }

  @override
  Widget build(BuildContext context) {
    return TtsClayScaffold(
      title: 'Read-aloud sources',
      onBack: _handleBack,
      busy: _busy,
      actions: [
        if (_isAndroid) ...[
          const SizedBox(width: 8),
          ClayCircleIconButton(
            icon: Icons.podcasts_rounded,
            tooltip: 'Podcast studio',
            size: 38,
            iconSize: 20,
            accentTint: true,
            onTap: () => _openScreen(const PodcastStudioScreen()),
          ),
          const SizedBox(width: 8),
          ClayCircleIconButton(
            icon: Icons.mic_rounded,
            tooltip: 'Voice writing',
            size: 38,
            iconSize: 20,
            accentTint: true,
            onTap: () => _openScreen(
              const VoiceWritingScreen(),
              refreshOnReturn: true,
            ),
          ),
        ],
      ],
      body: ListView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(18, 6, 18, 24),
        children: [
          ..._buildActionCards(),
          const _ClayEmbossedDivider(),
          Text(
            'Saved sources',
            style: GoogleFonts.nunito(
              fontSize: 18.5,
              fontWeight: FontWeight.w900,
              color: const Color(0xFF1F1933),
              letterSpacing: -0.2,
            ),
          ),
          const SizedBox(height: 10),
          _buildSavedSources(),
        ],
      ),
    );
  }

  List<Widget> _buildActionCards() {
    final cards = <Widget>[
      if (_isAndroid)
        _ClaySourceCard(
          leading: const _ClayGlyphIcon(
            icon: Icons.description_rounded,
            gradientColors: [
              Color(0xFFDCD3FC),
              Color(0xFFBBA9F5),
              Color(0xFF9984E2),
            ],
            shadowColor: Color(0xFF715DC2),
            size: 33,
          ),
          title: 'Document workspace',
          subtitle: 'Dictate, search documents, and generate drafts',
          disabled: _busy,
          onTap: () => _openScreen(
            const DocumentWorkspaceScreen(),
            refreshOnReturn: true,
          ),
        ),
      if (kIsWeb)
        _ClaySourceCard(
          leading: const _ClayGlyphIcon(
            icon: Icons.movie_creation_rounded,
            gradientColors: [
              Color(0xFFDCD3FC),
              Color(0xFFBBA9F5),
              Color(0xFF9984E2),
            ],
            shadowColor: Color(0xFF715DC2),
            size: 32,
          ),
          title: 'Video Studio',
          subtitle: 'Edit a video timeline and export a video',
          disabled: _busy,
          onTap: () => launchUrl(
            Uri.base.resolve('video_studio.html'),
            webOnlyWindowName: '_self',
          ),
        ),
      if (_isAndroid)
        _ClaySourceCard(
          leading: const _ClayWaveformIcon(),
          title: 'Voiceover studio',
          subtitle: 'Edit narration blocks and export a WAV file',
          disabled: _busy,
          onTap: () => _openScreen(const VoiceoverStudioScreen()),
        ),
      if (_isAndroid)
        _ClaySourceCard(
          leading: const _ClayGlyphIcon(
            icon: Icons.groups_rounded,
            gradientColors: [
              Color(0xFFD3EFE6),
              Color(0xFFA7DAC9),
              Color(0xFF7FBCA9),
            ],
            shadowColor: Color(0xFF5D9C89),
            size: 35,
          ),
          title: 'Meeting notes',
          subtitle: 'Capture a transcript, generate a recap, and ask questions',
          disabled: _busy,
          onTap: () => _openScreen(const MeetingNotesScreen()),
        ),
      _ClaySourceCard(
        leading: const _ClayGlyphIcon(
          icon: Icons.upload_file_rounded,
          gradientColors: [
            Color(0xFFFFF0B8),
            Color(0xFFF6D77B),
            Color(0xFFE0B94F),
          ],
          shadowColor: Color(0xFFB58C2D),
          size: 33,
        ),
        title: 'Import TXT or XLSX',
        subtitle: 'Plain text and Excel workbooks',
        disabled: _busy,
        onTap: () => _import(_pickFile),
      ),
      _ClaySourceCard(
        leading: const _ClayGlyphIcon(
          icon: Icons.link_rounded,
          gradientColors: [
            Color(0xFFDCD3FC),
            Color(0xFFB8A6F2),
            Color(0xFF937EE0),
          ],
          shadowColor: Color(0xFF6B58B8),
          size: 33,
          angle: -0.75,
        ),
        title: 'Import webpage or article',
        disabled: _busy,
        onTap: () => _showInput(link: true),
      ),
      _ClaySourceCard(
        leading: const _ClayGlyphIcon(
          icon: Icons.content_paste_rounded,
          gradientColors: [
            Color(0xFFFAD3C7),
            Color(0xFFF0AE9B),
            Color(0xFFDA8A75),
          ],
          shadowColor: Color(0xFFB3634F),
          size: 32,
        ),
        title: 'Paste notes or email',
        disabled: _busy,
        onTap: () => _showInput(link: false),
      ),
    ];

    return [
      for (var i = 0; i < cards.length; i++) ...[
        cards[i],
        if (i < cards.length - 1) const SizedBox(height: 11),
      ],
    ];
  }

  Widget _buildSavedSources() {
    return FutureBuilder<List<SavedNarrationSource>>(
      future: _sources,
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return snapshot.hasError
              ? const Align(
                  alignment: Alignment.centerLeft,
                  child: ClayTintedPill(text: 'Could not load saved sources.'),
                )
              : const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Center(
                    child: CircularProgressIndicator(
                      color: ClayColors.royalLilac,
                    ),
                  ),
                );
        }
        final sources = snapshot.requireData;
        if (sources.isEmpty) {
          return const Align(
            alignment: Alignment.centerLeft,
            child: ClayTintedPill(text: 'No sources imported yet.'),
          );
        }
        return Column(
          children: [
            for (var i = 0; i < sources.length; i++) ...[
              _ClaySourceCard(
                leading: const _ClayGlyphIcon(
                  icon: Icons.description_rounded,
                  gradientColors: [
                    Color(0xFFDCD3FC),
                    Color(0xFFBBA9F5),
                    Color(0xFF9984E2),
                  ],
                  shadowColor: Color(0xFF715DC2),
                  size: 30,
                ),
                title: sources[i].title,
                subtitle: sources[i].type,
                trailing: const Icon(
                  Icons.chevron_right_rounded,
                  color: Color(0xFF6E6685),
                ),
                onTap: () =>
                    context.push('/audiobooks/read-aloud/${sources[i].id}'),
              ),
              if (i < sources.length - 1) const SizedBox(height: 10),
            ],
          ],
        );
      },
    );
  }
}

class _ClaySourceCard extends StatelessWidget {
  const _ClaySourceCard({
    required this.leading,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.trailing,
    this.disabled = false,
  });

  final Widget leading;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback onTap;
  final bool disabled;

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 150),
      opacity: disabled ? 0.65 : 1.0,
      child: Container(
        constraints: const BoxConstraints(minHeight: 62),
        decoration: clayPorcelainDecoration(borderRadius: 20),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: disabled ? null : onTap,
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: 16,
                vertical: subtitle == null ? 14 : 12,
              ),
              child: Row(
                children: [
                  SizedBox(
                    width: 44,
                    height: 38,
                    child: Center(child: leading),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          title,
                          style: GoogleFonts.inter(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w500,
                            color: const Color(0xFF1E1830),
                            letterSpacing: -0.2,
                            height: 1.2,
                          ),
                        ),
                        if (subtitle != null) ...[
                          const SizedBox(height: 3),
                          Text(
                            subtitle!,
                            style: GoogleFonts.inter(
                              fontSize: 12.8,
                              fontWeight: FontWeight.w400,
                              color: const Color(0xFF3A3252),
                              height: 1.25,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (trailing != null) ...[
                    const SizedBox(width: 8),
                    trailing!,
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ClayGlyphIcon extends StatelessWidget {
  const _ClayGlyphIcon({
    required this.icon,
    required this.gradientColors,
    required this.shadowColor,
    required this.size,
    this.angle = 0,
  });

  final IconData icon;
  final List<Color> gradientColors;
  final Color shadowColor;
  final double size;
  final double angle;

  @override
  Widget build(BuildContext context) {
    final glyph = Stack(
      alignment: Alignment.center,
      children: [
        Transform.translate(
          offset: const Offset(1.2, 2.6),
          child: Icon(
            icon,
            size: size,
            color: shadowColor.withValues(alpha: 0.38),
          ),
        ),
        ShaderMask(
          blendMode: BlendMode.srcIn,
          shaderCallback: (bounds) => LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: gradientColors,
          ).createShader(bounds),
          child: Icon(
            icon,
            size: size,
            color: Colors.white,
          ),
        ),
      ],
    );

    if (angle == 0) return glyph;
    return Transform.rotate(angle: angle, child: glyph);
  }
}

class _ClayWaveformIcon extends StatelessWidget {
  const _ClayWaveformIcon();

  static const _barHeights = [10.0, 18.0, 28.0, 20.0, 11.0];

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        for (var i = 0; i < _barHeights.length; i++) ...[
          Container(
            width: 4.5,
            height: _barHeights[i],
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(99),
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xFFF3C6D4),
                  Color(0xFFDF9BB0),
                  Color(0xFFC57992),
                ],
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFFB56A84).withValues(alpha: 0.35),
                  blurRadius: 3,
                  offset: const Offset(0.8, 2),
                ),
              ],
            ),
          ),
          if (i < _barHeights.length - 1) const SizedBox(width: 3),
        ],
      ],
    );
  }
}

class _ClayEmbossedDivider extends StatelessWidget {
  const _ClayEmbossedDivider();

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 3,
      margin: const EdgeInsets.symmetric(vertical: 16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(99),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFFC8BFE3),
            Color(0xFFE7E1F6),
          ],
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.white.withValues(alpha: 0.8),
            blurRadius: 2,
            offset: const Offset(0, 1.5),
          ),
        ],
      ),
    );
  }
}
