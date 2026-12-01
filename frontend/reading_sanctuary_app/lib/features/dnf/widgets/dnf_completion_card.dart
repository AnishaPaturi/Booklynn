import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../../core/widgets/book_cover.dart';
import '../../../shared/models/book.dart';
import '../../../shared/services/providers.dart';
import '../models/dnf_completion_data.dart';

class DnfCompletionCard extends ConsumerStatefulWidget {
  final DnfCompletionData data;
  final VoidCallback onBackToShelf;
  final VoidCallback onDnfShelf;
  final VoidCallback onUndo;

  const DnfCompletionCard({
    super.key,
    required this.data,
    required this.onBackToShelf,
    required this.onDnfShelf,
    required this.onUndo,
  });

  @override
  ConsumerState<DnfCompletionCard> createState() => _DnfCompletionCardState();
}

class _DnfCompletionCardState extends ConsumerState<DnfCompletionCard> {
  late String? _selectedReason;
  late final TextEditingController _notesController;
  bool _isSavingNote = false;

  static const List<(String, String)> _predefinedReasons = [
    ('PACING', 'Pacing Dragged'),
    ('NOT_MY_VIBE', 'Not My Vibe'),
    ('LOST_INTEREST', 'Lost Interest'),
    ('WRITING_STYLE', 'Writing Style'),
    ('WRONG_TIME', 'Right Book, Wrong Time'),
    ('DISAPPOINTING', 'Disappointing Plot'),
  ];

  @override
  void initState() {
    super.initState();
    _selectedReason = widget.data.dnfReason;
    _notesController = TextEditingController(text: widget.data.dnfNotes ?? '');
  }

  @override
  void dispose() {
    _notesController.dispose();
    super.dispose();
  }

  void _updateReason(String reasonKey) {
    setState(() {
      _selectedReason = _selectedReason == reasonKey ? null : reasonKey;
    });
    ref.read(booksProvider.notifier).setStatus(
          widget.data.bookId,
          ReadingStatus.dnf,
          dnfDate: widget.data.dnfDate,
          dnfReason: _selectedReason,
          dnfNotes: _notesController.text.trim().isEmpty ? null : _notesController.text.trim(),
        );
  }

