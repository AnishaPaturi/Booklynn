import 'package:vector_math/vector_math_64.dart' show Vector3;
import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/account_preferences.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/network/network_providers.dart';
import '../../../../core/widgets/clay_components.dart';
import '../../../authentication/presentation/providers/auth_provider.dart';

part 'figurine_mesh.dart';

class FigurineSpec {
  final Map<String, double> joints;
  double angle(String joint) =>
      (joints[joint] ?? 0).clamp(-85.0, 85.0) * math.pi / 180;

  final String? id;
  final String shelfId;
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
    this.joints = const {},
    this.id,
    this.shelfId = '',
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
    this.outfitColor = const Color(0xFF472C9E),
    this.eyeColor = const Color(0xFFD4A74A),
  });

  FigurineSpec copyWith({
    Map<String, double>? joints,
    String? id,
    String? shelfId,
    String? characterName,
    String? bookTitle,
    String? authorName,
    String? seriesName,
    String? appearanceDescription,
    String? pose,
    String? expression,
    String? heldAccessory,
    bool clearHeldAccessory = false,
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
        joints: joints ?? this.joints,
        id: id ?? this.id,
        shelfId: shelfId ?? this.shelfId,
        characterName: characterName ?? this.characterName,
        bookTitle: bookTitle ?? this.bookTitle,
        authorName: authorName ?? this.authorName,
        seriesName: seriesName ?? this.seriesName,
        appearanceDescription:
            appearanceDescription ?? this.appearanceDescription,
        pose: pose ?? this.pose,
        expression: expression ?? this.expression,
        heldAccessory:
            clearHeldAccessory ? null : (heldAccessory ?? this.heldAccessory),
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
        'joints': joints,
        'expression': expression,
        'heldAccessory': heldAccessory,
        'hairColor': hairColor.toARGB32(),
        'skinColor': skinColor.toARGB32(),
        'outfitColor': outfitColor.toARGB32(),
        'eyeColor': eyeColor.toARGB32(),
      };

  Map<String, dynamic> toStorageJson() => {
        'id': id,
        'shelfId': shelfId,
        'characterName': characterName,
        'bookTitle': bookTitle,
        'authorName': authorName,
        'seriesName': seriesName,
        'appearanceDescription': appearanceDescription,
        'pose': pose,
        'joints': joints,
        'expression': expression,
        'heldAccessory': heldAccessory,
        'targetTierIndex': targetTierIndex,
        'positionX': positionX,
        'scale': scale,
        'rotationYDeg': rotationYDeg,
        'hairColor': hairColor.toARGB32(),
        'skinColor': skinColor.toARGB32(),
        'outfitColor': outfitColor.toARGB32(),
        'eyeColor': eyeColor.toARGB32(),
      };

  factory FigurineSpec.fromBackendMap(Map<String, dynamic> row) {
    Map<String, dynamic> rig = {};
    final rawRig = row['rig_config_json'] ?? row['rigConfigJson'];
    if (rawRig is String && rawRig.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawRig);
        if (decoded is Map<String, dynamic>) rig = decoded;
      } catch (_) {}
    } else if (rawRig is Map<String, dynamic>) {
      rig = rawRig;
    }

    Color parseColor(dynamic val, Color fallback) {
      if (val is int) return Color(val);
      if (val is num) return Color(val.toInt());
      return fallback;
    }

    return FigurineSpec(
      id: row['id']?.toString(),
      shelfId: (row['shelf_id'] ?? row['shelfId'] ?? '').toString(),
      characterName:
          (row['character_name'] ?? row['characterName'] ?? 'Reader Figurine')
              .toString(),
      bookTitle: (row['book_title'] ?? row['bookTitle'] ?? '').toString(),
      authorName: (row['author_name'] ?? row['authorName'] ?? '').toString(),
      seriesName: (row['series_name'] ?? row['seriesName'] ?? '').toString(),
      appearanceDescription:
          (row['appearance_description'] ?? row['appearanceDescription'] ?? '')
              .toString(),
      joints: {
        for (final entry in ((rig['joints'] ?? row['joints']) is Map
                ? (rig['joints'] ?? row['joints']) as Map
                : const {})
            .entries)
          if (entry.value is num && (entry.value as num).isFinite)
            entry.key.toString():
                (entry.value as num).toDouble().clamp(-85.0, 85.0)
      },
      pose: (row['pose'] ?? 'STANDING').toString(),
      expression:
          (rig['expression'] ?? row['expression'] ?? 'NEUTRAL').toString(),
      heldAccessory: (rig['heldAccessory'] ?? row['heldAccessory'])?.toString(),
      targetTierIndex:
          ((row['tier_index'] ?? row['targetTierIndex']) as num?)?.toInt() ?? 0,
      positionX:
          ((row['position_x'] ?? row['positionX']) as num?)?.toDouble() ?? 0.0,
      scale: (row['scale'] as num?)?.toDouble() ?? 1.0,
      rotationYDeg:
          ((row['rotation_deg'] ?? row['rotationYDeg']) as num?)?.toDouble() ??
              0.0,
      hairColor: parseColor(
          rig['hairColor'] ?? row['hairColor'], const Color(0xFF1F1C28)),
      skinColor: parseColor(
          rig['skinColor'] ?? row['skinColor'], const Color(0xFFDAB092)),
      outfitColor: parseColor(
          rig['outfitColor'] ?? row['outfitColor'], const Color(0xFF472C9E)),
      eyeColor: parseColor(
          rig['eyeColor'] ?? row['eyeColor'], const Color(0xFFD4A74A)),
    );
  }
}

