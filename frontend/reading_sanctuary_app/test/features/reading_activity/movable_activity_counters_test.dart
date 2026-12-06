import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:reading_sanctuary_app/features/reading_activity/activity_store.dart';
import 'package:reading_sanctuary_app/features/reading_activity/movable_activity_counters.dart';
import 'package:reading_sanctuary_app/features/reading_activity/reading_activity_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _TestStore implements ReadingActivityStore {
  @override
  Stream<void> get changes => const Stream<void>.empty();

  @override
  Future<List<Map<String, Object?>>> between(
      DateTime first, DateTime last) async {
    return [
      {'kind': 'PDF'},
      {'kind': 'EPUB'},
      {'kind': 'CHAPTER'},
    ];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets(
      'counters start centered, drag together, and restore after remount',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final router = GoRouter(routes: [
      GoRoute(
        path: '/',
        builder: (_, __) => const Scaffold(body: MovableActivityCounters()),
      ),
      GoRoute(
        path: '/reading-activity',
        builder: (_, __) => const Scaffold(body: Text('Stats destination')),
      ),
    ]);
    addTearDown(router.dispose);

    Widget app() => ProviderScope(
          overrides: [readingActivityProvider.overrideWithValue(_TestStore())],
          child: MaterialApp.router(routerConfig: router),
        );

    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    final counters = find.byType(FloatingActivityCounters);
    final original = tester.getRect(counters);
    expect(original.center.dx, closeTo(400, 0.1));
    expect(original.top, closeTo(6, 0.1));

    await tester.drag(
        find.byIcon(Icons.menu_book_rounded), const Offset(90, 140));
    await tester.pumpAndSettle();
    final moved = tester.getRect(counters);
    expect(moved.left, greaterThan(original.left + 50));
    expect(moved.top, greaterThan(original.top + 90));

    await tester.tap(find.byIcon(Icons.headphones_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Stats destination'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    router.go('/');
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(counters), moved.topLeft);
  });
}
