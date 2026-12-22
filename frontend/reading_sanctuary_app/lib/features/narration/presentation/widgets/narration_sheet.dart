import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/widgets/book_cover.dart';
import '../../../../shared/services/providers.dart' show booksProvider;
import '../../application/narration_controller.dart';
import '../../domain/narration_models.dart';

const _purple = Color(0xFF7C4DFF);
const _lavender = Color(0xFFE9E1FF);
const _gold = Color(0xFFF6C453);
const _orange = Color(0xFFFF9F5A);

/// Comparison helper for the sheet's own state.
bool _speedsEqual(double a, double b) => (a - b).abs() < 0.005;

class NarrationSheet extends ConsumerStatefulWidget {
  final NarrationScope scope;
  final VoidCallback? onMinimize;

  const NarrationSheet({super.key, required this.scope, this.onMinimize});

  static Future<void> show(
    BuildContext context, {
    required NarrationScope scope,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.25),
      builder: (_) => NarrationSheet(scope: scope),
    );
  }

  @override
  ConsumerState<NarrationSheet> createState() => _NarrationSheetState();
}

class _NarrationSheetState extends ConsumerState<NarrationSheet> {
  bool _chooserOverride = false;
  final TextEditingController _patternController = TextEditingController();
  final TextEditingController _replacementController = TextEditingController();
  bool _pronunciationOpen = false;
  bool _offlineOpen = false;
  bool _optionsOpen = false;
  bool _castOpen = true;

