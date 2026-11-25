import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../../core/services/push_notification_service.dart';
import '../../onboarding/presentation/welcome_screen.dart';
import '../../profile/presentation/profile_gate.dart';
import '../../splash/presentation/splash_screen.dart';
import 'email_verification_screen.dart';

/// The first screen for the current Firebase user.
enum AuthRoute { welcome, verifyEmail, profile }

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  /// Where a user goes after sign-in.
  ///
  /// Only email verification is skipped for Google accounts (Google has
  /// already confirmed the address). Every signed-in user then goes through
  /// the same [ProfileGate] (Complete Profile, with date of birth) and the
  /// same identity checks (ID + face) before requesting or donating blood:
  /// the sign-in method never grants verification.
  static AuthRoute routeFor({
    required bool signedIn,
    required bool emailVerified,
    required Iterable<String> providerIds,
  }) {
    if (!signedIn) return AuthRoute.welcome;
    final isGoogleUser = providerIds.contains('google.com');
    if (!isGoogleUser && !emailVerified) return AuthRoute.verifyEmail;
    return AuthRoute.profile;
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.userChanges(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const SplashScreen();
        }

        final user = snapshot.data;
        final route = routeFor(
          signedIn: user != null,
          emailVerified: user?.emailVerified ?? false,
          providerIds:
              user?.providerData.map((p) => p.providerId) ?? const <String>[],
        );

        switch (route) {
          case AuthRoute.welcome:
            unawaited(PushNotificationService.instance.clearRegisteredUser());
            return const WelcomeScreen();
          case AuthRoute.verifyEmail:
            unawaited(PushNotificationService.instance.clearRegisteredUser());
            return const EmailVerificationScreen();
          case AuthRoute.profile:
            unawaited(_registerNotifications(user!.uid));
            return ProfileGate(user: user);
        }
      },
    );
  }

  Future<void> _registerNotifications(String uid) async {
    try {
      await PushNotificationService.instance.registerTokenForUser(uid);
    } catch (error, stackTrace) {
      debugPrint('Notification token registration failed: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  }
}
