import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/network/network_providers.dart';
import '../../../../core/widgets/clay_components.dart';

class FigurineSpec {
  final String? id;
  final String characterName;
  final String bookTitle;
  final String authorName;
  final String seriesName;
  final String appearanceDescription;
  final String pose;
  final String expression;
  final String? heldAccessory;
  final int targetTierIndex;
  final double positionX;
  final double scale;
  final double rotationYDeg;
  final Color hairColor;
  final Color skinColor;
  final Color outfitColor;
  final Color eyeColor;

  const FigurineSpec({
    this.id,
    required this.characterName,
    this.bookTitle = '',
    this.authorName = '',
    this.seriesName = '',
    this.appearanceDescription = '',
    this.pose = 'STANDING',
    this.expression = 'NEUTRAL',
    this.heldAccessory,
    this.targetTierIndex = 0,
    this.positionX = 0.0,
    this.scale = 1.0,
    this.rotationYDeg = 0.0,
    this.hairColor = const Color(0xFF1F1C28),
    this.skinColor = const Color(0xFFDAB092),
    this.outfitColor = const Color(0xFF28203D),
    this.eyeColor = const Color(0xFFD4A74A),
  });

  FigurineSpec copyWith({
    String? id,
    String? characterName,
    String? bookTitle,
    String? authorName,
    String? seriesName,
    String? appearanceDescription,
    String? pose,
    String? expression,
    String? heldAccessory,
    int? targetTierIndex,
    double? positionX,
    double? scale,
    double? rotationYDeg,
    Color? hairColor,
    Color? skinColor,
    Color? outfitColor,
    Color? eyeColor,
  }) =>
      FigurineSpec(
        id: id ?? this.id,
        characterName: characterName ?? this.characterName,
        bookTitle: bookTitle ?? this.bookTitle,
        authorName: authorName ?? this.authorName,
        seriesName: seriesName ?? this.seriesName,
        appearanceDescription:
            appearanceDescription ?? this.appearanceDescription,
        pose: pose ?? this.pose,
        expression: expression ?? this.expression,
        heldAccessory: heldAccessory ?? this.heldAccessory,
        targetTierIndex: targetTierIndex ?? this.targetTierIndex,
        positionX: positionX ?? this.positionX,
        scale: scale ?? this.scale,
        rotationYDeg: rotationYDeg ?? this.rotationYDeg,
        hairColor: hairColor ?? this.hairColor,
        skinColor: skinColor ?? this.skinColor,
        outfitColor: outfitColor ?? this.outfitColor,
        eyeColor: eyeColor ?? this.eyeColor,
      );

  Map<String, dynamic> toRigJson() => {
        'expression': expression,
        'heldAccessory': heldAccessory,
        'hairColor': hairColor.toARGB32(),
        'skinColor': skinColor.toARGB32(),
        'outfitColor': outfitColor.toARGB32(),
        'eyeColor': eyeColor.toARGB32(),
      };
}

/// Interactive articulated 3D-projected character figurine with limb posing
/// (standing, sitting on edge, sitting on book stack, dangling legs, leaning,
/// holding book/sword) + rotational drag inspection.
class RiggedFigurineWidget extends StatelessWidget {
  final FigurineSpec spec;
  final double size;

  const RiggedFigurineWidget({super.key, required this.spec, this.size = 110});