class ShelfFigurinesNotifier
    extends StateNotifier<Map<String, List<FigurineSpec>>> {
  static const _cacheKey = 'booklynn_shelf_figurines_v1';

  final ApiClient? _apiClient;
  final bool _isAuthenticated;
  final Future<AccountPreferences> Function() _prefsFactory;

  ShelfFigurinesNotifier({
    required ApiClient? apiClient,
    required bool isAuthenticated,
    Future<AccountPreferences> Function()? prefsFactory,
  })  : _apiClient = apiClient,
        _isAuthenticated = isAuthenticated,
        _prefsFactory = prefsFactory ?? AccountPreferences.getInstance,
        super(const {}) {
    loadAll();
  }

  Future<void> loadAll() async {
    try {
      final prefs = await _prefsFactory();
      final cachedRaw = prefs.getString(_cacheKey);
      if (cachedRaw != null && cachedRaw.isNotEmpty) {
        final decoded = jsonDecode(cachedRaw);
        if (decoded is Map && mounted) {
          final map = <String, List<FigurineSpec>>{};
          decoded.forEach((k, v) {
            if (v is List) {
              map[k.toString()] = v
                  .whereType<Map<String, dynamic>>()
                  .map(FigurineSpec.fromBackendMap)
                  .toList();
            }
          });
          state = map;
        }
      }
    } catch (_) {}

    final client = _apiClient;
    if (!_isAuthenticated || client == null) return;
    try {
      final remote = await client.get('/shelves-studio/figurines');
      if (remote is List && mounted) {
        final grouped = <String, List<FigurineSpec>>{};
        for (final raw in remote.whereType<Map<String, dynamic>>()) {
          final fig = FigurineSpec.fromBackendMap(raw);
          if (fig.shelfId.isEmpty) continue;
          grouped.putIfAbsent(fig.shelfId, () => []).add(fig);
        }
        state = grouped;
        await _saveCache(grouped);
      }
    } catch (_) {}
  }

  Future<void> _saveCache(Map<String, List<FigurineSpec>> map) async {
    try {
      final prefs = await _prefsFactory();
      final encoded = <String, dynamic>{};
      map.forEach((k, v) {
        encoded[k] = v.map((f) => f.toStorageJson()).toList();
      });
      await prefs.setString(_cacheKey, jsonEncode(encoded));
    } catch (_) {}
  }

  void upsertLocal(FigurineSpec spec) {
    final shelfKey = spec.shelfId;
    if (shelfKey.isEmpty) return;
    final current = List<FigurineSpec>.from(state[shelfKey] ?? const []);
    final idx =
        spec.id != null ? current.indexWhere((f) => f.id == spec.id) : -1;
    final withId = spec.id == null
        ? spec.copyWith(
            id: 'local_fig_${DateTime.now().millisecondsSinceEpoch}')
        : spec;
    if (idx >= 0) {
      current[idx] = withId;
    } else {
      current.add(withId);
    }
    final next = Map<String, List<FigurineSpec>>.from(state)
      ..[shelfKey] = current;
    state = next;
    unawaited(_saveCache(next));
  }

  void removeLocal(String shelfId, String figurineId) {
    final current = List<FigurineSpec>.from(state[shelfId] ?? const [])
      ..removeWhere((f) => f.id == figurineId);
    final next = Map<String, List<FigurineSpec>>.from(state)
      ..[shelfId] = current;
    state = next;
    unawaited(_saveCache(next));
  }
}

