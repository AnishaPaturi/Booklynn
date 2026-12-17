import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:reading_sanctuary_app/features/authentication/presentation/screens/signup_screen.dart';
import 'package:reading_sanctuary_app/features/onboarding/onboarding_preferences.dart';
import 'package:reading_sanctuary_app/features/onboarding/onboarding_screen.dart';
import 'package:reading_sanctuary_app/features/profile/presentation/widgets/html_avatar_selector.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets(
      'advances through all 24 onboarding steps, embeds HTML avatar selector at step 20, and persists draft',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(440, 960);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: OnboardingScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('STEP 1 OF 24'), findsOneWidget);
    expect(find.text("Let's create your reading sanctuary"), findsOneWidget);

    await tester.tap(find.text('Begin Sanctuary Setup'));
    await tester.pumpAndSettle();
    expect(find.textContaining('STEP 2 OF 24'), findsOneWidget);

    await tester.tap(find.text('Previous'));
    await tester.pumpAndSettle();
    expect(find.textContaining('STEP 1 OF 24'), findsOneWidget);

    await tester.tap(find.text('Begin Sanctuary Setup'));
    await tester.pumpAndSettle();

    for (var step = 2; step < 20; step++) {
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
    }

    expect(find.textContaining('STEP 20 OF 24'), findsOneWidget);
    expect(find.byType(HtmlAvatarSelectorWidget), findsOneWidget);

    // Confirm or continue to Step 24
    for (var step = 20; step < 24; step++) {
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
    }

    expect(find.textContaining('STEP 24 OF 24'), findsOneWidget);
    expect(find.text('Create Account'), findsOneWidget);
    expect(find.text('I already have an account · Log In'), findsOneWidget);

    final draft = await OnboardingPreferences.loadDraft();
    expect(draft?.stepIndex, 23);
  });

  testWidgets('skipping onboarding persists completion and routes to signup',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(440, 960);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    final router = GoRouter(
      initialLocation: '/onboarding?redirect=%2Flibrary',
      routes: [
        GoRoute(
          path: '/onboarding',
          builder: (_, s) => OnboardingScreen(
            redirectTo: s.uri.queryParameters['redirect'],
          ),
        ),
        GoRoute(
          path: '/signup',
          builder: (_, s) => Scaffold(
            body: Text('Signup:${s.uri.queryParameters['redirect']}'),
          ),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(child: MaterialApp.router(routerConfig: router)),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();

    expect(find.text('Signup:/library'), findsOneWidget);
    expect(await OnboardingPreferences.hasCompletedOnboarding(), isTrue);
  });

  testWidgets('final onboarding step navigates cleanly to login with redirect',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(440, 960);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    await OnboardingPreferences.saveDraft(
      const OnboardingDraft(stepIndex: 23, displayName: 'BooklynnReader'),
    );

    final router = GoRouter(
      initialLocation: '/onboarding?redirect=%2Fbookshelves',
      routes: [
        GoRoute(
          path: '/onboarding',
          builder: (_, s) => OnboardingScreen(
            redirectTo: s.uri.queryParameters['redirect'],
          ),
        ),
        GoRoute(
          path: '/login',
          builder: (_, s) => Scaffold(
            body: Text('Login:${s.uri.queryParameters['redirect']}'),
          ),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(child: MaterialApp.router(routerConfig: router)),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('STEP 24 OF 24'), findsOneWidget);
    await tester.tap(find.text('I already have an account · Log In'));
    await tester.pumpAndSettle();

    expect(find.text('Login:/bookshelves'), findsOneWidget);
    expect(await OnboardingPreferences.hasCompletedOnboarding(), isTrue);
  });

  testWidgets('SignUpScreen pre-populates handle and goal summary from onboarding draft',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(440, 960);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    await OnboardingPreferences.saveDraft(
      const OnboardingDraft(
        stepIndex: 23,
        handle: 'anisha_sanctuary',
        annualGoal: 40,
        timber: 'Oak',
      ),
    );

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: SignUpScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('anisha_sanctuary'), findsOneWidget);
    expect(
      find.text('Sanctuary ready · 40 books/yr · Oak shelf'),
      findsOneWidget,
    );
  });
}
