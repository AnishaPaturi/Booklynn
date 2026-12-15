import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:reading_sanctuary_app/core/design/booklynn_tokens.dart';
import 'package:reading_sanctuary_app/core/widgets/clay_components.dart';

class _HelpTopic {
  const _HelpTopic({
    required this.category,
    required this.question,
    required this.answer,
  });

  final String category;
  final String question;
  final String answer;
}

const _helpCategories = <String>[
  'All',
  'Getting Started',
  '3D & Performance',
  'Library & Sync',
  'Widgets & iOS',
  'Stats & Reading',
];

const _topics = <_HelpTopic>[
  _HelpTopic(
    category: 'Getting Started',
    question: 'What can I do inside Booklynn?',
    answer:
        'Booklynn combines a 3D personal library sanctuary, custom bookshelves, '
        'a hybrid 3D EPUB/PDF reader, audiobook playback, Read-Aloud narration, '
        'a voice-recorder studio, reading journals, and reading statistics '
        'backed by your cloud account.',
  ),
  _HelpTopic(
    category: 'Getting Started',
    question: 'How do virtual 3D books and spine artwork work?',
    answer:
        'Books added via ISBN, title lookup, or document import generate a 3D '
        'edition projection with cover textures, spine typography, ribbon '
        'bookmarks, and thickness scaled to the book.',
  ),
  _HelpTopic(
    category: 'Stats & Reading',
    question: 'How does the Hybrid 3D Book Reader stay easy to read?',
    answer:
        'Booklynn renders your physical desk and book environment in Three.js '
        '3D while keeping selectable EPUB/PDF text in a crisp native reader '
        'viewport. You can also adjust typography, spacing, and environment presets.',
  ),
  _HelpTopic(
    category: 'Stats & Reading',
    question: 'Why do imported books show in totals without dates or hours?',
    answer:
        'Books imported from external lists or older records without completion '
        'dates or timed session logs are preserved truthfully in your library '
        'totals and completed counts without fabricating fake dates or hours.',
  ),
  _HelpTopic(
    category: 'Library & Sync',
    question: 'How does Booklynn sync across Android, iOS, and Web?',
    answer:
        'Your library, reading positions, highlights, journal entries, '
        'audiobook history, and account preferences sync through the Railway '
        'API into Neon PostgreSQL. Sign in with the same account on any device '
        'or visit Cloud Sync & Devices to check your outbox and conflicts.',
  ),
  _HelpTopic(
    category: 'Library & Sync',
    question: 'Why are some Settings saved per device while others sync?',
    answer:
        'Display theme, reader typography, bookshelf finishes, and '
        'notification preferences belong to your account, whereas 3D quality, '
        'frame-rate cap, dynamic shadows, reduced motion, and battery saver stay '
        'per device so weaker phones never slow down stronger ones.',
  ),
  _HelpTopic(
    category: '3D & Performance',
    question: 'How can I make 3D scenes smoother or save battery?',
    answer:
        'Open Settings -> 3D Rendering & Performance to choose Low (Power Saver) '
        'or Medium quality, cap Max FPS at 30 FPS, turn off Dynamic Shadows, or '
        'enable Battery Saver 3D Mode. You can also enable Reduced Motion under '
        'Accessibility.',
  ),
  _HelpTopic(
    category: 'Widgets & iOS',
    question: 'Which home-screen widgets does Booklynn support?',
    answer:
        'Booklynn includes 13 widgets across Reading Streak, currently reading '
        'book resume, Voice Recorder dictation, and Audiobook playback & shelves '
        '(compact, expanded, now playing, and shelf variants).',
  ),
  _HelpTopic(
    category: 'Widgets & iOS',
    question: 'How do iOS sideloaded builds (AltStore) keep my books?',
    answer:
        'When sideloading or refreshing a build via AltStore on iOS, make sure '
        'you sign back into the same Booklynn account so your books, covers, '
        'reading positions, and audiobooks restore from Neon PostgreSQL.',
  ),
];

