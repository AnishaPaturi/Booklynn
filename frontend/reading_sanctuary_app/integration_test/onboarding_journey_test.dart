import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:integration_test/integration_test.dart';
import 'package:reading_sanctuary_app/app/app.dart';
import 'package:reading_sanctuary_app/app/router.dart';
import 'package:reading_sanctuary_app/features/authentication/data/services/session_storage.dart';
import 'package:reading_sanctuary_app/features/authentication/presentation/providers/auth_provider.dart';
import 'package:reading_sanctuary_app/features/home/home_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _account = '17398174-7ea1-4b7b-bd26-e7df0c957466';
const _email = 'booklynn-onboarding@example.com';
const _password = 'fixture-only-password';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;

  testWidgets(
      'new reader walks Splash -> Landing -> Onboarding -> SignUp -> Home and signs back in',
      (tester) async {
    SharedPreferences.setMockInitialValues({});

    final backend = _EntryFlowBackend();
    await http.runWithClient(() async {
      await getAuthSessionStorage().clearSession();
      var container = ProviderContainer();

      Future<void> mount() async {
        await tester.pumpWidget(UncontrolledProviderScope(
          container: container,
          child: const ReadingSanctuaryApp(),
        ));
        await tester.pump();
      }

      // Router information can update before Navigator has rendered the
      // destination, especially with the live integration-test binding.
      // Wait for the real widget, with a bounded and descriptive failure.
      Future<void> waitForWidget(Finder finder, String description) async {
        for (var attempt = 0; attempt < 120; attempt++) {
          await tester.pump(const Duration(milliseconds: 100));
          if (finder.evaluate().isNotEmpty) {
            expect(finder, findsOneWidget, reason: description);
            return;
          }
        }
        fail('Timed out waiting for $description on '
            '${container.read(routerProvider).routeInformationProvider.value.uri.path}');
      }

      Future<void> reveal(Finder finder, String description) async {
        await waitForWidget(finder, description);
        // Allow route/card transitions to finish before scrolling or tapping.
        await tester.pump(const Duration(milliseconds: 350));
        await tester.ensureVisible(finder);
        await tester.pump(const Duration(milliseconds: 350));
        expect(finder.hitTestable(), findsOneWidget, reason: description);
      }

      Future<void> press(String text) async {
        final control = find.text(text);
        await reveal(control, 'button "$text"');
        await tester.tap(control);
        await tester.pump();
      }

      Future<void> enter(String label, String value) async {
        final field = find.byWidgetPredicate(
          (widget) => widget is TextField && widget.decoration?.hintText == label,
          description: 'text field "$label"',
        );
        await reveal(field, 'text field "$label"');
        await tester.enterText(field, value);
        await tester.pump();
      }

      Future<void> waitForPath(bool Function(String) isExpected) async {
        final router = container.read(routerProvider);
        for (var attempt = 0; attempt < 120; attempt++) {
          await tester.pump(const Duration(milliseconds: 150));
          if (isExpected(router.routeInformationProvider.value.uri.path)) {
            return;
          }
        }
        fail(
            'Unexpected route: ${router.routeInformationProvider.value.uri.path}');
      }

      try {
        await mount();
        await waitForPath((path) => path == '/landing');
        await press('Get Started');
        await waitForPath((path) => path == '/onboarding');

        // The current onboarding has 24 steps, not the old five screens.
        // Wait for the restored draft before moving through the real UI.
        await waitForWidget(find.text('Physical 2D/2.5D Bookshelves'),
            'initial onboarding content');
        for (var step = 1; step <= 24; step++) {
          await waitForWidget(find.textContaining('STEP $step OF 24 ·'),
              'onboarding step $step of 24');
          if (step == 1) {
            await press('Begin Sanctuary Setup');
          } else if (step < 24) {
            await press('Continue');
          } else {
            await press('Create Account');
          }
        }
        await waitForPath((path) => path == '/signup');

        await enter('Username', 'Avery');
        await enter('Email Address', _email);
        await enter('Password', _password);
        await enter('Confirm Password', _password);
        await press('Sign Up');
        await waitForPath((path) => path == '/home');
        await waitForWidget(find.byType(HomeScreen), 'authenticated home');
        expect(container.read(authNotifierProvider).isAuthenticated, isTrue);

        await container.read(authNotifierProvider.notifier).logout();
        await tester.pumpWidget(const SizedBox.shrink());
        container.dispose();
        container = ProviderContainer();
        await mount();

        await waitForPath((path) => path == '/landing');
        await press('Log In');
        await waitForPath((path) => path == '/login');
        await enter('Email or Username', _email);
        await enter('Password', _password);
        await press('Login');
        await waitForPath((path) => path == '/home');
        await waitForWidget(find.byType(HomeScreen), 'authenticated home');
        expect(container.read(authNotifierProvider).isAuthenticated, isTrue);

        expect(backend.registrationCount, 1);
        expect(backend.loginCount, 2);
      } finally {
        await container.read(authNotifierProvider.notifier).logout();
        await tester.pumpWidget(const SizedBox.shrink());
        container.dispose();
      }
    }, () => MockClient(backend.respond));
  });
}

class _EntryFlowBackend {
  int registrationCount = 0;
  int loginCount = 0;
  final session = const {
    'userId': _account,
    'email': _email,
    'displayName': 'Avery',
    'accessToken': 'test-onboarding-token',
  };

  Future<http.Response> respond(http.Request request) async {
    final method = request.method;
    final path = request.url.path;
    Map<String, dynamic> body() =>
        jsonDecode(request.body) as Map<String, dynamic>;
    http.Response reply(Object data, [int status = 200]) => http.Response(
          jsonEncode(data),
          status,
          headers: {'content-type': 'application/json'},
        );
    if (method == 'POST' && path == '/api/v1/users/register') {
      expect(body()['email'], _email);
      registrationCount++;
      return reply(session, 201);
    }
    if (method == 'POST' && path == '/api/v1/auth/login') {
      expect(body(), {'email': _email, 'password': _password});
      loginCount++;
      return reply(session);
    }
    if (request.headers['authorization'] != 'Bearer test-onboarding-token') {
      return reply({'detail': 'Unauthorized test session'}, 401);
    }
    if (path == '/api/v1/users/me') return reply(session);
    if (path == '/api/v1/books') return reply([]);
    if (path == '/api/v1/bookshelves') return reply([]);
    if (path == '/api/v1/analytics/goals') return reply([]);
    if (path.endsWith('/sync/devices') && method == 'POST') {
      return reply(
          {'id': '175aede7-27d0-4298-8cca-41c15debd682', ...body()}, 201);
    }
    if (path.endsWith('/sync/pull')) {
      return reply({'changes': [], 'nextCursor': 0, 'hasMore': false});
    }
    if (path.endsWith('/notifications/preferences')) {
      return reply(method == 'PUT' ? body() : {});
    }
    return reply({'detail': 'No fixture for $method $path'}, 404);
  }
}
