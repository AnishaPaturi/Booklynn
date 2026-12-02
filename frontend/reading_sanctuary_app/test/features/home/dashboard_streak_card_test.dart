import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:reading_sanctuary_app/features/analytics/application/analytics_providers.dart';
import 'package:reading_sanctuary_app/features/analytics/data/models/reading_streak.dart';
import 'package:reading_sanctuary_app/features/home/presentation/widgets/dashboard_streak_card.dart';

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  for (final counted in [false, true]) {
    testWidgets('shows automatic visit status when counted is $counted',
        (tester) async {
      await tester.pumpWidget(ProviderScope(
        overrides: [
          readingStreakProvider.overrideWith((ref) async => StreakResponse(
                currentStreakDays: counted ? 2 : 0,
                longestStreakDays: 2,
                activeDatesThisYear: const [],
                totalActiveDaysThisYear: counted ? 2 : 0,
                isTodayComplete: counted,
              )),
        ],
        child: const MaterialApp(
          home: Scaffold(body: DashboardStreakCard()),
        ),
      ));
      await tester.pumpAndSettle();

      expect(find.text('Mark Today Complete'), findsNothing);
      expect(
        find.text(counted
            ? 'You kept your streak going!'
            : 'Your streak updates when you open Booklynn.'),
        findsOneWidget,
      );
    });
  }
}
