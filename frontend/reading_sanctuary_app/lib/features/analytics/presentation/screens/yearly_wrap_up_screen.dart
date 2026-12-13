import '../../../reading_activity/reading_activity_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../core/analytics3d/analytics_3d_stage.dart';
import '../../../../core/analytics3d/analytics_scene_controller.dart';
import '../../../../core/rendering3d/sanctuary_backend.dart';
import '../../../../shared/models/book.dart';
import '../../../../shared/services/providers.dart';
import '../../application/analytics_providers.dart';
import '../../application/authoritative_analytics_service.dart';
import '../../data/models/yearly_wrap_up.dart';

class YearlyWrapUpScreen extends ConsumerStatefulWidget {
  const YearlyWrapUpScreen({super.key, this.year});
  final int? year;

  @override
  ConsumerState<YearlyWrapUpScreen> createState() => _YearlyWrapUpScreenState();
}

class _YearlyWrapUpScreenState extends ConsumerState<YearlyWrapUpScreen> {
  late int _year = widget.year ?? DateTime.now().year;
  int? _month;

  @override
  Widget build(BuildContext context) {
    final period = (year: _year, month: _month);
    final report = ref.watch(wrappedReportProvider(period));
    final annual = _month == null;
    final periodLabel =
        annual ? '$_year' : DateFormat.yMMMM().format(DateTime(_year, _month!));
    return Scaffold(
      backgroundColor: const Color(0xFFF4F0FA),
      appBar: AppBar(title: const Text('Booklynn Wrapped')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: Column(
                children: [
                  Wrap(
                      spacing: 16,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        IconButton(
                            tooltip: 'Previous year',
                            icon: const Icon(Icons.chevron_left),
                            onPressed: _year > 1900
                                ? () => setState(() => _year--)
                                : null),
                        Text('$_year',
                            style: Theme.of(context).textTheme.titleLarge),
                        IconButton(
                            tooltip: 'Next year',
                            icon: const Icon(Icons.chevron_right),
                            onPressed: _year < DateTime.now().year
                                ? () => setState(() => _year++)
                                : null),
                        DropdownButton<int>(
                          value: _month ?? 0,
                          items: [
                            const DropdownMenuItem(
                                value: 0, child: Text('Full year')),
                            for (var m = 1;
                                m <=
                                    (_year == DateTime.now().year
                                        ? DateTime.now().month
                                        : 12);
                                m++)
                              DropdownMenuItem(
                                  value: m,
                                  child: Text(DateFormat.MMMM()
                                      .format(DateTime(_year, m)))),
                            if (_year == DateTime.now().year &&
                                (_month ?? 0) > DateTime.now().month)
                              DropdownMenuItem(
                                  value: _month!,
                                  child: Text(DateFormat.MMMM()
                                      .format(DateTime(_year, _month!)))),
                          ],
                          onChanged: (month) => setState(
                              () => _month = month == 0 ? null : month),
                        ),
                      ]),
                  ReadingActivitySummary(year: _year, month: _month),
                  const SizedBox(height: 8),
                  Expanded(
                      child: report.when(
                    loading: () =>
                        const Center(child: CircularProgressIndicator()),
                    error: (_, __) => Center(
                        child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text(
                            'Wrapped could not load. Check your connection and try again.'),
                        TextButton(
                            onPressed: () =>
                                ref.invalidate(wrappedReportProvider(period)),
                            child: const Text('Retry')),
                      ],
                    )),
                    data: (data) => _WrappedStories(
                        key: ValueKey(period),
                        report: data,
                        period: periodLabel),
                  )),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _WrappedStories extends ConsumerStatefulWidget {
  const _WrappedStories(
      {super.key, required this.report, required this.period});
  final YearlyWrapUpResponse report;
  final String period;

  @override
  ConsumerState<_WrappedStories> createState() => _WrappedStoriesState();
}

class _WrappedStoriesState extends ConsumerState<_WrappedStories> {
  final _pages = PageController();
  int _index = 0;
  bool _playing = false;

  late final Analytics3DSceneController _sceneController =
      Analytics3DSceneController(
    sceneId: SanctuarySceneId.yearlyWrapUp,
  );

  @override
  void dispose() {
    _pages.dispose();
    _sceneController.onDispose();
    super.dispose();
  }

  List<Book> _safeBooks() {
    try {
      return ref.watch(booksProvider).valueOrNull ?? const <Book>[];
    } catch (_) {
      return const <Book>[];
    }
  }

  @override
  Widget build(BuildContext context) {
    final report = widget.report;
    if (report.totalBooksCompleted == 0 &&
        report.totalAllMinutes == 0 &&
        report.activeReadingDays == 0 &&
        report.pagesAdvanced == 0) {
      return const Center(
          child:
              Text('No recorded books or reading sessions for this period.'));
    }

    final isCurrentYtd =
        report.year == DateTime.now().year && report.month == null;
    final specs = AuthoritativeAnalyticsService.virtualSpecsForYear(
      _safeBooks(),
      report.year,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _sceneController.updateSceneData({
        'year': report.year,
        'stage': _index,
        'books': Analytics3DSceneController.serializeBookSpecs(specs),
        'monthlyBars': [
          for (final e in report.monthlyActivity.entries)
            {'label': 'M${e.key}', 'value': e.value, 'color': '#6C5CE7'},
        ],
      });
    });

    final reducedMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;

    final cards =
        <({String label, String title, String detail, Color surface})>[
      (
        label: isCurrentYtd
            ? 'Your reading recap (Year to Date)'
            : 'Your reading recap',
        title: widget.period,
        detail:
            '${report.totalBooksCompleted} books finished · ${report.activeReadingDays} active days',
        surface: const Color(0xFFDDD6FE)
      ),
      (
        label: 'Time with stories',
        title:
            '${report.totalAllMinutes ~/ 60}h ${report.totalAllMinutes % 60}m',
        detail:
            '${report.totalReadingMinutes} min reading\n${report.totalAudiobookMinutes} min audiobooks\n${report.totalTtsMinutes} min text-to-speech',
        surface: const Color(0xFFFFDDCF)
      ),
      if (report.pagesAdvanced > 0)
        (
          label: 'Pages advanced',
          title: '${report.pagesAdvanced}',
          detail: 'Across recorded reading sessions.',
          surface: const Color(0xFFFFE8AF)
        ),
      if (report.longestStreakDays > 0)
        (
          label: 'Longest streak',
          title: '${report.longestStreakDays} days',
          detail: report.busiestDay == null
              ? ''
              : 'Busiest day · ${report.busiestDay}\n${report.busiestDayMinutes} min recorded',
          surface: const Color(0xFFBDE9E1)
        ),
      if (report.mostReadBook != null)
        (
          label: 'Most time spent reading',
          title: report.mostReadBook!,
          detail: '',
          surface: const Color(0xFFDDD6FE)
        ),
      if (report.topAuthor != null && report.topAuthor != 'None')
        (
          label: 'Most completed author',
          title: report.topAuthor!,
          detail: report.favoriteGenre == null
              ? ''
              : 'Top genre · ${report.favoriteGenre}',
          surface: const Color(0xFFFFDDCF)
        ),
      if (report.timeline.isNotEmpty)
        (
          label: 'Reading timeline',
          title: 'Books you finished',
          detail: report.timeline
              .map((book) => '${book.date}  ·  ${book.title}')
              .join('\n'),
          surface: const Color(0xFFFFF4DB)
        ),
      if (report.monthlyActivity.length > 1)
        (
          label: 'Month by month',
          title: 'Reading and listening',
          detail: report.monthlyActivity.entries
              .map((entry) =>
                  '${DateFormat.MMMM().format(DateTime(report.year, entry.key))}  ·  ${entry.value} min')
              .join('\n'),
          surface: const Color(0xFFBDE9E1)
        ),
    ];
    void turn(int delta) {
      final next = (_index + delta).clamp(0, cards.length - 1);
      if (reducedMotion) {
        _pages.jumpToPage(next);
      } else {
        _pages.animateToPage(next,
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOutCubic);
      }
      _sceneController.setWrapUpStage(next);
    }

    return Column(
      children: [
        Analytics3DStage(
          controller: _sceneController,
          title: '3D Annual Exhibition · ${widget.period}',
          subtitle: isCurrentYtd
              ? 'Year-to-date cinematic pedestal gallery'
              : 'Twelve-stage reading retrospective',
          badgeText: 'Scene ${_index + 1}/${cards.length}',
          supportsOrtho: false,
          height: 170,
          accessibleSummaryRows: [
            (label: 'Completed Books', value: '${report.totalBooksCompleted}'),
            (label: 'Total Minutes', value: '${report.totalAllMinutes} min'),
            (label: 'Longest Streak', value: '${report.longestStreakDays} days'),
          ],
          fallbackChild: Container(
            color: const Color(0xFFEDE4FA),
            alignment: Alignment.center,
            child: Text(
              '${report.totalBooksCompleted} books · ${report.totalAllMinutes} mins recorded',
              style: const TextStyle(
                  fontWeight: FontWeight.w700, color: Color(0xFF2B234A)),
            ),
          ),
        ),
        const SizedBox(height: 8),
        LinearProgressIndicator(
            value: (_index + 1) / cards.length,
            borderRadius: BorderRadius.circular(8),
            semanticsLabel: 'Story progress'),
        const SizedBox(height: 8),
        Expanded(
          child: PageView.builder(
            controller: _pages,
            onPageChanged: (index) {
              setState(() => _index = index);
              _sceneController.setWrapUpStage(index);
            },
            itemCount: cards.length,
            itemBuilder: (context, index) {
              final card = cards[index];
              const ink = Color(0xFF2B234A);
              return Card(
                elevation: 2,
                margin: const EdgeInsets.symmetric(horizontal: 3, vertical: 4),
                color: card.surface,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(28)),
                child: SingleChildScrollView(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 24, vertical: 26),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.auto_stories_rounded,
                            color: ink.withValues(alpha: 0.7), size: 32),
                        const SizedBox(height: 28),
                        Text(card.label,
                            style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                                color: ink)),
                        const SizedBox(height: 12),
                        Text(card.title,
                            style: const TextStyle(
                                fontSize: 39,
                                fontWeight: FontWeight.w900,
                                color: ink,
                                height: 1.08)),
                        if (card.detail.isNotEmpty) ...[
                          const SizedBox(height: 18),
                          Text(card.detail,
                              style: const TextStyle(
                                  fontSize: 16, height: 1.55, color: ink)),
                        ],
                      ]),
                ),
              );
            },
          ),
        ),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          IconButton(
              tooltip: 'Previous story',
              onPressed: _index > 0 ? () => turn(-1) : null,
              icon: const Icon(Icons.chevron_left)),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: _playing ? 'Pause recap' : 'Replay from start',
                icon: Icon(_playing ? Icons.pause_circle_outline : Icons.replay_rounded),
                onPressed: () {
                  setState(() => _playing = false);
                  _pages.jumpToPage(0);
                  _sceneController.setWrapUpStage(0);
                },
              ),
              TextButton.icon(
                icon: const Icon(Icons.copy_outlined),
                label: const Text('Copy recap'),
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(
                      text:
                          'Booklynn Wrapped · ${widget.period}\n${report.totalBooksCompleted} books finished · ${report.totalAllMinutes} minutes recorded · ${report.longestStreakDays}-day streak'));
                  if (context.mounted)
                    ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Recap copied')));
                },
              ),
            ],
          ),
          IconButton(
              tooltip: 'Next story',
              onPressed: _index + 1 < cards.length ? () => turn(1) : null,
              icon: const Icon(Icons.chevron_right)),
        ]),
      ],
    );
  }
}
