import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/widgets/clay_components.dart';
import '../../data/models/decor_catalog.dart';
import '../../application/shelf_slots.dart';
import 'figurine_studio_modal.dart';

class ShelfDecorDragPayload {
  final String? existingInstanceId;
  final String assetId;
  final String sourceShelfId;

  const ShelfDecorDragPayload({
    this.existingInstanceId,
    required this.assetId,
    required this.sourceShelfId,
  });
}

class ShelfDecorTraySheet extends ConsumerStatefulWidget {
  final String shelfId;
  final String shelfTitle;
  final int bookCount;

  const ShelfDecorTraySheet({
    super.key,
    required this.shelfId,
    required this.shelfTitle,
    required this.bookCount,
  });

  static Future<void> show(
    BuildContext context, {
    required String shelfId,
    required String shelfTitle,
    required int bookCount,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => ShelfDecorTraySheet(
        shelfId: shelfId,
        shelfTitle: shelfTitle,
        bookCount: bookCount,
      ),
    );
  }

  @override
  ConsumerState<ShelfDecorTraySheet> createState() =>
      _ShelfDecorTraySheetState();
}

class _ShelfDecorTraySheetState extends ConsumerState<ShelfDecorTraySheet> {
  DecorCategory? _selectedCategory;
  int? _collection;
  String _query = '';
  static const _collections = [
    'Original Decor',
    'Premium fantasy',
    'Designer vinyl',
    'Realistic fantasy',
    'Whimsical cottagecore',
    'Book boyfriends',
    'Rina Kent Universe',
    'Booklynn Originals'
  ];

  int _figureCollection(FigurineSpec figure) {
    if (figure.artwork < 0) return 7;
    if (figure.artwork >= 109) return 6;
    if (figure.artwork >= 100) return 5;
    return figure.artwork ~/ 25 + 1;
  }

  Future<void> _openFigure(FigurineSpec figure) async {
    final shelfId = widget.shelfId.startsWith('custom:')
        ? widget.shelfId.substring(7)
        : widget.shelfId;
    const capacity = ShelfSlots.perTier;
    final tierCount =
        ((widget.bookCount + capacity - 1) ~/ capacity).clamp(1, 1000).toInt();
    final gap = _targetGapIndex.clamp(0, widget.bookCount).toInt();
    final tier = (gap ~/ capacity).clamp(0, tierCount - 1).toInt();
    final start = tier * capacity;
    final count = (widget.bookCount - start).clamp(0, capacity).toInt();
    final position = count == 0
        ? 0.0
        : (2.0 * (gap - start) / count - 1.0).clamp(-1.0, 1.0).toDouble();

    await FigurineStudioModal.show(context,
        shelfId: shelfId,
        tierCount: tierCount,
        initial: figure.copyWith(
          targetTierIndex: tier,
          positionX: position,
        ));
  }

  int _targetGapIndex = 0;

  @override
  void initState() {
    super.initState();
    _targetGapIndex = widget.bookCount;
  }