  @override
  void dispose() {
    _patternController.dispose();
    _replacementController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller =
        ref.watch(narrationControllerProvider(widget.scope).notifier);
    final state = ref.watch(narrationControllerProvider(widget.scope));
    final book = ref.watch(booksProvider).valueOrNull
        ?.where((book) => book.id == widget.scope.bookId).firstOrNull;
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surface = isDark ? const Color(0xFF1E1830) : Colors.white;
    final onSurface = isDark ? Colors.white : const Color(0xFF2A2140);
    final showChooser = _chooserOverride || !state.hasSession;
    final maxHeight = MediaQuery.of(context).size.height * 0.72;

    return SafeArea(
      top: false,
      child: Container(
        constraints: BoxConstraints(maxHeight: maxHeight),
        decoration: BoxDecoration(
          color: surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          boxShadow: const [
            BoxShadow(
              color: Color(0x33000000),
              blurRadius: 24,
              offset: Offset(0, -6),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 10),
            Container(
              width: 42,
              height: 5,
              decoration: BoxDecoration(
                color: scheme.outlineVariant.withValues(alpha: 0.7),
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 8, 4),
              child: Row(
                children: [
                  Icon(Icons.graphic_eq_rounded, color: _purple, size: 22),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      state.hasSession && !showChooser
                          ? 'Narration · ${state.mode!.label}'
                          : 'Listen to this document',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: onSurface,
                      ),
                    ),
                  ),
                  if (state.hasSession && !showChooser)
                    TextButton(
                      onPressed: () => setState(() => _chooserOverride = true),
                      child: const Text('Change mode'),
                    ),
                  IconButton(
                    tooltip: 'Minimize narration controls',
                    onPressed: () {
                      if (widget.onMinimize != null) {
                        widget.onMinimize!();
                      } else {
                        Navigator.of(context).maybePop();
                      }
                    },
                    icon: const Icon(Icons.keyboard_arrow_down_rounded),
                  ),
                  IconButton(
                    tooltip: 'Close narration controls',
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            if (book != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                child: Row(
                  children: [
                    SizedBox(width: 48, child: BookCover(book: book, elevation: 0, borderRadius: 5)),
                    const SizedBox(width: 12),
                    Expanded(child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(book.title, maxLines: 2, overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: onSurface, fontWeight: FontWeight.w700)),
                        Text(book.author, maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: onSurface.withValues(alpha: 0.7))),
                      ],
                    )),
                  ],
                ),
              ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                child: showChooser
                    ? _buildModeChooser(controller, onSurface, isDark)
                    : _buildControls(context, controller, onSurface, isDark),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildModeChooser(
      NarrationController controller, Color onSurface, bool isDark) {
    final state = controller.currentState;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (state.hasSession)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Narration already has a session. Switching mode keeps your reading position.',
                    style: TextStyle(
                        fontSize: 12.5,
                        color: onSurface.withValues(alpha: 0.75)),
                  ),
                ),
                TextButton(
                  onPressed: () => setState(() => _chooserOverride = false),
                  child: const Text('Keep current'),
                ),
              ],
            ),
          ),
        _ModeCard(
          title: 'Option A · Standard TTS',
          description:
              'Listen to the document using one selected voice. Uses your device speech engine and works offline.',
          icon: Icons.record_voice_over_rounded,
          accent: _purple,
          isDark: isDark,
          onTap: () {
            setState(() => _chooserOverride = false);
            unawaited(controller.selectStandardTts());
          },
        ),
        const SizedBox(height: 12),
        _ModeCard(
          title: 'Option B · AI Multi-Voice',
          description:
              'Automatically identify narrators, characters and conversations and narrate them using appropriate voices.',
          icon: Icons.diversity_3_rounded,
          accent: _orange,
          isDark: isDark,
          onTap: () {
            setState(() => _chooserOverride = false);
            if (!controller.currentState.prefs.consentAiAnalysis) {
              unawaited(controller.selectMultiVoice());
            } else {
              unawaited(controller.selectMultiVoice());
            }
          },
        ),
        const SizedBox(height: 14),
        Text(
          'Both modes work inside this PDF/EPUB reader. Your document text is never changed. Scientific formulas are pronounced naturally only for speech.',
          style: TextStyle(
            fontSize: 12.5,
            height: 1.35,
            color: onSurface.withValues(alpha: 0.7),
          ),
        ),
      ],
    );
  }

  Widget _buildControls(BuildContext context, NarrationController controller,
      Color onSurface, bool isDark) {
    final state = controller.currentState;
    final muted = onSurface.withValues(alpha: 0.68);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (state.isBusy)
          _StatusCard(
            message: state.statusMessage.isEmpty
                ? 'Preparing narration…'
                : state.statusMessage,
            progress: state.totalChunks > 0
                ? state.analyzedChunks / state.totalChunks
                : null,
            progressLabel: state.totalChunks > 0
                ? 'Document analysis: ${state.analyzedChunks} of ${state.totalChunks} parts'
                : 'Extracting document text',
          ),
        if (state.errorMessage != null)
          _MessageCard(
            icon: Icons.error_outline_rounded,
            color: const Color(0xFFD9534F),
            text: state.errorMessage!,
            actions: [
              TextButton(
                onPressed: () {
                  controller.dismissError();
                  unawaited(controller.retryCurrent());
                },
                child: const Text('Retry'),
              ),
              if (state.mode == NarrationMode.aiMultiVoice)
                TextButton(
                  onPressed: () {
                    controller.dismissError();
                    unawaited(controller.selectStandardTts());
                  },
                  child: const Text('Use Standard TTS'),
                ),
            ],
          ),
        if (state.notice != null)
          _MessageCard(
            icon: Icons.info_outline_rounded,
            color: _purple,
            text: state.notice!,
            actions: [
              TextButton(
                onPressed: controller.dismissNotice,
                child: const Text('OK'),
              ),
            ],
          ),
        if (state.provisional &&
            state.mode == NarrationMode.aiMultiVoice &&
            state.units.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: _gold.withValues(alpha: 0.25),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    'Provisional voices',
                    style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: isDark ? _gold : const Color(0xFF7A5B00)),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'The full document is not analyzed yet. Voices may change when analysis finishes.',
                    style: TextStyle(fontSize: 11.5, color: muted),
                  ),
                ),
              ],
            ),
          ),
        _buildNowPlayingCard(context, controller, onSurface, isDark),
        const SizedBox(height: 10),
        _buildTransport(context, controller, onSurface),
        const SizedBox(height: 6),
        _buildSpeedSection(controller, onSurface, muted, isDark),
        const SizedBox(height: 10),
        if (state.mode == NarrationMode.standardTts)
          _buildStandardSettings(context, controller, onSurface, muted, isDark)
        else
          _buildMultiVoiceSettings(
              context, controller, onSurface, muted, isDark),
        const SizedBox(height: 10),
        _buildSleepTimer(controller, onSurface, muted, isDark),
        const SizedBox(height: 8),
        _buildPronunciationSection(controller, onSurface, muted, isDark),
        const SizedBox(height: 8),
        _buildOfflineSection(controller, onSurface, muted, isDark),
        const SizedBox(height: 8),
        _buildOptionsSection(controller, onSurface, muted, isDark),
      ],
    );
  }

  Widget _buildNowPlayingCard(BuildContext context,
      NarrationController controller, Color onSurface, bool isDark) {
    final state = controller.currentState;
    final unit = state.currentUnit;
    final muted = onSurface.withValues(alpha: 0.7);
    final cardColor =
        isDark ? const Color(0xFF2A2240) : _lavender.withValues(alpha: 0.55);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  unit == null
                      ? (state.isBusy
                          ? 'Preparing your document…'
                          : 'Ready to listen')
                      : [
                          state.currentChapterLabel,
                          if (unit.pageNumber != null)
                            'Page ${unit.pageNumber}',
                        ].where((s) => s.isNotEmpty).join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: onSurface),
                ),
              ),
              if (state.playing)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const _PulsingDot(color: _purple),
                    const SizedBox(width: 6),
                    Text('Playing',
                        style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: _purple)),
                  ],
                )
              else if (state.paused)
                Text('Paused',
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: muted)),
            ],
          ),
          const SizedBox(height: 6),
          if (state.mode == NarrationMode.aiMultiVoice &&
              state.cast.isNotEmpty &&
              unit != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  _Chip(
                    text:
                        '${_speakerFor(state, unit.speakerId)}${unit.type == NarrationSegmentType.dialogue ? ' · Dialogue' : ''}',
                    color: _orange,
                    isDark: isDark,
                  ),
                  if (_voiceNameFor(state, unit.speakerId) != null)
                    _Chip(
                      text: _voiceNameFor(state, unit.speakerId)!,
                      color: _purple,
                      isDark: isDark,
                    ),
                  if (unit.attributionConfidence < 0.6)
                    _Chip(
                      text: 'Uncertain speaker · fallback',
                      color: _gold,
                      isDark: isDark,
                    ),
                ],
              ),
            ),
          if (unit != null)
            Text(
              unit.speechText,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 13, height: 1.4, color: onSurface),
            )
          else if (state.chapters.isEmpty && !state.isBusy)
            Text(
              'Choose a mode to extract the document text.',
              style: TextStyle(fontSize: 13, color: muted),
            ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: (state.progressPercentage / 100).clamp(0.0, 1.0),
              minHeight: 6,
              backgroundColor: isDark
                  ? Colors.white.withValues(alpha: 0.12)
                  : Colors.white.withValues(alpha: 0.8),
              valueColor: const AlwaysStoppedAnimation<Color>(_purple),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Text(
                '${state.progressPercentage.toStringAsFixed(0)}% · ${state.sourceLabel}',
                style: TextStyle(fontSize: 11.5, color: muted),
              ),
              const Spacer(),
              if (state.mode == NarrationMode.aiMultiVoice)
                GestureDetector(
                  onTap: () {
                    final current = state.currentUnit;
                    if (current != null) {
                      unawaited(_showCorrectSpeakerDialog(
                          context, controller, current));
                    }
                  },
                  child: Text(
                    'Wrong speaker?',
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: _purple),
                  ),
                ),
            ],
          ),
          if (state.buffering)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                children: [
                  const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  const SizedBox(width: 8),
                  Text('Buffering…',
                      style: TextStyle(fontSize: 12, color: muted)),
                ],
              ),
            ),
          if (!state.followEnabled && state.playing)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                children: [
                  Icon(Icons.my_location_rounded, size: 16, color: _purple),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'You moved away from the spoken text.',
                      style: TextStyle(fontSize: 12, color: muted),
                    ),
                  ),
                  TextButton(
                    onPressed: () => unawaited(controller.resumeFollowing()),
                    child: const Text('Resume Following'),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  String _speakerFor(NarrationState state, String speakerId) {
    final member =
        state.cast.where((c) => c.speakerId == speakerId).firstOrNull;
    return member?.displayName ?? 'Narrator';
  }

  String? _voiceNameFor(NarrationState state, String speakerId) {
    final member =
        state.cast.where((c) => c.speakerId == speakerId).firstOrNull;
    if (member == null) return null;
    if (state.mode == NarrationMode.standardTts) return null;
    return member.voiceName ?? member.voiceId;
  }

  Widget _buildTransport(
      BuildContext context, NarrationController controller, Color onSurface) {
    final state = controller.currentState;
    final enabled = state.units.isNotEmpty && !state.isBusy;
    final canChapter = state.chapters.length > 1;
    final iconColor = onSurface;
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            _TransportButton(
              icon: Icons.skip_previous_rounded,
              tooltip: 'Previous sentence',
              onTap: enabled ? controller.previousSentence : null,
              color: iconColor,
            ),
            _TransportButton(
              icon: Icons.replay_10_rounded,
              tooltip: 'Skip backward',
              onTap: enabled ? controller.skipBackward : null,
              color: iconColor,
            ),
            _PlayButton(
              playing: state.playing,
              busy: state.buffering,
              enabled: enabled,
              onTap: enabled ? controller.togglePlayPause : null,
            ),
            _TransportButton(
              icon: Icons.forward_10_rounded,
              tooltip: 'Skip forward',
              onTap: enabled ? controller.skipForward : null,
              color: iconColor,
            ),
            _TransportButton(
              icon: Icons.skip_next_rounded,
              tooltip: 'Next sentence',
              onTap: enabled ? controller.nextSentence : null,
              color: iconColor,
            ),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            TextButton.icon(
              onPressed:
                  enabled && canChapter ? controller.previousChapter : null,
              icon: const Icon(Icons.menu_book_rounded, size: 17),
              label: const Text('Prev chapter'),
            ),
            const SizedBox(width: 4),
            TextButton.icon(
              onPressed: enabled ? () => unawaited(controller.stop()) : null,
              icon: const Icon(Icons.stop_circle_outlined, size: 17),
              label: const Text('Stop'),
            ),
            const SizedBox(width: 4),
            TextButton.icon(
              onPressed: enabled && canChapter ? controller.nextChapter : null,
              icon: const Icon(Icons.menu_book_rounded, size: 17),
              label: const Text('Next chapter'),
            ),
          ],
        ),
        if (state.isPaused && state.errorMessage == null)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: TextButton.icon(
              onPressed: () => unawaited(controller.resume()),
              icon: const Icon(Icons.play_arrow_rounded, size: 18),
              label: const Text('Resume from this sentence'),
            ),
          ),
      ],
    );
  }

  Widget _buildSpeedSection(NarrationController controller, Color onSurface,
      Color muted, bool isDark) {
    final speed = controller.currentState.prefs.speed;
    const presets = [0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0];
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withValues(alpha: 0.04)
            : const Color(0xFFF6F1FF),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.speed_rounded, size: 18, color: _purple),
              const SizedBox(width: 6),
              Text('Playback speed',
                  style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: onSurface)),
              const Spacer(),
              Text(
                  '${speed.toStringAsFixed(speed == 1.0 || speed == 2.0 || speed == 0.5 ? 1 : 2)}×',
                  style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: _purple)),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final preset in presets)
                ChoiceChip(
                  label: Text(
                      '${preset.toStringAsFixed(preset == 1.0 || preset == 2.0 || preset == 0.5 ? 1 : 2)}×'),
                  selected: _speedsEqual(speed, preset),
                  visualDensity: VisualDensity.compact,
                  onSelected: (_) => unawaited(controller.setSpeed(preset)),
                ),
            ],
          ),
          Slider(
            value: speed.clamp(0.5, 2.0),
            min: 0.5,
            max: 2.0,
            divisions: 30,
            label: '${speed.toStringAsFixed(2)}×',
            onChanged: (v) => unawaited(controller.setSpeed(v)),
          ),
          Text(
            'Changes apply while playing without restarting the document. Location is kept.',
            style: TextStyle(fontSize: 11, color: muted),
          ),
        ],
      ),
    );
  }

  Widget _buildStandardSettings(
      BuildContext context,
      NarrationController controller,
      Color onSurface,
      Color muted,
      bool isDark) {
    final state = controller.currentState;
    final voice = state.selectedVoice;
    final voices =
        state.availableVoices.where(TtsVoiceFilter.installed).toList();
    final locales = <String>{
      for (final v in voices)
        if ((v['locale'] ?? '').isNotEmpty) v['locale']!
    }.toList()
      ..sort();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SectionTitle(
            icon: Icons.record_voice_over_rounded,
            title: 'Voice and delivery',
            onSurface: onSurface),
        if (voices.isEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              'No installed device voices were reported. The default system voice will be used.',
              style: TextStyle(fontSize: 12.5, color: muted),
            ),
          )
        else
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.04)
                  : const Color(0xFFF6F1FF),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        voice == null
                            ? 'System default voice'
                            : '${voice['name']}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: onSurface),
                      ),
                      if (voice != null)
                        Text(
                          _voiceSubtitle(voice),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11.5, color: muted),
                        ),
                    ],
                  ),
                ),
                TextButton(
                  onPressed: () => _showVoicePicker(
                      context, controller, voices, locales, onSurface, isDark),
                  child: const Text('Choose'),
                ),
                IconButton(
                  tooltip: 'Preview voice',
                  onPressed: () => unawaited(controller.previewStandardVoice()),
                  icon: const Icon(Icons.play_circle_outline_rounded),
                ),
              ],
            ),
          ),
        const SizedBox(height: 10),
        Row(
          children: [
            Text('Pitch',
                style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: onSurface)),
            const SizedBox(width: 8),
            Text('Lower', style: TextStyle(fontSize: 11, color: muted)),
            Expanded(
              child: Slider(
                value: state.prefs.pitch.clamp(0.5, 1.5),
                min: 0.5,
                max: 1.5,
                divisions: 20,
                label: state.prefs.pitch.toStringAsFixed(2),
                onChanged: (v) => unawaited(controller.setPitch(v)),
              ),
            ),
            Text('Higher', style: TextStyle(fontSize: 11, color: muted)),
            const SizedBox(width: 6),
            Text(state.prefs.pitch.toStringAsFixed(2),
                style: TextStyle(
                    fontSize: 12, fontWeight: FontWeight.w700, color: _purple)),
          ],
        ),
        Row(
          children: [
            Icon(Icons.volume_up_rounded, size: 18, color: _purple),
            const SizedBox(width: 6),
            Expanded(
              child: Slider(
                value: state.volume.clamp(0.0, 1.0),
                min: 0.0,
                max: 1.0,
                divisions: 20,
                label: '${(state.volume * 100).round()}%',
                onChanged: (v) => unawaited(controller.setVolume(v)),
              ),
            ),
            Text('${(state.volume * 100).round()}%',
                style: TextStyle(fontSize: 12, color: muted)),
          ],
        ),
      ],
    );
  }

  String _voiceSubtitle(Map<String, String> voice) {
    final parts = <String>[];
    if ((voice['locale'] ?? '').isNotEmpty) parts.add(voice['locale']!);
    final features = (voice['features'] ?? '').toLowerCase();
    if (features.contains('network'))
      parts.add('requires network');
    else if (features.isNotEmpty) parts.add('offline');
    return parts.join(' · ');
  }

  Widget _buildMultiVoiceSettings(
      BuildContext context,
      NarrationController controller,
      Color onSurface,
      Color muted,
      bool isDark) {
    final state = controller.currentState;
    final expressive =
        state.prefs.synthChoice == NarrationSynthChoice.expressiveElevenLabs;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SectionTitle(
            icon: Icons.psychology_alt_rounded,
            title: 'Analysis and voices',
            onSurface: onSurface),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: isDark
                ? Colors.white.withValues(alpha: 0.04)
                : const Color(0xFFF6F1FF),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Document type: ${_prettyType(state.documentType)} · Perspective: ${_prettyPerspective(state.narrativePerspective)}',
                style: TextStyle(fontSize: 12.5, color: onSurface),
              ),
              const SizedBox(height: 4),
              Text(
                state.analysisSource == 'GEMINI'
                    ? 'Speaker analysis: ${state.usingAiProvider ? 'AI' : 'rule-based'} (${state.analyzedChunks}/${state.totalChunks == 0 ? '—' : state.totalChunks} parts)'
                    : 'Speaker analysis: on-device rule-based${state.provisional ? ' (provisional)' : ''}',
                style: TextStyle(fontSize: 12, color: muted),
              ),
              if (!state.prefs.consentAiAnalysis)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Better speaker detection: send document text to the backend AI provider for structure and speaker analysis. Playback still uses low-cost device voices by default.',
                        style: TextStyle(fontSize: 12, color: muted),
                      ),
                      const SizedBox(height: 6),
                      OutlinedButton.icon(
                        onPressed: state.mode == NarrationMode.aiMultiVoice
                            ? () =>
                                unawaited(controller.grantAiConsentAndUpgrade())
                            : null,
                        icon: const Icon(Icons.auto_awesome_rounded, size: 16),
                        label: const Text('Use AI analysis'),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 10),
              Text('Synthesis voices',
                  style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: onSurface)),
              RadioListTile<NarrationSynthChoice>(
                dense: true,
                contentPadding: EdgeInsets.zero,
                value: NarrationSynthChoice.lowCostDevice,
                groupValue: state.prefs.synthChoice,
                title: const Text('Device voices (low cost, offline friendly)',
                    style: TextStyle(fontSize: 13)),
                subtitle: Text(
                    'Uses installed device voices for each character.',
                    style: TextStyle(fontSize: 11.5, color: muted)),
                onChanged: (v) {
                  if (v != null) unawaited(controller.setSynthChoice(v));
                },
              ),
              RadioListTile<NarrationSynthChoice>(
                dense: true,
                contentPadding: EdgeInsets.zero,
                value: NarrationSynthChoice.expressiveElevenLabs,
                groupValue: state.prefs.synthChoice,
                title: const Text('Expressive cloud voices (uses credits)',
                    style: TextStyle(fontSize: 13)),
                subtitle: Text(
                    'ElevenLabs voices with word timing. Requires approval and internet, or offline preparation.',
                    style: TextStyle(fontSize: 11.5, color: muted)),
                onChanged: (v) {
                  if (v == null) return;
                  if (v == NarrationSynthChoice.expressiveElevenLabs &&
                      !state.expressiveCostApproved) {
                    unawaited(_confirmExpressive(controller));
                  } else {
                    unawaited(controller.setSynthChoice(v));
                  }
                },
              ),
              if (expressive && state.expressiveCostApproved)
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Cloud voice generation is approved for this session. Only changed characters or segments are regenerated.',
                    style: TextStyle(fontSize: 11.5, color: muted),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => setState(() => _castOpen = !_castOpen),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
            child: Row(
              children: [
                Icon(Icons.groups_rounded, size: 18, color: _purple),
                const SizedBox(width: 6),
                Text('Voice cast (${state.cast.length})',
                    style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: onSurface)),
                const Spacer(),
                if (state.cast.any((c) => c.isUserOverride))
                  TextButton(
                    onPressed: () => unawaited(controller.resetCast()),
                    child: const Text('Reset auto'),
                  ),
                Icon(
                  _castOpen
                      ? Icons.expand_less_rounded
                      : Icons.expand_more_rounded,
                  color: muted,
                ),
              ],
            ),
          ),
        ),
        if (_castOpen)
          for (final member in state.cast)
            _CastTile(
              member: member,
              isDark: isDark,
              onSurface: onSurface,
              muted: muted,
              onPreview: () =>
                  unawaited(controller.previewCastVoice(member.speakerId)),
              onChangeVoice: () =>
                  _showCastVoicePicker(context, controller, member),
              onMerge: member.roleType == 'NARRATOR' || state.cast.length < 2
                  ? null
                  : () => _showMergeDialog(context, controller, member),
            ),
      ],
    );
  }

  Future<void> _confirmExpressive(NarrationController controller) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Use expressive cloud voices?'),
        content: const Text(
          'This sends each narration segment to ElevenLabs and uses your provider credits. Only upcoming segments are generated while listening, and unchanged segments are reused from the cache. You can switch back to device voices at any time.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Approve and use'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await controller.approveExpressiveCost();
    }
  }

  Widget _buildSleepTimer(NarrationController controller, Color onSurface,
      Color muted, bool isDark) {
    final state = controller.currentState;
    const options = [null, 5, 15, 30, 45, 60];
    final active = state.sleepTimerEndsAt != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.bedtime_outlined, size: 18, color: _purple),
            const SizedBox(width: 6),
            Text('Sleep timer',
                style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: onSurface)),
            const SizedBox(width: 8),
            if (active)
              Text(
                'Stops in ${_formatRemaining(state.sleepRemainingSeconds)}',
                style: TextStyle(
                    fontSize: 12, fontWeight: FontWeight.w700, color: _purple),
              ),
          ],
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final minutes in options)
              ChoiceChip(
                label: Text(minutes == null ? 'Off' : '$minutes min'),
                selected: minutes == null
                    ? !active
                    : state.prefs.sleepTimerMinutes == minutes && active,
                visualDensity: VisualDensity.compact,
                onSelected: (_) => unawaited(controller.setSleepTimer(minutes)),
              ),
          ],
        ),
      ],
    );
  }

  String _formatRemaining(int seconds) {
    final m = seconds ~/ 60;
    final s = seconds % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }

  Widget _buildPronunciationSection(NarrationController controller,
      Color onSurface, Color muted, bool isDark) {
    final state = controller.currentState;
    return _ExpandableSection(
      icon: Icons.spellcheck_rounded,
      title: 'Scientific pronunciation (${state.pronunciations.length})',
      open: _pronunciationOpen,
      onToggle: () => setState(() => _pronunciationOpen = !_pronunciationOpen),
      onSurface: onSurface,
      muted: muted,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Formulas and units are read naturally for speech only: H₂O → “H two O”, CO₂ → “C O two”, ΔH → “delta H”, 25°C → “twenty-five degrees Celsius”, 10⁻³ → “ten to the power of minus three”. The page text is never changed.',
            style: TextStyle(fontSize: 11.5, height: 1.35, color: muted),
          ),
          const SizedBox(height: 8),
          for (final rule in state.pronunciations)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${rule.pattern} → ${rule.replacement}',
                      style: TextStyle(fontSize: 12.5, color: onSurface),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Remove rule',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.delete_outline_rounded, size: 18),
                    onPressed: () =>
                        unawaited(controller.removePronunciation(rule.pattern)),
                  ),
                ],
              ),
            ),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _patternController,
                  decoration: const InputDecoration(
                    isDense: true,
                    labelText: 'Text in document',
                    hintText: 'e.g. NaCl',
                  ),
                  style: const TextStyle(fontSize: 13),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _replacementController,
                  decoration: const InputDecoration(
                    isDense: true,
                    labelText: 'Say this',
                    hintText: 'e.g. sodium chloride',
                  ),
                  style: const TextStyle(fontSize: 13),
                ),
              ),
              IconButton(
                tooltip: 'Add pronunciation rule',
                icon: const Icon(Icons.add_circle_outline_rounded),
                onPressed: () {
                  final pattern = _patternController.text.trim();
                  final replacement = _replacementController.text.trim();
                  if (pattern.isEmpty || replacement.isEmpty) return;
                  _patternController.clear();
                  _replacementController.clear();
                  unawaited(controller.addPronunciation(PronunciationRule(
                      pattern: pattern, replacement: replacement)));
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildOfflineSection(NarrationController controller, Color onSurface,
      Color muted, bool isDark) {
    final state = controller.currentState;
    final offline = state.offline;
    final mb = offline.estimatedBytes / (1024 * 1024);
    final expressive =
        state.prefs.synthChoice == NarrationSynthChoice.expressiveElevenLabs;
    final ready = offline.totalSegments > 0 && offline.complete;
    return _ExpandableSection(
      icon: Icons.download_for_offline_outlined,
      title: 'Offline listening',
      open: _offlineOpen,
      onToggle: () => setState(() => _offlineOpen = !_offlineOpen),
      onSurface: onSurface,
      muted: muted,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            !expressive
                ? 'Device-voice narration works offline when the document text is saved and the device voice is installed. ${state.preparedUnits} of ${state.totalPreparedUnits} narration segments are available.'
                : 'Expressive cloud voices need prepared audio for offline use. ${offline.preparedSegments} of ${offline.totalSegments} segments prepared${offline.estimatedBytes > 0 ? ' · ${mb.toStringAsFixed(1)} MB on this device' : ''}.',
            style: TextStyle(fontSize: 12, height: 1.35, color: muted),
          ),
          if (state.preparing) ...[
            const SizedBox(height: 8),
            LinearProgressIndicator(
              value: state.preparationProgress,
              minHeight: 6,
              valueColor: const AlwaysStoppedAnimation<Color>(_purple),
            ),
            const SizedBox(height: 4),
            Text(
              'Preparing audio: ${(state.preparationProgress * 100).round()}% (audio generation, separate from document analysis)',
              style: TextStyle(fontSize: 11.5, color: muted),
            ),
          ],
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              if (state.currentUnit != null && expressive)
                OutlinedButton(
                  onPressed: state.preparing
                      ? null
                      : () => unawaited(controller.prepareOffline(
                          chapterIndex: state.currentUnit!.chapterIndex)),
                  child: const Text('Prepare current chapter'),
                ),
              if (expressive)
                OutlinedButton(
                  onPressed: state.preparing
                      ? null
                      : () => unawaited(controller.prepareOffline(whole: true)),
                  child: Text(ready
                      ? 'All narration prepared'
                      : 'Prepare whole document'),
                ),
              if (state.preparing)
                TextButton(
                  onPressed: controller.cancelPreparation,
                  child: const Text('Cancel'),
                ),
              if (offline.hasPrepared)
                TextButton(
                  onPressed: () => unawaited(controller.removeOfflineAudio()),
                  child: const Text('Remove downloaded audio'),
                ),
              if (!expressive && state.mode != null)
                OutlinedButton(
                  onPressed: () =>
                      unawaited(controller.prepareOffline(whole: true)),
                  child: const Text('Save document for offline'),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildOptionsSection(NarrationController controller, Color onSurface,
      Color muted, bool isDark) {
    final state = controller.currentState;
    return _ExpandableSection(
      icon: Icons.tune_rounded,
      title: 'Extraction options',
      open: _optionsOpen,
      onToggle: () => setState(() => _optionsOpen = !_optionsOpen),
      onSurface: onSurface,
      muted: muted,
      child: Column(
        children: [
          SwitchListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: const Text('Skip repeated headers and footers',
                style: TextStyle(fontSize: 13)),
            subtitle: Text(
                'Removes repeated page headers, footers and page numbers.',
                style: TextStyle(fontSize: 11.5, color: muted)),
            value: state.prefs.skipHeadersFooters,
            onChanged: (v) =>
                unawaited(controller.setSkipOptions(skipHeadersFooters: v)),
          ),
          SwitchListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: const Text('Skip footnotes', style: TextStyle(fontSize: 13)),
            value: state.prefs.skipFootnotes,
            onChanged: (v) =>
                unawaited(controller.setSkipOptions(skipFootnotes: v)),
          ),
          SwitchListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: const Text('Skip reference list',
                style: TextStyle(fontSize: 13)),
            subtitle: Text(
                'Stops before the references or bibliography section.',
                style: TextStyle(fontSize: 11.5, color: muted)),
            value: state.prefs.skipReferences,
            onChanged: (v) =>
                unawaited(controller.setSkipOptions(skipReferences: v)),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              'Options apply when a narration mode is selected again for this document.',
              style: TextStyle(fontSize: 11.5, color: muted),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showVoicePicker(
    BuildContext context,
    NarrationController controller,
    List<Map<String, String>> voices,
    List<String> locales,
    Color onSurface,
    bool isDark,
  ) async {
    var selectedLocale = 'all';
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: isDark ? const Color(0xFF1E1830) : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) {
          final filtered = selectedLocale == 'all'
              ? voices
              : voices.where((v) => v['locale'] == selectedLocale).toList();
          final current = controller.currentState.selectedVoice;
          return SafeArea(
            child: SizedBox(
              height: MediaQuery.of(context).size.height * 0.6,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 8, 6),
                    child: Row(
                      children: [
                        const Expanded(
                          child: Text('Select voice',
                              style: TextStyle(
                                  fontSize: 16, fontWeight: FontWeight.w700)),
                        ),
                        DropdownButton<String>(
                          value: selectedLocale,
                          items: [
                            const DropdownMenuItem(
                                value: 'all', child: Text('All languages')),
                            for (final locale in locales)
                              DropdownMenuItem(
                                  value: locale, child: Text(locale)),
                          ],
                          onChanged: (v) {
                            if (v != null) {
                              setSheetState(() => selectedLocale = v);
                            }
                          },
                        ),
                        IconButton(
                          onPressed: () => Navigator.of(sheetContext).pop(),
                          icon: const Icon(Icons.close_rounded),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: ListView.builder(
                      itemCount: filtered.length + 1,
                      itemBuilder: (_, index) {
                        if (index == 0) {
                          final isDefault = current == null;
                          return ListTile(
                            leading: Icon(
                              isDefault
                                  ? Icons.radio_button_checked
                                  : Icons.radio_button_off,
                              color: _purple,
                            ),
                            title: const Text('System default voice'),
                            onTap: () {
                              Navigator.of(sheetContext).pop();
                              unawaited(controller.setStandardVoice(null));
                            },
                          );
                        }
                        final voice = filtered[index - 1];
                        final selected = current != null &&
                            current['name'] == voice['name'] &&
                            current['locale'] == voice['locale'];
                        return ListTile(
                          leading: Icon(
                            selected
                                ? Icons.radio_button_checked
                                : Icons.radio_button_off,
                            color: selected
                                ? _purple
                                : onSurface.withValues(alpha: 0.35),
                          ),
                          title: Text(voice['name'] ?? 'Voice'),
                          subtitle: Text(_voiceSubtitle(voice)),
                          onTap: () {
                            Navigator.of(sheetContext).pop();
                            unawaited(controller.setStandardVoice(voice));
                          },
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _showCastVoicePicker(BuildContext context,
      NarrationController controller, NarrationCastMember member) async {
    final options = await controller.castVoiceOptions();
    if (!context.mounted) return;
    if (options.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('No alternate voices are available right now.')),
      );
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        child: SizedBox(
          height: MediaQuery.of(context).size.height * 0.55,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    Expanded(
                      child: Text('Voice for ${member.displayName}',
                          style: const TextStyle(
                              fontSize: 16, fontWeight: FontWeight.w700)),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(sheetContext).pop(),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView.builder(
                  itemCount: options.length,
                  itemBuilder: (_, index) {
                    final option = options[index];
                    final selected = member.voiceId == option['id'] ||
                        (member.voiceName != null &&
                            member.voiceName == option['name']);
                    return ListTile(
                      leading: Icon(
                        selected
                            ? Icons.radio_button_checked
                            : Icons.radio_button_off,
                        color: selected ? _purple : null,
                      ),
                      title: Text(option['name'] ?? 'Voice'),
                      subtitle: Text([
                        if ((option['gender'] ?? '').isNotEmpty)
                          option['gender']!,
                        if ((option['locale'] ?? '').isNotEmpty)
                          option['locale']!,
                      ].join(' · ')),
                      onTap: () async {
                        Navigator.of(sheetContext).pop();
                        await controller.changeCastVoice(
                          member.speakerId,
                          voiceId: option['id'] ?? '',
                          voiceName: option['name'],
                          accent: option['locale'],
                          voiceProvider: option['provider'] ?? 'DEVICE',
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showMergeDialog(BuildContext context,
      NarrationController controller, NarrationCastMember source) async {
    final targets = controller.currentState.cast
        .where((c) => c.speakerId != source.speakerId)
        .toList();
    if (targets.isEmpty) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        title: Text('Merge “${source.displayName}” into'),
        children: [
          for (final target in targets)
            SimpleDialogOption(
              onPressed: () {
                Navigator.of(dialogContext).pop();
                unawaited(controller.mergeCharacters(
                    source.speakerId, target.speakerId));
              },
              child: Text(
                  '${target.displayName}${target.roleType == 'NARRATOR' ? ' (Narrator)' : ''}'),
            ),
        ],
      ),
    );
  }

  Future<void> _showCorrectSpeakerDialog(BuildContext context,
      NarrationController controller, NarrationSegment segment) async {
    final cast = controller.currentState.cast;
    if (cast.isEmpty) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        title: const Text('Who is speaking this sentence?'),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
            child: Text(
              segment.text.length > 160
                  ? '${segment.text.substring(0, 160)}…'
                  : segment.text,
              style: const TextStyle(fontSize: 12.5),
            ),
          ),
          for (final member in cast)
            SimpleDialogOption(
              onPressed: () {
                Navigator.of(dialogContext).pop();
                unawaited(controller.correctSpeaker(
                    segment.segmentId, member.speakerId));
              },
              child: Row(
                children: [
                  Icon(
                    member.speakerId == segment.speakerId
                        ? Icons.radio_button_checked
                        : Icons.radio_button_off,
                    size: 18,
                    color: _purple,
                  ),
                  const SizedBox(width: 8),
                  Text(member.displayName),
                ],
              ),
            ),
        ],
      ),
    );
  }

  String _prettyType(String type) {
    switch (type.toUpperCase()) {
      case 'ACADEMIC':
      case 'ACADEMIC_NOTES':
        return 'Academic notes';
      case 'FICTION':
      case 'NOVEL':
        return 'Fiction';
      case 'RESEARCH':
        return 'Research document';
      case 'NON_FICTION':
        return 'Non-fiction';
      default:
        return 'General document';
    }
  }

  String _prettyPerspective(String value) {
    switch (value.toUpperCase()) {
      case 'FIRST_PERSON':
        return 'First person';
      case 'MIXED':
        return 'Mixed / dual POV';
      case 'DIALOGUE':
        return 'Conversation';
      default:
        return 'Third person';
    }
  }
}

/// Filter helper for installed device voices.
class TtsVoiceFilter {
  static bool installed(Map<String, String> voice) {
    final features = (voice['features'] ?? '').toLowerCase();
    if (features.isEmpty) return true;
    return !features.split('\t').contains('notinstalled');
  }
}

/// Compact minimized playback bar shown in the reader while a narration
/// session exists. Expanding it reopens the full control sheet.
class NarrationCompactBar extends ConsumerWidget {
  final NarrationScope scope;
  final VoidCallback onExpand;

  const NarrationCompactBar({
    super.key,
    required this.scope,
    required this.onExpand,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.watch(narrationControllerProvider(scope).notifier);
    final state = ref.watch(narrationControllerProvider(scope));
    if (!state.hasSession) return const SizedBox.shrink();
    final book = ref.watch(booksProvider).valueOrNull
        ?.where((book) => book.id == scope.bookId).firstOrNull;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surface = isDark ? const Color(0xFF221B36) : Colors.white;
    final onSurface = isDark ? Colors.white : const Color(0xFF2A2140);
    final unit = state.currentUnit;
    final speaker = unit == null
        ? null
        : state.cast
            .where((c) => c.speakerId == unit.speakerId)
            .firstOrNull
            ?.displayName;
    final enabled = state.units.isNotEmpty && !state.isBusy;
    final subtitle = [
      if (state.mode != null) state.mode!.label,
      if (state.currentChapterLabel.isNotEmpty) state.currentChapterLabel,
      if (state.mode == NarrationMode.aiMultiVoice && speaker != null) speaker,
    ].join(' · ');

    return Material(
      color: Colors.transparent,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: surface.withValues(alpha: 0.97),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: _purple.withValues(alpha: 0.25)),
          boxShadow: const [
            BoxShadow(
              color: Color(0x33000000),
              blurRadius: 16,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            if (state.errorMessage != null)
              IconButton(
                  tooltip: 'Retry narration',
                  onPressed: controller.retryCurrent,
                  icon: const Icon(Icons.refresh_rounded))
            else if (!state.followEnabled)
              IconButton(
                  tooltip: 'Follow spoken text',
                  onPressed: controller.resumeFollowing,
                  icon: const Icon(Icons.my_location_rounded))
            else
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: _lavender,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(Icons.graphic_eq_rounded, color: _purple),
              ),
            const SizedBox(width: 8),
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onExpand,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      state.isBusy
                          ? 'Preparing narration…'
                          : state.title.isEmpty
                              ? 'Narration'
                              : state.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: onSurface),
                    ),
                    Text(
                      state.errorMessage ??
                          (state.isBusy
                              ? state.statusMessage
                              : state.buffering
                                  ? 'Buffering…'
                                  : state.notice != null
                                      ? state.notice!
                                      : subtitle.isEmpty
                                          ? state.sourceLabel
                                          : subtitle),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 11,
                          color: onSurface.withValues(alpha: 0.65)),
                    ),
                    const SizedBox(height: 4),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        semanticsLabel: 'Narration progress',
                        value: state.isBusy
                            ? (state.totalChunks > 0
                                ? state.analyzedChunks / state.totalChunks
                                : null)
                            : (state.progressPercentage / 100).clamp(0.0, 1.0),
                        minHeight: 3,
                        backgroundColor: isDark ? Colors.white24 : _lavender,
                        valueColor:
                            const AlwaysStoppedAnimation<Color>(_purple),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            IconButton(
              tooltip: 'Previous sentence',
              visualDensity: VisualDensity.compact,
              onPressed: enabled && state.currentIndex > 0
                  ? controller.previousSentence
                  : null,
              icon: Icon(Icons.skip_previous_rounded, color: onSurface),
            ),
            IconButton(
              tooltip: state.playing ? 'Pause narration' : 'Play narration',
              onPressed: enabled ? controller.togglePlayPause : null,
              icon: Icon(
                state.playing
                    ? Icons.pause_circle_filled_rounded
                    : Icons.play_circle_filled_rounded,
                size: 36,
                color: _purple,
              ),
            ),
            IconButton(
              tooltip: 'Next sentence',
              visualDensity: VisualDensity.compact,
              onPressed: enabled && state.currentIndex + 1 < state.units.length
                  ? controller.nextSentence
                  : null,
              icon: Icon(Icons.skip_next_rounded, color: onSurface),
            ),
            IconButton(
              tooltip: 'Expand narration controls',
              visualDensity: VisualDensity.compact,
              onPressed: onExpand,
              icon: Icon(Icons.expand_less_rounded, color: onSurface),
            ),
          ],
        ),
      ),
    );
  }
}

/// Caption overlay with sentence and word-level highlighting. It stays inside
/// the reader without covering the document text.
class NarrationCaption extends ConsumerWidget {
  final NarrationScope scope;

  const NarrationCaption({super.key, required this.scope});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(narrationControllerProvider(scope));
    final highlight = state.highlight;
    if (!state.playing || highlight == null) return const SizedBox.shrink();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surface = isDark ? const Color(0xFF221B36) : const Color(0xFFF3EEFF);
    final onSurface = isDark ? Colors.white : const Color(0xFF2A2140);
    final text = highlight.speechText;
    final start = highlight.wordStart.clamp(0, text.length);
    final end = highlight.wordEnd.clamp(start, text.length);
    final before = text.substring(0, start);
    final word = text.substring(start, end);
    final after = text.substring(end);
    return IgnorePointer(
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 14),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: surface.withValues(alpha: 0.95),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: highlight.isDialogue
                ? _orange.withValues(alpha: 0.5)
                : _purple.withValues(alpha: 0.25),
          ),
          boxShadow: const [
            BoxShadow(
              color: Color(0x22000000),
              blurRadius: 10,
              offset: Offset(0, 2),
            ),
          ],
        ),
        child: RichText(
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          text: TextSpan(
            style: TextStyle(fontSize: 13, height: 1.35, color: onSurface),
            children: [
              if (state.mode == NarrationMode.aiMultiVoice)
                TextSpan(
                  text: '${highlight.speakerName}: ',
                  style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: highlight.isDialogue ? _orange : _purple),
                ),
              TextSpan(text: before),
              if (word.isNotEmpty)
                TextSpan(
                  text: word,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: isDark ? _gold : const Color(0xFF5B2BD6),
                    backgroundColor: isDark
                        ? _gold.withValues(alpha: 0.22)
                        : _gold.withValues(alpha: 0.45),
                  ),
                ),
              TextSpan(text: after),
            ],
          ),
        ),
      ),
    );
  }
}

class _ModeCard extends StatelessWidget {
  final String title;
  final String description;
  final IconData icon;
  final Color accent;
  final bool isDark;
  final VoidCallback onTap;

  const _ModeCard({
    required this.title,
    required this.description,
    required this.icon,
    required this.accent,
    required this.isDark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final onSurface = isDark ? Colors.white : const Color(0xFF2A2140);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: isDark
                ? Colors.white.withValues(alpha: 0.05)
                : accent.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: accent.withValues(alpha: 0.3)),
          ),
          child: Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(icon, color: accent, size: 24),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                            color: onSurface)),
                    const SizedBox(height: 3),
                    Text(description,
                        style: TextStyle(
                            fontSize: 12.5,
                            height: 1.35,
                            color: onSurface.withValues(alpha: 0.75))),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded,
                  color: accent.withValues(alpha: 0.8)),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusCard extends StatelessWidget {
  final String message;
  final double? progress;
  final String progressLabel;

  const _StatusCard({
    required this.message,
    this.progress,
    required this.progressLabel,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = isDark ? Colors.white : const Color(0xFF2A2140);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _lavender.withValues(alpha: isDark ? 0.16 : 0.7),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const SizedBox(
                width: 16,
                height: 16,
                child:
                    CircularProgressIndicator(strokeWidth: 2, color: _purple),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(message,
                    style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: onSurface)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 5,
              backgroundColor: _lavender,
              valueColor: const AlwaysStoppedAnimation<Color>(_purple),
            ),
          ),
          const SizedBox(height: 4),
          Text(progressLabel,
              style: TextStyle(
                  fontSize: 11, color: onSurface.withValues(alpha: 0.7))),
        ],
      ),
    );
  }
}

