part of 'figurine_studio_modal.dart';

const _characters = [
  ('Xaden Riorson', 'Fourth Wing'),
  ('Rhysand', 'A Court of Thorns and Roses'),
  ('Cassian', 'A Court of Thorns and Roses'),
  ('Azriel', 'A Court of Thorns and Roses'),
  ('Alex Volkov', 'Twisted Love'),
  ('Rhys Larsen', 'Twisted Games'),
  ('Aaron Warner', 'Shatter Me'),
  ('Ryan Shay', 'The Right Move'),
  ('Garrett Graham', 'The Deal'),
];

const _rinaKent = [
  ('Levi King', 'Cruel King · Royal Elite Series'),
  (
    'Aiden King',
    'Deviant King, Steel Princess & Twisted Kingdom · Royal Elite Series'
  ),
  ('Xander Knight', 'Black Knight · Royal Elite Series'),
  ('Ronan Astor', 'Vicious Prince · Royal Elite Series'),
  ('Cole Nash', 'Ruthless Empire · Royal Elite Series'),
  ('Jonathan King', 'Kingdom Duet'),
  ('Asher Carson', 'Lies & Truths Duet'),
  ('Kyle Hunter', 'Throne Duet'),
  ('Sebastian Weaver', 'Thorns Duet'),
  ('Adrian Volkov', 'Deception Trilogy'),
  ('Kirill Morozov', 'Monster Trilogy'),
  ('Nathaniel Weaver', 'Empire of Desire · Empire Series'),
  ('Knox Van Doren', 'Empire of Sin · Empire Series'),
  ('Daniel Sterling', 'Empire of Hate · Empire Series'),
  ('Kingsley Shaw', 'Empire of Lust · Empire Series'),
  ('Killian Carson', 'God of Malice · Legacy of Gods'),
  ('Creighton King', 'God of Pain · Legacy of Gods'),
  ('Jeremy Volkov', 'God of Wrath · Legacy of Gods'),
  ('Landon King', 'God of Ruin · Legacy of Gods'),
  ('Nikolai Sokolov', 'God of Fury · Legacy of Gods'),
  ('Brandon King', 'God of Fury · Legacy of Gods'),
  ('Eli King', 'God of War · Legacy of Gods'),
  ('Kayden Davenport', 'Book 1 · Villain Series'),
  ('Gareth Carson', 'Book 1 · Villain Series'),
  ('Yulian Dimitriev', 'Book 2 · Villain Series'),
  ('Vaughn Morozov', 'Book 2 · Villain Series'),
  ('Cyrus Antonov', 'Book 3 · Villain Series'),
  ('Jethro Tice', 'Book 3 · Villain Series'),
  ('Kane Davenport', 'Book 1 · Vipers Series'),
  ('Jude Callahan', 'Book 2 · Vipers Series'),
  ('Preston Armstrong', 'Book 3 · Vipers Series'),
  ('Marcus Osborn', 'Book 3 · Vipers Series'),
];

const figurineAliases = {
  'Kayden Davenport': 'Kayden Lockwood',
  'Jethro Tice': 'Eduard Antonov',
};

// Artwork IDs are persisted on shelves. Keep the first 109 slots stable.
const _rinaStart = 109;
int _collectionFor(int id) => id < 0
    ? 6
    : id >= _rinaStart
        ? 5
        : id ~/ 25;

