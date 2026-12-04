import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reading_sanctuary_app/features/analytics/application/analytics_providers.dart';
import 'package:reading_sanctuary_app/features/analytics/data/models/yearly_wrap_up.dart';
import 'package:reading_sanctuary_app/features/analytics/presentation/screens/yearly_wrap_up_screen.dart';

void main() {
  testWidgets('Wrapped shows server totals and advances to recorded time',
      (tester) async {
    final report = YearlyWrapUpResponse.fromJson({
      'year': 2026,
      'totalCompletedBooks': 7,
      'totalReadingMinutes': 125,
      'longestStreak': 3,
      'activeReadingDays': 5,
    });
    await tester.pumpWidget(ProviderScope(
      overrides: [
        wrappedReportProvider((year: 2026, month: null))
            .overrideWith((ref) async => report),
      ],
      child: const MaterialApp(home: YearlyWrapUpScreen(year: 2026)),
    ));

    await tester.pumpAndSettle();
    expect(find.text('7 books finished · 5 active days'), findsOneWidget);
    await tester.tap(find.byTooltip('Next story'));
    await tester.pumpAndSettle();
    expect(find.text('2h 5m'), findsOneWidget);
    expect(find.text('Copy recap'), findsOneWidget);
  });
}