  @override
  Widget build(BuildContext context) {
    final isSitting = spec.pose == 'SITTING_EDGE' ||
        spec.pose == 'SITTING_BOOK_STACK' ||
        spec.pose == 'DANGLING_LEGS';
    final legAngle = switch (spec.pose) {
      'DANGLING_LEGS' => 0.48,
      'SITTING_EDGE' => 0.35,
      'SITTING_BOOK_STACK' => 0.28,
      'LEANING' => -0.18,
      _ => 0.0,
    };
    final torsoTilt = spec.pose == 'LEANING' ? -0.14 : (isSitting ? 0.06 : 0.0);

    return Transform.scale(
      scale: spec.scale,
      alignment: Alignment.bottomCenter,
      child: Transform(
        alignment: Alignment.bottomCenter,
        transform: Matrix4.identity()
          ..setEntry(3, 2, 0.002)
          ..rotateY(spec.rotationYDeg * math.pi / 180.0),
        child: SizedBox(
          width: size * 0.65,
          height: size,
          child: Stack(
            alignment: Alignment.bottomCenter,
            children: [
              if (spec.pose == 'SITTING_BOOK_STACK')
                Positioned(
                  bottom: 0,
                  child: Container(
                    width: size * 0.42,
                    height: size * 0.16,
                    decoration: BoxDecoration(
                      color: const Color(0xFF5337B0),
                      borderRadius: BorderRadius.circular(3),
                      border: Border.all(color: Colors.white54, width: 0.8),
                    ),
                  ),
                ),
              // Articulated Legs
              Positioned(
                bottom: spec.pose == 'SITTING_BOOK_STACK' ? size * 0.14 : 0,
                child: Transform.rotate(
                  angle: legAngle,
                  alignment: Alignment.topCenter,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _limb(size * 0.10, size * 0.34, spec.outfitColor),
                      SizedBox(width: size * 0.04),
                      _limb(
                        size * 0.10,
                        size * 0.34,
                        spec.outfitColor,
                        extraAngle:
                            spec.pose == 'DANGLING_LEGS' ? -0.22 : 0.0,
                      ),
                    ],
                  ),
                ),
              ),
              // Articulated Torso + Arms + Head + Props
              Positioned(
                bottom: isSitting ? size * 0.25 : size * 0.30,
                child: Transform.rotate(
                  angle: torsoTilt,
                  alignment: Alignment.bottomCenter,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Head + Hair + Eyes
                      Container(
                        width: size * 0.25,
                        height: size * 0.26,
                        decoration: BoxDecoration(
                          color: spec.skinColor,
                          shape: BoxShape.circle,
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x33000000),
                              blurRadius: 4,
                              offset: Offset(1, 2),
                            ),
                          ],
                        ),
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            Positioned(
                              top: 0,
                              left: 0,
                              right: 0,
                              child: Container(
                                height: size * 0.10,
                                decoration: BoxDecoration(
                                  color: spec.hairColor,
                                  borderRadius: const BorderRadius.vertical(
                                      top: Radius.circular(99)),
                                ),
                              ),
                            ),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                CircleAvatar(
                                    radius: size * 0.018,
                                    backgroundColor: spec.eyeColor),
                                SizedBox(width: size * 0.045),
                                CircleAvatar(
                                    radius: size * 0.018,
                                    backgroundColor: spec.eyeColor),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 2),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Transform.rotate(
                            angle: spec.heldAccessory != null ? -0.45 : 0.1,
                            child: _limb(
                                size * 0.075, size * 0.26, spec.outfitColor),
                          ),
                          Container(
                            width: size * 0.24,
                            height: size * 0.30,
                            margin: const EdgeInsets.symmetric(horizontal: 2),
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [
                                  spec.outfitColor,
                                  spec.outfitColor.withValues(alpha: 0.8),
                                ],
                              ),
                              borderRadius: BorderRadius.circular(7),
                            ),
                          ),
                          Transform.rotate(
                            angle: spec.heldAccessory != null ? -0.35 : -0.1,
                            child: _limb(
                                size * 0.075, size * 0.26, spec.outfitColor),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              if (spec.heldAccessory != null)
                Positioned(
                  bottom: isSitting ? size * 0.32 : size * 0.38,
                  right: size * 0.03,
                  child: Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF3D5),
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: const Color(0xFF8C6A22)),
                    ),
                    child: Icon(
                      spec.heldAccessory == 'sword'
                          ? Icons.bolt_rounded
                          : Icons.menu_book_rounded,
                      size: size * 0.13,
                      color: const Color(0xFF472C9E),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _limb(double w, double h, Color color, {double extraAngle = 0}) {
    final child = Container(
      width: w,
      height: h,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(99),
      ),
    );
    return extraAngle == 0
        ? child
        : Transform.rotate(angle: extraAngle, child: child);
  }
}