class _MessageCard extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String text;
  final List<Widget> actions;

  const _MessageCard({
    required this.icon,
    required this.color,
    required this.text,
    this.actions = const [],
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = isDark ? Colors.white : const Color(0xFF2A2140);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.16 : 0.09),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 18, color: color),
              const SizedBox(width: 8),
              Expanded(
                child: Text(text,
                    style: TextStyle(
                        fontSize: 12.5, height: 1.35, color: onSurface)),
              ),
            ],
          ),
          if (actions.isNotEmpty)
            Row(mainAxisAlignment: MainAxisAlignment.end, children: actions),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final IconData icon;
  final String title;
  final Color onSurface;

  const _SectionTitle(
      {required this.icon, required this.title, required this.onSurface});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6, top: 2),
      child: Row(
        children: [
          Icon(icon, size: 18, color: _purple),
          const SizedBox(width: 6),
          Text(title,
              style: TextStyle(
                  fontSize: 13, fontWeight: FontWeight.w700, color: onSurface)),
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  final String text;
  final Color color;
  final bool isDark;

  const _Chip({required this.text, required this.color, required this.isDark});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.22 : 0.16),
        borderRadius: BorderRadius.circular(9),
      ),
      child: Text(text,
          style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: isDark ? Colors.white : const Color(0xFF33265A))),
    );
  }
}

