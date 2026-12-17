import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/account_preferences.dart';
import '../../../../core/widgets/clay_components.dart';

class HtmlAvatarArchetype {
  final String id;
  final String name;
  final String category;
  final bool featured;
  final String? imageUrl;
  final String subtitle;
  final String bio;
  final String keepsake;
  final Color auraColor;
  final int loreStat;
  final int wonderStat;

  const HtmlAvatarArchetype({
    required this.id,
    required this.name,
    required this.category,
    required this.featured,
    this.imageUrl,
    required this.subtitle,
    required this.bio,
    required this.keepsake,
    required this.auraColor,
    required this.loreStat,
    required this.wonderStat,
  });
}

class AvatarAuraPreset {
  final String id;
  final String name;
  final Color ring;

  const AvatarAuraPreset(this.id, this.name, this.ring);
}

const List<AvatarAuraPreset> booklynnAuraPresets = [
  AvatarAuraPreset('lavender', 'Lavender Glow', Color(0xFF6C5CE7)),
  AvatarAuraPreset('gold', 'Candlelight Gold', Color(0xFFC99A4E)),
  AvatarAuraPreset('coral', 'Warm Peach', Color(0xFFE08E79)),
  AvatarAuraPreset('sage', 'Sage Mist', Color(0xFF7E9377)),
  AvatarAuraPreset('celestial', 'Celestial Blue', Color(0xFF6A86B5)),
];