  @override
  Widget build(BuildContext context) {
    final placedAll = ref.watch(shelfDecorProvider);
    final placedOnShelf =
        placedAll.where((d) => d.shelfId == widget.shelfId).toList();
    final filtered = DecorCatalog.items
        .where((item) =>
            (_collection == null || _collection == 0) &&
            (_selectedCategory == null || item.category == _selectedCategory) &&
            '${item.label} ${item.category.label} original'
                .toLowerCase()
                .contains(_query))
        .toList();
    final figures = figurinePresets
        .where((figure) =>
            (_collection == null || _collection == _figureCollection(figure)) &&
            '${figure.characterName} ${figure.bookTitle} ${figurineAliases[figure.characterName] ?? ''} ${_collections[_figureCollection(figure)]}'
                .toLowerCase()
                .contains(_query))
        .toList();

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.84,
      ),
      decoration: const BoxDecoration(
        color: Color(0xFFFAF8FF),
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 44,
              height: 4,
              decoration: BoxDecoration(
                color: const Color(0xFFD6CBEF),
                borderRadius: BorderRadius.circular(999),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 16, 8),
              child: Row(
                children: [
                  const Icon(Icons.auto_awesome_rounded,
                      color: ClayColors.primaryPurple),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Shelf Collectibles (${DecorCatalog.items.length + figurinePresets.length})',
                          style: GoogleFonts.inter(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: ClayColors.textDark,
                          ),
                        ),
                        Text(
                          'Tap to place on "${widget.shelfTitle}" or drag onto gaps between books.',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.inter(
                            fontSize: 12,
                            color: ClayColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: TextField(
                onChanged: (value) =>
                    setState(() => _query = value.trim().toLowerCase()),
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  hintText: 'Search collectibles',
                  isDense: true,
                ),
              ),
            ),
            if (widget.bookCount > 0)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Row(
                  children: [
                    Text(
                      'Place in slot:',
                      style: GoogleFonts.inter(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: ClayColors.textMuted,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            ChoiceChip(
                              label: const Text('Start'),
                              selected: _targetGapIndex == 0,
                              onSelected: (_) =>
                                  setState(() => _targetGapIndex = 0),
                            ),
                            for (var i = 1; i < widget.bookCount; i++) ...[
                              const SizedBox(width: 6),
                              ChoiceChip(
                                label: Text('After #$i'),
                                selected: _targetGapIndex == i,
                                onSelected: (_) =>
                                    setState(() => _targetGapIndex = i),
                              ),
                            ],
                            const SizedBox(width: 6),
                            ChoiceChip(
                              label: const Text('End'),
                              selected: _targetGapIndex >= widget.bookCount,
                              onSelected: (_) => setState(
                                  () => _targetGapIndex = widget.bookCount),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 8),
            SizedBox(
              height: 36,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                children: [
                  ChoiceChip(
                    label: Text(
                        'All (${DecorCatalog.items.length + figurinePresets.length})'),
                    selected: _collection == null,
                    onSelected: (_) => setState(() {
                      _collection = null;
                      _selectedCategory = null;
                    }),
                  ),
                  for (var i = 0; i < _collections.length; i++) ...[
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: Text(
                          '${_collections[i]} (${i == 0 ? DecorCatalog.items.length : figurinePresets.where((f) => _figureCollection(f) == i).length})'),
                      selected: _collection == i && _selectedCategory == null,
                      onSelected: (_) => setState(() {
                        _collection = i;
                        _selectedCategory = null;
                      }),
                    ),
                  ],
                  if (_collection == 0)
                    for (final cat in DecorCategory.values) ...[
                      const SizedBox(width: 8),
                      ChoiceChip(
                        label: Text(cat.label),
                        selected: _selectedCategory == cat,
                        onSelected: (_) =>
                            setState(() => _selectedCategory = cat),
                      ),
                    ],
                ],
              ),
            ),
            if (placedOnShelf.isNotEmpty) ...[
              const SizedBox(height: 10),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Currently on this shelf (${placedOnShelf.length})',
                    style: GoogleFonts.inter(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: ClayColors.primaryPurple,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              SizedBox(
                height: 66,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  itemCount: placedOnShelf.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (context, idx) {
                    final placed = placedOnShelf[idx];
                    final item = DecorCatalog.byId(placed.assetId);
                    return Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 6),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEDE6FA),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (item != null)
                            Image.asset(
                              item.assetPath,
                              width: 34,
                              height: 44,
                              fit: BoxFit.contain,
                              errorBuilder: (_, __, ___) =>
                                  const Icon(Icons.spa_rounded, size: 22),
                            ),
                          const SizedBox(width: 6),
                          Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                item?.label ?? placed.assetId,
                                style: GoogleFonts.inter(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700),
                              ),
                              Text(
                                placed.slotIndex == 0
                                    ? 'Slot: Start'
                                    : 'Slot: After #${placed.slotIndex}',
                                style: GoogleFonts.inter(
                                    fontSize: 10.5,
                                    color: ClayColors.textMuted),
                              ),
                            ],
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(Icons.close_rounded, size: 16),
                            tooltip: 'Remove from shelf',
                            onPressed: () => ref
                                .read(shelfDecorProvider.notifier)
                                .removeDecor(placed.instanceId),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
            const SizedBox(height: 10),
            Expanded(
              child: GridView.builder(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 120,
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  childAspectRatio: 0.86,
                ),
                itemCount: filtered.length + figures.length,
                itemBuilder: (context, index) {
                  if (index >= filtered.length) {
                    final figure = figures[index - filtered.length];
                    return InkWell(
                      key: ValueKey(
                          'collectible-${figure.artwork}-${figure.characterName}'),
                      onTap: () => _openFigure(figure),
                      child: Column(
                        children: [
                          Expanded(
                              child: FittedBox(
                                  child: RiggedFigurineWidget(
                                      spec: figure, size: 102))),
                          Text(figure.characterName,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center),
                        ],
                      ),
                    );
                  }
                  final item = filtered[index];
                  final card = Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: const Color(0xFFE1D6F6)),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF7B63B8).withValues(alpha: 0.1),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Expanded(
                          child: Image.asset(
                            item.assetPath,
                            fit: BoxFit.contain,
                            errorBuilder: (_, __, ___) => const Icon(
                                Icons.spa_rounded,
                                color: ClayColors.primaryPurple),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          item.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: GoogleFonts.inter(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: ClayColors.textDark,
                          ),
                        ),
                      ],
                    ),
                  );

                  return InkWell(
                    borderRadius: BorderRadius.circular(18),
                    onTap: () async {
                      await ref.read(shelfDecorProvider.notifier).addDecor(
                            shelfId: widget.shelfId,
                            assetId: item.id,
                            slotIndex: _targetGapIndex,
                          );
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                                'Placed ${item.label} on "${widget.shelfTitle}".'),
                            behavior: SnackBarBehavior.floating,
                          ),
                        );
                      }
                    },
                    child: Draggable<ShelfDecorDragPayload>(
                      data: ShelfDecorDragPayload(
                        assetId: item.id,
                        sourceShelfId: widget.shelfId,
                      ),
                      feedback: Material(
                        color: Colors.transparent,
                        child: Image.asset(
                          item.assetPath,
                          width: 68,
                          height: 78,
                          fit: BoxFit.contain,
                        ),
                      ),
                      child: card,
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
