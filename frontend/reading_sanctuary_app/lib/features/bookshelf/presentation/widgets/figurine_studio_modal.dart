import '../providers/bookshelf_provider.dart';
import 'package:uuid/uuid.dart';
import 'package:vector_math/vector_math_64.dart' show Vector3;
import 'dart:async';
import 'dart:ui' as ui;
import 'package:flutter/services.dart' show rootBundle;
import 'dart:convert';
import 'dart:math' as math;

import 'package:file_picker/file_picker.dart';
import 'package:palette_generator/palette_generator.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/account_preferences.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../core/network/network_providers.dart';
import '../../../../core/widgets/clay_components.dart';
import '../../../authentication/presentation/providers/auth_provider.dart';

part 'figurine_mesh.dart';
part 'figurine_gallery.dart';

FigurineSpec applyFigurinePatch(
    FigurineSpec base, Map<String, dynamic> ops, int tiers) {
  Never invalid(String key) =>
      throw FormatException('Invalid figurine field: $key');
  const allowed = {
    'targetTierIndex',
    'positionX',
    'scale',
    'rotationYDeg',
    'hairColor',
    'eyeColor',
    'skinColor',
    'outfitColor',
    'pose',
    'expression',
    'heldAccessory',
    'joints',
    'summary',
  };
  for (final key in ops.keys) {
    if (!allowed.contains(key)) invalid(key);
  }
  if (ops.containsKey('summary') && ops['summary'] is! String) {
    invalid('summary');
  }
  if (tiers < 1) invalid('tierCount');
  double number(String key, dynamic value, num min, num max) {
    if (value is! num || !value.isFinite || value < min || value > max) {
      invalid(key);
    }
    return value.toDouble();
  }

  String? choice(String key, Iterable<String> values) {
    if (!ops.containsKey(key)) return null;
    if (!values.contains(ops[key])) invalid(key);
    return ops[key] as String;
  }

  Color? color(String key) {
    if (!ops.containsKey(key)) return null;
    final raw = ops[key];
    if (raw is! String || !RegExp(r'^#[a-fA-F0-9]{6}$').hasMatch(raw)) {
      invalid(key);
    }
    return Color(0xff000000 | int.parse(raw.substring(1), radix: 16));
  }

  final joints = {...base.joints};
  if (ops.containsKey('joints')) {
    final patch = ops['joints'];
    if (patch is! Map) invalid('joints');
    for (final entry in patch.entries) {
      if (!figurineJointNames.contains(entry.key)) invalid('joints');
      joints[entry.key as String] = number('joint', entry.value, -85, 85);
    }
  }
  double? optional(String key, num min, num max) =>
      ops.containsKey(key) ? number(key, ops[key], min, max) : null;
  final tier = optional('targetTierIndex', 0, tiers - 1);
  if (tier != null && tier != tier.round()) invalid('targetTierIndex');
  return base.copyWith(
    targetTierIndex: tier?.toInt(),
    positionX: optional('positionX', -1, 1),
    scale: optional('scale', .7, 1.4),
    rotationYDeg: optional('rotationYDeg', -180, 180),
    hairColor: color('hairColor'),
    eyeColor: color('eyeColor'),
    skinColor: color('skinColor'),
    outfitColor: color('outfitColor'),
    pose: choice('pose', _FigurineStudioModalState._poses.map((p) => p.$1)),
    expression: choice(
        'expression', _FigurineStudioModalState._expressions.map((p) => p.$1)),
    clearHeldAccessory:
        ops.containsKey('heldAccessory') && ops['heldAccessory'] == null,
    heldAccessory: ops['heldAccessory'] == null
        ? null
        : choice('heldAccessory', const ['open_book', 'sword', 'lantern']),
    joints: joints,
  );
}

const figurineJointNames = [
  'Left shoulder',
  'Left elbow',
  'Right shoulder',
  'Right elbow',
  'Left knee',
  'Right knee'
];