class HelpScreen extends StatefulWidget {
  const HelpScreen({super.key});

  @override
  State<HelpScreen> createState() => _HelpScreenState();
}

class _HelpScreenState extends State<HelpScreen> {
  final TextEditingController _search = TextEditingController();
  String _query = '';
  String _category = 'All';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = BooklynnPalette.of(context);
    final q = _query.trim().toLowerCase();
    final filtered = _topics.where((t) {
      if (_category != 'All' && t.category != _category) return false;
      if (q.isEmpty) return true;
      return t.question.toLowerCase().contains(q) ||
          t.answer.toLowerCase().contains(q) ||
          t.category.toLowerCase().contains(q);
    }).toList();

    return Scaffold(
      backgroundColor: palette.canvasTop,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_rounded, color: palette.ink),
          tooltip: 'Back',
          onPressed: () =>
              context.canPop() ? context.pop() : context.go('/home'),
        ),
        title: Text(
          'Help & Support',
          style: GoogleFonts.inter(
            color: palette.ink,
            fontWeight: FontWeight.w800,
            fontSize: 18,
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          // App Version & Quick Diagnostics Card
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [ClayColors.peach, ClayColors.coral],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(24),
              boxShadow: [
                BoxShadow(
                  color: ClayColors.coral.withValues(alpha: 0.25),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.support_agent_rounded,
                        color: Colors.white, size: 34),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Booklynn Reading Sanctuary',
                            style: GoogleFonts.inter(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              fontSize: 16,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Version 0.1.0 (Build 4012) · Three.js 3D · Railway & Neon',
                            style: GoogleFonts.inter(
                              color: Colors.white.withValues(alpha: 0.92),
                              fontSize: 12.5,
                              height: 1.35,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    FilledButton.tonalIcon(
                      onPressed: () => context.push('/sync/settings'),
                      icon: const Icon(Icons.sync_rounded, size: 16),
                      label: const Text('Sync & Diagnostics'),
                    ),
                    FilledButton.tonalIcon(
                      onPressed: () => context.push('/settings'),
                      icon: const Icon(Icons.tune_rounded, size: 16),
                      label: const Text('3D & Settings'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Search input
          TextField(
            controller: _search,
            decoration: InputDecoration(
              hintText: 'Search help topics (sync, 3D, AltStore, widgets)...',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _query.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear search',
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () {
                        _search.clear();
                        setState(() => _query = '');
                      },
                    ),
            ),
            onChanged: (v) => setState(() => _query = v),
          ),
          const SizedBox(height: 12),

          // Category pills
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final cat in _helpCategories)
                ChoiceChip(
                  label: Text(cat),
                  selected: _category == cat,
                  onSelected: (_) => setState(() => _category = cat),
                ),
            ],
          ),
          const SizedBox(height: 16),

          if (filtered.isEmpty)
            ClayCard(
              padding: const EdgeInsets.all(20),
              child: Text(
                'No help topics matched "$_query". Try clearing the filter or search another term.',
                style: GoogleFonts.inter(
                  color: palette.inkMuted,
                  fontWeight: FontWeight.w600,
                ),
              ),
            )
          else
            for (final topic in filtered) ...[
              ClayCard(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                child: Theme(
                  data: Theme.of(context)
                      .copyWith(dividerColor: Colors.transparent),
                  child: ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    childrenPadding: const EdgeInsets.only(bottom: 12),
                    iconColor: palette.accent,
                    collapsedIconColor: palette.accent,
                    subtitle: Text(
                      topic.category,
                      style: GoogleFonts.inter(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: palette.accent,
                      ),
                    ),
                    title: Text(
                      topic.question,
                      style: GoogleFonts.inter(
                        fontWeight: FontWeight.w700,
                        fontSize: 14.5,
                        color: palette.ink,
                      ),
                    ),
                    children: [
                      Text(
                        topic.answer,
                        style: GoogleFonts.inter(
                          color: palette.inkMuted,
                          fontSize: 13.5,
                          height: 1.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),
            ],
        ],
      ),
    );
  }
}
