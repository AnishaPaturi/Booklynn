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
import 'package:reading_sanctuary_app/core/account_preferences.dart';
import 'package:reading_sanctuary_app/features/analytics/application/analytics_providers.dart';
import 'package:reading_sanctuary_app/features/analytics/data/models/reading_goal.dart';
import 'package:reading_sanctuary_app/features/authentication/data/services/session_storage.dart';
import 'package:reading_sanctuary_app/features/authentication/presentation/providers/auth_provider.dart';
import 'package:reading_sanctuary_app/features/bookshelf/presentation/providers/bookshelf_provider.dart';
import 'package:reading_sanctuary_app/features/onboarding/onboarding_screen.dart';
import 'package:reading_sanctuary_app/shared/services/providers.dart';

const _account = '17398174-7ea1-4b7b-bd26-e7df0c957466';
const _book = '6608d69d-563d-48fb-b22d-fa3e4488a6c7';
const _email = 'booklynn-onboarding@example.com';
const _password = 'fixture-only-password';
const _title = 'The Quiet Observatory';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;

  testWidgets('new reader saves a shelf and goal and can sign back in',
      (tester) async {
    final backend = _OnboardingBackend();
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

      final scroll = find.byType(Scrollable).first;

      Future<void> press(String text) async {
        final control = find.text(text).first;
        if (control.evaluate().isEmpty) {
          await tester.scrollUntilVisible(control, 150, scrollable: scroll);
        }
        await tester.ensureVisible(control);
        await tester.tap(control);
        await tester.pumpAndSettle();
      }

      Future<void> enter(String label, String value) async {
        final field = find.widgetWithText(TextField, label).first;
        if (field.evaluate().isEmpty) {
          await tester.scrollUntilVisible(field, 150, scrollable: scroll);
        }
        await tester.ensureVisible(field);
        await tester.enterText(field, value);
        await tester.pumpAndSettle();
      }

      Future<void> waitForPath(bool Function(String) isExpected) async {
        final router = container.read(routerProvider);
        for (var attempt = 0; attempt < 120; attempt++) {
          if (isExpected(router.routeInformationProvider.value.uri.path)) {
            return;
          }
          await tester.pump(const Duration(milliseconds: 150));
        }
        fail(
            'Unexpected route: ${router.routeInformationProvider.value.uri.path}');
      }

      try {
        await mount();
        await waitForPath((path) => path == '/onboarding');
        await press('Set up my shelf');
        await press('Start with an empty shelf');
        await enter('Your first name', 'Avery');
        for (var step = 0; step < 5; step++) {
          await press('Continue');
        }
        await enter('Book title', _title);
        await enter('Author (optional)', 'Rowan Bell');
        await press('Keep this book');
        await press('Continue');
        await press('Continue');
        await press('Finish setup');
        await enter('Email Address', _email);
        await enter('Password', _password);
        await enter('Confirm Password', _password);
        await press('Sign Up');
        await waitForPath((path) => path.startsWith('/bookshelf/'));

        final firstRepo = container.read(bookshelfRepositoryProvider);
        final shelf = (await firstRepo.getShelves()).single;
        expect(shelf.name, contains('Avery'));
        expect(shelf.bookIds, hasLength(1));
        final prefs = await AccountPreferences.forAccount(_account);
        final personalStyle = prefs.getString('booklynn.nook.${shelf.id}');
        expect(personalStyle, isNotNull);
        expect(jsonDecode(personalStyle!)['weekly'], 4);
        final annual =
            (await container.read(analyticsRepositoryProvider).getGoals())
                .single;
        expect(annual.periodType, GoalPeriod.YEARLY);
        expect(annual.targetValue, 24);
        expect(annual.active, isTrue);

        await container.read(authNotifierProvider.notifier).logout();
        await tester.pumpWidget(const SizedBox.shrink());
        container.dispose();
        container = ProviderContainer();
        await mount();
        await waitForPath((path) => path == '/onboarding');
        await press('Sign in');
        await enter('Email Address', _email);
        await enter('Password', _password);
        await press('Login');
        await waitForPath((path) => path == '/home');
        expect(find.byType(OnboardingScreen), findsNothing);

        final existingShelf =
            (await container.read(bookshelfRepositoryProvider).getShelves())
                .single;
        expect(existingShelf.id, shelf.id);
        final library = await container.read(bookRepositoryProvider).getBooks();
        expect(
          library.any((book) =>
              existingShelf.bookIds.contains(book.id) && book.title == _title),
          isTrue,
        );
        expect(
            (await container.read(analyticsRepositoryProvider).getGoals())
                .single
                .targetValue,
            24);
        expect(backend.registrationCount, 1);
        expect(backend.loginCount, 2);

        // Use the UI route so the saved preview is checked after a fresh login.
        container.read(routerProvider).go('/bookshelf/${existingShelf.id}');
        await tester.pumpAndSettle();
        expect(find.textContaining('Avery'), findsWidgets);
      } finally {
        await container.read(authNotifierProvider.notifier).logout();
        await tester.pumpWidget(const SizedBox.shrink());
        container.dispose();
      }
    }, () => MockClient(backend.respond));
  });
}

class _OnboardingBackend {
  int registrationCount = 0;
  int loginCount = 0;
  Map<String, dynamic>? book;
  Map<String, dynamic>? goal;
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
    if (path == '/api/v1/books') {
      if (method == 'POST') {
        book = {'id': _book, ...body(), 'files': []};
        return reply(book!, 201);
      }
      return reply([if (book != null) book]);
    }
    if (path == '/api/v1/books/$_book/reading') {
      if (method == 'PATCH') return reply(body());
      return reply({'status': 'WANT_TO_READ', 'currentPage': 0});
    }
    if (path == '/api/v1/books/$_book/files') return reply([]);
    if (path == '/api/v1/analytics/goals') {
      if (method == 'POST') {
        goal = {
          'id': 'onboarding-goal',
          ...body(),
          'isActive': true,
          'createdAt': DateTime.now().toIso8601String()
        };
        return reply(goal!, 201);
      }
      return reply([if (goal != null) goal]);
    }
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