class FigurineSpec {
  final Map<String, double> joints;
  double jointDegrees(String joint) {
    final value = joints[joint] ?? 0.0;
    return value.isFinite ? value.clamp(-85.0, 85.0).toDouble() : 0.0;
  }

  double angle(String joint) => jointDegrees(joint) * math.pi / 180;

  final String? id;
  final int? version;
  final bool pendingSync;
  final String shelfId;
  final String characterName;
  final String bookTitle;
  final String authorName;
  final String seriesName;
  final int artwork;
  final bool relief;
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
    this.artwork = -1,
    this.relief = false,
    this.joints = const {},
    this.id,
    this.version,
    this.pendingSync = false,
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
    int? artwork,
    bool? relief,
    Map<String, double>? joints,
    String? id,
    int? version,
    bool? pendingSync,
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
        artwork: artwork ?? this.artwork,
        relief: relief ?? this.relief,
        joints: joints ?? this.joints,
        id: id ?? this.id,
        version: version ?? this.version,
        pendingSync: pendingSync ?? this.pendingSync,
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
        if (artwork >= 0) ...{'artwork': artwork, 'relief': relief},
        'joints': joints,
        'expression': expression,
        'heldAccessory': heldAccessory,
        'hairColor': hairColor.toARGB32(),
        'skinColor': skinColor.toARGB32(),
        'outfitColor': outfitColor.toARGB32(),
        'eyeColor': eyeColor.toARGB32(),
      };

  Map<String, dynamic> toStorageJson() => {
        if (artwork >= 0) ...{'artwork': artwork, 'relief': relief},
        'id': id,
        'version': version,
        'pendingSync': pendingSync,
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

    final art = rig['artwork'] ?? row['artwork'];
    return FigurineSpec(
      artwork: art is int && art >= 0 && art < _illustrations.length ? art : -1,
      relief: (rig['relief'] ?? row['relief']) == true,
      id: row['id']?.toString(),
      version: ((row['current_version'] ?? row['version']) as num?)?.toInt(),
      pendingSync: row['pendingSync'] == true,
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

  int _revision = 0;
  Future<bool> loadAll() async {
    final revision = ++_revision;
    if (state.isEmpty) {
      try {
        final prefs = await _prefsFactory();
        final cachedRaw = prefs.getString(_cacheKey);
        if (cachedRaw != null && cachedRaw.isNotEmpty) {
          final decoded = jsonDecode(cachedRaw);
          if (decoded is Map && mounted && revision == _revision) {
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
    }

    final client = _apiClient;
    if (!_isAuthenticated ||
        client == null ||
        !mounted ||
        revision != _revision) {
      return false;
    }
    try {
      final remote = await client.get('/shelves-studio/figurines');
      if (remote is List && mounted && revision == _revision) {
        final grouped = <String, List<FigurineSpec>>{};
        for (final raw in remote.whereType<Map<String, dynamic>>()) {
          final fig = FigurineSpec.fromBackendMap(raw);
          if (fig.shelfId.isEmpty) continue;
          grouped.putIfAbsent(fig.shelfId, () => []).add(fig);
        }
        for (final draft in state.values.expand((items) => items)) {
          if (!draft.pendingSync &&
              !(draft.id?.startsWith('local_') ?? false)) {
            continue;
          }
          for (final items in grouped.values) {
            items.removeWhere((item) => item.id == draft.id);
          }
          final items = grouped.putIfAbsent(draft.shelfId, () => []);
          items.add(draft);
        }
        state = grouped;
        await _saveCache(grouped);
        return true;
      }
    } catch (_) {}
    return false;
  }

  Future<void> _cacheWrites = Future<void>.value();

  Future<void> _saveCache(Map<String, List<FigurineSpec>> map) {
    final snapshot = map.map((key, value) =>
        MapEntry(key, List<FigurineSpec>.from(value)));
    final write = _cacheWrites.then((_) => _writeCache(snapshot));
    _cacheWrites = write.catchError((Object _) {});
    return write;
  }

  Future<void> _writeCache(Map<String, List<FigurineSpec>> map) async {
    try {
      final prefs = await _prefsFactory();
      final encoded = <String, dynamic>{};
      map.forEach((k, v) {
        encoded[k] = v.map((f) => f.toStorageJson()).toList();
      });
      await prefs.setString(_cacheKey, jsonEncode(encoded));
    } catch (_) {}
  }

  void upsertLocal(FigurineSpec spec,
      {String? previousId, String? sourceShelfId}) {
    _revision++;
    if (spec.shelfId.isEmpty) return;
    final withId = spec.id == null
        ? spec.copyWith(id: 'local_fig_${const Uuid().v4()}')
        : spec;
    // Each placement has its own ID, even if two placements use the same
    // artwork. Remove only this placement from its previous location.
    final next = <String, List<FigurineSpec>>{
      for (final entry in state.entries)
        entry.key: entry.value
            .where((f) => f.id != withId.id &&
                (previousId == null || f.id != previousId))
            .toList(),
    };
    next.putIfAbsent(spec.shelfId, () => []).add(withId);
    state = next;
    unawaited(_saveCache(next));
  }

  void removeLocal(String shelfId, String figurineId) {
    _revision++;
    final next = <String, List<FigurineSpec>>{
      for (final entry in state.entries)
        entry.key: entry.value.where((f) => f.id != figurineId).toList(),
    };
    state = next;
    unawaited(_saveCache(next));
  }

  Future<void> deletePlacement(FigurineSpec figurine) async {
    final id = figurine.id;
    if (id == null) return;
    if (!id.startsWith('local_')) {
      final client = _apiClient;
      if (!_isAuthenticated || client == null) {
        throw StateError('Connect to Booklynn before removing this synced figurine.');
      }
      final reply = await client.delete('/shelves-studio/figurines/$id',
          timeout: const Duration(seconds: 12));
      if (reply is! Map || reply['deleted'] != true) {
        throw StateError('Booklynn did not confirm the removal.');
      }
    }
    if (!mounted) return;
    removeLocal(figurine.shelfId, id);
    await _saveCache(state);
  }

}

final shelfFigurinesProvider = StateNotifierProvider<ShelfFigurinesNotifier,
    Map<String, List<FigurineSpec>>>((ref) {
  final isAuthenticated =
      ref.watch(authNotifierProvider.select((s) => s.isAuthenticated));
  final owner = ref.watch(authNotifierProvider.select((s) => s.user?.id));
  return ShelfFigurinesNotifier(
    apiClient: isAuthenticated
        ? ref.watch(apiClientProvider).boundToCurrentSession()
        : null,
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
        child: spec.artwork >= 0
            ? FutureBuilder<CollectibleArt>(
                key: ValueKey(spec.artwork),
                future: CollectibleArt.load(spec.artwork),
                builder: (_, result) {
                  if (result.hasData) {
                    return CustomPaint(
                        painter: _ArtPainter(result.requireData, spec));
                  }
                  if (result.hasError) {
                    return Semantics(
                      label: 'Artwork unavailable for ${spec.characterName}',
                      child: const Center(
                          child: Icon(Icons.broken_image_outlined)),
                    );
                  }
                  return const Center(
                    child: SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  );
                },
              )
            : CustomPaint(
                painter: _FigureMesh(spec),
              ),
      ),
    );
  }
}

class FigurineReferenceDialog extends StatefulWidget {
  const FigurineReferenceDialog(
      {super.key, required this.original, required this.colors});
  final FigurineSpec original;
  final List<Color> colors;
  @override
  State<FigurineReferenceDialog> createState() =>
      _FigurineReferenceDialogState();
}

class _FigurineReferenceDialogState extends State<FigurineReferenceDialog> {
  late FigurineSpec draft = widget.original;
  String target = 'Hair';
  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Reference colours'),
        content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
          RiggedFigurineWidget(spec: draft, size: 128),
          const Text(
              'Choose a feature, then a colour from your photo. Only the colours are saved.'),
          Wrap(spacing: 5, children: [
            for (final name in const ['Hair', 'Eyes', 'Skin', 'Outfit'])
              ChoiceChip(
                  label: Text(name),
                  selected: target == name,
                  onSelected: (_) => setState(() => target = name)),
          ]),
          Wrap(children: [
            for (final color in widget.colors)
              IconButton(
                  tooltip:
                      'Use #${color.toARGB32().toRadixString(16).substring(2)}',
                  icon: CircleAvatar(backgroundColor: color, radius: 15),
                  onPressed: () => setState(() {
                        draft = switch (target) {
                          'Eyes' => draft.copyWith(eyeColor: color),
                          'Skin' => draft.copyWith(skinColor: color),
                          'Outfit' => draft.copyWith(outfitColor: color),
                          _ => draft.copyWith(hairColor: color),
                        };
                      })),
          ]),
        ])),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: identical(draft, widget.original)
                  ? null
                  : () => Navigator.pop(context, draft),
              child: const Text('Apply')),
        ],
      );
}

