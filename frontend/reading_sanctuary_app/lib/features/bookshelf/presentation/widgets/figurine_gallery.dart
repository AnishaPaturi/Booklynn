part of 'figurine_studio_modal.dart';

final figurinePresets = List<FigurineSpec>.generate(100, (i) {
  const names = [
    'Mira',
    'Jasper',
    'Iris',
    'Rowan',
    'Noor',
    'Theo',
    'Lyra',
    'Kai',
    'Zara',
    'Finn'
  ];
  const houses = [
    'Moonvale',
    'Emberfall',
    'Mosswood',
    'Starling',
    'Tideglass',
    'Rosecroft',
    'Goldleaf',
    'Frostmere',
    'Nightshade',
    'Suncrest'
  ];
  const coats = [
    0x6855AD,
    0xAE412C,
    0x247052,
    0x365498,
    0x147C87,
    0xAD446C,
    0xBB7923,
    0x5497C4,
    0x493454,
    0xE59838
  ];
  const hair = [
    0x211C24,
    0x7D3929,
    0xE9C78F,
    0x46312A,
    0xD4CBE7,
    0x322A4B,
    0xBE6448,
    0x234149,
    0x733955,
    0x96683B
  ];
  const skin = [0x986047, 0xE3AA80, 0x704334, 0xF5CEAE, 0xBA8057];
  const poses = [
    'HOLDING_BOOK',
    'LEANING',
    'STANDING',
    'SITTING_EDGE',
    'DANGLING_LEGS',
    'SITTING_BOOK_STACK',
    'STANDING',
    'LEANING',
    'SITTING_BOOK_STACK',
    'STANDING'
  ];
  const props = [
    'open_book',
    'lantern',
    'sword',
    null,
    null,
    'open_book',
    'lantern',
    null,
    null,
    'sword'
  ];
  const moods = ['SERENE', 'SMIRK', 'FIERCE', 'NEUTRAL', 'BROODING'];
  final h = i ~/ 10, n = i % 10, p = (n + h * 3) % 10;
  Color shade(int rgb) => Color(0xff000000 | rgb);
  return FigurineSpec(
    characterName: '${names[n]} ${houses[h]}',
    outfitColor: shade(coats[h]),
    hairColor: shade(hair[(n + h) % 10]),
    skinColor: shade(skin[(n + 2 * h) % 5]),
    eyeColor: shade(coats[(n + 4) % 10]),
    pose: poses[p],
    expression: moods[(n + 4 * h) % 5],
    heldAccessory: props[p],
    rotationYDeg: [-16.0, 0.0, 16.0][i % 3],
    joints: props[p] == 'open_book'
        ? const {}
        : {'Left elbow': 12.0 * (n % 5), 'Left shoulder': 6.0 * (h % 4)},
  );
}, growable: false);

class _FigureGallery extends StatelessWidget {
  const _FigureGallery();
  @override
  Widget build(BuildContext context) => SafeArea(
          child: Column(children: [
        ListTile(
            title: Text('Figurines (${figurinePresets.length})'),
            trailing: CloseButton()),
        Expanded(
            child: GridView.builder(
                padding: const EdgeInsets.all(12),
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 160, mainAxisExtent: 160),
                itemCount: figurinePresets.length,
                itemBuilder: (context, index) {
                  final figure = figurinePresets[index];
                  return InkWell(
                      onTap: () => Navigator.pop(context, figure),
                      child: Column(children: [
                        RiggedFigurineWidget(spec: figure, size: 102),
                        Text(figure.characterName,
                            textAlign: TextAlign.center,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis)
                      ]));
                }))
      ]));
}
