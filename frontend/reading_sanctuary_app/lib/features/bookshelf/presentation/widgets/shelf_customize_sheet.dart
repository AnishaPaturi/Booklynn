import 'package:flutter/material.dart';

import '../../../../core/design/booklynn_tokens.dart';
import '../../data/models/shelf_customization.dart';

/// Native Flutter customization sheet for configuring shelf wood / paint
/// finishes, structure style, mood tint, and 2D layout mode.
class ShelfCustomizeSheet extends StatefulWidget {
  const ShelfCustomizeSheet({
    super.key,
    required this.initialConfig,
    required this.hasManualOrder,
    required this.onSave,
  });

  final ShelfArrangementConfig initialConfig;
  final bool hasManualOrder;
  final Future<void> Function(ShelfArrangementConfig config) onSave;

  static Future<void> show(
    BuildContext context, {
    required ShelfArrangementConfig initialConfig,
    required bool hasManualOrder,
    required Future<void> Function(ShelfArrangementConfig config) onSave,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => ShelfCustomizeSheet(
        initialConfig: initialConfig,
        hasManualOrder: hasManualOrder,
        onSave: onSave,
      ),
    );
  }

  @override
  State<ShelfCustomizeSheet> createState() => _ShelfCustomizeSheetState();
}

class _ShelfCustomizeSheetState extends State<ShelfCustomizeSheet> {
  late ShelfMaterialPreset _material;
  late ShelfStructurePreset _structure;
  late ShelfLightingPreset _lighting;
  late BookArrangementMode _arrangement;
  late ShelfSortCriterion _sortBy;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _material = widget.initialConfig.material;
    _structure = widget.initialConfig.structure;
    _lighting = widget.initialConfig.lighting;
    _arrangement = widget.initialConfig.arrangementMode;
    _sortBy = widget.initialConfig.sortBy;
  }

  Future<void> _confirmAndSave() async {
    if (_saving) return;
    final switchingAwayFromManual =
        widget.initialConfig.arrangementMode == BookArrangementMode.manual &&
            _arrangement != BookArrangementMode.manual &&
            widget.hasManualOrder;

    if (switchingAwayFromManual) {
      final proceed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Replace Manual Arrangement?'),
          content: const Text(
            'Switching to automatic arrangement will clear your saved custom order. Continue?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Keep Manual'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Replace'),
            ),
          ],
        ),
      );
      if (proceed != true || !mounted) return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      final next = widget.initialConfig.copyWith(
        material: _material,
        structure: _structure,
        lighting: _lighting,
        arrangementMode: _arrangement,
        sortBy: _sortBy,
        manualPlacements: _arrangement == BookArrangementMode.manual
            ? widget.initialConfig.manualPlacements
            : const [],
        version: widget.initialConfig.version + 1,
      );
      await widget.onSave(next);
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'Failed to save shelf settings: $e');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = BooklynnPalette.of(context);
    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.86,
      ),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        border: Border.all(color: palette.border),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: palette.border,
                borderRadius: BorderRadius.circular(99),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
              child: Row(
                children: [
                  Text(
                    'Customize Bookshelf',
                    style: BooklynnTypography.display(context, size: 20),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: _saving
                        ? null
                        : () => setState(() {
                              _material = ShelfMaterialPreset.naturalOak;
                              _structure = ShelfStructurePreset.traditional;
                              _lighting = ShelfLightingPreset.naturalDaylight;
                              _arrangement = BookArrangementMode.automatic;
                              _sortBy = ShelfSortCriterion.recent;
                            }),
                    child: const Text('Reset'),
                  ),
                ],
              ),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Text(
                  _error!,
                  style: TextStyle(color: palette.error, fontSize: 12.5),
                ),
              ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const _SectionHeader('Shelf Material'),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: ShelfMaterialPreset.values.map((m) {
                        final selected = m == _material;
                        return ChoiceChip(
                          avatar: CircleAvatar(backgroundColor: m.baseColor),
                          label: Text(m.label),
                          selected: selected,
                          onSelected: (_) => setState(() => _material = m),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 16),
                    const _SectionHeader('Shelf Style'),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: ShelfStructurePreset.values.map((s) {
                        return ChoiceChip(
                          label: Text(s.label),
                          selected: s == _structure,
                          onSelected: (_) => setState(() => _structure = s),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 16),
                    const _SectionHeader('Ambient Lighting Mood'),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: ShelfLightingPreset.values.map((l) {
                        return ChoiceChip(
                          label: Text(l.label),
                          selected: l == _lighting,
                          onSelected: (_) => setState(() => _lighting = l),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 16),
                    const _SectionHeader('Book Arrangement Mode'),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: BookArrangementMode.values.map((a) {
                        return ChoiceChip(
                          label: Text(a.label),
                          selected: a == _arrangement,
                          onSelected: (_) => setState(() => _arrangement = a),
                        );
                      }).toList(),
                    ),
                    if (_arrangement != BookArrangementMode.manual) ...[
                      const SizedBox(height: 16),
                      const _SectionHeader('Auto-Sort Rule'),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: ShelfSortCriterion.values.map((s) {
                          return ChoiceChip(
                            label: Text(s.label),
                            selected: s == _sortBy,
                            onSelected: (_) => setState(() => _sortBy = s),
                          );
                        }).toList(),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed:
                          _saving ? null : () => Navigator.of(context).pop(),
                      child: const Text('Cancel'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: FilledButton(
                      onPressed: _saving ? null : _confirmAndSave,
                      child: Text(
                          _saving ? 'Saving to Cloud...' : 'Save Arrangement'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.title);
  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        title,
        style: BooklynnTypography.label(context, size: 13),
      ),
    );
  }
}