class FigurineStudioModal extends ConsumerStatefulWidget {
  final String shelfId;
  final int tierCount;
  final FigurineSpec? initial;
  final String? destinationShelfId;

  const FigurineStudioModal({
    super.key,
    required this.shelfId,
    this.tierCount = 3,
    this.initial,
    this.destinationShelfId,
  });

  static Future<FigurineSpec?> show(
    BuildContext context, {
    required String shelfId,
    int tierCount = 3,
    FigurineSpec? initial,
    String? destinationShelfId,
  }) {
    return showModalBottomSheet<FigurineSpec>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => FigurineStudioModal(
        shelfId: shelfId,
        tierCount: tierCount,
        initial: initial,
        destinationShelfId: destinationShelfId,
      ),
    );
  }

  @override
  ConsumerState<FigurineStudioModal> createState() =>
      _FigurineStudioModalState();
}

class _FigurineStudioModalState extends ConsumerState<FigurineStudioModal> {
  late FigurineSpec _spec;
  late String _destinationShelfId = widget.destinationShelfId ?? widget.shelfId;
  final List<FigurineSpec> _history = [];
  int _historyIdx = -1;
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _bookController = TextEditingController();
  final TextEditingController _aiPromptController = TextEditingController();
  bool _applyingAi = false;
  bool _saveAsCopy = false;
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
    if (_spec.pendingSync) {
      _statusNotice = 'Saved on this device. Apply to retry cloud sync.';
    }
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
      final previousName = _spec.characterName;
      final previousBook = _spec.bookTitle;
      _spec = _history[_historyIdx];
      if (previousBook != _spec.bookTitle &&
          _bookController.text == previousBook)
        _bookController.text = _spec.bookTitle;
      if (previousName != _spec.characterName)
        _nameController.text = _spec.characterName;
    });
  }

  void _redo() {
    if (_historyIdx >= _history.length - 1) return;
    setState(() {
      _historyIdx++;
      final previousName = _spec.characterName;
      final previousBook = _spec.bookTitle;
      _spec = _history[_historyIdx];
      if (previousBook != _spec.bookTitle &&
          _bookController.text == previousBook)
        _bookController.text = _spec.bookTitle;
      if (previousName != _spec.characterName)
        _nameController.text = _spec.characterName;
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

  bool _readingPhoto = false;
  Future<void> _referencePhoto() async {
    if (_readingPhoto) return;
    setState(() {
      _readingPhoto = true;
      _statusNotice = null;
    });
    try {
      final result = await FilePicker.platform
          .pickFiles(type: FileType.image, withData: true);
      if (result == null || !mounted) return;
      final bytes = result.files.single.bytes;
      if (bytes == null || bytes.isEmpty) throw const FormatException();
      final original = _spec;
      final provider = ResizeImage(MemoryImage(bytes),
          width: 192, height: 192, policy: ResizeImagePolicy.fit);
      final palette = await PaletteGenerator.fromImageProvider(provider,
          maximumColorCount: 16);
      final colors = palette.colors.toList();
      if (colors.isEmpty) throw const FormatException();
      if (!mounted) return;
      final next = await showDialog<FigurineSpec>(
          context: context,
          builder: (_) =>
              FigurineReferenceDialog(original: _spec, colors: colors));
      if (mounted && next != null && identical(_spec, original)) {
        setState(() => _pushHistory(next));
      }
    } catch (_) {
      if (mounted) {
        setState(() => _statusNotice =
            'Could not sample this photo. Try a clear PNG or JPEG.');
      }
    } finally {
      if (mounted) setState(() => _readingPhoto = false);
    }
  }

  Future<void> _applyAiInstruction() async {
    final prompt = _aiPromptController.text.trim();
    if (prompt.isEmpty || _applyingAi || _readingPhoto) return;
    final original = _spec;
    setState(() {
      _applyingAi = true;
      _statusNotice = null;
    });
    try {
      final isAuthenticated = ref.read(authNotifierProvider).isAuthenticated;
      FigurineSpec updated = _spec;
      if (isAuthenticated) {
        final consent = await showDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
                  title: const Text('Preview with AI?'),
                  content: const Text(
                      'Send this instruction, character name, book title, tier count and current pose, placement, scale, rotation, expression, accessory and joint settings to the AI provider for this edit?'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('Cancel')),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('Preview')),
                  ],
                ));
        if (!mounted || consent != true) return;
        final res = await ref
            .read(apiClientProvider)
            .post('/ai-gateway/figurines/parse-instruction', body: {
          'instruction': prompt,
          'characterName': _nameController.text.trim(),
          'bookTitle': _bookController.text.trim(),
          'tierCount': widget.tierCount,
          'currentState': {
            'targetTierIndex': original.targetTierIndex,
            'positionX': original.positionX,
            'pose': original.pose,
            'scale': original.scale,
            'rotationYDeg': original.rotationYDeg,
            'expression': original.expression,
            'heldAccessory': original.heldAccessory,
            'joints': {
              for (final joint in figurineJointNames)
                joint: original.jointDegrees(joint),
            },
          },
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
        if (res is! Map ||
            res['status'] != 'COMPLETED' ||
            res['fallbackUsed'] == true) {
          throw const FormatException(
              'AI unavailable. Use manual controls or try again.');
        }
        updated = applyFigurinePatch(original, ops, widget.tierCount);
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
      if (!isAuthenticated) {
        updated = _applyLocalColorAndPropHints(updated, prompt);
      }
      if (!mounted) return;
      if (!identical(_spec, original)) {
        throw const FormatException(
            'The figure changed. Retry on the current version.');
      }
      if (jsonEncode(updated.toStorageJson()) ==
          jsonEncode(original.toStorageJson())) {
        throw const FormatException(
            'No supported change found. Try a different instruction.');
      }
      final accept = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
                title: Text(
                    isAuthenticated ? 'AI preview' : 'Local keyword preview'),
                content: SingleChildScrollView(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                  RiggedFigurineWidget(spec: updated, size: 140),
                  Text(
                      'Tier ${updated.targetTierIndex + 1} Ã‚Â· ${((updated.positionX + 1) * 50).round()}% from left'),
                  Text(
                      '${updated.pose.replaceAll("_", " ")} Ã‚Â· ${updated.rotationYDeg.round()}Ã‚Â° Ã‚Â· ${(updated.scale * 100).round()}%'),
                ])),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('Cancel')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('Apply')),
                ],
              ));
      if (!mounted || accept != true) return;
      if (!identical(_spec, original)) {
        throw const FormatException(
            'The figure changed during preview. Retry on the current version.');
      }
      setState(() {
        _pushHistory(updated);
        _statusNotice = 'Preview applied. Save to keep this edit.';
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

  Future<void> _delete() async {
    final figure = widget.initial;
    if (figure?.id == null || _saving) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Remove this figurine?'),
        content: const Text('Only this placement will be removed. Other copies and the figurine gallery stay unchanged.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Remove')),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    setState(() { _saving = true; _statusNotice = null; });
    try {
      await ref.read(shelfFigurinesProvider.notifier).deletePlacement(figure!);
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (mounted) setState(() {
        _saving = false;
        _statusNotice = 'Could not remove this figurine. Check your connection and retry.';
      });
    }
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _statusNotice = null;
    });
    final finalSpec = _spec.copyWith(
      id: (_saveAsCopy || _spec.id == null)
          ? 'local_fig_${const Uuid().v4()}'
          : _spec.id,
      shelfId: _destinationShelfId,
      characterName: _nameController.text.trim().isEmpty
          ? 'Figurine'
          : _nameController.text.trim(),
      bookTitle: _bookController.text.trim(),
    );

    FigurineSpec savedSpec = finalSpec;
    final isAuthenticated = ref.read(authNotifierProvider).isAuthenticated;
    final isSyncableShelf = _destinationShelfId.startsWith('system:') ||
        (!_destinationShelfId.startsWith('local_') &&
            _destinationShelfId.length >= 16);

    if (_destinationShelfId != widget.shelfId &&
        (!isAuthenticated || !isSyncableShelf) &&
        !_saveAsCopy &&
        _spec.id != null &&
        !_spec.id!.startsWith('local_')) {
      setState(() {
        _saving = false;
        _statusNotice =
            'Connect to the cloud to move this synced figurine safely.';
      });
      return;
    }
    if (isAuthenticated && isSyncableShelf) {
      try {
        final body = {
          'shelfId': _destinationShelfId,
          'characterName': finalSpec.characterName,
          if (!_saveAsCopy && finalSpec.version != null)
            'expectedVersion': finalSpec.version,
          'bookTitle': finalSpec.bookTitle,
          'tierIndex': finalSpec.targetTierIndex,
          'positionX': finalSpec.positionX,
          'pose': finalSpec.pose,
          'scale': finalSpec.scale,
          'rotationDeg': finalSpec.rotationYDeg,
          'rigConfigJson': jsonEncode(finalSpec.toRigJson()),
          'instructionText': _aiPromptController.text.trim(),
        };
        final client = ref.read(apiClientProvider).boundToCurrentSession();
        final res = (!_saveAsCopy &&
                finalSpec.id != null &&
                !finalSpec.id!.startsWith('local_'))
            ? await client.put('/shelves-studio/figurines/${finalSpec.id}',
                body: body)
            : await client.post('/shelves-studio/figurines', body: body);
        if (res is Map && res['id'] != null) {
          if (_destinationShelfId != widget.shelfId) {
            final confirmedShelf = res['shelfId'] ?? res['shelf_id'];
            if (confirmedShelf == null) {
              // Older API versions return only ID and version. Read back the
              // saved figure instead of treating a successful move as failure.
              final figures = await client.get('/shelves-studio/figurines');
              if (figures is! List ||
                  !figures.any((row) =>
                      row is Map &&
                      row['id'].toString() == res['id'].toString() &&
                      (row['shelf_id'] ?? row['shelfId']).toString() ==
                          _destinationShelfId)) {
                throw const FormatException(
                    'Cloud did not confirm destination bookshelf.');
              }
            } else if (confirmedShelf.toString() != _destinationShelfId) {
              throw const FormatException(
                  'Cloud confirmed a different bookshelf.');
            }
          }
          savedSpec = finalSpec.copyWith(
              id: res['id'].toString(),
              version: (res['version'] as num?)?.toInt(),
              pendingSync: false);
        } else {
          throw const FormatException('Missing cloud save confirmation.');
        }
      } catch (e) {
        if (!mounted) return;
        if (e is ApiException && e.statusCode == 409) {
          setState(() {
            _saving = false;
            _saveAsCopy = true;
            _statusNotice =
                'Another device edited this figure. Close and reopen to refresh, or explicitly save a separate copy.';
          });
          return;
        }
        if (_saveAsCopy) {
          setState(() {
            _saving = false;
            _statusNotice = 'Could not save the separate copy. Please retry.';
          });
          return;
        }
        if (_destinationShelfId != widget.shelfId) {
          setState(() {
            _saving = false;
            _statusNotice =
                'Could not move figurine. Original placement preserved. Please retry.';
          });
          return;
        }
        savedSpec = savedSpec.copyWith(pendingSync: true);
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

    if (!mounted) return;
    final notifier = ref.read(shelfFigurinesProvider.notifier);
    notifier.upsertLocal(
      savedSpec,
      previousId: _saveAsCopy ? null : _spec.id,
      sourceShelfId: _saveAsCopy ? null : widget.shelfId,
    );
    if (_saveAsCopy) {
      unawaited(ref.read(shelfFigurinesProvider.notifier).loadAll());
    }
    Navigator.of(context).pop(savedSpec);
  }

  @override
  Widget build(BuildContext context) {
    final maxTier = math.max(1, math.max(widget.tierCount,
        _spec.targetTierIndex + 1));
    final destinations = <String, String>{
      'system:all': 'All Books',
      'system:currently_reading': 'Currently Reading',
      'system:want_to_read': 'Want to Read',
      'system:completed': 'Completed',
      'system:dnf': 'Did Not Finish',
      for (final shelf in ref.watch(bookshelfListProvider))
        shelf.id: shelf.name,
    }..remove(widget.shelfId);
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
                Expanded(
                    child: Text(
                  '3D Figurine Studio',
                  style: GoogleFonts.nunito(
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                    color: const Color(0xFF281B45),
                  ),
                )),
                if (widget.initial?.id != null)
                  IconButton(
                    tooltip: 'Remove figurine',
                    onPressed: _saving ? null : _delete,
                    icon: const Icon(Icons.delete_outline_rounded),
                  ),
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
            OutlinedButton.icon(
              icon: const Icon(Icons.grid_view),
              label: Text('Browse ${figurinePresets.length} figurines'),
              onPressed: () async {
                final pick = await showModalBottomSheet<FigurineSpec>(
                  context: context,
                  isScrollControlled: true,
                  builder: (_) => const FractionallySizedBox(
                      heightFactor: .8, child: _FigureGallery()),
                );
                if (!mounted || pick == null) return;
                final current = _spec.copyWith(
                    characterName: _nameController.text,
                    bookTitle: _bookController.text);
                _history[_historyIdx] = current;
                _nameController.text = pick.characterName;
                if (pick.bookTitle.isNotEmpty &&
                    _bookController.text.trim().isEmpty) {
                  _bookController.text = pick.bookTitle;
                }
                setState(() => _pushHistory(current.copyWith(
                      artwork: pick.artwork,
                      bookTitle: _bookController.text,
                      relief: false,
                      characterName: pick.characterName,
                      pose: pick.pose,
                      expression: pick.expression,
                      heldAccessory: pick.heldAccessory,
                      clearHeldAccessory: pick.heldAccessory == null,
                      hairColor: pick.hairColor,
                      eyeColor: pick.eyeColor,
                      skinColor: pick.skinColor,
                      outfitColor: pick.outfitColor,
                      joints: pick.joints,
                      rotationYDeg: pick.rotationYDeg,
                    )));
              },
            ),
            // Live Volumetric 3D Preview
            GestureDetector(
              onHorizontalDragEnd: _spec.artwork >= 0 && !_spec.relief
                  ? null
                  : (_) {
                      if (_history[_historyIdx].rotationYDeg !=
                          _spec.rotationYDeg)
                        setState(() => _pushHistory(_spec));
                    },
              onHorizontalDragUpdate: _spec.artwork >= 0 && !_spec.relief
                  ? null
                  : (d) => setState(() {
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
                      _spec.artwork >= 0
                          ? (_spec.relief
                              ? 'Drag to rotate the 3D relief'
                              : '2D illustration')
                          : 'Tier ${_spec.targetTierIndex + 1} · ${_spec.pose} · Drag to rotate',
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
            if (_spec.artwork >= 0)
              Wrap(spacing: 8, children: [
                for (final mode in [false, true])
                  ChoiceChip(
                      label: Text(mode ? '3D relief' : '2D artwork'),
                      selected: _spec.relief == mode,
                      onSelected: (_) => setState(
                          () => _pushHistory(_spec.copyWith(relief: mode)))),
                TextButton(
                    onPressed: () => setState(() => _pushHistory(
                        _spec.copyWith(artwork: -1, relief: false))),
                    child: const Text('Switch to poseable doll')),
              ])
            else ...[
              TextButton.icon(
                onPressed:
                    _readingPhoto || _applyingAi ? null : _referencePhoto,
                icon: const Icon(Icons.palette_outlined),
                label: Text(_readingPhoto
                    ? 'Sampling colours...'
                    : 'Use colours from a reference photo'),
              ),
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
                      onSelected: (_) => setState(
                          () => _pushHistory(_spec.copyWith(pose: id))),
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
                    onSelected: (v) => setState(() => _pushHistory(
                        _spec.copyWith(
                            heldAccessory: v ? 'open_book' : null,
                            clearHeldAccessory: !v))),
                  ),
                  ChoiceChip(
                    label: const Text('Blade'),
                    selected: _spec.heldAccessory == 'sword',
                    onSelected: (v) => setState(() => _pushHistory(
                        _spec.copyWith(
                            heldAccessory: v ? 'sword' : null,
                            clearHeldAccessory: !v))),
                  ),
                  ChoiceChip(
                    label: const Text('Lantern'),
                    selected: _spec.heldAccessory == 'lantern',
                    onSelected: (v) => setState(() => _pushHistory(
                        _spec.copyWith(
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
            ],
            if (widget.initial != null && destinations.isNotEmpty)
              DropdownButtonFormField<String>(
                value: destinations.containsKey(_destinationShelfId)
                    ? _destinationShelfId
                    : widget.shelfId,
                decoration:
                    const InputDecoration(labelText: 'Move to Bookshelf'),
                items: [
                  DropdownMenuItem(
                      value: widget.shelfId,
                      child: const Text('Current bookshelf')),
                  for (final shelf in destinations.entries)
                    DropdownMenuItem(
                        value: shelf.key, child: Text(shelf.value)),
                ],
                onChanged: _saving
                    ? null
                    : (value) {
                        if (value == null) return;
                        setState(() {
                          _destinationShelfId = value;
                          _spec = _spec.copyWith(targetTierIndex: 0);
                        });
                      },
              ),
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
            if (_spec.artwork < 0)
              ExpansionTile(title: const Text('Adjust joints'), children: [
                for (final joint in figurineJointNames)
                  Row(children: [
                    SizedBox(width: 112, child: Text(joint)),
                    Expanded(
                        child: Slider(
                      min: -85,
                      max: 85,
                      divisions: 34,
                      value: _spec.jointDegrees(joint),
                      label: '${_spec.jointDegrees(joint).round()}°',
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
                    onChangeEnd: (_) => setState(() => _pushHistory(_spec)),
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
                    onChangeEnd: (_) => setState(() => _pushHistory(_spec)),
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
                    child: Text(_saving
                        ? 'Saving...'
                        : _saveAsCopy
                            ? 'Save a copy'
                            : 'Apply to Shelf'),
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
