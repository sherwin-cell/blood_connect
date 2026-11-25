import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../../core/services/firestore_service.dart';
import '../domain/user_profile_model.dart';
import 'complete_profile_screen.dart';
import '../../dashboard/presentation/home_dashboard.dart';
import '../../splash/presentation/splash_screen.dart';

/// Routes authenticated users based on Firestore profile completeness.
/// ID verification is managed via dashboard prompts and action gates (e.g. posting requests).
class ProfileGate extends StatelessWidget {
  final User user;
  final FirestoreService _firestoreService;

  ProfileGate({
    super.key,
    required this.user,
    FirestoreService? firestoreService,
  }) : _firestoreService = firestoreService ?? FirestoreService();

  /// True once the basic profile is filled in. A new account's stub
  /// (email/password or Google) has neither, so it goes to Complete Profile.
  static bool isProfileComplete(UserProfile? profile) =>
      profile != null &&
      (profile.profileCompleted || profile.phoneNumber.trim().isNotEmpty);

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<UserProfile?>(
      stream: _firestoreService.getUserProfileStream(user.uid),
      builder: (context, profileSnapshot) {
        if (profileSnapshot.connectionState == ConnectionState.waiting) {
          return const SplashScreen();
        }

        if (profileSnapshot.hasError) {
          debugPrint(
            'Firestore Profile Stream Error: ${profileSnapshot.error}',
          );
        }

        // Missing or incomplete profile → Complete Profile Screen
        if (!isProfileComplete(profileSnapshot.data)) {
          return const CompleteProfileScreen(
            key: ValueKey('CompleteProfileScreen_Fresh'),
          );
        }

        // Complete basic profile → Home Dashboard (where ID verification status drives the banner)
        return const HomeDashboard();
      },
    );
  }
}
