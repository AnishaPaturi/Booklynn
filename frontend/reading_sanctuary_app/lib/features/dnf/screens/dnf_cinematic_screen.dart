import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';

import '../../../core/bookshelf3d/bookshelf3d.dart';
import '../../../core/rendering3d/rendering3d.dart';
import '../../../shared/models/book.dart';
import '../../../shared/services/providers.dart';
import '../models/dnf_completion_data.dart';
import '../widgets/burning_book_effect.dart';
import '../widgets/dnf_completion_card.dart';
import '../widgets/dnf_ember_particles.dart';

/// Screen 22 — DNF Cinematic Experience (`/dnf/:id`):
/// Genuine real-time Three.js 3D retirement sequence with free 3D book
/// inspection, gentle cover-closing transition, confirmation gate before
/// backend persistence, failure retry/cancel recovery, reduced-motion mode, and
/// native fallback preservation.
class DnfCinematicScreen extends ConsumerStatefulWidget {
  final Book book;
  final ReadingStatus? previousStatus;
  final String? initialReason;
  final String? initialNotes;

  const DnfCinematicScreen({
    super.key,
    required this.book,
    this.previousStatus,
    this.initialReason,
    this.initialNotes,
  });

  static Future<void> trigger(
    BuildContext context, {
    required Book book,
    ReadingStatus? previousStatus,
    String? initialReason,
    String? initialNotes,
  }) {
    return Navigator.of(context).push(
      PageRouteBuilder(
        opaque: false,
        barrierDismissible: false,
        pageBuilder: (context, animation, secondaryAnimation) {
          return FadeTransition(
            opacity: animation,
            child: DnfCinematicScreen(
              book: book,
              previousStatus: previousStatus,
              initialReason: initialReason,
              initialNotes: initialNotes,
            ),
          );
        },
        transitionDuration: const Duration(milliseconds: 500),
      ),
    );
  }

  @override
  ConsumerState<DnfCinematicScreen> createState() =>
      _DnfCinematicScreenState();
}