class FigurineStudioModal extends ConsumerStatefulWidget {
  final String shelfId;
  final int tierCount;
  final FigurineSpec? initial;

  const FigurineStudioModal({
    super.key,
    required this.shelfId,
    this.tierCount = 3,
    this.initial,
  });

  static Future<FigurineSpec?> show(
    BuildContext context, {
    required String shelfId,
    int tierCount = 3,
    FigurineSpec? initial,
  }) {
    return showModalBottomSheet<FigurineSpec>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => FigurineStudioModal(
        shelfId: shelfId,
        tierCount: tierCount,
        initial: initial,
      ),
    );
  }

  @override
  ConsumerState<FigurineStudioModal> createState() =>
      _FigurineStudioModalState();
}

class _FigurineStudioModalState extends ConsumerState<FigurineStudioModal> {
  late FigurineSpec _spec;
  final List<FigurineSpec> _history = [];
  int _historyIdx = -1;
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _bookController = TextEditingController();
  final TextEditingController _aiPromptController = TextEditingController();
  bool _applyingAi = false;
  bool _saving = false;

  static const _poses = [
    ('STANDING', 'Standing'),
    ('SITTING_EDGE', 'Sit Edge'),
    ('SITTING_BOOK_STACK', 'Book Stack'),
    ('DANGLING_LEGS', 'Dangling Legs'),
    ('LEANING', 'Leaning'),
  ];

  @override
  void initState() {
    super.initState();
    _spec = widget.initial ??
        const FigurineSpec(characterName: 'Custom Reader Figurine');
    _nameController.text = _spec.characterName;
    _bookController.text = _spec.bookTitle;
    _pushHistory(_spec);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _bookController.dispose();
    _aiPromptController.dispose();
    super.dispose();
  }

  void _pushHistory(FigurineSpec next) {
    if (_historyIdx < _history.length - 1) {
      _history.removeRange(_historyIdx + 1, _history.length);
    }
    _history.add(next);
    _historyIdx = _history.length - 1;
    _spec = next;
  }

  void _undo() {
    if (_historyIdx <= 0) return;
    setState(() {
      _historyIdx--;
      _spec = _history[_historyIdx];
    });
  }

  void _redo() {
    if (_historyIdx >= _history.length - 1) return;
    setState(() {
      _historyIdx++;
      _spec = _history[_historyIdx];
    });
  }