class _CastTile extends StatelessWidget {
  final NarrationCastMember member;
  final bool isDark;
  final Color onSurface;
  final Color muted;
  final VoidCallback onPreview;
  final VoidCallback onChangeVoice;
  final VoidCallback? onMerge;

  const _CastTile({
    required this.member,
    required this.isDark,
    required this.onSurface,
    required this.muted,
    required this.onPreview,
    required this.onChangeVoice,
    this.onMerge,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withValues(alpha: 0.04)
            : const Color(0xFFF8F4FF),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 16,
            backgroundColor: _purple.withValues(alpha: 0.15),
            child: Icon(
              member.roleType == 'NARRATOR'
                  ? Icons.auto_stories_rounded
                  : member.gender == 'FEMALE'
                      ? Icons.face_3_rounded
                      : member.gender == 'MALE'
                          ? Icons.face_6_rounded
                          : Icons.person_rounded,
              size: 17,
              color: _purple,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        member.displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: onSurface),
                      ),
                    ),
                    if (member.isUserOverride) ...[
                      const SizedBox(width: 6),
                      Text('custom',
                          style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: _orange)),
                    ],
                  ],
                ),
                Text(
                  '${member.voiceName ?? member.voiceId ?? 'System voice'} · ${member.voiceProvider == 'ELEVENLABS' ? 'Cloud' : 'Device'}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, color: muted),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Preview ${member.displayName}',
            visualDensity: VisualDensity.compact,
            onPressed: onPreview,
            icon: Icon(Icons.volume_up_rounded, size: 19, color: _purple),
          ),
          IconButton(
            tooltip: 'Change voice',
            visualDensity: VisualDensity.compact,
            onPressed: onChangeVoice,
            icon: Icon(Icons.swap_horiz_rounded, size: 19, color: onSurface),
          ),
          if (onMerge != null)
            PopupMenuButton<String>(
              tooltip: 'More',
              padding: EdgeInsets.zero,
              iconSize: 19,
              onSelected: (_) => onMerge?.call(),
              itemBuilder: (_) => const [
                PopupMenuItem(
                  value: 'merge',
                  child: Text('Merge into another character…'),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _ExpandableSection extends StatelessWidget {
  final IconData icon;
  final String title;
  final bool open;
  final VoidCallback onToggle;
  final Color onSurface;
  final Color muted;
  final Widget child;

  const _ExpandableSection({
    required this.icon,
    required this.title,
    required this.open,
    required this.onToggle,
    required this.onSurface,
    required this.muted,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      decoration: BoxDecoration(
        color: Theme.of(context).brightness == Brightness.dark
            ? Colors.white.withValues(alpha: 0.03)
            : const Color(0xFFFAF7FF),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: onToggle,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(
                children: [
                  Icon(icon, size: 18, color: _purple),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(title,
                        style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: onSurface)),
                  ),
                  Icon(
                    open
                        ? Icons.expand_less_rounded
                        : Icons.expand_more_rounded,
                    color: muted,
                  ),
                ],
              ),
            ),
          ),
          if (open)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: child,
            ),
        ],
      ),
    );
  }
}

