import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:reading_sanctuary_app/app/theme/app_theme.dart';
import 'package:reading_sanctuary_app/core/design/booklynn_tokens.dart';
import 'package:reading_sanctuary_app/core/network/api_client.dart';
import 'package:reading_sanctuary_app/core/rendering3d/sanctuary_viewport.dart';
import 'package:reading_sanctuary_app/features/authentication/data/services/auth_api_service.dart';
import 'package:reading_sanctuary_app/features/authentication/presentation/screens/login_screen.dart';
import 'package:reading_sanctuary_app/features/authentication/presentation/screens/signup_screen.dart';
import 'package:reading_sanctuary_app/features/authentication/presentation/widgets/forgot_password_dialog.dart';

Widget _buildTestApp(Widget child, {ThemeData? theme}) {
  return ProviderScope(
    child: MaterialApp(
      theme: theme ?? AppTheme.parchment(),
      home: child,
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    dotenv.testLoad(
      fileInput:
          'GOOGLE_WEB_CLIENT_ID=mock-client-id\nGOOGLE_SERVER_CLIENT_ID=mock-client-id\n',
    );
  });

  group('LoginScreen Tests', () {
    testWidgets('renders lightweight native UI without 3D viewport',
        (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(_buildTestApp(const LoginScreen()));
      await tester.pumpAndSettle();

      expect(find.byType(SanctuaryViewport), findsNothing);
      expect(find.text('Welcome back'), findsOneWidget);
      expect(find.text('Email or Username'), findsOneWidget);
      expect(find.text('Password'), findsOneWidget);
      expect(find.text('Forgot Password?'), findsOneWidget);
      expect(find.text('Login'), findsOneWidget);
      expect(find.text('or continue with'), findsOneWidget);
      expect(find.text("Don't have an account? "), findsOneWidget);
      expect(find.text('Sign Up'), findsOneWidget);

      expect(find.byTooltip('Continue with Google'), findsOneWidget);
      expect(find.byTooltip('Continue with Apple'), findsNothing);
      expect(find.byTooltip('Continue with Facebook'), findsNothing);

      final emailField = tester.widget<TextField>(
          find.widgetWithText(TextField, 'Email or Username'));
      final passwordField =
          tester.widget<TextField>(find.widgetWithText(TextField, 'Password'));
      expect(emailField.decoration?.fillColor, const Color(0xFFFAF8FF));
      expect(passwordField.decoration?.fillColor, const Color(0xFFFAF8FF));
    });

    testWidgets('adapts cleanly to Booklynn dark theme tokens', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        _buildTestApp(const LoginScreen(), theme: AppTheme.dark()),
      );
      await tester.pumpAndSettle();

      final emailField = tester.widget<TextField>(
          find.widgetWithText(TextField, 'Email or Username'));
      expect(
        emailField.decoration?.fillColor,
        BooklynnDarkPalette.instance.surface,
      );
    });

    testWidgets('shows session expired banner when sessionExpired is true',
        (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        _buildTestApp(const LoginScreen(sessionExpired: true)),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Your session has expired. Please sign in again.'),
        findsOneWidget,
      );
    });

    testWidgets('shows validation errors when fields are empty',
        (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(_buildTestApp(const LoginScreen()));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Login'));
      await tester.pumpAndSettle();

      expect(find.text('Please enter your email or username'), findsOneWidget);
      expect(find.text('Please enter your password'), findsOneWidget);
    });

    testWidgets('tapping Forgot Password opens dialog', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(_buildTestApp(const LoginScreen()));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Forgot Password?'));
      await tester.pumpAndSettle();

      expect(find.text('Reset Password'), findsOneWidget);
      expect(find.text('Set new password'), findsOneWidget);
    });
  });

  group('SignUpScreen Tests', () {
    testWidgets('renders lightweight native UI without 3D viewport',
        (tester) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(_buildTestApp(const SignUpScreen()));
      await tester.pumpAndSettle();

      expect(find.byType(SanctuaryViewport), findsNothing);
      expect(find.text('Create your sanctuary'), findsOneWidget);
      expect(find.text('Username'), findsOneWidget);
      expect(find.text('Email Address'), findsOneWidget);
      expect(find.text('Password'), findsOneWidget);
      expect(find.text('Confirm Password'), findsOneWidget);
      expect(find.text('Gender'), findsOneWidget);
      expect(find.text('Male'), findsOneWidget);
      expect(find.text('Female'), findsOneWidget);
      expect(find.byType(Radio<String>), findsNWidgets(2));
      expect(find.text('Sign Up'), findsOneWidget);
      expect(find.text('Already have an account? '), findsOneWidget);
      expect(find.text('Login'), findsOneWidget);
    });

    testWidgets('renders and toggles gender radio buttons on signup',
        (tester) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(_buildTestApp(const SignUpScreen()));
      await tester.pumpAndSettle();

      final initialGroup = tester.widget<RadioGroup<String>>(
        find.byType(RadioGroup<String>),
      );
      expect(initialGroup.groupValue, isNull);

      await tester.tap(find.text('Male'));
      await tester.pumpAndSettle();

      final maleSelected = tester.widget<RadioGroup<String>>(
        find.byType(RadioGroup<String>),
      );
      expect(maleSelected.groupValue, 'male');

      await tester.tap(find.text('Female'));
      await tester.pumpAndSettle();

      final femaleSelected = tester.widget<RadioGroup<String>>(
        find.byType(RadioGroup<String>),
      );
      expect(femaleSelected.groupValue, 'female');
    });

    testWidgets('validates password mismatch and email format on signup',
        (tester) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(_buildTestApp(const SignUpScreen()));
      await tester.pumpAndSettle();

      await tester.enterText(
          find.widgetWithText(TextField, 'Username'), 'testuser');
      await tester.enterText(
          find.widgetWithText(TextField, 'Email Address'), 'invalid-email');
      await tester.enterText(
          find.widgetWithText(TextField, 'Password'), 'password123');
      await tester.enterText(
          find.widgetWithText(TextField, 'Confirm Password'), 'mismatch456');

      await tester.tap(find.text('Sign Up'));
      await tester.pumpAndSettle();

      expect(find.text('Please enter a valid email address'), findsOneWidget);
      expect(find.text('Passwords do not match'), findsOneWidget);
    });
  });

  group('ForgotPasswordDialog Tests', () {
    testWidgets('resets password with the saved code and no email',
        (tester) async {
      final code = List.filled(43, 'a').join();
      final client = MockClient((request) async {
        expect(request.url.path, '/auth/recover');
        expect(jsonDecode(request.body),
            {'code': code, 'password': 'new-book-password'});
        return http.Response('{"email":"reader@example.test"}', 200);
      });
      addTearDown(client.close);
      final api = AuthApiService(
        apiClient: ApiClient(
          client: client,
          tokenProvider: () => null,
          baseUrl: 'https://booklynn.example',
        ),
      );
      await tester.pumpWidget(_buildTestApp(
        Scaffold(body: ForgotPasswordDialog(api: api)),
      ));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).at(0), code);
      await tester.enterText(
          find.byType(TextFormField).at(1), 'new-book-password');
      await tester.enterText(
          find.byType(TextFormField).at(2), 'new-book-password');
      await tester.tap(find.text('Set new password'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Password updated'), findsOneWidget);
      expect(find.text('Back to Login'), findsOneWidget);
    });
  });
}
