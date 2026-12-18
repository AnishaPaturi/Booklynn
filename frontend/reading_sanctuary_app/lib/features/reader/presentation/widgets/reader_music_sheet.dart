import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/design/booklynn_tokens.dart';
import '../../../../core/widgets/clay_components.dart';
import '../../application/reader_music_service.dart';

class ReaderMusicSheet extends ConsumerWidget {
  const ReaderMusicSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const ReaderMusicSheet(),
    );
  }

  IconData _iconForPreset(String id) => switch (id) {
        'lofi_keys' => Icons.piano_rounded,
        'acoustic_harp' => Icons.music_note_rounded,
        'piano_rain' => Icons.water_drop_rounded,
        'fireplace_strings' => Icons.local_fire_department_rounded,
        'forest_chimes' => Icons.park_rounded,
        _ => Icons.coffee_rounded,
      };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final music = ref.watch(readerMusicProvider);
    final notifier = ref.read(readerMusicProvider.notifier);
    final palette = BooklynnPalette.of(context);

    return SafeArea(
      top: false,
      child: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.85,
        ),
        decoration: BoxDecoration(
          color: palette.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          border: Border.all(color: palette.border),
        ),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: palette.borderFocused,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                const Icon(
                  Icons.library_music_rounded,
                  color: ClayColors.deepPurple,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Reading Music',
                        style: BooklynnTypography.display(context, size: 19),
                      ),
                      Text(
                        'Pick a cozy soundscape or select your own audio track',
                        style: BooklynnTypography.body(context, size: 12),
                      ),
                    ],
                  ),
                ),
                if (music.isPlaying || music.activeTrack != null)
                  IconButton(
                    tooltip: 'Stop music',
                    onPressed: notifier.stop,
                    icon: const Icon(Icons.stop_circle_outlined),
                  ),
              ],
            ),
            if (music.error != null) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEE2E2),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  music.error!,
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    color: const Color(0xFF991B1B),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 14),
            // Now playing & controls card
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: palette.accentSoft.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: palette.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              music.activeTrack?.title ?? 'No music selected',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.nunito(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                color: palette.ink,
                              ),
                            ),
                            Text(
                              music.isLoading
                                  ? 'Loading track...'
                                  : music.isPlaying
                                      ? 'Playing in background'
                                      : music.activeTrack != null
                                          ? 'Paused'
                                          : 'Tap a track below to start',
                              style: BooklynnTypography.body(context, size: 12),
                            ),
                          ],
                        ),
                      ),
                      FilledButton.icon(
                        onPressed:
                            music.isLoading ? null : notifier.togglePlayPause,
                        style: FilledButton.styleFrom(
                          backgroundColor: ClayColors.deepPurple,
                          foregroundColor: Colors.white,
                        ),
                        icon: Icon(
                          music.isPlaying
                              ? Icons.pause_rounded
                              : Icons.play_arrow_rounded,
                        ),
                        label: Text(music.isPlaying ? 'Pause' : 'Play'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      const Icon(Icons.volume_down_rounded, size: 18),
                      Expanded(
                        child: Slider(
                          value: music.volume,
                          onChanged: notifier.setVolume,
                        ),
                      ),
                      const Icon(Icons.volume_up_rounded, size: 18),
                      const SizedBox(width: 6),
                      FilterChip(
                        label: const Text('Loop'),
                        selected: music.loopEnabled,
                        onSelected: (_) => notifier.toggleLoop(),
                      ),
                    ],
                  ),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        'Sleep timer:',
                        style: BooklynnTypography.label(context, size: 12),
                      ),
                      for (final mins in const [null, 15, 30, 60])
                        ChoiceChip(
                          label: Text(mins == null ? 'Off' : '${mins}m'),
                          selected: music.sleepMinutes == mins,
                          onSelected: (_) => notifier.setSleepTimer(mins),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Your Music',
                  style: BooklynnTypography.label(context, size: 14),
                ),
                FilledButton.tonalIcon(
                  onPressed: notifier.pickAndAddCustomTrack,
                  icon: const Icon(Icons.audio_file_rounded, size: 18),
                  label: const Text('Select Music File'),
                ),
              ],
            ),
            if (music.customTracks.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6, bottom: 10),
                child: Text(
                  'Choose an MP3, M4A, WAV, or FLAC file from your device.',
                  style: BooklynnTypography.body(context, size: 12),
                ),
              )
            else ...[
              const SizedBox(height: 8),
              for (final track in music.customTracks)
                Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  elevation: 0,
                  color: music.activeTrack?.id == track.id
                      ? palette.accentSoft
                      : Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: BorderSide(color: palette.border),
                  ),
                  child: ListTile(
                    leading: Icon(
                      music.activeTrack?.id == track.id && music.isPlaying
                          ? Icons.equalizer_rounded
                          : Icons.music_note_rounded,
                      color: ClayColors.deepPurple,
                    ),
                    title: Text(
                      track.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(track.subtitle),
                    trailing: IconButton(
                      tooltip: 'Remove track',
                      icon: const Icon(Icons.delete_outline_rounded, size: 18),
                      onPressed: () => notifier.removeCustomTrack(track.id),
                    ),
                    onTap: () => notifier.playTrack(track),
                  ),
                ),
            ],
            const SizedBox(height: 12),
            Text(
              'Sanctuary Soundscapes',
              style: BooklynnTypography.label(context, size: 14),
            ),
            const SizedBox(height: 8),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: ReaderMusicSynth.presets.length,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                childAspectRatio: 2.15,
              ),
              itemBuilder: (context, index) {
                final track = ReaderMusicSynth.presets[index];
                final selected = music.activeTrack?.id == track.id;
                return InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => notifier.playTrack(track),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: selected ? ClayColors.deepPurple : Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: selected
                            ? ClayColors.deepPurple
                            : palette.border,
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          _iconForPreset(track.id),
                          size: 20,
                          color: selected
                              ? Colors.white
                              : ClayColors.deepPurple,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                track.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.inter(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: selected ? Colors.white : palette.ink,
                                ),
                              ),
                              Text(
                                track.subtitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.inter(
                                  fontSize: 10,
                                  color: selected
                                      ? Colors.white.withValues(alpha: 0.85)
                                      : ClayColors.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
