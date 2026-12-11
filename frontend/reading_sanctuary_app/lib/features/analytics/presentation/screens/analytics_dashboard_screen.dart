import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/analytics3d/analytics_3d_stage.dart';
import '../../../../core/analytics3d/analytics_scene_controller.dart';
import '../../../../core/design/booklynn_tokens.dart';
import '../../../../core/rendering3d/sanctuary_backend.dart';
import '../../../../core/widgets/clay_components.dart';
import '../../../../shared/models/book.dart';
import '../../../../shared/services/providers.dart';
import '../../application/analytics_providers.dart';
import '../../application/authoritative_analytics_service.dart';
import '../widgets/activity_heatmap.dart';
import '../widgets/analytics_header.dart';
import '../widgets/analytics_overview_cards.dart';
import '../widgets/author_analytics_card.dart';
import '../widgets/genre_pie_chart.dart';
import '../widgets/listening_analytics_card.dart';
import '../widgets/monthly_books_chart.dart';
import '../widgets/reading_activity_chart.dart';
import '../widgets/reading_goals_card.dart';
import '../widgets/reading_pace_card.dart';
import '../widgets/reading_streak_card.dart';

class AnalyticsDashboardScreen extends ConsumerStatefulWidget {
  const AnalyticsDashboardScreen({super.key});

  @override
  ConsumerState<AnalyticsDashboardScreen> createState() =>
      _AnalyticsDashboardScreenState();
}