// First 21 editable designs from d974bca, in their original order.
// These use the articulated mesh renderer, never a sprite sheet.
final _originals = List<FigurineSpec>.generate(21, (i) {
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

final _illustrations =
    List<FigurineSpec>.generate(_rinaStart + _rinaKent.length, (i) {
  if (i >= _rinaStart) {
    final (name, title) = _rinaKent[i - _rinaStart];
    return FigurineSpec(artwork: i, characterName: name, bookTitle: title);
  }
  if (i >= 100) {
    final (name, title) = _characters[i - 100];
    return FigurineSpec(artwork: i, characterName: name, bookTitle: title);
  }
  const names = [
    'Selene Briar Aurelia Ember Lilac Frost Marina Sol Tide Lyric Raven Elion Reed Talon Amethyst Odette Fern Aria Opal Astra Ziya Leon Nyx Flora Saffron',
    'Pip Mochi Nova Bao Blossom Frosty Scout Ripple Cosmos Pearl Snowdrop Bramble Bandit Honey Inky Wisp Chai Pippin Gumdrop Sprout Lotus Maple Atlas Moss Echo',
    'Kael Ivara Soren Torin Isla Rowan Elara Magnus Ren Sylvan Shade Orion Lark Basil Kestrel Ash Zahra Finn Anvil Vesper Hector Merlin Dorian Freya Aegis',
    'Hazel Thimble Clover Biscuit Acorn Pond Button Rosehip Prickle Nell Daisy Burrow Fawn Woolly Sunny Puddle Morel Dozy Sage Spiral Ginger Digger Robin June Hoot'
  ];
  return FigurineSpec(
      artwork: i, characterName: names[i ~/ 25].split(' ')[i % 25]);
}, growable: false);

final figurinePresets =
    List<FigurineSpec>.unmodifiable([..._illustrations, ..._originals]);

class _FigureGallery extends StatefulWidget {
  const _FigureGallery();
  @override
  State<_FigureGallery> createState() => _FigureGalleryState();
}

class _FigureGalleryState extends State<_FigureGallery> {
  String query = '';
  int? collection;
  static const collections = [
    'Premium fantasy',
    'Designer vinyl',
    'Realistic fantasy',
    'Whimsical cottagecore',
    'Book boyfriends',
    'Rina Kent Universe',
    'Booklynn Originals',
  ];
  @override
  Widget build(BuildContext context) {
    final results = [...figurinePresets.skip(100), ...figurinePresets.take(100)]
        .where((f) =>
            (collection == null || _collectionFor(f.artwork) == collection) &&
            '${f.characterName} ${f.bookTitle} ${figurineAliases[f.characterName] ?? ''} ${collections[_collectionFor(f.artwork)]}'
                .toLowerCase()
                .contains(query))
        .toList();
    return SafeArea(
        child: CustomScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            slivers: [
          SliverToBoxAdapter(
              child: Column(children: [
            ListTile(
                title: Text('Figurines (${results.length})'),
                trailing: const CloseButton()),
            Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: TextField(
                    onChanged: (text) =>
                        setState(() => query = text.trim().toLowerCase()),
                    decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.search),
                        hintText: 'Search by character or book'))),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Wrap(spacing: 8, runSpacing: 4, children: [
                ChoiceChip(
                    label: Text('All (${figurinePresets.length})'),
                    selected: collection == null,
                    onSelected: (_) => setState(() => collection = null)),
                for (var i = 0; i < collections.length; i++)
                  ChoiceChip(
                      label: Text(
                          '${collections[i]} (${figurinePresets.where((f) => _collectionFor(f.artwork) == i).length})'),
                      selected: collection == i,
                      onSelected: (_) => setState(() => collection = i)),
              ]),
            ),
            ListTile(
                leading: const Icon(Icons.person_add_alt_1),
                title: const Text('Create custom figurine'),
                onTap: () => Navigator.pop(
                    context,
                    const FigurineSpec(
                        characterName: 'Custom Reader Figurine'))),
          ])),
          if (results.isEmpty)
            const SliverToBoxAdapter(
                child: Center(child: Text('No matching figurines'))),
          SliverPadding(
              padding: EdgeInsets.fromLTRB(
                  12, 4, 12, MediaQuery.viewInsetsOf(context).bottom + 12),
              sliver: SliverGrid.builder(
                  gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                      maxCrossAxisExtent: 170,
                      mainAxisExtent:
                          126 + MediaQuery.textScalerOf(context).scale(40)),
                  itemCount: results.length,
                  itemBuilder: (context, index) {
                    final figure = results[index];
                    return InkWell(
                        key: figure.artwork < 0
                            ? ValueKey(figure.characterName)
                            : ValueKey(figure.artwork),
                        onTap: () => Navigator.pop(context, figure),
                        child: Column(children: [
                          RiggedFigurineWidget(spec: figure, size: 102),
                          Flexible(
                              child: Text(figure.characterName,
                                  textAlign: TextAlign.center,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis)),
                        ]));
                  })),
        ]));
  }
}

class CollectibleArt {
  final ui.Image image;
  final Rect source;
  final List<(double, double, double)> strips;
  CollectibleArt(this.image, this.source, this.strips);
  static final _sheets = <int, Future<List<CollectibleArt>>>{};
  static Future<CollectibleArt> load(int id) async {
    RangeError.checkValidIndex(id, _illustrations);
    final offset = id - _rinaStart;
    final sheet = offset < 0 ? id ~/ 25 : 5 + offset ~/ 16;
    final slot = offset < 0 ? id % 25 : offset % 16;
    final future = _sheets.putIfAbsent(sheet, () => _read(sheet));
    try {
      return (await future)[slot];
    } catch (_) {
      if (identical(_sheets[sheet], future)) _sheets.remove(sheet);
      rethrow;
    }
  }