  Future<void> _applyAiInstruction() async {
    final prompt = _aiPromptController.text.trim();
    if (prompt.isEmpty) return;
    setState(() => _applyingAi = true);
    try {
      final res = await ref
          .read(apiClientProvider)
          .post('/ai-gateway/figurines/parse-instruction', body: {
        'instruction': prompt,
        'characterName': _nameController.text.trim(),
        'bookTitle': _bookController.text.trim(),
        'tierCount': widget.tierCount,
        'consentGranted': true,
      });
      Map<String, dynamic> ops = {};
      if (res is Map<String, dynamic>) {
        if (res['operationsJson'] != null) {
          ops = jsonDecode(res['operationsJson'].toString())
              as Map<String, dynamic>;
        } else if (res['operations'] is Map<String, dynamic>) {
          ops = res['operations'] as Map<String, dynamic>;
        }
      }
      if (!mounted) return;
      setState(() {
        _pushHistory(_spec.copyWith(
          targetTierIndex: (ops['targetTierIndex'] as num?)?.toInt() ??
              _spec.targetTierIndex,
          positionX: (ops['positionX'] as num?)?.toDouble() ?? _spec.positionX,
          pose: ops['pose']?.toString() ?? _spec.pose,
          heldAccessory: ops['heldAccessory']?.toString(),
          scale: (ops['scale'] as num?)?.toDouble() ?? _spec.scale,
          rotationYDeg:
              (ops['rotationYDeg'] as num?)?.toDouble() ?? _spec.rotationYDeg,
        ));
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not parse instruction: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _applyingAi = false);
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    final finalSpec = _spec.copyWith(
      characterName: _nameController.text.trim().isEmpty
          ? 'Figurine'
          : _nameController.text.trim(),
      bookTitle: _bookController.text.trim(),
    );
    try {
      await ref.read(apiClientProvider).post('/shelves-studio/figurines', body: {
        'shelfId': widget.shelfId,
        'characterName': finalSpec.characterName,
        'bookTitle': finalSpec.bookTitle,
        'tierIndex': finalSpec.targetTierIndex,
        'positionX': finalSpec.positionX,
        'pose': finalSpec.pose,
        'scale': finalSpec.scale,
        'rotationDeg': finalSpec.rotationYDeg,
        'rigConfigJson': jsonEncode(finalSpec.toRigJson()),
        'instructionText': _aiPromptController.text.trim(),
      });
    } catch (_) {}
    if (!mounted) return;
    Navigator.of(context).pop(finalSpec);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.9,
      ),
      decoration: const BoxDecoration(
        color: Color(0xFFF6F2FD),
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 20),
          children: [
            Row(
              children: [
                Text(
                  '3D Figurine Studio',
                  style: GoogleFonts.nunito(
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                    color: const Color(0xFF281B45),
                  ),
                ),
                const Spacer(),
                IconButton(
                  tooltip: 'Undo',
                  onPressed: _historyIdx > 0 ? _undo : null,
                  icon: const Icon(Icons.undo_rounded),
                ),
                IconButton(
                  tooltip: 'Redo',
                  onPressed:
                      _historyIdx < _history.length - 1 ? _redo : null,
                  icon: const Icon(Icons.redo_rounded),
                ),
              ],
            ),
            const SizedBox(height: 8),
            // Live Articulated 3D Preview
            GestureDetector(
              onHorizontalDragUpdate: (d) => setState(() {
                _spec = _spec.copyWith(
                  rotationYDeg: (_spec.rotationYDeg + d.delta.dx * 1.1)
                      .clamp(-180.0, 180.0),
                );
              }),
              child: Container(
                height: 150,
                decoration: BoxDecoration(
                  color: const Color(0xFFEBE4FA),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    RiggedFigurineWidget(spec: _spec, size: 112),
                    Text(
                      'Tier ${_spec.targetTierIndex + 1} · ${_spec.pose} · Drag to turn',
                      style: GoogleFonts.inter(
                          fontSize: 11, color: const Color(0xFF5D4E7B)),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _nameController,
              decoration: const InputDecoration(
                labelText: 'Character or Figurine Name',
                filled: true,
                fillColor: Colors.white,
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _bookController,
              decoration: const InputDecoration(
                labelText: 'Book / Series (optional)',
                filled: true,
                fillColor: Colors.white,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _aiPromptController,
              decoration: InputDecoration(
                labelText: 'Conversational AI Pose & Shelf Command',
                hintText:
                    'e.g. Second shelf, sitting on edge with dangling legs holding a book',
                filled: true,
                fillColor: Colors.white,
                suffixIcon: IconButton(
                  onPressed: _applyingAi ? null : _applyAiInstruction,
                  icon: _applyingAi
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.auto_awesome_rounded,
                          color: ClayColors.deepPurple),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final (id, label) in _poses)
                  ChoiceChip(
                    label: Text(label),
                    selected: _spec.pose == id,
                    onSelected: (_) =>
                        setState(() => _pushHistory(_spec.copyWith(pose: id))),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                const Text('Prop: '),
                ChoiceChip(
                  label: const Text('Book'),
                  selected: _spec.heldAccessory == 'open_book',
                  onSelected: (v) => setState(() => _pushHistory(
                      _spec.copyWith(heldAccessory: v ? 'open_book' : null))),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('Blade'),
                  selected: _spec.heldAccessory == 'sword',
                  onSelected: (v) => setState(() => _pushHistory(
                      _spec.copyWith(heldAccessory: v ? 'sword' : null))),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Cancel'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton(
                    onPressed: _saving ? null : _save,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: ClayColors.deepPurple,
                      foregroundColor: Colors.white,
                    ),
                    child: Text(_saving ? 'Saving...' : 'Apply to Shelf'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