class _DnfCinematicScreenState extends ConsumerState<DnfCinematicScreen>
    with TickerProviderStateMixin {
  late final AnimationController _cinematicController;
  late final AnimationController _pulseController;
  late final DnfCinematicSceneController _sceneController;
  late final TextEditingController _notesController;

  late final Animation<double> _extractionScale;
  late final Animation<double> _backgroundDarken;
  late final Animation<double> _ignitionProgress;
  late final Animation<double> _burnProgress;

  bool _hasTriggeredHaptic = false;
  bool _persisting = false;
  bool _confirmedPersisted = false;
  String? _saveError;
  String? _selectedReason;
  late DnfCompletionData _completionData;

  static const List<(String, String)> _reasons = [
    ('PACING', 'Pacing Dragged'),
    ('NOT_MY_VIBE', 'Not My Vibe'),
    ('LOST_INTEREST', 'Lost Interest'),
    ('WRITING_STYLE', 'Writing Style'),
    ('WRONG_TIME', 'Wrong Time'),
  ];

  @override
  void initState() {
    super.initState();
    _completionData = DnfCompletionData.fromBook(
      widget.book,
      reason: widget.initialReason,
      notes: widget.initialNotes,
    );
    _selectedReason = _completionData.dnfReason;
    _notesController =
        TextEditingController(text: _completionData.dnfNotes ?? '');

    _sceneController = DnfCinematicSceneController(
      bookSpec: VirtualBookSpec.fromBook(widget.book),
      stage: 0,
    );

    _cinematicController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3400),
    );
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat();

    _extractionScale = Tween<double>(begin: 0.85, end: 1.0).animate(
      CurvedAnimation(
        parent: _cinematicController,
        curve: const Interval(0.0, 0.25, curve: Curves.easeOutCubic),
      ),
    );
    _backgroundDarken = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _cinematicController,
        curve: const Interval(0.10, 0.45, curve: Curves.easeInOut),
      ),
    );
    _ignitionProgress = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _cinematicController,
        curve: const Interval(0.35, 0.72, curve: Curves.easeInCubic),
      ),
    );
    _burnProgress = Tween<double>(begin: 0.0, end: 0.45).animate(
      CurvedAnimation(
        parent: _cinematicController,
        curve: const Interval(0.60, 1.0, curve: Curves.easeOutQuad),
      ),
    );

    _cinematicController.addListener(_onTick);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final media = MediaQuery.maybeOf(context);
      final reduced = (media?.disableAnimations ?? false) ||
          (media?.accessibleNavigation ?? false);
      if (reduced) {
        _cinematicController.value = 1.0;
        _sceneController.setStage(2);
      } else {
        _cinematicController.forward();
      }
    });
  }

  void _onTick() {
    final p = _cinematicController.value;
    if (p >= 0.72) {
      _sceneController.setStage(2);
    } else if (p >= 0.30) {
      _sceneController.setStage(1);
    } else {
      _sceneController.setStage(0);
    }

    if (p >= 0.35 && !_hasTriggeredHaptic) {
      _hasTriggeredHaptic = true;
      HapticFeedback.lightImpact();
    }
  }

  Future<void> _confirmAndPersistDnf() async {
    if (_persisting || _confirmedPersisted) return;
    setState(() {
      _persisting = true;
      _saveError = null;
    });

    final notes = _notesController.text.trim();
    try {
      await ref.read(booksProvider.notifier).setStatus(
            widget.book.id,
            ReadingStatus.dnf,
            dnfDate: _completionData.dnfDate,
            dnfReason: _selectedReason,
            dnfNotes: notes.isEmpty ? null : notes,
          );
      if (!mounted) return;
      _sceneController.setStage(3);
      HapticFeedback.mediumImpact();
      setState(() {
        _confirmedPersisted = true;
        _completionData = _completionData.copyWith(
          dnfReason: _selectedReason,
          dnfNotes: notes.isEmpty ? null : notes,
        );
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saveError =
            'Could not save DNF status to the server. Your reading history is untouched ($e).';
      });
    } finally {
      if (mounted) {
        setState(() => _persisting = false);
      }
    }
  }

  Future<void> _handleUndo() async {
    final revertStatus = widget.previousStatus ??
        (_completionData.previousStatus == ReadingStatus.dnf
            ? ReadingStatus.currentlyReading
            : _completionData.previousStatus);

    await ref.read(booksProvider.notifier).setStatus(
          widget.book.id,
          revertStatus,
        );

    if (mounted) {
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('"${widget.book.title}" restored to ${revertStatus.label}.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  void _handleExit() {
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    } else {
      context.go('/tracker/dnf');
    }
  }

  @override
  void dispose() {
    _cinematicController.removeListener(_onTick);
    _cinematicController.dispose();
    _pulseController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF120E1C),
      body: Stack(
        fit: StackFit.expand,
        children: [
          SanctuaryViewport(
            controller: _sceneController,
            preferredQuality: RenderQualityTier.high,
            fallbackBuilder: (context, status) {
              return AnimatedBuilder(
                animation:
                    Listenable.merge([_cinematicController, _pulseController]),
                builder: (context, _) {
                  final bgAlpha = 0.85 * _backgroundDarken.value;
                  return Stack(
                    fit: StackFit.expand,
                    children: [
                      BackdropFilter(
                        filter: ImageFilter.blur(
                          sigmaX: 12.0 * _backgroundDarken.value,
                          sigmaY: 12.0 * _backgroundDarken.value,
                        ),
                        child: Container(
                          color: Colors.black.withValues(alpha: bgAlpha),
                        ),
                      ),
                      if (status == SanctuaryRenderStatus.fallback)
                        Center(
                          child: Transform.scale(
                            scale: _extractionScale.value,
                            child: BurningBookEffect(
                              book: widget.book,
                              ignitionProgress: _ignitionProgress.value,
                              burnProgress: _burnProgress.value,
                              pulseValue: _pulseController.value,
                            ),
                          ),
                        ),
                      if (_ignitionProgress.value > 0.1)
                        DnfEmberParticles(
                          intensity:
                              _ignitionProgress.value * (1.0 - _burnProgress.value),
                        ),
                    ],
                  );
                },
              );
            },
          ),
          SafeArea(
            child: Column(
              children: [
                PointerInterceptor(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    child: Row(
                      children: [
                        TextButton.icon(
                          onPressed: _persisting ? null : _handleExit,
                          icon: const Icon(
                            Icons.close_rounded,
                            color: Colors.white70,
                          ),
                          label: const Text(
                            'Cancel',
                            style: TextStyle(color: Colors.white70),
                          ),
                        ),
                        const Spacer(),
                        if (!_confirmedPersisted)
                          TextButton(
                            onPressed: () {
                              _cinematicController.animateTo(
                                1.0,
                                duration: const Duration(milliseconds: 220),
                              );
                              _sceneController.setStage(2);
                            },
                            child: Text(
                              'Skip Animation',
                              style: GoogleFonts.inter(
                                color: const Color(0xFFFDE69B),
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Column(
                    children: [
                      Text(
                        widget.book.title,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.playfairDisplay(
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        widget.book.author.isEmpty
                            ? 'Personal Library'
                            : widget.book.author,
                        style: GoogleFonts.inter(
                          fontSize: 13,
                          color: Colors.white70,
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
                      child: _confirmedPersisted
                          ? PointerInterceptor(
                              child: Center(
                                child: DnfCompletionCard(
                                  data: _completionData,
                                  onBackToShelf: _handleExit,
                                  onDnfShelf: () {
                                    if (Navigator.of(context).canPop()) {
                                      Navigator.of(context).pop();
                                    }
                                    context.go('/tracker/dnf');
                                  },
                                  onUndo: _handleUndo,
                                ),
                              ),
                            )
                          : PointerInterceptor(
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(maxWidth: 460),
                                child: Container(
                                  padding: const EdgeInsets.all(18),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF1D172B)
                                        .withValues(alpha: 0.94),
                                    borderRadius: BorderRadius.circular(24),
                                    border: Border.all(
                                      color: const Color(0xFFF6D98E)
                                          .withValues(alpha: 0.35),
                                    ),
                                  ),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      Text(
                                        'Pause this chapter intentionally',
                                        style: GoogleFonts.inter(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w700,
                                          color: const Color(0xFFFDE69B),
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        'Your progress (${(widget.book.progress * 100).round()}%), annotations, highlights, and reading history stay preserved.',
                                        style: GoogleFonts.inter(
                                          fontSize: 12.5,
                                          color: Colors.white70,
                                        ),
                                      ),
                                      const SizedBox(height: 10),
                                      SingleChildScrollView(
                                        scrollDirection: Axis.horizontal,
                                        child: Row(
                                          children: _reasons.map((item) {
                                            final selected =
                                                _selectedReason == item.$1;
                                            return Padding(
                                              padding: const EdgeInsets.only(
                                                  right: 6),
                                              child: ChoiceChip(
                                                label: Text(item.$2),
                                                selected: selected,
                                                onSelected: (_) => setState(() {
                                                  _selectedReason = selected
                                                      ? null
                                                      : item.$1;
                                                }),
                                              ),
                                            );
                                          }).toList(),
                                        ),
                                      ),
                                      const SizedBox(height: 10),
                                      TextField(
                                        controller: _notesController,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 13,
                                        ),
                                        maxLines: 2,
                                        decoration: InputDecoration(
                                          hintText:
                                              'Optional reflection note...',
                                          hintStyle: const TextStyle(
                                              color: Colors.white38),
                                          filled: true,
                                          fillColor: Colors.white
                                              .withValues(alpha: 0.06),
                                          border: OutlineInputBorder(
                                            borderRadius:
                                                BorderRadius.circular(14),
                                            borderSide: BorderSide.none,
                                          ),
                                        ),
                                      ),
                                      if (_saveError != null) ...[
                                        const SizedBox(height: 10),
                                        Text(
                                          _saveError!,
                                          style: const TextStyle(
                                            color: Color(0xFFFF8A80),
                                            fontSize: 12,
                                          ),
                                        ),
                                      ],
                                      const SizedBox(height: 12),
                                      Row(
                                        children: [
                                          Expanded(
                                            child: OutlinedButton(
                                              onPressed: _persisting
                                                  ? null
                                                  : _handleExit,
                                              style: OutlinedButton.styleFrom(
                                                foregroundColor: Colors.white70,
                                                side: const BorderSide(
                                                    color: Colors.white24),
                                              ),
                                              child: const Text('Cancel'),
                                            ),
                                          ),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            flex: 2,
                                            child: FilledButton(
                                              onPressed: _persisting
                                                  ? null
                                                  : _confirmAndPersistDnf,
                                              style: FilledButton.styleFrom(
                                                backgroundColor:
                                                    const Color(0xFFE5A93B),
                                                foregroundColor:
                                                    const Color(0xFF1A1328),
                                              ),
                                              child: Text(
                                                _persisting
                                                    ? 'Saving...'
                                                    : _saveError != null
                                                        ? 'Retry DNF Save'
                                                        : 'Confirm DNF',
                                              ),
                                            ),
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
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