const List<HtmlAvatarArchetype> booklynnHtmlAvatars = [
  HtmlAvatarArchetype(
    id: 'reader',
    name: 'Reader',
    category: 'Cozy & Craft',
    featured: true,
    imageUrl:
        'https://i.pinimg.com/736x/7a/d8/2f/7ad82f0c286df8b74b4d40efe5439d25.jpg',
    subtitle:
        'Curled atop a tower of well-loved stories with tea and dog-eared pages.',
    bio: 'Never without a stack of hardcover adventures and a warm mug nearby, the Reader finds secret doorways tucked between every chapter.',
    keepsake: 'Pressed Wildflower Bookmark',
    auraColor: Color(0xFFD98260),
    loreStat: 94,
    wonderStat: 91,
  ),
  HtmlAvatarArchetype(
    id: 'scholar',
    name: 'Scholar',
    category: 'Cozy & Craft',
    featured: true,
    imageUrl:
        'https://i.pinimg.com/1200x/8f/f8/ee/8ff8ee5cd623f67b885387c37bd9048b.jpg',
    subtitle: 'Deciphering golden runes, ancient maps, and starlit scrolls.',
    bio: 'Armed with round spectacles, leather satchels, and luminous manuscripts, the Scholar turns every forgotten footnote into a grand discovery.',
    keepsake: 'Runic Astrolabe & Satchel',
    auraColor: Color(0xFFD4A857),
    loreStat: 99,
    wonderStat: 86,
  ),
  HtmlAvatarArchetype(
    id: 'librarian',
    name: 'Librarian',
    category: 'Cozy & Craft',
    featured: true,
    imageUrl:
        'https://i.pinimg.com/736x/3e/19/a6/3e19a6cc4278c13258cda26501552808.jpg',
    subtitle:
        'Keeper of sunlit aisles, quiet whispers, and rare first editions.',
    bio: 'Walking between towering shelves in golden afternoon light, the Librarian always knows the exact volume your heart was searching for.',
    keepsake: 'Brass Archive Key',
    auraColor: Color(0xFF7E9377),
    loreStat: 97,
    wonderStat: 84,
  ),
  HtmlAvatarArchetype(
    id: 'cat',
    name: 'Cat',
    category: 'Cozy & Craft',
    featured: true,
    imageUrl:
        'https://i.pinimg.com/736x/2d/3f/c4/2d3fc46b31b3e3a67a221296f4f4424c.jpg',
    subtitle:
        'Napping on warm sunbeams, velvet cushions, and open manuscripts.',
    bio: 'A discerning feline companion who supervises every reading session from the coziest armchair in the study.',
    keepsake: 'Velvet Ribbon Collar',
    auraColor: Color(0xFFC49A6C),
    loreStat: 82,
    wonderStat: 96,
  ),
  HtmlAvatarArchetype(
    id: 'queen',
    name: 'Queen',
    category: 'Mystical & Royal',
    featured: true,
    imageUrl:
        'https://i.pinimg.com/736x/61/71/98/61719853a122d430af85800259464d2c.jpg',
    subtitle:
        'Sovereign of crimson velvet halls, gilded chronicles, and timeless poise.',
    bio: 'Crowned in ruby filigree upon a lion-carved throne, the Queen commands kingdoms of intrigue, diplomacy, and epic sagas.',
    keepsake: 'Garnet Filigree Crown',
    auraColor: Color(0xFFB93A44),
    loreStat: 90,
    wonderStat: 93,
  ),
  HtmlAvatarArchetype(
    id: 'sorceress',
    name: 'Sorceress',
    category: 'Mystical & Royal',
    featured: true,
    imageUrl:
        'https://i.pinimg.com/736x/2a/36/39/2a36392ea996095cc1c54c430b279208.jpg',
    subtitle:
        'Channeling silver starlight and azure wisps from an ancient twisted staff.',
    bio: 'Cloaked in midnight indigo and silvered locks, the Sorceress weaves celestial magic through every page she turns.',
    keepsake: 'Starlight Orb Staff',
    auraColor: Color(0xFF688AC6),
    loreStat: 95,
    wonderStat: 98,
  ),
  HtmlAvatarArchetype(
    id: 'witch',
    name: 'Witch',
    category: 'Mystical & Royal',
    featured: true,
    imageUrl:
        'https://i.pinimg.com/1200x/ee/dc/36/eedc367a98787f16267097a44527764d.jpg',
    subtitle:
        'Brewing twilight charms with rose-quartz wands and embroidered cloaks.',
    bio: 'Beneath a gold-trimmed pointed brim, the Witch gathers potion vials, lunar herbs, and velvet-bound grimoires.',
    keepsake: 'Rose-Quartz Moon Staff',
    auraColor: Color(0xFF9C6CA8),
    loreStat: 92,
    wonderStat: 97,
  ),
  HtmlAvatarArchetype(
    id: 'dragon-rider',
    name: 'Dragon rider',
    category: 'Mystical & Royal',
    featured: true,
    imageUrl:
        'https://i.pinimg.com/736x/02/a8/28/02a82826bbee987326f5e09c986ac1f9.jpg',
    subtitle:
        'Soaring above cloud-swept citadels astride an obsidian-scaled guardian.',
    bio: 'Bound by sky and storm to an ancient sapphire-eyed dragon, the Dragon Rider crosses mountain peaks in search of uncharted legends.',
    keepsake: 'Obsidian Scale Medallion',
    auraColor: Color(0xFF4E76A8),
    loreStat: 85,
    wonderStat: 99,
  ),
  HtmlAvatarArchetype(
    id: 'adventurer',
    name: 'Adventurer',
    category: 'Adventurers',
    featured: true,
    imageUrl:
        'https://i.pinimg.com/736x/62/95/58/629558da12fbedb9a1db481cf9684fb0.jpg',
    subtitle:
        'Blazing sunlit woodland trails with bow, quiver, and forest-green cloak.',
    bio: 'Fearless and keen-eyed beneath dappled canopy light, the Adventurer tracks hidden ruins and whispered woodland myths.',
    keepsake: 'Gilded Leaf Cloak & Bow',
    auraColor: Color(0xFF68865C),
    loreStat: 84,
    wonderStat: 96,
  ),
  HtmlAvatarArchetype(
    id: 'artist',
    name: 'Artist',
    category: 'Cozy & Craft',
    featured: true,
    imageUrl:
        'https://i.pinimg.com/736x/fc/64/79/fc6479533d48eb013948df7440280c17.jpg',
    subtitle:
        'Bringing daydream worlds to life in sunlit studios splashed with color.',
    bio: 'In paint-speckled overalls surrounded by sketchbooks and wildflowers, the Artist turns every story into a vibrant canvas.',
    keepsake: 'Well-Loved Watercolor Palette',
    auraColor: Color(0xFFE09284),
    loreStat: 86,
    wonderStat: 98,
  ),
  HtmlAvatarArchetype(
    id: 'alchemist',
    name: 'Alchemist',
    category: 'Mystical & Royal',
    featured: false,
    imageUrl:
        'https://i.pinimg.com/736x/ca/da/71/cada71d4571cb684e409ce097003da3d.jpg',
    subtitle:
        'Distilling liquid starlight, amber elixirs, and botanical tinctures.',
    bio: 'Surrounded by bubbling glass alembics and copper scales, the Alchemist transforms curiosity into golden wonder.',
    keepsake: 'Amber Elixir Vial',
    auraColor: Color(0xFFD0984E),
    loreStat: 96,
    wonderStat: 92,
  ),
  HtmlAvatarArchetype(
    id: 'stargazer',
    name: 'Stargazer',
    category: 'Mystical & Royal',
    featured: false,
    imageUrl:
        'https://i.pinimg.com/736x/45/84/64/45846499cf5c39f09cfd2178d8835945.jpg',
    subtitle:
        'Charting constellations and midnight prophecies from rooftop observatories.',
    bio: 'With brass telescope and celestial charts in hand, the Stargazer reads the stories written across the night sky.',
    keepsake: 'Celestial Brass Spyglass',
    auraColor: Color(0xFF7080B2),
    loreStat: 94,
    wonderStat: 97,
  ),
  HtmlAvatarArchetype(
    id: 'herbalist',
    name: 'Herbalist',
    category: 'Cozy & Craft',
    featured: false,
    imageUrl:
        'https://i.pinimg.com/1200x/c6/6f/51/c66f514d97ed8373082b949bc359c121.jpg',
    subtitle:
        'Tending dried lavender bundles, apothecary jars, and woodland remedies.',
    bio: 'At home in greenhouse sunbeams and stone cottages, the Herbalist catalogs every medicinal petal and enchanted root.',
    keepsake: 'Woven Apothecary Basket',
    auraColor: Color(0xFF76966C),
    loreStat: 93,
    wonderStat: 90,
  ),
  HtmlAvatarArchetype(
    id: 'poet',
    name: 'Poet',
    category: 'Cozy & Craft',
    featured: false,
    imageUrl: null, // Bespoke inline storybook vector portrait
    subtitle:
        'Penning lyrical verses by candlelight with feather quill and leather journal.',
    bio: 'Capturing fleeting emotions and quiet rainy afternoons in ink, the Poet weaves rhythm and memory into timeless stanzas.',
    keepsake: 'Feather Quill & Verse Book',
    auraColor: Color(0xFFA88668),
    loreStat: 91,
    wonderStat: 95,
  ),
  HtmlAvatarArchetype(
    id: 'clockmaker',
    name: 'Clockmaker',
    category: 'Cozy & Craft',
    featured: false,
    imageUrl:
        'https://i.pinimg.com/736x/a7/50/f0/a750f065bd8c75b98141b347336d9e92.jpg',
    subtitle:
        'Crafting intricate brass gears, pocket chronometers, and timeless mechanisms.',
    bio: 'Behind jeweler loupes and ticking workshop lamps, the Clockmaker aligns every tiny spring to keep stories running on time.',
    keepsake: 'Moonphase Pocket Watch',
    auraColor: Color(0xFFC29456),
    loreStat: 95,
    wonderStat: 89,
  ),
  HtmlAvatarArchetype(
    id: 'knight',
    name: 'Knight',
    category: 'Adventurers',
    featured: false,
    imageUrl:
        'https://i.pinimg.com/1200x/97/01/af/9701af3e6f8e31b9eaff7f1826ce3905.jpg',
    subtitle:
        'Sworn protector of ancient realms, noble oaths, and chivalric quests.',
    bio: 'Clad in etched steel and steadfast resolve, the Knight stands guard at the threshold of every perilous chapter.',
    keepsake: 'Crested Silver Signet',
    auraColor: Color(0xFF8892A2),
    loreStat: 85,
    wonderStat: 91,
  ),
  HtmlAvatarArchetype(
    id: 'bard',
    name: 'Bard',
    category: 'Adventurers',
    featured: false,
    imageUrl:
        'https://i.pinimg.com/736x/e2/6f/f4/e26ff417931b70036e99d9d8b464934a.jpg',
    subtitle:
        'Carrying tavern ballads, lute melodies, and tales from distant crossroads.',
    bio: 'Wherever a hearth fire crackles, the Bard turns history into song and strangers into lifelong companions.',
    keepsake: 'Inlaid Rosewood Lute',
    auraColor: Color(0xFFCA865C),
    loreStat: 89,
    wonderStat: 96,
  ),
  HtmlAvatarArchetype(
    id: 'oracle',
    name: 'Oracle',
    category: 'Mystical & Royal',
    featured: false,
    imageUrl:
        'https://i.pinimg.com/736x/1c/e0/c6/1ce0c6eeaac34c46ab65b985742d4a18.jpg',
    subtitle:
        'Gazing into moonlit mirrors and shimmering threads of destiny.',
    bio: 'Veiled in quiet wisdom and celestial intuition, the Oracle illuminates the hidden twists waiting ahead in your story.',
    keepsake: 'Iridescent Moon Crystal',
    auraColor: Color(0xFF9484BA),
    loreStat: 96,
    wonderStat: 99,
  ),
];

