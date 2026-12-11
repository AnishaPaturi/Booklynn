import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:reading_sanctuary_app/app/router.dart';
import 'package:reading_sanctuary_app/core/rendering3d/sanctuary_backend.dart';
import 'package:reading_sanctuary_app/features/authentication/data/models/auth_user.dart';
import 'package:reading_sanctuary_app/features/authentication/data/services/session_storage.dart';
import 'package:reading_sanctuary_app/features/authentication/presentation/providers/auth_provider.dart';
import 'package:reading_sanctuary_app/features/authentication/presentation/screens/login_screen.dart';
import 'package:reading_sanctuary_app/features/authentication/presentation/screens/signup_screen.dart';
import 'package:reading_sanctuary_app/features/landing/presentation/screens/landing_screen.dart';
import 'package:reading_sanctuary_app/features/onboarding/onboarding_screen.dart';
import 'package:reading_sanctuary_app/features/text_to_speech/data/services/tts_service.dart';
import 'package:reading_sanctuary_app/features/text_to_speech/presentation/providers/tts_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth_provider_test.dart' show FakeAuthApiService;

class _SilentTtsService extends TtsService {
  @override
  Future<void> initialize() async {}

  @override
  Future<bool> refreshSystemEngine(
          {required double speechRate, required double pitch}) async =>
      false;

  @override
  Future<String?> identifySpeechLanguage(String text,
          {int minimumLength = 80}) async =>
      null;

  @override
  Future<List<Map<String, String>>> getVoices() async => [];

  @override
  Future<Map<String, String>?> getDefaultVoice() async => null;

  @override
  Future<void> updateMedia(String? title,
      {required bool playing,
      String? artwork,
      int? position,
      int? duration}) async {}

  @override
  Future<void> speak(String text) async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    dotenv.testLoad(
      fileInput:
          'GOOGLE_WEB_CLIENT_ID=mock-client-id\nGOOGLE_SERVER_CLIENT_ID=mock-client-id\n',
    );
  });

  setUp(() {
    Sanctuary3DRenderRuntime.forceFallbackInTests = true;
    SharedPreferences.setMockInitialValues({});
  });

  tearDown(() {
    Sanctuary3DRenderRuntime.forceFallbackInTests = false;
  });

  testWidgets('unauthenticated launch flows Splash -> Landing -> Onboarding -> SignUp <-> Login',
      (tester) async {
    tester.view.physicalSize = const Size(500, 1100);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    late GoRouter router;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authSessionStorageProvider
              .overrideWithValue(InMemoryAuthSessionStorage()),
        ],
        child: Consumer(builder: (context, ref, _) {
          router = ref.watch(routerProvider);
          return MaterialApp.router(routerConfig: router);
        }),
      ),
    );
    await tester.pumpAndSettle();

    expect(router.routeInformationProvider.value.uri.path, '/landing');
    expect(find.byType(LandingScreen), findsOneWidget);
    expect(find.text('Your books. Your world.\nYour reading sanctuary.'), findsOneWidget);

    await tester.tap(find.text('Get Started'));
    await tester.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.path, '/onboarding');
    expect(find.byType(OnboardingScreen), findsOneWidget);

    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.path, '/signup');
    expect(find.byType(SignUpScreen), findsOneWidget);

    await tester.tap(find.text('Login'));
    await tester.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.path, '/login');
    expect(find.byType(LoginScreen), findsOneWidget);

    await tester.tap(find.text('Sign Up'));
    await tester.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.path, '/signup');
  });

  testWidgets('authenticated session bypasses entry screens straight to /home',
      (tester) async {
    tester.view.physicalSize = const Size(500, 1100);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final storage = InMemoryAuthSessionStorage();
    await storage.saveSession(
      token: 'valid-jwt-token',
      user: const AuthUser(
        id: 'reader-1',
        email: 'reader@booklynn.app',
        displayName: 'Reader',
        token: 'valid-jwt-token',
      ),
    );
    final api = FakeAuthApiService();

    late GoRouter router;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authSessionStorageProvider.overrideWithValue(storage),
          authApiServiceProvider.overrideWithValue(api),
          ttsServiceProvider.overrideWithValue(_SilentTtsService()),
        ],
        child: Consumer(builder: (context, ref, _) {
          router = ref.watch(routerProvider);
          return MaterialApp.router(routerConfig: router);
        }),
      ),
    );
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      if (router.routeInformationProvider.value.uri.path == '/home') break;
    }

    expect(router.routeInformationProvider.value.uri.path, '/home');
    expect(find.byType(LandingScreen), findsNothing);
    expect(find.byType(OnboardingScreen), findsNothing);
  });

  testWidgets('protected deep link redirects to login and returns to target after login',
      (tester) async {
    tester.view.physicalSize = const Size(500, 1100);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final api = FakeAuthApiService()
      ..loginResult = const AuthUser(
        id: 'reader-1',
        email: 'reader@booklynn.app',
        token: 'jwt-1',
        displayName: 'Reader',
      );
    late GoRouter router;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authSessionStorageProvider
              .overrideWithValue(InMemoryAuthSessionStorage()),
          authApiServiceProvider.overrideWithValue(api),
          ttsServiceProvider.overrideWithValue(_SilentTtsService()),
        ],
        child: Consumer(builder: (context, ref, _) {
          router = ref.watch(routerProvider);
          return MaterialApp.router(routerConfig: router);
        }),
      ),
    );
    await tester.pumpAndSettle();

    router.go('/library');
    await tester.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.path, '/login');
    expect(
      router.routeInformationProvider.value.uri.queryParameters['redirect'],
      '/library',
    );

    await tester.enterText(
        find.widgetWithText(TextField, 'Email or Username'), 'reader@booklynn.app');
    await tester.enterText(
        find.widgetWithText(TextField, 'Password'), 'secret-pass');
    await tester.tap(find.text('Login'));
    await tester.pumpAndSettle();

    expect(router.routeInformationProvider.value.uri.path, '/library');
  });

  testWidgets('duplicate login taps do not send concurrent requests',
      (tester) async {
    tester.view.physicalSize = const Size(500, 1100);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final completer = Completer<AuthUser>();
    var loginRequests = 0;
    final slowApi = _DelayedAuthApi(() {
      loginRequests++;
      return completer.future;
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authSessionStorageProvider
              .overrideWithValue(InMemoryAuthSessionStorage()),
          authApiServiceProvider.overrideWithValue(slowApi),
        ],
        child: const MaterialApp(home: LoginScreen()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
        find.widgetWithText(TextField, 'Email or Username'), 'reader@booklynn.app');
    await tester.enterText(
        find.widgetWithText(TextField, 'Password'), 'secret-pass');

    await tester.tap(find.text('Login'));
    await tester.pump();
    await tester.tap(find.byType(LoginScreen));
    await tester.pump();

    expect(loginRequests, 1);

    completer.complete(
      const AuthUser(
        id: 'reader-1',
        email: 'reader@booklynn.app',
        token: 'jwt-1',
      ),
    );
    await tester.pumpAndSettle();
  });
}

class _DelayedAuthApi extends FakeAuthApiService {
  _DelayedAuthApi(this._onLogin);
  final Future<AuthUser> Function() _onLogin;

  @override
  Future<AuthUser> login({required String email, required String password}) =>
      _onLogin();
}