class _AnalyticsDashboardScreenState
    extends ConsumerState<AnalyticsDashboardScreen> {
  String _museumMetric = 'BOOKS'; // BOOKS | READING | LISTENING
  String? _selectedInspectionLabel;

  late final Analytics3DSceneController _sceneController =
      Analytics3DSceneController(
    sceneId: SanctuarySceneId.analyticsMuseum,
    onPick: (payload) {
      if (!mounted) return;
      final type = payload['type']?.toString();
      if (type == 'analyticsBar') {
        setState(() {
          _selectedInspectionLabel =
              '${payload['label']}: ${payload['value']} ${_museumMetric == 'BOOKS' ? 'books' : 'min'}';
        });
      } else if (type == 'book') {
        setState(() {
          _selectedInspectionLabel = 'Museum Volume: ${payload['title']}';
        });
      } else if (type == 'modality') {
        setState(() {
          _selectedInspectionLabel =
              '${payload['kind'] == 'reading' ? 'Reading' : 'Listening'}: ${payload['value']} min';
        });
      }
    },
  );

  @override
  void dispose() {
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

  void _syncScene({
    required int year,
    required List<({String label, num value, String color})> bars,
    required int readingMinutes,
    required int listeningMinutes,
    required int streakDays,
    required List<Book> libraryBooks,
  }) {
    final specs = AuthoritativeAnalyticsService.virtualSpecsForYear(
      libraryBooks,
      year,
    );
    _sceneController.updateSceneData({
      'year': year,
      'bars': [
        for (final b in bars)
          {'label': b.label, 'value': b.value, 'color': b.color},
      ],
      'readingMinutes': readingMinutes,
      'listeningMinutes': listeningMinutes,
      'streakDays': streakDays,
      'books': Analytics3DSceneController.serializeBookSpecs(specs),
    });
  }

  @override
  Widget build(BuildContext context) {
    final year = ref.watch(selectedAnalyticsYearProvider);
    final reconciliation = ref.watch(historicalReconciliationProvider);
    final libraryBooks = _safeBooks();
    final overviewAsync = ref.watch(analyticsOverviewProvider);
    final activityAsync = ref.watch(dailyActivityProvider);
    final streakAsync = ref.watch(readingStreakProvider);
    final paceAsync = ref.watch(readingPaceProvider);
    final booksAsync = ref.watch(booksCompletedProvider);
    final genreAsync = ref.watch(genreAnalyticsProvider);
    final authorAsync = ref.watch(authorAnalyticsProvider);
    final listeningAsync = ref.watch(listeningAnalyticsProvider);

    final overview = overviewAsync.valueOrNull;
    final booksCompleted = booksAsync.valueOrNull;
    final activity = activityAsync.valueOrNull;
    final streak = streakAsync.valueOrNull;

    final museumBars = <({String label, num value, String color})>[];
    if (_museumMetric == 'BOOKS' && booksCompleted != null) {
      for (final m in booksCompleted.monthlyBreakdown) {
        museumBars.add((
          label: m.monthName.isNotEmpty ? m.monthName : 'M${m.month}',
          value: m.booksCount,
          color: '#6C5CE7',
        ));
      }
    } else if (activity != null && activity.dailyBreakdown.isNotEmpty) {
      final bucket = activity.dailyBreakdown.length > 12
          ? activity.dailyBreakdown
              .sublist(activity.dailyBreakdown.length - 12)
          : activity.dailyBreakdown;
      for (final d in bucket) {
        museumBars.add((
          label: d.date.length >= 10 ? d.date.substring(5) : d.date,
          value: _museumMetric == 'LISTENING'
              ? d.listeningMinutes
              : d.readingMinutes,
          color: _museumMetric == 'LISTENING' ? '#FF9E7D' : '#8BD3C7',
        ));
      }
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _syncScene(
        year: year,
        bars: museumBars,
        readingMinutes: overview?.totalReadingMinutes ?? 0,
        listeningMinutes: overview?.totalListeningMinutes ?? 0,
        streakDays: streak?.currentStreakDays ?? overview?.currentStreakDays ?? 0,
        libraryBooks: libraryBooks,
      );
    });

    final palette = BooklynnPalette.of(context);

    return Scaffold(
      backgroundColor: ClayColors.background,
      body: RefreshIndicator(
        color: ClayColors.deepPurple,
        backgroundColor: const Color(0xFFFAF8FF),
        onRefresh: () async {
          ref.invalidate(analyticsOverviewProvider);
          ref.invalidate(dailyActivityProvider);
          ref.invalidate(readingStreakProvider);
          ref.invalidate(readingPaceProvider);
          ref.invalidate(booksCompletedProvider);
          ref.invalidate(genreAnalyticsProvider);
          ref.invalidate(authorAnalyticsProvider);
          ref.invalidate(listeningAnalyticsProvider);
          ref.invalidate(readingGoalsProvider);
        },
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(
            parent: BouncingScrollPhysics(),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const AnalyticsHeader(),
              const SizedBox(height: 16),

              // 3D Reading Museum Stage (Screen 40 Genuine 3D)
              Analytics3DStage(
                controller: _sceneController,
                title: '3D Reading Museum · $year',
                subtitle: _selectedInspectionLabel ??
                    'Physical book stacks, monthly telemetry pillars & streak beacon',
                badgeText: _museumMetric == 'BOOKS'
                    ? '${booksCompleted?.totalCompleted ?? 0} books'
                    : '${overview?.totalAllMinutes ?? 0} mins',
                accessibleSummaryRows: [
                  (
                    label: 'Library Books (non-deleted)',
                    value: '${overview?.totalBooks ?? reconciliation.totalLibraryBooks}'
                  ),
                  (
                    label: 'Total Completed Books',
                    value: '${overview?.completedBooks ?? reconciliation.completedBooksTotal}'
                  ),
                  (
                    label: 'Completed in $year',
                    value: '${booksCompleted?.totalCompleted ?? 0}'
                  ),
                  if (reconciliation.undatedCompletedBooks > 0)
                    (
                      label: 'Historical Completed (no completion date)',
                      value: '${reconciliation.undatedCompletedBooks}'
                    ),
                  (
                    label: 'Reading / Listening Minutes',
                    value:
                        '${overview?.totalReadingMinutes ?? 0}m / ${overview?.totalListeningMinutes ?? 0}m'
                  ),
                ],
                fallbackChild: Container(
                  padding: const EdgeInsets.all(16),
                  alignment: Alignment.center,
                  color: palette.surfaceMuted,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.museum_rounded,
                          size: 40, color: palette.accent),
                      const SizedBox(height: 8),
                      Text(
                        'Reading Museum · ${overview?.completedBooks ?? 0} completed · ${overview?.totalAllMinutes ?? 0} min',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.inter(
                          fontWeight: FontWeight.w700,
                          color: palette.ink,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // 3D Metric Switcher & Multi-Screen Quick Actions
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final m in const [
                    ('BOOKS', 'Monthly Books'),
                    ('READING', 'Reading Mins'),
                    ('LISTENING', 'Listening Mins'),
                  ])
                    ChoiceChip(
                      label: Text(m.$2),
                      selected: _museumMetric == m.$1,
                      onSelected: (_) => setState(() => _museumMetric = m.$1),
                    ),
                  ActionChip(
                    avatar: const Icon(Icons.track_changes_rounded, size: 16),
                    label: const Text('Goals'),
                    onPressed: () => context.push('/statistics/goals'),
                  ),
                  ActionChip(
                    avatar: const Icon(Icons.auto_stories_rounded, size: 16),
                    label: const Text('Yearly Wrap-Up'),
                    onPressed: () =>
                        context.push('/statistics/wrap-up?year=$year'),
                  ),
                  ActionChip(
                    avatar: const Icon(Icons.calendar_month_rounded, size: 16),
                    label: const Text('Calendar'),
                    onPressed: () => context.push('/calendar'),
                  ),
                  ActionChip(
                    avatar: const Icon(Icons.insights_rounded, size: 16),
                    label: const Text('Activity Observatory'),
                    onPressed: () => context.push('/reading-activity'),
                  ),
                ],
              ),

              if (reconciliation.undatedCompletedBooks > 0 ||
                  reconciliation.availableYears.length > 1) ...[
                const SizedBox(height: 14),
                ClayCard(
                  color: const Color(0xFFFFF8E8),
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Historical Library Reconciliation',
                        style: GoogleFonts.inter(
                          fontWeight: FontWeight.w800,
                          fontSize: 13.5,
                          color: ClayColors.textDark,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${reconciliation.totalLibraryBooks} active books accounted for · '
                        '${reconciliation.datedCompletedBooks} dated completions · '
                        '${reconciliation.undatedCompletedBooks} imported/historical completed without date.',
                        style: GoogleFonts.inter(
                          fontSize: 12,
                          color: ClayColors.textMuted,
                        ),
                      ),
                      if (reconciliation.availableYears.length > 1) ...[
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final y in reconciliation.availableYears)
                              ChoiceChip(
                                label: Text(
                                  '$y (${reconciliation.completedByYear[y] ?? 0})',
                                ),
                                selected: y == year,
                                onSelected: (_) {
                                  ref
                                      .read(selectedAnalyticsYearProvider.notifier)
                                      .state = y;
                                },
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 20),

              // Overview Cards
              overviewAsync.when(
                data: (ov) => AnalyticsOverviewCards(overview: ov),
                loading: () => const _LoadingPlaceholder(height: 120),
                error: (e, _) => _ErrorCard(
                  message: 'Overview unavailable: $e',
                  onRetry: () => ref.invalidate(analyticsOverviewProvider),
                ),
              ),
              const SizedBox(height: 20),

              // Reading Streak & Goals
              streakAsync.when(
                data: (s) => ReadingStreakCard(streak: s),
                loading: () => const _LoadingPlaceholder(height: 90),
                error: (e, _) => _ErrorCard(
                  message: 'Streak unavailable: $e',
                  onRetry: () => ref.invalidate(readingStreakProvider),
                ),
              ),
              const SizedBox(height: 20),

              const ReadingGoalsCard(),
              const SizedBox(height: 20),

              // Activity Chart
              activityAsync.when(
                data: (act) => ReadingActivityChart(activity: act),
                loading: () => const _LoadingPlaceholder(height: 260),
                error: (e, _) => _ErrorCard(
                  message: 'Activity chart unavailable: $e',
                  onRetry: () => ref.invalidate(dailyActivityProvider),
                ),
              ),
              const SizedBox(height: 20),

              // Calendar Heatmap
              streakAsync.when(
                data: (s) => ActivityHeatmap(streak: s, year: year),
                loading: () => const _LoadingPlaceholder(height: 160),
                error: (e, _) => const SizedBox.shrink(),
              ),
              const SizedBox(height: 20),

              // Monthly Completed Books Chart
              booksAsync.when(
                data: (books) => MonthlyBooksChart(booksCompleted: books),
                loading: () => const _LoadingPlaceholder(height: 220),
                error: (e, _) => const SizedBox.shrink(),
              ),
              const SizedBox(height: 20),

              // Reading Pace & Listening Side-by-Side on wide screens
              LayoutBuilder(
                builder: (context, constraints) {
                  if (constraints.maxWidth > 800) {
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: paceAsync.when(
                            data: (pace) => ReadingPaceCard(pace: pace),
                            loading: () =>
                                const _LoadingPlaceholder(height: 180),
                            error: (e, _) =>
                                _ErrorCard(message: 'Pace unavailable: $e'),
                          ),
                        ),
                        const SizedBox(width: 20),
                        Expanded(
                          child: listeningAsync.when(
                            data: (listening) =>
                                ListeningAnalyticsCard(listening: listening),
                            loading: () =>
                                const _LoadingPlaceholder(height: 180),
                            error: (e, _) => _ErrorCard(
                                message: 'Listening stats unavailable: $e'),
                          ),
                        ),
                      ],
                    );
                  }
                  return Column(
                    children: [
                      paceAsync.when(
                        data: (pace) => ReadingPaceCard(pace: pace),
                        loading: () => const _LoadingPlaceholder(height: 180),
                        error: (e, _) =>
                            _ErrorCard(message: 'Pace unavailable: $e'),
                      ),
                      const SizedBox(height: 20),
                      listeningAsync.when(
                        data: (listening) =>
                            ListeningAnalyticsCard(listening: listening),
                        loading: () => const _LoadingPlaceholder(height: 180),
                        error: (e, _) => _ErrorCard(
                            message: 'Listening stats unavailable: $e'),
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 20),

              // Genre & Author breakdown
              LayoutBuilder(
                builder: (context, constraints) {
                  if (constraints.maxWidth > 800) {
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: genreAsync.when(
                            data: (genres) =>
                                GenrePieChart(genreData: genres),
                            loading: () =>
                                const _LoadingPlaceholder(height: 220),
                            error: (e, _) =>
                                _ErrorCard(message: 'Genres unavailable: $e'),
                          ),
                        ),
                        const SizedBox(width: 20),
                        Expanded(
                          child: authorAsync.when(
                            data: (authors) =>
                                AuthorAnalyticsCard(authorData: authors),
                            loading: () =>
                                const _LoadingPlaceholder(height: 220),
                            error: (e, _) => _ErrorCard(
                                message: 'Authors unavailable: $e'),
                          ),
                        ),
                      ],
                    );
                  }
                  return Column(
                    children: [
                      genreAsync.when(
                        data: (genres) => GenrePieChart(genreData: genres),
                        loading: () => const _LoadingPlaceholder(height: 220),
                        error: (e, _) =>
                            _ErrorCard(message: 'Genres unavailable: $e'),
                      ),
                      const SizedBox(height: 20),
                      authorAsync.when(
                        data: (authors) =>
                            AuthorAnalyticsCard(authorData: authors),
                        loading: () => const _LoadingPlaceholder(height: 220),
                        error: (e, _) =>
                            _ErrorCard(message: 'Authors unavailable: $e'),
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 32),
            ],
          ),
        ),
      ),
    );
  }
}

class _LoadingPlaceholder extends StatelessWidget {
  final double height;
  const _LoadingPlaceholder({required this.height});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE5DCF4)),
      ),
      child: const Center(
        child: SizedBox(
          width: 24,
          height: 24,
          child: CircularProgressIndicator(
              strokeWidth: 2.5, color: ClayColors.deepPurple),
        ),
      ),
    );
  }
}

class _ErrorCard extends StatelessWidget {
  final String message;
  final VoidCallback? onRetry;
  const _ErrorCard({required this.message, this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: ClayColors.coral.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          const Icon(Icons.info_outline, color: ClayColors.coral, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style:
                  const TextStyle(color: ClayColors.textMuted, fontSize: 12),
            ),
          ),
          if (onRetry != null)
            TextButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    );
  }
}
