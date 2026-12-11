import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:reading_sanctuary_app/core/rendering3d/sanctuary_backend.dart';
import 'package:reading_sanctuary_app/features/onboarding/onboarding_preferences.dart';
import 'package:reading_sanctuary_app/features/onboarding/onboarding_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  setUp(() {
    Sanctuary3DRenderRuntime.forceFallbackInTests = true;
    SharedPreferences.setMockInitialValues({});
  });

  tearDown(() {
    Sanctuary3DRenderRuntime.forceFallbackInTests = false;
  });

  testWidgets('advances through all 5 onboarding scenes and supports back step',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(440, 940);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: OnboardingScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Your personal library'), findsOneWidget);

    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Your reading experience'), findsOneWidget);

    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Listen to your books'), findsOneWidget);

    await tester.tap(find.text('Previous'));
    await tester.pumpAndSettle();
    expect(find.text('Your reading experience'), findsOneWidget);

    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Watch your journey grow'), findsOneWidget);

    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Enter your reading sanctuary'), findsOneWidget);
    expect(find.text('Create Account'), findsOneWidget);
    expect(find.text('I already have an account · Log In'), findsOneWidget);
  });

  testWidgets('skipping onboarding persists completion and routes to signup',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(440, 940);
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
    tester.view.physicalSize = const Size(440, 940);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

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

    for (var i = 0; i < 4; i++) {
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('I already have an account · Log In'));
    await tester.pumpAndSettle();

    expect(find.text('Login:/bookshelves'), findsOneWidget);
    expect(await OnboardingPreferences.hasCompletedOnboarding(), isTrue);
  });
}