class SelectedAvatarSelection {
  final String avatarId;
  final String auraId;
  final Uint8List? customImageBytes;

  const SelectedAvatarSelection({
    this.avatarId = 'reader',
    this.auraId = 'lavender',
    this.customImageBytes,
  });

  HtmlAvatarArchetype get archetype => booklynnHtmlAvatars.firstWhere(
        (a) => a.id == avatarId,
        orElse: () => booklynnHtmlAvatars.first,
      );

  AvatarAuraPreset get aura => booklynnAuraPresets.firstWhere(
        (a) => a.id == auraId,
        orElse: () => booklynnAuraPresets.first,
      );
}

final selectedAvatarSelectionProvider =
    FutureProvider<SelectedAvatarSelection>((ref) async {
  final prefs = await AccountPreferences.getInstance();
  final avatarId = prefs.getString('booklynn_avatar_id') ?? 'reader';
  final auraId = prefs.getString('booklynn_avatar_aura') ?? 'lavender';
  final customB64 = prefs.getString('booklynn_avatar_custom_b64');
  Uint8List? bytes;
  if (customB64 != null && customB64.isNotEmpty) {
    try {
      bytes = base64Decode(customB64);
    } catch (_) {}
  }
  return SelectedAvatarSelection(
    avatarId: avatarId,
    auraId: auraId,
    customImageBytes: bytes,
  );
});

