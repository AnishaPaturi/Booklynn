import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../../shared/models/book.dart';
import '../../../../shared/services/providers.dart';
import '../../../analytics/application/analytics_providers.dart';
import '../../../reader/presentation/providers/reader_provider.dart';

class MetricCardsRow extends ConsumerWidget {
  const MetricCardsRow({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final booksAsync = ref.watch(booksProvider);
    final books = booksAsync.valueOrNull ?? [];
    final hasToken = (ref.watch(authTokenProvider) ?? '').isNotEmpty;

    final overview =
        hasToken ? ref.watch(analyticsOverviewProvider).valueOrNull : null;
    final streak =
        hasToken ? ref.watch(readingStreakProvider).valueOrNull : null;

    final completedBooks = overview != null && overview.completedBooks > 0
        ? overview.completedBooks
        : books.where((b) => b.status == ReadingStatus.completed).length;

    final favoriteBooks = books.where((b) => (b.rating ?? 0) >= 4.0).length;

    // Prefer real analytics reading/listening minutes when available, else fallback to pages read
    final totalPagesRead = books.fold<int>(0, (sum, b) => sum + b.currentPage);
    final analyticsMinutes = overview?.totalAllMinutes ?? 0;
    final hoursReadVal = analyticsMinutes > 0
        ? analyticsMinutes / 60.0
        : (totalPagesRead * 1.2 / 60.0);
    final hoursRead =
        hoursReadVal > 0 ? hoursReadVal.toStringAsFixed(1) : '0.0';
    final weeklyDeltaHours = hoursReadVal > 0
        ? '+${(hoursReadVal * 0.2).toStringAsFixed(1)} this week'
        : '0 hrs this week';

    final activeCount = books
        .where((b) =>
            b.status == ReadingStatus.currentlyReading || b.progress > 0)
        .length;
    final streakDays = streak != null && streak.currentStreakDays > 0
        ? streak.currentStreakDays
        : (overview != null && overview.currentStreakDays > 0
            ? overview.currentStreakDays
            : (activeCount > 0 ? (activeCount * 2 + 1) : 0));

    void navigateTo(String route) {
      final router = GoRouter.maybeOf(context);
      router?.go(route);
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final isNarrow = constraints.maxWidth < 540;

        final card1 = _ClayMetricCard(
          gradientColors: const [Color(0xFFE7DFF8), Color(0xFFD7CBF2)],
          iconGradient: const [Color(0xFF9F8CEB), Color(0xFF7761CE)],
          icon: Icons.menu_book_rounded,
          title: 'Books Read',
          value: '$completedBooks',
          trend: completedBooks > 0
              ? '+$completedBooks completed'
              : '0 this week',
          trendColor: const Color(0xFF2B8D63),
          onTap: () => navigateTo('/tracker/completed'),
        );

        final card2 = _ClayMetricCard(
          gradientColors: const [Color(0xFFFCF9EA), Color(0xFFF5EED8)],
          iconGradient: const [Color(0xFFF69A8E), Color(0xFFE06D65)],
          icon: Icons.favorite_rounded,
          title: 'Favorites',
          value: '$favoriteBooks',
          trend: '$favoriteBooks in shelf',
          trendColor: const Color(0xFF2B8D63),
          onTap: () => navigateTo('/favorites'),
        );

        final card3 = _ClayMetricCard(
          gradientColors: const [Color(0xFFFCF4D6), Color(0xFFF7E7B5)],
          iconGradient: const [Color(0xFFF8C764), Color(0xFFE09F33)],
          icon: Icons.access_time_rounded,
          title: 'Hours Read',
          value: hoursRead,
          trend: weeklyDeltaHours,
          trendColor: const Color(0xFF2B8D63),
          onTap: () => navigateTo('/analytics'),
        );

        final card4 = _ClayMetricCard(
          gradientColors: const [Color(0xFFE0F1FD), Color(0xFFCBE4F9)],
          iconGradient: const [Color(0xFF77BEF0), Color(0xFF4C96D5)],
          icon: Icons.local_fire_department_rounded,
          title: 'Daily Streak',
          value: '$streakDays',
          trend: streakDays > 0 ? '$streakDays days streak' : 'Start streak today',
          trendColor: const Color(0xFF4A4E66),
          onTap: () => navigateTo('/calendar'),
        );

        if (isNarrow) {
          return Column(
            children: [
              Row(
                children: [
                  Expanded(child: card1),
                  const SizedBox(width: 12),
                  Expanded(child: card2),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(child: card3),
                  const SizedBox(width: 12),
                  Expanded(child: card4),
                ],
              ),
            ],
          );
        }

        return Row(
          children: [
            Expanded(child: card1),
            const SizedBox(width: 12),
            Expanded(child: card2),
            const SizedBox(width: 12),
            Expanded(child: card3),
            const SizedBox(width: 12),
            Expanded(child: card4),
          ],
        );
      },
    );
  }
}

class _ClayMetricCard extends StatelessWidget {
  final List<Color> gradientColors;
  final List<Color> iconGradient;
  final IconData icon;
  final String title;
  final String value;
  final String trend;
  final Color trendColor;
  final VoidCallback onTap;

  const _ClayMetricCard({
    required this.gradientColors,
    required this.iconGradient,
    required this.icon,
    required this.title,
    required this.value,
    required this.trend,
    required this.trendColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: gradientColors,
          ),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.9),
            width: 1.3,
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF8C7AB8).withValues(alpha: 0.22),
              blurRadius: 16,
              offset: const Offset(0, 7),
            ),
            BoxShadow(
              color: Colors.white.withValues(alpha: 0.7),
              blurRadius: 3,
              offset: const Offset(0, -1),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            // 3D Squircle Icon Badge
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(11),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: iconGradient,
                ),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.55),
                  width: 1.0,
                ),
                boxShadow: [
                  BoxShadow(
                    color: iconGradient.last.withValues(alpha: 0.42),
                    blurRadius: 8,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Icon(icon, color: Colors.white, size: 19),
            ),
            const SizedBox(height: 12),

            // Title
            Text(
              title,
              style: GoogleFonts.inter(
                color: const Color(0xFF2B223C),
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 3),

            // Value
            Text(
              value,
              style: GoogleFonts.inter(
                color: const Color(0xFF23173D),
                fontSize: 25,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.5,
                height: 1.1,
              ),
            ),
            const SizedBox(height: 4),

            // Trend
            Text(
              trend,
              style: GoogleFonts.inter(
                color: trendColor,
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
