import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:reading_sanctuary_app/core/account_preferences.dart';
import 'package:reading_sanctuary_app/core/widgets/clay_components.dart';
import 'package:reading_sanctuary_app/shared/models/book.dart';
import 'package:reading_sanctuary_app/shared/services/providers.dart';
import 'package:reading_sanctuary_app/features/home/presentation/widgets/reader_sidebar.dart';

class JournalEntry {
  final String id;
  final String title;
  final String bookTitle;
  final String content;
  final DateTime date;
  final double rating;
  final String mood;

  const JournalEntry({
    required this.id,
    required this.title,
    required this.bookTitle,
    required this.content,
    required this.date,
    required this.rating,
    required this.mood,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'bookTitle': bookTitle,
        'content': content,
        'date': date.toIso8601String(),
        'rating': rating,
        'mood': mood,
      };

  factory JournalEntry.fromJson(Map<String, dynamic> json) => JournalEntry(
        id: json['id']?.toString() ?? '',
        title: json['title']?.toString() ?? 'Journal Entry',
        bookTitle: json['bookTitle']?.toString() ?? 'General',
        content: json['content']?.toString() ?? '',
        date:
            DateTime.tryParse(json['date']?.toString() ?? '') ?? DateTime.now(),
        rating: (json['rating'] as num?)?.toDouble() ?? 5.0,
        mood: json['mood']?.toString() ?? 'Inspiring',
      );
}

class JournalNotifier extends StateNotifier<List<JournalEntry>> {
  static const String _storageKey = 'sanctuary_journal_entries';

  JournalNotifier() : super([]) {
    _load();
  }

  Future<void> _load() async {
    try {
      final prefs = await AccountPreferences.getInstance();
      final data = prefs.getString(_storageKey);
      if (data != null && data.isNotEmpty) {
        final decoded = jsonDecode(data);
        if (decoded is List) {
          final list = decoded
              .map((item) =>
                  JournalEntry.fromJson(item as Map<String, dynamic>))
              .where((item) => item.id != '1' && item.id != '2')
              .toList();
          state = list;
          await _save();
          return;
        }
      }
    } catch (_) {}

    state = const [];
    _save();
  }

  Future<void> _save() async {
    try {
      final prefs = await AccountPreferences.getInstance();
      final jsonList = state.map((e) => e.toJson()).toList();
      await prefs.setString(_storageKey, jsonEncode(jsonList));
    } catch (_) {}
  }

  Future<void> addEntry({
    required String title,
    required String bookTitle,
    required String content,
    required double rating,
    required String mood,
  }) async {
    final newEntry = JournalEntry(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      title: title.trim(),
      bookTitle: bookTitle.trim(),
      content: content.trim(),
      date: DateTime.now(),
      rating: rating,
      mood: mood,
    );
    state = [newEntry, ...state];
    await _save();
  }

  Future<void> deleteEntry(String id) async {
    state = state.where((e) => e.id != id).toList();
    await _save();
  }
}

final journalProvider =
    StateNotifierProvider<JournalNotifier, List<JournalEntry>>((ref) {
  return JournalNotifier();
});

class JournalScreen extends ConsumerStatefulWidget {
  final bool openNew;

  const JournalScreen({super.key, this.openNew = false});

  @override
  ConsumerState<JournalScreen> createState() => _JournalScreenState();
}

class _JournalScreenState extends ConsumerState<JournalScreen> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    if (widget.openNew) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final books = ref.read(booksProvider).valueOrNull ?? [];
        _showNewEntryDialog(context, books: books);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final entries = ref.watch(journalProvider);
    final booksAsync = ref.watch(booksProvider);
    final books = booksAsync.valueOrNull ?? [];

    final filtered = entries.where((e) {
      if (_searchQuery.isEmpty) return true;
      final q = _searchQuery.toLowerCase();
      return e.title.toLowerCase().contains(q) ||
          e.bookTitle.toLowerCase().contains(q) ||
          e.content.toLowerCase().contains(q);
    }).toList();

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 850;

        return Scaffold(
          key: _scaffoldKey,
          backgroundColor: const Color(0xFFF4F0FA),
          drawer: isWide
              ? null
              : Drawer(
                  width: 220,
                  backgroundColor: Colors.transparent,
                  elevation: 0,
                  child: ReaderSidebar(
                    width: 220,
                    activeRoute: '/journal',
                    onItemTapped: () => Navigator.of(context).pop(),
                  ),
                ),
          floatingActionButton: _ClayNewEntryFab(
            onTap: () => _showNewEntryDialog(context, books: books),
          ),
          body: Stack(
            children: [
              // Soft pastel lavender gradient canvas
              Positioned.fill(
                child: Container(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Color(0xFFF5F0FD),
                        Color(0xFFEEE6FA),
                        Color(0xFFEAE1F9),
                      ],
                    ),
                  ),
                ),
              ),

