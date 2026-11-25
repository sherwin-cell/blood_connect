import 'package:blood_connect/features/auth/presentation/auth_gate.dart';
import 'package:blood_connect/features/profile/domain/user_profile_model.dart';
import 'package:blood_connect/features/profile/presentation/profile_gate.dart';
import 'package:blood_connect/features/verification/domain/entities/account_verification_stage.dart';
import 'package:flutter_test/flutter_test.dart';

/// X8 (Chapter 3, Sprint 1): Google Sign-In is an optional way to sign in.
/// It must not skip registration or verification requirements: only email
/// verification is skipped (Google confirmed the address); Complete Profile
/// and identity verification (ID + face) apply to every account.
void main() {
  AuthRoute route({
    bool signedIn = true,
    bool emailVerified = false,
    List<String> providers = const ['password'],
  }) => AuthGate.routeFor(
    signedIn: signedIn,
    emailVerified: emailVerified,
    providerIds: providers,
  );

  /// The users/{uid} stub FirestoreService.createUserProfile writes on a
  /// first Google sign-in (same as for email/password sign-up, minus DOB).
  final googleStub = UserProfile.fromFirestore({
    'uid': 'g1',
    'fullName': 'Juan Dela Cruz',
    'email': 'juan@gmail.com',
    'profileCompleted': false,
    'faceVerified': false,
  });

  group('AuthGate routing', () {
    test('signed out: welcome', () {
      expect(route(signedIn: false), AuthRoute.welcome);
    });

    test('email/password account must verify its email first', () {
      expect(route(emailVerified: false), AuthRoute.verifyEmail);
      expect(route(emailVerified: true), AuthRoute.profile);
    });

    test('Google account skips only email verification', () {
      expect(
        route(providers: ['google.com'], emailVerified: true),
        AuthRoute.profile,
      );
      expect(
        route(providers: ['google.com'], emailVerified: false),
        AuthRoute.profile,
      );
    });

    test('a non-Google provider is never treated as Google', () {
      expect(
        route(providers: ['password', 'phone'], emailVerified: false),
        AuthRoute.verifyEmail,
      );
      expect(route(providers: const []), AuthRoute.verifyEmail);
    });
  });

  group('After Google sign-in the usual requirements still apply', () {
    test('a new Google account must complete its profile (incl. DOB)', () {
      expect(ProfileGate.isProfileComplete(googleStub), isFalse);
      expect(ProfileGate.isProfileComplete(null), isFalse);
    });

    test('a new Google account is not identity-verified', () {
      expect(googleStub.faceVerified, isFalse);
      expect(googleStub.isVerified, isFalse);
      expect(
        AccountVerificationStage.of(
          faceVerified: googleStub.faceVerified,
          hasSubmittedId: false,
        ),
        AccountVerificationStage.notVerified,
      );
    });

    test('completing the profile does not verify identity', () {
      final completed = UserProfile.fromFirestore({
        'uid': 'g1',
        'email': 'juan@gmail.com',
        'phoneNumber': '09171234567',
        'profileCompleted': true,
        'faceVerified': false,
      });
      expect(ProfileGate.isProfileComplete(completed), isTrue);
      expect(completed.isVerified, isFalse);
      expect(
        AccountVerificationStage.of(faceVerified: false, hasSubmittedId: true),
        AccountVerificationStage.faceNotVerified,
      );
    });
  });
}
