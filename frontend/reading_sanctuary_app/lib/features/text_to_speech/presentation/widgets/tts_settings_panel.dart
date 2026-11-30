import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../../core/widgets/clay_components.dart';
import 'tts_voice_selector.dart';

class TtsSettingsPanel extends StatelessWidget {
  final bool preferPiper;
  final ValueChanged<bool>? onPreferPiper;
  final ValueListenable<String>? narrationEngine;
  final double speechRate;
  final double pitch;
  final Map<String, String>? selectedVoice;
  final List<Map<String, String>> availableVoices;
  final ValueChanged<double> onSpeechRateChanged;
  final ValueChanged<double> onPitchChanged;
  final ValueChanged<double>? onSpeechRateCommitted;
  final ValueChanged<double>? onPitchCommitted;
  final Future<void> Function(Map<String, String>) onVoiceChanged;
  final Future<void> Function()? onClearVoice;
  final Future<void> Function()? onResetAudio;

  const TtsSettingsPanel({
    super.key,
    this.preferPiper = false,
    this.onPreferPiper,
    this.narrationEngine,
    required this.speechRate,
    required this.pitch,
    required this.selectedVoice,
    required this.availableVoices,
    required this.onSpeechRateChanged,
    required this.onPitchChanged,
    this.onSpeechRateCommitted,
    this.onPitchCommitted,
    required this.onVoiceChanged,
    this.onClearVoice,
    this.onResetAudio,
  });

  static void show(
    BuildContext context, {
    bool preferPiper = false,
    ValueChanged<bool>? onPreferPiper,
    ValueListenable<String>? narrationEngine,
    required double speechRate,
    required double pitch,
    required Map<String, String>? selectedVoice,
    required List<Map<String, String>> availableVoices,
    required ValueChanged<double> onSpeechRateChanged,
    required ValueChanged<double> onPitchChanged,
    required Future<void> Function(Map<String, String>) onVoiceChanged,
    Future<void> Function()? onClearVoice,
    Future<void> Function()? onResetAudio,
  }) {
    var rate = speechRate;
    var voicePitch = pitch;
    var narrator = selectedVoice;
    var usePiper = preferPiper;
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: StatefulBuilder(
            builder: (context, setState) => TtsSettingsPanel(
                  preferPiper: usePiper,
                  narrationEngine: narrationEngine,
                  onPreferPiper: onPreferPiper == null
                      ? null
                      : (value) {
                          setState(() => usePiper = value);
                          onPreferPiper(value);
                        },
                  speechRate: rate,
                  pitch: voicePitch,
                  selectedVoice: narrator,
                  availableVoices: availableVoices,
                  onSpeechRateChanged: (value) => setState(() => rate = value),
                  onPitchChanged: (value) => setState(() => voicePitch = value),
                  onSpeechRateCommitted: onSpeechRateChanged,
                  onPitchCommitted: onPitchChanged,
                  onVoiceChanged: (voice) async {
                    await onVoiceChanged(voice);
                    if (context.mounted) setState(() => narrator = voice);
                  },
                  onClearVoice: onClearVoice == null
                      ? null
                      : () async {
                          await onClearVoice();
                          if (context.mounted) setState(() => narrator = null);
                        },
                  onResetAudio: onResetAudio == null
                      ? null
                      : () async {
                          await onResetAudio();
                          if (context.mounted) {
                            setState(() {
                              rate = 1.0;
                              voicePitch = 1.0;
                              narrator = null;
                            });
                          }
                        },
                )),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final maxRate =
        !kIsWeb && defaultTargetPlatform == TargetPlatform.android ? 2.5 : 2.0;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Text-to-Speech Settings',
                  style: GoogleFonts.inter(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: ClayColors.textDark,
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded,
                      color: ClayColors.deepPurple),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            const Divider(color: Color(0xFFEDE5F8), height: 24),
            const SizedBox(height: 8),

            // Speech Rate
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Speech Rate',
                  style: GoogleFonts.inter(
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                    color: ClayColors.textDark,
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFAF7FE),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFDDD2F5)),
                  ),
                  child: Text(
                    '${speechRate.toStringAsFixed(2)}x',
                    style: GoogleFonts.inter(
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                      color: ClayColors.deepPurple,
                    ),
                  ),
                ),
              ],
            ),
            SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 5,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
                activeTrackColor: ClayColors.deepPurple,
                inactiveTrackColor: const Color(0xFFDDD2F5),
                thumbColor: ClayColors.deepPurple,
              ),
              child: Slider(
                min: 0.5,
                max: maxRate,
                divisions: ((maxRate - 0.5) * 20).round(),
                value: speechRate.clamp(0.5, maxRate),
                onChanged: onSpeechRateChanged,
                onChangeEnd: onSpeechRateCommitted,
              ),
            ),
            const SizedBox(height: 12),

            // Pitch
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Voice Pitch',
                  style: GoogleFonts.inter(
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                    color: ClayColors.textDark,
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFAF7FE),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFDDD2F5)),
                  ),
                  child: Text(
                    pitch.toStringAsFixed(2),
                    style: GoogleFonts.inter(
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                      color: ClayColors.deepPurple,
                    ),
                  ),
                ),
              ],
            ),
            SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 5,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
                activeTrackColor: ClayColors.deepPurple,
                inactiveTrackColor: const Color(0xFFDDD2F5),
                thumbColor: ClayColors.deepPurple,
              ),
              child: Slider(
                min: 0.5,
                max: 2.0,
                divisions: 6,
                value: pitch.clamp(0.5, 2.0),
                onChanged: onPitchChanged,
                onChangeEnd: onPitchCommitted,
              ),
            ),
            const SizedBox(height: 20),

            if (onPreferPiper != null)
              SwitchListTile(
                title: const Text('Prefer Piper for English'),
                subtitle: const Text(
                    'Piper uses neutral pitch. Device pitch and voices apply to device speech.'),
                value: preferPiper,
                onChanged: onPreferPiper,
              ),
            if (narrationEngine case final engine?)
              ValueListenableBuilder<String>(
                valueListenable: engine,
                builder: (_, label, __) => Text(label),
              ),

            // Voice selection button
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
                foregroundColor: ClayColors.deepPurple,
                side: const BorderSide(color: Color(0xFFDDD2F5)),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              icon: const Icon(Icons.record_voice_over_rounded,
                  color: ClayColors.deepPurple),
              label: Text(
                selectedVoice != null
                    ? '${selectedVoice!['name'] ?? 'Custom Voice'} (${selectedVoice!['locale'] ?? '-'})'
                    : 'Select Device Voice (${availableVoices.length} available)',
                style: GoogleFonts.inter(
                  fontWeight: FontWeight.w600,
                  fontSize: 13.5,
                  color: ClayColors.textDark,
                ),
              ),
              onPressed: () {
                TtsVoiceSelectorSheet.show(
                  context,
                  voices: availableVoices,
                  selectedVoice: selectedVoice,
                  onVoiceSelected: onVoiceChanged,
                  onClearVoice: onClearVoice,
                );
              },
            ),
            if (onResetAudio != null) ...[
              const SizedBox(height: 10),
              Center(
                child: TextButton.icon(
                  onPressed: onResetAudio,
                  icon: const Icon(Icons.refresh_rounded,
                      size: 18, color: ClayColors.deepPurple),
                  label: Text(
                    'Reset speed, pitch & voice',
                    style: GoogleFonts.inter(
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                      color: ClayColors.deepPurple,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