              // Decorative 4-point clay sparkles
              const Positioned.fill(
                child: IgnorePointer(
                  child: _JournalDecorations(),
                ),
              ),

              SafeArea(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (isWide) const ReaderSidebar(activeRoute: '/journal'),
                    Expanded(
                      child: Column(
                        children: [
                          // 3D Clay Header Bar
                          Padding(
                            padding: const EdgeInsets.fromLTRB(18, 12, 18, 8),
                            child: Row(
                              children: [
                                if (!isWide)
                                  _ClaySquareIconButton(
                                    icon: Icons.menu_rounded,
                                    tooltip: 'Menu',
                                    isPrimary: false,
                                    onTap: () => _scaffoldKey.currentState
                                        ?.openDrawer(),
                                  )
                                else
                                  const SizedBox(width: 4),
                                Expanded(
                                  child: Text(
                                    'Reading Journal',
                                    textAlign: isWide
                                        ? TextAlign.start
                                        : TextAlign.center,
                                    style: GoogleFonts.nunito(
                                      fontWeight: FontWeight.w900,
                                      fontSize: 24,
                                      color: const Color(0xFF3E2A68),
                                      letterSpacing: -0.3,
                                    ),
                                  ),
                                ),
                                _ClaySquareIconButton(
                                  icon: Icons.add_rounded,
                                  tooltip: 'New Entry',
                                  isPrimary: true,
                                  onTap: () => _showNewEntryDialog(
                                    context,
                                    books: books,
                                  ),
                                ),
                              ],
                            ),
                          ),

                          // 3D Purple-Framed Search Capsule
                          Padding(
                            padding: const EdgeInsets.fromLTRB(18, 6, 18, 14),
                            child: Container(
                              padding: const EdgeInsets.all(4.5),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(999),
                                gradient: const LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    Color(0xFF7058CA),
                                    Color(0xFF533DB0),
                                  ],
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: const Color(0xFF533DB0)
                                        .withValues(alpha: 0.30),
                                    blurRadius: 14,
                                    offset: const Offset(0, 6),
                                  ),
                                ],
                              ),
                              child: Container(
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF6F1FE),
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.8),
                                    width: 1,
                                  ),
                                ),
                                child: TextField(
                                  onChanged: (v) => setState(
                                    () => _searchQuery = v.trim(),
                                  ),
                                  style: GoogleFonts.inter(
                                    fontSize: 13.5,
                                    color: const Color(0xFF2B1C47),
                                  ),
                                  decoration: InputDecoration(
                                    hintText:
                                        'Search your thoughts, book titles...',
                                    prefixIcon: const Icon(
                                      Icons.search_rounded,
                                      color: Color(0xFF6B53C2),
                                    ),
                                    border: InputBorder.none,
                                    enabledBorder: InputBorder.none,
                                    focusedBorder: InputBorder.none,
                                    filled: false,
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 16,
                                      vertical: 12,
                                    ),
                                    hintStyle: GoogleFonts.inter(
                                      fontSize: 13.5,
                                      color: const Color(0xFF6E6485),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),

                          // Entries List or Empty State
                          Expanded(
                            child: filtered.isEmpty
                                ? _buildEmptyState(context, books)
                                : ListView.separated(
                                    physics: const BouncingScrollPhysics(),
                                    padding: const EdgeInsets.fromLTRB(
                                      18,
                                      4,
                                      18,
                                      96,
                                    ),
                                    itemCount: filtered.length,
                                    separatorBuilder: (_, __) =>
                                        const SizedBox(height: 14),
                                    itemBuilder: (context, index) {
                                      final entry = filtered[index];
                                      final dateStr = DateFormat('MMM d, yyyy')
                                          .format(entry.date);

                                      return _ClayJournalCard(
                                        entry: entry,
                                        dateStr: dateStr,
                                        onDelete: () {
                                          ref
                                              .read(journalProvider.notifier)
                                              .deleteEntry(entry.id);
                                          ScaffoldMessenger.of(context)
                                              .showSnackBar(
                                            const SnackBar(
                                              content: Text('Entry removed'),
                                              behavior:
                                                  SnackBarBehavior.floating,
                                            ),
                                          );
                                        },
                                      );
                                    },
                                  ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildEmptyState(BuildContext context, List<Book> books) {
    return Center(
      child: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(28, 16, 28, 96),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 340),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(26),
            gradient: const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color(0xFFFFFBF4),
                Color(0xFFF8EDE2),
                Color(0xFFEEDFD1),
              ],
            ),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.94),
              width: 1.4,
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF8C7AB8).withValues(alpha: 0.22),
                blurRadius: 18,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 68,
                height: 68,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Color(0xFFEDE6FC),
                      Color(0xFFD0C0F0),
                      Color(0xFFB6A0E5),
                    ],
                  ),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.85),
                    width: 1.2,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF8C7AB8).withValues(alpha: 0.25),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.auto_stories_rounded,
                  size: 32,
                  color: Color(0xFF5D46B8),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'No journal entries yet',
                textAlign: TextAlign.center,
                style: GoogleFonts.nunito(
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                  color: const Color(0xFF2B1C47),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Record quotes, reviews, and reading thoughts.',
                textAlign: TextAlign.center,
                style: GoogleFonts.inter(
                  fontSize: 12.5,
                  color: const Color(0xFF5D5272),
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 18),
              ClayPillButton(
                text: 'Write First Entry',
                color: const Color(0xFF5D46B8),
                textColor: Colors.white,
                onTap: () => _showNewEntryDialog(context, books: books),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showNewEntryDialog(BuildContext context, {List<Book> books = const []}) {
    final titleController = TextEditingController();
    final contentController = TextEditingController();
    String bookTitle = books.isNotEmpty ? books.first.title : 'My Reading';
    String mood = 'Inspiring';
    const double rating = 5.0;

    const moods = [
      'Inspiring',
      'Insightful',
      'Emotional',
      'Comforting',
      'Mind-bending',
      'Thrilling',
    ];

    showDialog<void>(
      context: context,
      barrierColor: const Color(0xFF2E2842).withValues(alpha: 0.48),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => Dialog(
          backgroundColor: Colors.transparent,
          elevation: 0,
          insetPadding:
              const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380),
            child: Container(
              padding: const EdgeInsets.fromLTRB(22, 22, 22, 20),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(28),
                gradient: const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0xFFFFFBF4),
                    Color(0xFFF8EDE2),
                    Color(0xFFEEDFD1),
                  ],
                ),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.94),
                  width: 1.5,
                ),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF201836).withValues(alpha: 0.30),
                    blurRadius: 28,
                    offset: const Offset(0, 14),
                  ),
                  BoxShadow(
                    color: const Color(0xFFD5B9A3).withValues(alpha: 0.35),
                    blurRadius: 6,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'New Journal Entry',
                      style: GoogleFonts.nunito(
                        fontWeight: FontWeight.w900,
                        fontSize: 20,
                        color: const Color(0xFF261844),
                        letterSpacing: -0.2,
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Entry Title
                    _ClayDialogFieldBox(
                      borderRadius: 18,
                      child: TextField(
                        controller: titleController,
                        textCapitalization: TextCapitalization.sentences,
                        style: GoogleFonts.inter(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: const Color(0xFF261844),
                        ),
                        decoration: InputDecoration(
                          hintText: 'Entry Title (e.g. Chapter 4 Thoughts)',
                          hintStyle: GoogleFonts.inter(
                            fontSize: 13.5,
                            color: const Color(0xFF4A3D5C),
                          ),
                          filled: false,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 14,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Associated Book
                    if (books.isNotEmpty) ...[
                      _ClayDialogFieldBox(
                        borderRadius: 18,
                        child: DropdownButtonFormField<String>(
                          initialValue: bookTitle,
                          isExpanded: true,
                          dropdownColor: const Color(0xFFFBF3EA),
                          icon: const Icon(
                            Icons.arrow_drop_down_rounded,
                            color: Color(0xFF8C7362),
                            size: 24,
                          ),
                          style: GoogleFonts.inter(
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                            color: const Color(0xFF261844),
                          ),
                          decoration: const InputDecoration(
                            filled: false,
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 12,
                            ),
                          ),
                          items: books
                              .map(
                                (b) => DropdownMenuItem(
                                  value: b.title,
                                  child: Text(
                                    b.title,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              )
                              .toList(),
                          onChanged: (v) {
                            if (v != null) {
                              setDialogState(() => bookTitle = v);
                            }
                          },
                        ),
                      ),
                      const SizedBox(height: 14),
                    ],

                    // Entry Content
                    _ClayDialogFieldBox(
                      borderRadius: 20,
                      child: TextField(
                        controller: contentController,
                        maxLines: 4,
                        style: GoogleFonts.inter(
                          fontSize: 14,
                          height: 1.4,
                          color: const Color(0xFF261844),
                        ),
                        decoration: InputDecoration(
                          hintText:
                              'What are you thinking? Key takeaways, favourite quotes, or emotional reactions...',
                          hintStyle: GoogleFonts.inter(
                            fontSize: 13.5,
                            height: 1.4,
                            color: const Color(0xFF4A3D5C),
                          ),
                          filled: false,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 14,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Mood Selector Row
                    Row(
                      children: [
                        Text(
                          'Mood:',
                          style: GoogleFonts.inter(
                            fontWeight: FontWeight.w800,
                            fontSize: 13.5,
                            color: const Color(0xFF261844),
                          ),
                        ),
                        const SizedBox(width: 10),
                        _ClayDialogFieldBox(
                          borderRadius: 999,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 2,
                          ),
                          child: DropdownButtonHideUnderline(
                            child: DropdownButton<String>(
                              value: mood,
                              isDense: true,
                              dropdownColor: const Color(0xFFFBF3EA),
                              icon: const Icon(
                                Icons.arrow_drop_down_rounded,
                                color: Color(0xFF8C7362),
                                size: 22,
                              ),
                              style: GoogleFonts.inter(
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                                color: const Color(0xFF261844),
                              ),
                              items: moods
                                  .map(
                                    (m) => DropdownMenuItem(
                                      value: m,
                                      child: Text(m),
                                    ),
                                  )
                                  .toList(),
                              onChanged: (v) {
                                if (v != null) {
                                  setDialogState(() => mood = v);
                                }
                              },
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),

                    // Actions Row
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        TextButton(
                          onPressed: () => Navigator.of(ctx).pop(),
                          child: Text(
                            'Cancel',
                            style: GoogleFonts.inter(
                              color: const Color(0xFF8C8299),
                              fontWeight: FontWeight.w600,
                              fontSize: 14.5,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        _ClaySaveButton(
                          onTap: () {
                            final title = titleController.text.trim();
                            final content = contentController.text.trim();
                            if (title.isNotEmpty && content.isNotEmpty) {
                              ref.read(journalProvider.notifier).addEntry(
                                    title: title,
                                    bookTitle: bookTitle,
                                    content: content,
                                    rating: rating,
                                    mood: mood,
                                  );
                              Navigator.of(ctx).pop();
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Journal entry saved!'),
                                  behavior: SnackBarBehavior.floating,
                                  backgroundColor: Color(0xFF2E9E67),
                                ),
                              );
                            }
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ClayJournalCard extends StatelessWidget {
  final JournalEntry entry;
  final String dateStr;
  final VoidCallback onDelete;

  const _ClayJournalCard({
    required this.entry,
    required this.dateStr,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFFFFFDF2),
            Color(0xFFFCF6DD),
            Color(0xFFF3E8C6),
          ],
        ),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.94),
          width: 1.4,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF8C7AB8).withValues(alpha: 0.22),
            blurRadius: 16,
            offset: const Offset(0, 7),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      entry.title,
                      style: GoogleFonts.inter(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: const Color(0xFF261844),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFECE5FA),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            entry.bookTitle,
                            style: GoogleFonts.inter(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFF5D46B8),
                            ),
                          ),
                        ),
                        Text(
                          dateStr,
                          style: GoogleFonts.inter(
                            fontSize: 11.5,
                            color: const Color(0xFF6E6485),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                icon: const Icon(
                  Icons.more_vert_rounded,
                  size: 20,
                  color: Color(0xFF6E6485),
                ),
                onSelected: (val) {
                  if (val == 'delete') onDelete();
                },
                itemBuilder: (c) => const [
                  PopupMenuItem(
                    value: 'delete',
                    child: Row(
                      children: [
                        Icon(
                          Icons.delete_outline_rounded,
                          color: Colors.red,
                          size: 18,
                        ),
                        SizedBox(width: 8),
                        Text('Delete', style: TextStyle(color: Colors.red)),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            entry.content,
            style: GoogleFonts.inter(
              fontSize: 13.5,
              height: 1.5,
              color: const Color(0xFF4C3F5E),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: List.generate(5, (starIdx) {
                  final filled = starIdx < entry.rating;
                  return Icon(
                    filled ? Icons.star_rounded : Icons.star_outline_rounded,
                    color: const Color(0xFFFBBF24),
                    size: 17,
                  );
                }),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                decoration: BoxDecoration(
                  color: ClayColors.peach.withValues(alpha: 0.4),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  entry.mood,
                  style: GoogleFonts.inter(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF6B3A2C),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ClayDialogFieldBox extends StatelessWidget {
  final Widget child;
  final double borderRadius;
  final EdgeInsetsGeometry? padding;

  const _ClayDialogFieldBox({
    required this.child,
    this.borderRadius = 18,
    this.padding,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(borderRadius),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFFFFFCF8),
            Color(0xFFF7ECE0),
            Color(0xFFECD8C7),
          ],
        ),
        border: Border.all(
          color: const Color(0xFFE0BFA8),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFCBB19E).withValues(alpha: 0.35),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
          BoxShadow(
            color: Colors.white.withValues(alpha: 0.9),
            blurRadius: 3,
            offset: const Offset(0, -1.5),
          ),
        ],
      ),
      child: child,
    );
  }
}

class _ClaySaveButton extends StatelessWidget {
  final VoidCallback onTap;

  const _ClaySaveButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 11),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color(0xFF8877E8),
              Color(0xFF6A56D1),
              Color(0xFF5340B8),
            ],
          ),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.4),
            width: 1.1,
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF5340B8).withValues(alpha: 0.36),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Text(
          'Save',
          style: GoogleFonts.inter(
            fontWeight: FontWeight.w800,
            fontSize: 14.5,
            color: Colors.white,
          ),
        ),
      ),
    );
  }
}

class _ClayNewEntryFab extends StatelessWidget {
  final VoidCallback onTap;

  const _ClayNewEntryFab({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color(0xFF6A54BF),
              Color(0xFF4F3B9F),
              Color(0xFF3E2D85),
            ],
          ),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.32),
            width: 1.1,
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF3E2D85).withValues(alpha: 0.38),
              blurRadius: 14,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.edit_rounded,
              color: Colors.white.withValues(alpha: 0.9),
              size: 19,
            ),
            const SizedBox(width: 8),
            Text(
              'New Entry',
              style: GoogleFonts.nunito(
                fontWeight: FontWeight.w800,
                fontSize: 15,
                color: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ClaySquareIconButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final bool isPrimary;
  final VoidCallback onTap;

  const _ClaySquareIconButton({
    required this.icon,
    required this.tooltip,
    required this.isPrimary,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: isPrimary
                  ? const [
                      Color(0xFF7D66D4),
                      Color(0xFF5D46B8),
                      Color(0xFF4A359E),
                    ]
                  : const [
                      Color(0xFFF6F2FD),
                      Color(0xFFD8CDF3),
                      Color(0xFFC0AFE8),
                    ],
            ),
            border: Border.all(
              color: isPrimary
                  ? Colors.white.withValues(alpha: 0.35)
                  : Colors.white.withValues(alpha: 0.88),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: (isPrimary
                        ? const Color(0xFF4A359E)
                        : const Color(0xFF8C7AB8))
                    .withValues(alpha: 0.30),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Icon(
            icon,
            color: isPrimary ? Colors.white : const Color(0xFF472B7A),
            size: 22,
          ),
        ),
      ),
    );
  }
}

class _JournalDecorations extends StatelessWidget {
  const _JournalDecorations();

  @override
  Widget build(BuildContext context) {
    return const Stack(
      children: [
        Positioned(
          top: 120,
          right: 18,
          child: _JournalSparkle(size: 13, color: Color(0xFFF5C75B)),
        ),
        Positioned(
          bottom: 24,
          right: 16,
          child: _JournalSparkle(size: 24, color: Color(0xFFFFFFFF)),
        ),
      ],
    );
  }
}

class _JournalSparkle extends StatelessWidget {
  final double size;
  final Color color;

  const _JournalSparkle({required this.size, required this.color});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _JournalSparklePainter(color: color),
    );
  }
}

class _JournalSparklePainter extends CustomPainter {
  final Color color;

  _JournalSparklePainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final path = Path()
      ..moveTo(cx, 0)
      ..quadraticBezierTo(cx, cy, size.width, cy)
      ..quadraticBezierTo(cx, cy, cx, size.height)
      ..quadraticBezierTo(cx, cy, 0, cy)
      ..quadraticBezierTo(cx, cy, cx, 0)
      ..close();

    canvas.drawShadow(
      path.shift(const Offset(0, 1.5)),
      const Color(0xFF7B64A8).withValues(alpha: 0.25),
      3,
      false,
    );
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _JournalSparklePainter oldDelegate) =>
      oldDelegate.color != color;
}