final shelfFigurinesProvider = StateNotifierProvider<ShelfFigurinesNotifier,
    Map<String, List<FigurineSpec>>>((ref) {
  final isAuthenticated =
      ref.watch(authNotifierProvider.select((s) => s.isAuthenticated));
  final owner = ref.watch(authNotifierProvider.select((s) => s.user?.id));
  return ShelfFigurinesNotifier(
    apiClient: isAuthenticated ? ref.watch(apiClientProvider) : null,
    isAuthenticated: isAuthenticated,
    prefsFactory: () => AccountPreferences.forAccount(owner),
  );
});

/// Genuine volumetric 3D-projected articulated character figurine painted with
/// real yaw foreshortening, front/side/back awareness, depth shading,
/// articulated sitting/edge/dangling/book-stack/leaning poses, and props.
class RiggedFigurineWidget extends StatelessWidget {
  final FigurineSpec spec;
  final double size;

  const RiggedFigurineWidget({super.key, required this.spec, this.size = 110});

  @override
  Widget build(BuildContext context) {
    return Transform.scale(
      scale: spec.scale.clamp(0.6, 1.5),
      alignment: Alignment.bottomCenter,
      child: SizedBox(
        width: size * 0.78,
        height: size,
        child: CustomPaint(
          painter: _FigureMesh(spec),
        ),
      ),
    );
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
  String? _statusNotice;

  static const _poses = [
    ('STANDING', 'Standing'),
    ('SITTING_EDGE', 'Sit Edge'),
    ('SITTING_BOOK_STACK', 'Book Stack'),
    ('DANGLING_LEGS', 'Dangling Legs'),
    ('LEANING', 'Leaning'),
    ('HOLDING_BOOK', 'Reading'),
  ];

  static const _expressions = [
    ('NEUTRAL', 'Neutral'),
    ('SMIRK', 'Smirk'),
    ('SERENE', 'Serene'),
    ('BROODING', 'Brooding'),
    ('FIERCE', 'Fierce'),
  ];

  static const _outfitPalette = [
    Color(0xFF472C9E),
    Color(0xFF1E1B28),
    Color(0xFF7D2E3B),
    Color(0xFF2D5E4A),
    Color(0xFFC28E36),
    Color(0xFF3E5A8A),
  ];

  static const _hairPalette = [
    Color(0xFF1F1C28),
    Color(0xFF5D3A29),
    Color(0xFFD9AE5F),
    Color(0xFFB3422E),
    Color(0xFFE9E6F2),
    Color(0xFF4E378A),
  ];

  @override
  void initState() {
    super.initState();
    _spec = (widget.initial ??
            FigurineSpec(
              shelfId: widget.shelfId,
              characterName: 'Custom Reader Figurine',
            ))
        .copyWith(shelfId: widget.shelfId);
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

  FigurineSpec _applyLocalColorAndPropHints(FigurineSpec base, String prompt) {
    final lower = prompt.toLowerCase();
    var next = base;
    if (lower.contains('black') || lower.contains('shadow')) {
      next = next.copyWith(outfitColor: const Color(0xFF1E1B28));
    } else if (lower.contains('red') ||
        lower.contains('crimson') ||
        lower.contains('burgundy')) {
      next = next.copyWith(outfitColor: const Color(0xFF7D2E3B));
    } else if (lower.contains('green') || lower.contains('forest')) {
      next = next.copyWith(outfitColor: const Color(0xFF2D5E4A));
    } else if (lower.contains('gold') || lower.contains('amber')) {
      next = next.copyWith(outfitColor: const Color(0xFFC28E36));
    } else if (lower.contains('blue') || lower.contains('navy')) {
      next = next.copyWith(outfitColor: const Color(0xFF3E5A8A));
    }
    if (lower.contains('silver hair') || lower.contains('white hair')) {
      next = next.copyWith(hairColor: const Color(0xFFE9E6F2));
    } else if (lower.contains('blonde') || lower.contains('golden hair')) {
      next = next.copyWith(hairColor: const Color(0xFFD9AE5F));
    } else if (lower.contains('auburn') || lower.contains('red hair')) {
      next = next.copyWith(hairColor: const Color(0xFFB3422E));
    }
    if (lower.contains('lantern')) {
      next = next.copyWith(heldAccessory: 'lantern');
    } else if (lower.contains('sword') || lower.contains('blade')) {
      next = next.copyWith(heldAccessory: 'sword');
    } else if (lower.contains('book')) {
      next = next.copyWith(heldAccessory: 'open_book');
    }
    if (lower.contains('smirk')) {
      next = next.copyWith(expression: 'SMIRK');
    } else if (lower.contains('brood')) {
      next = next.copyWith(expression: 'BROODING');
    } else if (lower.contains('fierce')) {
      next = next.copyWith(expression: 'FIERCE');
    } else if (lower.contains('serene') || lower.contains('smile')) {
      next = next.copyWith(expression: 'SERENE');
    }
    return next;
  }

  Future<void> _applyAiInstruction() async {
    final prompt = _aiPromptController.text.trim();
    if (prompt.isEmpty) return;
    setState(() {
      _applyingAi = true;
      _statusNotice = null;
    });
    try {
      final isAuthenticated = ref.read(authNotifierProvider).isAuthenticated;
      FigurineSpec updated = _spec;
      if (isAuthenticated) {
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
        updated = updated.copyWith(
          targetTierIndex: (ops['targetTierIndex'] as num?)?.toInt() ??
              updated.targetTierIndex,
          positionX:
              (ops['positionX'] as num?)?.toDouble() ?? updated.positionX,
          pose: ops['pose']?.toString() ?? updated.pose,
          expression: ops['expression']?.toString() ?? updated.expression,
          heldAccessory: ops['heldAccessory']?.toString(),
          scale: (ops['scale'] as num?)?.toDouble() ?? updated.scale,
          rotationYDeg:
              (ops['rotationYDeg'] as num?)?.toDouble() ?? updated.rotationYDeg,
        );
      } else {
        // Offline / local preview parse
        final lower = prompt.toLowerCase();
        var tier = updated.targetTierIndex;
        if (lower.contains('second')) tier = math.min(1, widget.tierCount - 1);
        if (lower.contains('third')) tier = math.min(2, widget.tierCount - 1);
        if (lower.contains('top')) tier = 0;
        if (lower.contains('bottom')) tier = math.max(0, widget.tierCount - 1);
        var pose = updated.pose;
        if (lower.contains('dangl')) {
          pose = 'DANGLING_LEGS';
        } else if (lower.contains('stack')) {
          pose = 'SITTING_BOOK_STACK';
        } else if (lower.contains('edge') || lower.contains('sit')) {
          pose = 'SITTING_EDGE';
        } else if (lower.contains('lean')) {
          pose = 'LEANING';
        }
        updated = updated.copyWith(
          targetTierIndex: tier,
          pose: pose,
          positionX: lower.contains('left')
              ? -0.55
              : (lower.contains('right') ? 0.55 : updated.positionX),
        );
      }
      updated = _applyLocalColorAndPropHints(updated, prompt);
      if (!mounted) return;
      setState(() {
        _pushHistory(updated);
        _statusNotice = 'Applied AI figurine edit.';
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _statusNotice = 'Could not parse instruction: $e';
        });
      }
    } finally {
      if (mounted) setState(() => _applyingAi = false);
    }
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _statusNotice = null;
    });
    final finalSpec = _spec.copyWith(
      shelfId: widget.shelfId,
      characterName: _nameController.text.trim().isEmpty
          ? 'Figurine'
          : _nameController.text.trim(),
      bookTitle: _bookController.text.trim(),
    );