/// Renders an authentic avatar portrait (network verified portrait or bespoke
/// illustrated vector CustomPainter for offline / Poet archetype / Cat).
class BooklynnAvatarArtwork extends StatelessWidget {
  final HtmlAvatarArchetype archetype;
  final Uint8List? customBytes;
  final Color? auraRing;

  const BooklynnAvatarArtwork({
    super.key,
    required this.archetype,
    this.customBytes,
    this.auraRing,
  });

  @override
  Widget build(BuildContext context) {
    Widget art;
    if (customBytes != null) {
      art = Image.memory(customBytes!, fit: BoxFit.cover);
    } else if (archetype.imageUrl != null) {
      art = Image.network(
        archetype.imageUrl!,
        fit: BoxFit.cover,
        alignment: Alignment.topCenter,
        errorBuilder: (_, __, ___) => CustomPaint(
          painter: _StorybookPortraitPainter(archetype: archetype),
        ),
      );
    } else {
      art = CustomPaint(
        painter: _StorybookPortraitPainter(archetype: archetype),
      );
    }

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: auraRing ?? archetype.auraColor,
          width: 2.2,
        ),
        boxShadow: [
          BoxShadow(
            color: (auraRing ?? archetype.auraColor).withValues(alpha: 0.35),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: art,
      ),
    );
  }
}

