import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../design/booklynn_tokens.dart';
import 'reading_environment.dart';

/// Shared native Flutter modal configuring the 3D environment preset,
/// room lighting intensity, curved page-turn toggle, and inspection mode
/// completely independently of document typography/themes.
class ReadingEnvironmentSheet extends ConsumerWidget {
  const ReadingEnvironmentSheet({
    super.key,
    this.onResetCamera,
  });

  final VoidCallback? onResetCamera;

  static Future<void> show(
    BuildContext context, {
    VoidCallback? onResetCamera,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => ReadingEnvironmentSheet(onResetCamera: onResetCamera),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = BooklynnPalette.of(context);
    final env = ref.watch(readingEnvironmentProvider);
    final notifier = ref.read(readingEnvironmentProvider.notifier);

    return SafeArea(
      top: false,
      child: Container(
        decoration: BoxDecoration(
          color: palette.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          border: Border.all(color: palette.border),
        ),
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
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
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Reading Environment',
                          style: BooklynnTypography.display(context, size: 19),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Independent from document font & page theme',
                          style: BooklynnTypography.body(context, size: 12),
                        ),
                      ],
                    ),
                  ),
                  if (onResetCamera != null)
                    TextButton.icon(
                      onPressed: () {
                        onResetCamera!();
                        Navigator.of(context).pop();
                      },
                      icon: const Icon(Icons.center_focus_strong_rounded, size: 18),
                      label: const Text('Reset View'),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                '3D Desk & Room Atmosphere',
                style: BooklynnTypography.label(context, size: 13),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: ReadingEnvironmentPreset.values.map((preset) {
                  final selected = env.preset == preset;
                  return ChoiceChip(
                    avatar: CircleAvatar(
                      backgroundColor: preset.deskColor,
                      radius: 8,
                    ),
                    label: Text(preset.label),
                    selected: selected,
                    onSelected: (_) => notifier.setPreset(preset),
                  );
                }).toList(),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Room Lighting (${(env.lightingIntensity * 100).round()}%)',
                      style: BooklynnTypography.label(context, size: 13),
                    ),
                  ),
                  Text(
                    env.lightingMood.label,
                    style: BooklynnTypography.body(
                      context,
                      size: 12,
                      color: palette.accentDeep,
                    ),
                  ),
                ],
              ),
              Slider(
                value: env.lightingIntensity,
                min: 0.20,
                max: 1.0,
                divisions: 16,
                onChanged: notifier.setLightingIntensity,
              ),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: ReadingLightingMood.values.map((mood) {
                  return ChoiceChip(
                    label: Text(mood.label),
                    selected: env.lightingMood == mood,
                    onSelected: (_) => notifier.setLightingMood(mood),
                  );
                }).toList(),
              ),
              const SizedBox(height: 10),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text('3D Page-Turn Animations'),
                subtitle: const Text('Curved page mesh sweep when flipping pages'),
                value: env.pageTurnAnimationEnabled,
                onChanged: notifier.setPageTurnAnimationEnabled,
              ),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text('Closed Book Inspection Mode'),
                subtitle: const Text('Rotate and inspect physical front cover, spine, and back cover'),
                value: env.visualMode == ReaderVisualMode.bookInspection,
                onChanged: (inspect) => notifier.setVisualMode(
                  inspect
                      ? ReaderVisualMode.bookInspection
                      : (env.preset == ReadingEnvironmentPreset.distractionFree
                          ? ReaderVisualMode.distractionFree
                          : ReaderVisualMode.hybridImmersive),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