    FigurineSpec savedSpec = finalSpec;
    final isAuthenticated = ref.read(authNotifierProvider).isAuthenticated;
    final isSyncableShelf =
        !widget.shelfId.startsWith('local_') && widget.shelfId.length >= 16;

    if (isAuthenticated && isSyncableShelf) {
      try {
        final body = {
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
        };
        final client = ref.read(apiClientProvider);
        final res =
            (finalSpec.id != null && !finalSpec.id!.startsWith('local_'))
                ? await client.put('/shelves-studio/figurines/${finalSpec.id}',
                    body: body)
                : await client.post('/shelves-studio/figurines', body: body);
        if (res is Map && res['id'] != null) {
          savedSpec = finalSpec.copyWith(id: res['id'].toString());
        }
      } catch (e) {
        if (!mounted) return;
        setState(() {
          _saving = false;
          _statusNotice =
              'Could not sync figurine to cloud ($e). Saved locally on device.';
        });
        ref.read(shelfFigurinesProvider.notifier).upsertLocal(savedSpec);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(_statusNotice!)),
        );
        Navigator.of(context).pop(savedSpec);
        return;
      }
    }

    ref.read(shelfFigurinesProvider.notifier).upsertLocal(savedSpec);
    if (!mounted) return;
    Navigator.of(context).pop(savedSpec);
  }

  @override
  Widget build(BuildContext context) {
    final maxTier = math.max(1, widget.tierCount);
    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.92,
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
                  onPressed: _historyIdx < _history.length - 1 ? _redo : null,
                  icon: const Icon(Icons.redo_rounded),
                ),
              ],
            ),
            const SizedBox(height: 8),
            // Live Volumetric 3D Preview
            GestureDetector(
              onHorizontalDragUpdate: (d) => setState(() {
                _spec = _spec.copyWith(
                  rotationYDeg: (_spec.rotationYDeg + d.delta.dx * 1.1)
                      .clamp(-180.0, 180.0),
                );
              }),
              child: Container(
                height: 162,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0xFFEDE6FA), Color(0xFFE0D4F7)],
                  ),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    RiggedFigurineWidget(spec: _spec, size: 120),
                    Text(
                      'Tier ${_spec.targetTierIndex + 1} · ${_spec.pose} · ${_spec.rotationYDeg.round()}° (Drag to rotate 360°)',
                      style: GoogleFonts.inter(
                          fontSize: 11, color: const Color(0xFF5D4E7B)),
                    ),
                  ],
                ),
              ),
            ),
            if (_statusNotice != null) ...[
              const SizedBox(height: 8),
              Text(
                _statusNotice!,
                style: GoogleFonts.inter(
                  fontSize: 12,
                  color: const Color(0xFF472C9E),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            const SizedBox(height: 10),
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
              onSubmitted: (_) => _applyAiInstruction(),
              decoration: InputDecoration(
                labelText: 'AI Pose, Style & Shelf Command',
                hintText:
                    'e.g. Second shelf, dangling legs, crimson coat, holding a lantern',
                filled: true,
                fillColor: Colors.white,
                suffixIcon: IconButton(
                  tooltip: 'Apply AI Command',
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
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final (id, label) in _expressions)
                  ChoiceChip(
                    label: Text(label),
                    selected: _spec.expression == id,
                    onSelected: (_) => setState(
                        () => _pushHistory(_spec.copyWith(expression: id))),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const Text('Prop:'),
                ChoiceChip(
                  label: const Text('None'),
                  selected: _spec.heldAccessory == null,
                  onSelected: (_) => setState(() =>
                      _pushHistory(_spec.copyWith(clearHeldAccessory: true))),
                ),
                ChoiceChip(
                  label: const Text('Book'),
                  selected: _spec.heldAccessory == 'open_book',
                  onSelected: (v) => setState(() => _pushHistory(_spec.copyWith(
                      heldAccessory: v ? 'open_book' : null,
                      clearHeldAccessory: !v))),
                ),
                ChoiceChip(
                  label: const Text('Blade'),
                  selected: _spec.heldAccessory == 'sword',
                  onSelected: (v) => setState(() => _pushHistory(_spec.copyWith(
                      heldAccessory: v ? 'sword' : null,
                      clearHeldAccessory: !v))),
                ),
                ChoiceChip(
                  label: const Text('Lantern'),
                  selected: _spec.heldAccessory == 'lantern',
                  onSelected: (v) => setState(() => _pushHistory(_spec.copyWith(
                      heldAccessory: v ? 'lantern' : null,
                      clearHeldAccessory: !v))),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                const Text('Outfit: '),
                const SizedBox(width: 6),
                for (final c in _outfitPalette)
                  GestureDetector(
                    onTap: () => setState(
                        () => _pushHistory(_spec.copyWith(outfitColor: c))),
                    child: Container(
                      width: 24,
                      height: 24,
                      margin: const EdgeInsets.only(right: 6),
                      decoration: BoxDecoration(
                        color: c,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: _spec.outfitColor == c
                              ? ClayColors.amberDark
                              : Colors.white,
                          width: _spec.outfitColor == c ? 2.5 : 1.5,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                const Text('Hair: '),
                const SizedBox(width: 14),
                for (final c in _hairPalette)
                  GestureDetector(
                    onTap: () => setState(
                        () => _pushHistory(_spec.copyWith(hairColor: c))),
                    child: Container(
                      width: 24,
                      height: 24,
                      margin: const EdgeInsets.only(right: 6),
                      decoration: BoxDecoration(
                        color: c,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: _spec.hairColor == c
                              ? ClayColors.amberDark
                              : Colors.white,
                          width: _spec.hairColor == c ? 2.5 : 1.5,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Text('Tier:', style: GoogleFonts.inter(fontSize: 12.5)),
                const SizedBox(width: 8),
                for (var t = 0; t < maxTier; t++)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text('${t + 1}'),
                      selected: _spec.targetTierIndex == t,
                      onSelected: (_) => setState(() =>
                          _pushHistory(_spec.copyWith(targetTierIndex: t))),
                    ),
                  ),
              ],
            ),
            ExpansionTile(title: const Text('Adjust joints'), children: [
              for (final joint in const [
                'Left shoulder',
                'Left elbow',
                'Right shoulder',
                'Right elbow',
                'Left knee',
                'Right knee'
              ])
                Row(children: [
                  SizedBox(width: 112, child: Text(joint)),
                  Expanded(
                      child: Slider(
                    min: -85,
                    max: 85,
                    divisions: 34,
                    value: _spec.joints[joint] ?? 0,
                    label: '${(_spec.joints[joint] ?? 0).round()}°',
                    onChanged: (v) => setState(() => _spec =
                        _spec.copyWith(joints: {..._spec.joints, joint: v})),
                    onChangeEnd: (_) => setState(() => _pushHistory(_spec)),
                  )),
                ]),
              TextButton(
                  onPressed: () => setState(
                      () => _pushHistory(_spec.copyWith(joints: const {}))),
                  child: const Text('Reset joints')),
            ]),
            Row(
              children: [
                Text('Position', style: GoogleFonts.inter(fontSize: 12)),
                Expanded(
                  child: Slider(
                    value: _spec.positionX.clamp(-1.0, 1.0),
                    min: -1.0,
                    max: 1.0,
                    onChanged: (v) =>
                        setState(() => _spec = _spec.copyWith(positionX: v)),
                  ),
                ),
                Text('Scale', style: GoogleFonts.inter(fontSize: 12)),
                Expanded(
                  child: Slider(
                    value: _spec.scale.clamp(0.7, 1.4),
                    min: 0.7,
                    max: 1.4,
                    onChanged: (v) =>
                        setState(() => _spec = _spec.copyWith(scale: v)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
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
