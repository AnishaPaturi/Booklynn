import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:reading_sanctuary_app/features/analytics/application/analytics_providers.dart';
import 'package:reading_sanctuary_app/features/analytics/data/models/reading_goal.dart';
import 'package:reading_sanctuary_app/features/analytics/data/repositories/analytics_repository.dart';
import 'package:reading_sanctuary_app/features/authentication/data/models/auth_user.dart';
import 'package:reading_sanctuary_app/features/authentication/presentation/providers/auth_provider.dart';
import 'package:reading_sanctuary_app/features/bookshelf/data/repositories/bookshelf_repository.dart';
import 'package:reading_sanctuary_app/features/bookshelf/presentation/providers/bookshelf_provider.dart';
import 'package:reading_sanctuary_app/shared/services/book_repository.dart';
import 'package:reading_sanctuary_app/shared/services/providers.dart';
import '../authentication/auth_provider_test.dart' show FakeAuthApiService;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:reading_sanctuary_app/app/router.dart';
import 'package:reading_sanctuary_app/features/authentication/data/services/session_storage.dart';
import 'package:reading_sanctuary_app/features/onboarding/onboarding_screen.dart';
import 'package:reading_sanctuary_app/features/onboarding/reading_nook.dart';

class _Goals extends Fake implements AnalyticsRepository {
  ReadingGoalRequest? created;

  @override
  Future<List<ReadingGoalResponse>> getGoals({bool? activeOnly}) async => [];

  @override
  Future<ReadingGoalResponse> createGoal(ReadingGoalRequest request) async {
    created = request;
    return ReadingGoalResponse(
      id: 'goal-test',
      goalType: request.goalType,
      targetValue: request.targetValue,
      periodType: request.periodType,
      startDate: DateTime.parse(request.startDate),
      endDate: DateTime.parse(request.endDate),
      active: true,
      createdAt: DateTime.now(),
    );
  }
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  testWidgets('the app entry and old signup link open the new onboarding',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    late GoRouter router;
    await tester.pumpWidget(ProviderScope(
      overrides: [
        authSessionStorageProvider
            .overrideWithValue(InMemoryAuthSessionStorage()),
      ],
      child: Consumer(builder: (context, ref, _) {
        router = ref.watch(routerProvider);
        return MaterialApp.router(routerConfig: router);
      }),
    ));
    await tester.pumpAndSettle();
    expect(find.byType(OnboardingScreen), findsOneWidget);
    router.go('/signup?redirect=%2Flibrary');
    await tester.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.path, '/onboarding');
    expect(
        tester
            .widget<OnboardingScreen>(find.byType(OnboardingScreen))
            .redirectTo,
        '/library');
  });

  testWidgets('the shelf stays personalized through setup and back navigation',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(440, 940);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(const ProviderScope(
      child: MaterialApp(home: OnboardingScreen()),
    ));
    await tester.pumpAndSettle();

    Future<void> press(String label) async {
      final button = find.text(label);
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pumpAndSettle();
    }

    await press('Set up my shelf');
    await press('Start with an empty shelf');
    await tester.enterText(find.byType(TextField), 'Avery');
    await press('Continue');
    expect(find.textContaining('books a year'), findsOneWidget);
    await press('Continue');
    await press('Peach studio');
    await press('Continue');
    await press('Walnut');
    final preview = tester.widget<ReadingNook>(find.byType(ReadingNook));
    expect((preview.name, preview.room, preview.board), ('Avery', 1, 1));
    await press('Continue');
    await press('Fern');
    await tester.tap(find.byTooltip('Previous step'));
    await tester.pumpAndSettle();
    expect(tester.widget<ReadingNook>(find.byType(ReadingNook)).board, 1);
    await press('Continue');
    expect(tester.widget<ReadingNook>(find.byType(ReadingNook)).plant, 1);
    await press('Continue');
    await press('Skip for now');
    await press('Continue');
    await press('Continue');
    await press('Finish setup');
    expect(find.text('Keep your reading nook.'), findsOneWidget);
    expect(find.text('Avery'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('returning readers can sign in without starting setup',
      (tester) async {
    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (_, __) => const OnboardingScreen()),
      GoRoute(
          path: '/login',
          builder: (_, __) =>
              const Scaffold(body: Text('Existing account sign-in'))),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(
        ProviderScope(child: MaterialApp.router(routerConfig: router)));
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
    expect(find.text('Existing account sign-in'), findsOneWidget);
  });

  testWidgets('account creation saves the completed shelf, first book and goal',
      (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(440, 940);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    SharedPreferences.setMockInitialValues({});
    final books = MockBookRepository([]);
    final shelves = BookshelfRepository();
    final goals = _Goals();
    final auth = FakeAuthApiService()
      ..registerResult = const AuthUser(
        id: 'onboarding-reader',
        email: 'reader@example.com',
        token: 'onboarding-test-token',
        displayName: 'Avery',
      );
    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (_, __) => const OnboardingScreen()),
      GoRoute(
        path: '/bookshelf/:id',
        builder: (_, __) => const Scaffold(body: Text('Saved reading nook')),
      ),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        authApiServiceProvider.overrideWithValue(auth),
        authSessionStorageProvider
            .overrideWithValue(InMemoryAuthSessionStorage()),
        bookshelfRepositoryProvider.overrideWithValue(shelves),
        analyticsRepositoryProvider.overrideWithValue(goals),
        bookRepositoryProvider.overrideWithValue(books),
      ],
      child: MaterialApp.router(routerConfig: router),
    ));

    Future<void> press(String label) async {
      final target = find.text(label);
      await tester.ensureVisible(target);
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    await press('Set up my shelf');
    await press('Start with an empty shelf');
    await tester.enterText(find.byType(TextField), 'Avery');
    for (var i = 0; i < 5; i++) {
      await press('Continue');
    }
    await tester.enterText(find.byType(TextField).at(1), 'A Gentle Orbit');
    await tester.pumpAndSettle();
    await press('Keep this book');
    await press('Continue');
    await press('Continue');
    await press('Finish setup');
    await tester.enterText(
        find.widgetWithText(TextField, 'Email Address'), 'reader@example.com');
    await tester.enterText(
        find.widgetWithText(TextField, 'Password'), 'an-example-password');
    await tester.enterText(find.widgetWithText(TextField, 'Confirm Password'),
        'an-example-password');
    await tester.pumpAndSettle();
    await press('Sign Up');
    expect(find.text('Saved reading nook'), findsOneWidget);
    final savedShelf = await shelves.getShelves();
    expect(savedShelf.single.name, 'Avery’s reading nook');
    expect(savedShelf.single.bookIds, hasLength(1));
    expect(goals.created?.targetValue, 24);
    debugDefaultTargetPlatformOverride = null;
  });
}