  static Future<List<CollectibleArt>> _read(int sheet) async {
    final data = await rootBundle.load('assets/images/collectibles$sheet.png');
    final codec = await ui.instantiateImageCodec(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
    final im = (await codec.getNextFrame()).image;
    codec.dispose();
    final pixels = (await im.toByteData())!;
    final columns = sheet >= 5
        ? 4
        : sheet == 4
            ? 3
            : 5;
    final w = im.width / columns;
    // The character sheet has uneven transparent gutters.
    final rows = sheet == 4
        ? [0, 405, 813, im.height]
        : sheet >= 5
            ? [0, 312, 625, 938, im.height]
            : List.generate(6, (r) => (im.height * r / 5).round());
    return List.generate(columns * columns, (i) {
      final row = i ~/ columns;
      final x = (i % columns * w).round(), y = rows[row];
      final h = (rows[row + 1] - y).toDouble();
      final strips = <(double, double, double)>[];
      for (int j = 0; j < h.floor(); j += 2) {
        int a = 0, b = w.floor() - 1;
        bool clear(int k) =>
            pixels.getUint8(((y + j) * im.width + x + k) * 4 + 3) < 120;
        while (a < b && clear(a)) {
          a++;
        }
        while (b > a && clear(b)) {
          b--;
        }
        if (a < b) strips.add((j / h, a / w, b / w));
      }
      return CollectibleArt(
          im,
          Rect.fromLTWH(
              x.toDouble(), y.toDouble(), w.floorToDouble(), h.floorToDouble()),
          strips);
    });
  }

  void paint(Canvas c, Size size, FigurineSpec spec) {
    final d = size.shortestSide;
    c.save();
    c.translate(size.width / 2, size.height - d);
    c.scale(d);
    final ink = Paint()..filterQuality = FilterQuality.medium;
    if (!spec.relief) {
      c.drawImageRect(image, source, const Rect.fromLTWH(-.5, 0, 1, 1), ink);
    } else {
      final angle = spec.rotationYDeg * math.pi / 180;
      final co = math.cos(angle), si = math.sin(angle);
      // Rounded cross sections form a gold-edged, double-sided relief.
      double depth(double u) =>
          .045 + .095 * math.sqrt(math.max(0, 1 - 4 * (u - .5) * (u - .5)));
      final metal = Paint();
      for (final (y, l, r) in strips) {
        final edge = si * co >= 0 ? l : r;
        final center = (edge - .5) * co;
        final radius = depth(edge) * si.abs();
        metal.shader = ui.Gradient.linear(
            Offset(center - radius - .001, y),
            Offset(center + radius + .001, y),
            const [Color(0xff79502b), Color(0xffffdf93), Color(0xff95602f)],
            const [0, .5, 1]);
        c.drawRect(
            Rect.fromLTRB(
                center - radius, y, center + radius, y + 2.6 / source.height),
            metal);
      }
      final points = <Offset>[], uv = <Offset>[];
      final indices = <int>[];
      for (int i = 0; i <= 64; i++) {
        final u = i / 64;
        final x = (u - .5) * co.abs() + depth(u) * (co < 0 ? -si : si);
        points.addAll([Offset(x, 0), Offset(x, 1)]);
        final sx = source.left + u * source.width;
        uv.addAll([Offset(sx, source.top), Offset(sx, source.bottom)]);
        final a = i * 2;
        if (i < 64) indices.addAll([a, a + 1, a + 2, a + 1, a + 3, a + 2]);
      }
      final mesh = ui.Vertices(ui.VertexMode.triangles, points,
          textureCoordinates: uv, indices: indices);
      ink.shader = ui.ImageShader(
          image, TileMode.clamp, TileMode.clamp, Matrix4.identity().storage);
      c.drawVertices(mesh, BlendMode.srcOver, ink);
      mesh.dispose();
    }
    c.restore();
  }
}

class _ArtPainter extends CustomPainter {
  final CollectibleArt art;
  final FigurineSpec spec;
  _ArtPainter(this.art, this.spec);
  @override
  void paint(Canvas c, Size s) => art.paint(c, s, spec);
  @override
  bool shouldRepaint(_ArtPainter old) => old.spec != spec || old.art != art;
}
