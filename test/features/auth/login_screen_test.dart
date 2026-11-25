import 'dart:async';

import 'package:blood_connect/features/auth/data/auth_service.dart';
import 'package:blood_connect/features/auth/presentation/login_screen.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Sign-in (Chapter 3, PB-01): email/password and Google Sign-In.
class _FakeAuth extends AuthService {
  final logins = <(String, String)>[];
  Object? loginError;
  Completer<UserCredential>? pendingLogin;
  bool googleCancels = true;

  @override
  Future<UserCredential> login({
    required String email,
    required String password,
  }) {
    logins.add((email, password));
    if (loginError != null) return Future.error(loginError!);
    return (pendingLogin ??= Completer<UserCredential>()).future;
  }

  @override
  Future<UserCredential?> signInWithGoogle() async =>
      googleCancels ? null : throw FirebaseAuthException(code: 'user-disabled');
}

void main() {
  group('AuthService.getErrorMessage', () {
    String msg(String code) =>
        AuthService.getErrorMessage(FirebaseAuthException(code: code));

    test('maps Firebase codes to user-facing messages', () {
      expect(msg('invalid-email'), 'Please enter a valid email address.');
      expect(msg('wrong-password'), 'Invalid email or password.');
      expect(msg('invalid-credential'), 'Invalid email or password.');
      expect(msg('user-disabled'), contains('disabled'));
      expect(msg('too-many-requests'), contains('Too many attempts'));
      expect(msg('network-request-failed'), contains('Network error'));
    });

    test('falls back to the exception message, then a generic one', () {
      expect(
        AuthService.getErrorMessage(
          FirebaseAuthException(code: 'other', message: 'Custom'),
        ),
        'Custom',
      );
      expect(msg('other'), 'Authentication failed. Please try again.');
    });
  });

  group('LoginScreen', () {
    late _FakeAuth auth;

    Future<void> pump(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1200, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      auth = _FakeAuth();
      await tester.pumpWidget(
        MaterialApp(home: LoginScreen(authService: auth)),
      );
    }

    Finder field(String label) => find.widgetWithText(TextFormField, label);
    Finder loginButton() => find.widgetWithText(ElevatedButton, 'Login');

    testWidgets('empty form shows required-field errors and does not log in', (
      tester,
    ) async {
      await pump(tester);
      await tester.tap(loginButton());
      await tester.pump();

      expect(find.text('Email address is required'), findsOneWidget);
      expect(find.text('Password is required'), findsOneWidget);
      expect(auth.logins, isEmpty);
    });

    testWidgets('invalid email and short password are rejected', (
      tester,
    ) async {
      await pump(tester);
      await tester.enterText(field('Email Address'), 'not-an-email');
      await tester.enterText(field('Password'), '123');
      await tester.tap(loginButton());
      await tester.pump();

      expect(find.text('Enter a valid email address'), findsOneWidget);
      expect(
        find.text('Password must be at least 6 characters'),
        findsOneWidget,
      );
      expect(auth.logins, isEmpty);
    });

    testWidgets('valid input logs in once with the trimmed email', (
      tester,
    ) async {
      await pump(tester);
      await tester.enterText(field('Email Address'), '  donor@example.com ');
      await tester.enterText(field('Password'), 'secret123');
      await tester.tap(loginButton());
      await tester.pump();

      expect(auth.logins, [('donor@example.com', 'secret123')]);
      // While signing in the button is disabled: no second attempt.
      expect(
        tester
            .widget<ElevatedButton>(find.byType(ElevatedButton).first)
            .onPressed,
        isNull,
      );
    });

    testWidgets('a rejected sign-in shows the friendly error', (tester) async {
      await pump(tester);
      auth.loginError = FirebaseAuthException(code: 'invalid-credential');
      await tester.enterText(field('Email Address'), 'donor@example.com');
      await tester.enterText(field('Password'), 'wrongpass');
      await tester.tap(loginButton());
      await tester.pumpAndSettle();

      expect(find.text('Invalid email or password.'), findsOneWidget);
      expect(
        tester.widget<ElevatedButton>(loginButton()).onPressed,
        isNotNull,
        reason: 'The user can try again',
      );
    });

    testWidgets('cancelled Google Sign-In is reported', (tester) async {
      await pump(tester);
      await tester.tap(find.text('Continue with Google'));
      await tester.pumpAndSettle();

      expect(find.text('Google Sign-In was cancelled.'), findsOneWidget);
    });

    testWidgets('failed Google Sign-In shows the friendly error', (
      tester,
    ) async {
      await pump(tester);
      auth.googleCancels = false;
      await tester.tap(find.text('Continue with Google'));
      await tester.pumpAndSettle();

      expect(find.textContaining('disabled'), findsOneWidget);
    });
  });
}