  Future<void> _saveNote() async {
    setState(() => _isSavingNote = true);
    await ref.read(booksProvider.notifier).setStatus(
          widget.data.bookId,
          ReadingStatus.dnf,
          dnfDate: widget.data.dnfDate,
          dnfReason: _selectedReason,
          dnfNotes: _notesController.text.trim().isEmpty ? null : _notesController.text.trim(),
        );
    if (mounted) {
      setState(() => _isSavingNote = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Reflection saved.'),
          duration: Duration(seconds: 2),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    const luminousGold = Color(0xFFFDE69B);
    const champagneGold = Color(0xFFE5C686);
    const coralMetric = Color(0xFFEA8A5C);
    const warmDateGold = Color(0xFFF6D98E);
    const labelGrey = Color(0xFFAFA8C2);
    const subGrey = Color(0xFF9189A4);

    final dnfFormattedDate = DateFormat.yMMMd().format(widget.data.dnfDate);
    final pctStopped = (widget.data.readingProgress * 100).round();

    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 36),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // 1. 3D Clay Peach-Amber Flame Medallion
          Container(
            width: 54,
            height: 54,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xFFFFC592),
                  Color(0xFFF19057),
                  Color(0xFFBD5B29),
                ],
                stops: [0.0, 0.55, 1.0],
              ),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.35),
                width: 1.0,
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFFFF9E5E).withValues(alpha: 0.32),
                  blurRadius: 22,
                  spreadRadius: 1,
                ),
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.5),
                  blurRadius: 14,
                  offset: const Offset(0, 7),
                ),
              ],
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                // Subtle debossed flame shadow
                Transform.translate(
                  offset: const Offset(0, 1),
                  child: Icon(
                    Icons.local_fire_department_rounded,
                    color: const Color(0xFFFFDFB8).withValues(alpha: 0.38),
                    size: 28,
                  ),
                ),
                const Icon(
                  Icons.local_fire_department_rounded,
                  color: Color(0xFF6B2F11),
                  size: 27,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // 2. Main Glowing Title
          Text(
            'DID NOT FINISH',
            textAlign: TextAlign.center,
            style: GoogleFonts.inter(
              fontSize: 27,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.8,
              color: luminousGold,
              shadows: [
                Shadow(
                  color: const Color(0xFFFFC857).withValues(alpha: 0.55),
                  blurRadius: 18,
                ),
                Shadow(
                  color: const Color(0xFFFF9838).withValues(alpha: 0.28),
                  blurRadius: 32,
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),

          // 3. Poetic Tagline
          Text(
            "SOME STORIES AREN'T MEANT TO BE FINISHED.",
            textAlign: TextAlign.center,
            style: GoogleFonts.inter(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.9,
              color: champagneGold,
            ),
          ),
          const SizedBox(height: 26),

          // 4. 3D Clay Book Sleeve Frame with Lavender Page Edge
          Container(
            width: 174,
            height: 224,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xFF332E4B),
                  Color(0xFF211C34),
                  Color(0xFF141122),
                ],
              ),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.14),
                width: 1.2,
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFFE89149).withValues(alpha: 0.24),
                  blurRadius: 36,
                  spreadRadius: 4,
                ),
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.68),
                  blurRadius: 24,
                  offset: const Offset(0, 14),
                ),
              ],
            ),
            child: Container(
              padding: const EdgeInsets.only(right: 7),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                gradient: const LinearGradient(
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                  colors: [
                    Color(0xFFB5A3DE),
                    Color(0xFFD6C8F4),
                    Color(0xFFA993D6),
                  ],
                ),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: BookCover(
                  book: widget.data.book,
                  elevation: 0,
                  borderRadius: 12,
                  aspectRatio: null,
                ),
              ),
            ),
          ),
          const SizedBox(height: 20),

          // 5. Title & Author
          Text(
            widget.data.title,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.inter(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              color: Colors.white,
              letterSpacing: -0.3,
              height: 1.2,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            widget.data.author,
            textAlign: TextAlign.center,
            style: GoogleFonts.inter(
              fontSize: 14.5,
              fontWeight: FontWeight.w500,
              color: const Color(0xFFC3BAD6),
            ),
          ),
          const SizedBox(height: 26),

          // 6. 3D Dark Clay Dual Stats Card
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              gradient: const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0xFF2F2B3E),
                  Color(0xFF201D2C),
                  Color(0xFF14121C),
                ],
                stops: [0.0, 0.55, 1.0],
              ),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.13),
                width: 1.1,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.62),
                  blurRadius: 22,
                  offset: const Offset(0, 12),
                ),
                BoxShadow(
                  color: Colors.white.withValues(alpha: 0.06),
                  blurRadius: 4,
                  offset: const Offset(0, -1),
                ),
              ],
            ),
            child: Row(
              children: [
                // Stopped at
                Expanded(
                  child: Column(
                    children: [
                      Text(
                        '$pctStopped%',
                        style: GoogleFonts.inter(
                          fontSize: 28,
                          fontWeight: FontWeight.w800,
                          color: coralMetric,
                          height: 1.1,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'PROGRESS STOPPED',
                        style: GoogleFonts.inter(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.0,
                          color: labelGrey,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${widget.data.currentPage} of ${widget.data.totalPages} pages',
                        style: GoogleFonts.inter(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                          color: subGrey,
                        ),
                      ),
                    ],
                  ),
                ),

                // Subtle vertical divider
                Container(
                  width: 1,
                  height: 54,
                  color: Colors.white.withValues(alpha: 0.14),
                ),

                // DNF Date
                Expanded(
                  child: Column(
                    children: [
                      Text(
                        dnfFormattedDate,
                        textAlign: TextAlign.center,
                        style: GoogleFonts.inter(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: warmDateGold,
                          height: 1.25,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'RETIREMENT DATE',
                        style: GoogleFonts.inter(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.0,
                          color: labelGrey,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'Saved to Did Not Finish',
                        style: GoogleFonts.inter(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                          color: subGrey,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 26),

          // 7. Reasons Prompt & 3D Clay Pill Selector
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              'Why are you parting ways?',
              style: GoogleFonts.inter(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: champagneGold,
                fontStyle: FontStyle.italic,
              ),
            ),
          ),
          const SizedBox(height: 14),
          Align(
            alignment: Alignment.centerLeft,
            child: Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final reason in _predefinedReasons)
                  _ClayReasonPill(
                    label: reason.$2,
                    selected: _selectedReason == reason.$1,
                    onTap: () => _updateReason(reason.$1),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // 8. Optional Thoughts Note Field
          Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              gradient: const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0xFF191526),
                  Color(0xFF211C31),
                ],
              ),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.11),
                width: 1.0,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.4),
                  blurRadius: 12,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: TextField(
              controller: _notesController,
              maxLines: 2,
              style: GoogleFonts.inter(fontSize: 13, color: Colors.white),
              decoration: InputDecoration(
                hintText: 'Leave a parting thought for your future self...',
                hintStyle: GoogleFonts.inter(
                  fontSize: 12.5,
                  color: const Color(0xFF7B7292),
                  fontStyle: FontStyle.italic,
                ),
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                suffixIcon: IconButton(
                  icon: _isSavingNote
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Color(0xFFF6D98E),
                          ),
                        )
                      : const Icon(Icons.check_rounded, color: Color(0xFFF6D98E), size: 19),
                  tooltip: 'Save thought',
                  onPressed: _saveNote,
                ),
              ),
            ),
          ),
          const SizedBox(height: 26),

          // 9. Philosophical Epilogue
          Text(
            '“A book abandoned, not forgotten.”',
            textAlign: TextAlign.center,
            style: GoogleFonts.inter(
              fontSize: 15,
              fontStyle: FontStyle.italic,
              color: const Color(0xFF9C93B0),
            ),
          ),
          const SizedBox(height: 26),

          // 10. Primary Actions: Back to Shelf & DNF Shelf (3D Clay Pills)
          Row(
            children: [
              Expanded(
                child: GestureDetector(
                  onTap: widget.onBackToShelf,
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 15),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(18),
                      gradient: const LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Color(0xFF2D283E),
                          Color(0xFF1B1828),
                        ],
                      ),
                      border: Border.all(
                        color: champagneGold.withValues(alpha: 0.45),
                        width: 1.2,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.5),
                          blurRadius: 12,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: Center(
                      child: Text(
                        'Back to Shelf',
                        style: GoogleFonts.inter(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: luminousGold,
                          letterSpacing: 0.2,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: GestureDetector(
                  onTap: widget.onDnfShelf,
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 15),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(18),
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          Color(0xFFFCC87B),
                          Color(0xFFEA8F56),
                        ],
                      ),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.35),
                        width: 1.0,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFFEA8F56).withValues(alpha: 0.32),
                          blurRadius: 16,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(
                          Icons.auto_stories_rounded,
                          size: 18,
                          color: Color(0xFF241106),
                        ),
                        const SizedBox(width: 7),
                        Text(
                          'DNF Shelf',
                          style: GoogleFonts.inter(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: const Color(0xFF241106),
                            letterSpacing: 0.2,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // 11. Undo Action
          TextButton.icon(
            onPressed: widget.onUndo,
            icon: const Icon(Icons.undo_rounded, size: 15, color: Color(0xFFA79EC0)),
            label: Text(
              'Accidentally retired? Undo DNF',
              style: GoogleFonts.inter(
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
                color: const Color(0xFFA79EC0),
                decoration: TextDecoration.underline,
                decorationColor: const Color(0xFFA79EC0).withValues(alpha: 0.55),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ClayReasonPill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _ClayReasonPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: selected
                  ? const [
                      Color(0xFFFFC47B),
                      Color(0xFFEE8E56),
                      Color(0xFFC76835),
                    ]
                  : const [
                      Color(0xFF2E2A3D),
                      Color(0xFF1F1C2B),
                      Color(0xFF14121D),
                    ],
            ),
            border: Border.all(
              color: selected
                  ? Colors.white.withValues(alpha: 0.35)
                  : Colors.white.withValues(alpha: 0.13),
              width: 1.0,
            ),
            boxShadow: [
              BoxShadow(
                color: selected
                    ? const Color(0xFFEE8E56).withValues(alpha: 0.34)
                    : Colors.black.withValues(alpha: 0.55),
                blurRadius: selected ? 14 : 10,
                offset: const Offset(0, 5),
              ),
              BoxShadow(
                color: Colors.white.withValues(alpha: selected ? 0.25 : 0.05),
                blurRadius: 2,
                offset: const Offset(0, -1),
              ),
            ],
          ),
          child: Text(
            label,
            style: GoogleFonts.inter(
              fontSize: 13,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: selected ? const Color(0xFF231106) : const Color(0xFFDCD6EA),
            ),
          ),
        ),
      ),
    );
  }
}