class _StorybookPortraitPainter extends CustomPainter {
  final HtmlAvatarArchetype archetype;
  _StorybookPortraitPainter({required this.archetype});

  @override
  void paint(Canvas canvas, Size size) {
    final bg = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFFF6F2FD), Color(0xFFE7DFFA)],
      ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, bg);

    final halo = Paint()..color = Colors.white.withValues(alpha: 0.7);
    canvas.drawCircle(
      Offset(size.width * 0.5, size.height * 0.40),
      size.width * 0.34,
      halo,
    );

    // Cloak & shoulders
    final robe = Paint()..color = const Color(0xFF472C9E);
    final path = Path()
      ..moveTo(size.width * 0.22, size.height)
      ..quadraticBezierTo(
          size.width * 0.5, size.height * 0.56, size.width * 0.78, size.height)
      ..close();
    canvas.drawPath(path, robe);

    // Head + hair
    canvas.drawCircle(
      Offset(size.width * 0.5, size.height * 0.39),
      size.width * 0.16,
      Paint()..color = const Color(0xFFF2C9AE),
    );
    canvas.drawArc(
      Rect.fromCircle(
          center: Offset(size.width * 0.5, size.height * 0.36),
          radius: size.width * 0.175),
      3.14,
      3.14,
      true,
      Paint()..color = const Color(0xFF281B45),
    );

    // Open book icon held in foreground
    final bookPaint = Paint()..color = const Color(0xFFFFF8EB);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(size.width * 0.5, size.height * 0.76),
          width: size.width * 0.38,
          height: size.height * 0.16,
        ),
        const Radius.circular(6),
      ),
      bookPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _StorybookPortraitPainter oldDelegate) =>
      oldDelegate.archetype.id != archetype.id;
}

/// Reusable HTML-derived Avatar Carousel Selector (shared by Step 20 of
/// Onboarding and Edit Profile). Styled cleanly in Booklynn's lavender theme.
class HtmlAvatarSelectorWidget extends ConsumerStatefulWidget {
  final String initialAvatarId;
  final String initialAuraId;
  final Uint8List? initialCustomBytes;
  final void Function(HtmlAvatarArchetype avatar, AvatarAuraPreset aura,
      Uint8List? customBytes) onConfirm;
  final String confirmLabel;

  const HtmlAvatarSelectorWidget({
    super.key,
    this.initialAvatarId = 'reader',
    this.initialAuraId = 'lavender',
    this.initialCustomBytes,
    required this.onConfirm,
    this.confirmLabel = 'Confirm Avatar',
  });

  @override
  ConsumerState<HtmlAvatarSelectorWidget> createState() =>
      _HtmlAvatarSelectorWidgetState();
}