class _TransportButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;
  final Color color;

  const _TransportButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      iconSize: 26,
      onPressed: onTap,
      icon: Icon(icon,
          color: onTap == null ? color.withValues(alpha: 0.3) : color),
    );
  }
}

class _PlayButton extends StatelessWidget {
  final bool playing;
  final bool busy;
  final bool enabled;
  final VoidCallback? onTap;

  const _PlayButton({
    required this.playing,
    required this.busy,
    required this.enabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: enabled ? onTap : null,
      child: Container(
        width: 58,
        height: 58,
        decoration: BoxDecoration(
          color: enabled ? _purple : _purple.withValues(alpha: 0.35),
          shape: BoxShape.circle,
          boxShadow: const [
            BoxShadow(
              color: Color(0x407C4DFF),
              blurRadius: 14,
              offset: Offset(0, 5),
            ),
          ],
        ),
        child: Center(
          child: busy
              ? const SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(
                      strokeWidth: 2.5, color: Colors.white),
                )
              : Icon(
                  playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                  color: Colors.white,
                  size: 34,
                ),
        ),
      ),
    );
  }
}

class _PulsingDot extends StatefulWidget {
  final Color color;
  const _PulsingDot({required this.color});

  @override
  State<_PulsingDot> createState() => _PulsingDotState();
}

class _PulsingDotState extends State<_PulsingDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: Tween(begin: 0.35, end: 1.0).animate(_controller),
      child: Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(color: widget.color, shape: BoxShape.circle),
      ),
    );
  }
}