class _HtmlAvatarSelectorWidgetState
    extends ConsumerState<HtmlAvatarSelectorWidget> {
  String _category = 'All';
  late int _selectedGlobalIdx;
  late AvatarAuraPreset _aura;
  Uint8List? _customBytes;
  double _dragDeltaX = 0.0;

  static const _categories = [
    'All',
    'Classic 10',
    'Cozy & Craft',
    'Mystical & Royal',
    'Adventurers',
  ];

  @override
  void initState() {
    super.initState();
    _selectedGlobalIdx = booklynnHtmlAvatars
        .indexWhere((a) => a.id == widget.initialAvatarId)
        .clamp(0, booklynnHtmlAvatars.length - 1);
    _aura = booklynnAuraPresets.firstWhere(
      (a) => a.id == widget.initialAuraId,
      orElse: () => booklynnAuraPresets.first,
    );
    _customBytes = widget.initialCustomBytes;
  }

  List<HtmlAvatarArchetype> get _filtered {
    if (_category == 'All') return booklynnHtmlAvatars;
    if (_category == 'Classic 10') {
      return booklynnHtmlAvatars.where((a) => a.featured).toList();
    }
    return booklynnHtmlAvatars.where((a) => a.category == _category).toList();
  }

  void _stepSelection(int delta) {
    final list = _filtered;
    if (list.isEmpty) return;
    final current = booklynnHtmlAvatars[_selectedGlobalIdx];
    var local = list.indexWhere((a) => a.id == current.id);
    if (local < 0) local = 0;
    final nextLocal = (local + delta) % list.length;
    final wrapped = nextLocal < 0 ? nextLocal + list.length : nextLocal;
    setState(() {
      _customBytes = null;
      _selectedGlobalIdx =
          booklynnHtmlAvatars.indexWhere((a) => a.id == list[wrapped].id);
    });
  }

  Future<void> _uploadCustomPortrait() async {
    final picked =
        await FilePicker.platform.pickFiles(type: FileType.image, withData: true);
    final bytes = picked?.files.single.bytes;
    if (bytes != null && mounted) {
      setState(() => _customBytes = bytes);
    }
  }

  void _showDossierDrawer(HtmlAvatarArchetype char) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: const BoxDecoration(
          color: Color(0xFFF6F2FD),
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    SizedBox(
                      width: 78,
                      height: 98,
                      child: BooklynnAvatarArtwork(
                        archetype: char,
                        customBytes: _customBytes,
                        auraRing: _aura.ring,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            char.name,
                            style: GoogleFonts.nunito(
                              fontSize: 21,
                              fontWeight: FontWeight.w800,
                              color: const Color(0xFF281B45),
                            ),
                          ),
                          Text(
                            char.category,
                            style: GoogleFonts.inter(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: ClayColors.deepPurple,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Keepsake: ${char.keepsake}',
                            style: GoogleFonts.inter(fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  char.bio,
                  style: GoogleFonts.inter(
                      fontSize: 13, color: const Color(0xFF473765), height: 1.5),
                ),
                const SizedBox(height: 12),
                Text('Aura Frame',
                    style: GoogleFonts.inter(
                        fontSize: 12, fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 10,
                  children: [
                    for (final preset in booklynnAuraPresets)
                      GestureDetector(
                        onTap: () {
                          setState(() => _aura = preset);
                          Navigator.of(ctx).pop();
                        },
                        child: CircleAvatar(
                          radius: 16,
                          backgroundColor: preset.ring,
                          child: _aura.id == preset.id
                              ? const Icon(Icons.check,
                                  color: Colors.white, size: 16)
                              : null,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () {
                    Navigator.of(ctx).pop();
                    _uploadCustomPortrait();
                  },
                  icon: const Icon(Icons.upload_rounded),
                  label: const Text('Upload Custom Portrait'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final list = _filtered;
    final active = booklynnHtmlAvatars[_selectedGlobalIdx];
    final localIdx =
        list.indexWhere((a) => a.id == active.id).clamp(0, list.length - 1);
    final prevChar = list[(localIdx - 1 + list.length) % list.length];
    final nextChar = list[(localIdx + 1) % list.length];

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final cat in _categories) ...[
                ChoiceChip(
                  label: Text(cat),
                  selected: _category == cat,
                  onSelected: (_) => setState(() => _category = cat),
                  selectedColor: const Color(0xFFDCD1FA),
                ),
                const SizedBox(width: 6),
              ],
            ],
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          alignment: WrapAlignment.center,
          children: [
            for (final char in list)
              ChoiceChip(
                label: Text(char.name),
                selected: char.id == active.id,
                onSelected: (_) => setState(() {
                  _customBytes = null;
                  _selectedGlobalIdx =
                      booklynnHtmlAvatars.indexWhere((a) => a.id == char.id);
                }),
                selectedColor: ClayColors.deepPurple,
                labelStyle: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: char.id == active.id
                      ? Colors.white
                      : const Color(0xFF281B45),
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),

        // 3D Slide-Over Interactive Drag Stage
        GestureDetector(
          onHorizontalDragUpdate: (d) =>
              setState(() => _dragDeltaX = (_dragDeltaX + d.delta.dx).clamp(-60.0, 60.0)),
          onHorizontalDragEnd: (details) {
            if (_dragDeltaX < -24 ||
                (details.primaryVelocity ?? 0) < -250) {
              _stepSelection(1);
            } else if (_dragDeltaX > 24 ||
                (details.primaryVelocity ?? 0) > 250) {
              _stepSelection(-1);
            }
            setState(() => _dragDeltaX = 0);
          },
          child: SizedBox(
            height: 224,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.center,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  onPressed: () => _stepSelection(-1),
                  icon: const Icon(Icons.chevron_left_rounded, size: 28),
                ),
                if (list.length > 2)
                  GestureDetector(
                    onTap: () => _stepSelection(-1),
                    child: Opacity(
                      opacity: 0.65,
                      child: Transform.scale(
                        scale: 0.82,
                        child: SizedBox(
                          width: 68,
                          height: 140,
                          child: BooklynnAvatarArtwork(archetype: prevChar),
                        ),
                      ),
                    ),
                  ),
                const SizedBox(width: 8),
                GestureDetector(
                  onTap: () => _showDossierDrawer(active),
                  child: Transform.translate(
                    offset: Offset(_dragDeltaX * 0.45, 0),
                    child: SizedBox(
                      width: 146,
                      height: 204,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          BooklynnAvatarArtwork(
                            archetype: active,
                            customBytes: _customBytes,
                            auraRing: _aura.ring,
                          ),
                          Positioned(
                            left: 8,
                            right: 8,
                            bottom: 8,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.52),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: Text(
                                      active.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: GoogleFonts.nunito(
                                        color: Colors.white,
                                        fontSize: 13,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    '${localIdx + 1}/${list.length}',
                                    style: GoogleFonts.inter(
                                      color: Colors.white70,
                                      fontSize: 10.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                if (list.length > 2)
                  GestureDetector(
                    onTap: () => _stepSelection(1),
                    child: Opacity(
                      opacity: 0.65,
                      child: Transform.scale(
                        scale: 0.82,
                        child: SizedBox(
                          width: 68,
                          height: 140,
                          child: BooklynnAvatarArtwork(archetype: nextChar),
                        ),
                      ),
                    ),
                  ),
                IconButton(
                  onPressed: () => _stepSelection(1),
                  icon: const Icon(Icons.chevron_right_rounded, size: 28),
                ),
              ],
            ),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          active.subtitle,
          textAlign: TextAlign.center,
          style: GoogleFonts.inter(
              fontSize: 12, color: const Color(0xFF5D4E7B)),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            TextButton.icon(
              onPressed: () => _showDossierDrawer(active),
              icon: const Icon(Icons.auto_awesome_rounded, size: 16),
              label: const Text('Character Dossier & Aura'),
            ),
            TextButton.icon(
              onPressed: _uploadCustomPortrait,
              icon: const Icon(Icons.photo_camera_rounded, size: 16),
              label: const Text('Upload Photo'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            onPressed: () => widget.onConfirm(active, _aura, _customBytes),
            style: ElevatedButton.styleFrom(
              backgroundColor: ClayColors.deepPurple,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 12),
              shape: const StadiumBorder(),
            ),
            child: Text('${widget.confirmLabel} · ${active.name}'),
          ),
        ),
      ],
    );
  }
}
