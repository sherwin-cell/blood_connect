import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/statuses.dart';
import '../domain/entities/account_verification_stage.dart';
import '../domain/repositories/i_verification_repository.dart';
import 'id_verification_flow.dart';
import 'provider/verification_provider.dart';
import 'screens/face_verification_instructions_screen.dart';
import 'screens/face_verification_result_screen.dart';

/// Account identity verification, always in this order:
///
/// 1. Valid ID (front + back) uploaded privately (backend) and saved to
///    id_verifications/{uid}. Skipped when an ID is already on file.
/// 2. ID check: the backend reads the ID and matches it with the profile.
///    Unreadable or mismatched -> the user retakes or replaces the ID and it
///    is checked again. Never uses a face verification attempt.
/// 3. Selfie, which the backend compares with the ID's front photo.
///
/// The ID must come first because the backend matches the selfie against it.
/// Verification is automatic; there is no manual PRC approval.
abstract final class IdentityVerificationFlow {
  /// Shown when the app could not find out whether an ID is saved (no
  /// connection, or a Firestore error). Nothing is uploaded in that case.
  static const cannotCheckIdMessage =
      "We couldn't check your saved ID. Check your connection and try again.";

  /// Whether id_verifications/{uid} has both ID images. [IdOnFile.unknown]
  /// when the read failed: never treat that as "no ID" (2026-11-29), or the
  /// app would start another upload over an ID that is already saved.
  static Future<IdOnFile> checkIdOnFile(
    IVerificationRepository repository,
    String uid,
  ) async {
    try {
      final status = await repository.getIdVerificationStatus(uid);
      return status == IdVerificationStatus.submitted
          ? IdOnFile.saved
          : IdOnFile.none;
    } catch (e) {
      debugPrint('Could not check ID submission: $e');
      return IdOnFile.unknown;
    }
  }

  /// True only when an ID is known to be on file.
  static Future<bool> hasIdOnFile(
    IVerificationRepository repository,
    String uid,
  ) async => await checkIdOnFile(repository, uid) == IdOnFile.saved;

  /// Makes sure an ID is on file, running the ID upload flow if not.
  /// Returns false when the user backed out, the ID could not be saved, or
  /// the saved ID could not be checked (a retry message is shown).
  static Future<bool> ensureIdOnFile(BuildContext context) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return false;
    return ensureIdOnFileFor(context, user.uid);
  }

  /// [ensureIdOnFile] for [uid]; [startUpload] runs the ID upload flow
  /// (replaceable in tests).
  static Future<bool> ensureIdOnFileFor(
    BuildContext context,
    String uid, {
    Future<Object?> Function(BuildContext context)? startUpload,
  }) async {
    final repository = context.read<IVerificationRepository>();
    final messenger = ScaffoldMessenger.of(context);
    switch (await checkIdOnFile(repository, uid)) {
      case IdOnFile.saved:
        return true;
      case IdOnFile.unknown:
        // Not "no ID": do not start another upload.
        messenger.showSnackBar(
          const SnackBar(content: Text(cannotCheckIdMessage)),
        );
        return false;
      case IdOnFile.none:
        break;
    }
    if (!context.mounted) return false;

    final result = await (startUpload ?? IdVerificationFlow.start)(context);
    if (result == null) return false;

    // Trust what was saved, not what the screens returned.
    final saved = await checkIdOnFile(repository, uid);
    if (saved != IdOnFile.saved) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            saved == IdOnFile.unknown
                ? cannotCheckIdMessage
                : 'Your ID could not be saved. Please try again.',
          ),
        ),
      );
    }
    return saved == IdOnFile.saved;
  }

  /// Runs the whole flow from the dashboard.
  ///
  /// Do not pop the top route after awaiting this: it can complete while the
  /// selfie camera is still open, because the guide screen replaces itself
  /// with the camera (pushReplacement completes the guide's push future).
  /// Callers that want to close themselves should remove their own route.
  static Future<void> start(BuildContext context) async {
    if (FirebaseAuth.instance.currentUser == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please log in to continue.')),
      );
      return;
    }

    if (!await ensureIdOnFile(context)) return;
    if (!context.mounted) return;
    await startFaceVerification(context);
  }

  /// Selfie step, for users whose ID is already on file. First the backend
  /// reads the ID and matches it with the profile ([confirmIdMatches]); only
  /// then does the guide (FaceVerificationInstructionsScreen → SelfieScreen)
  /// open. SelfieScreen still re-checks for an ID before the camera starts.
  ///
  /// Like [start], this can complete while the camera is still open.
  static Future<void> startFaceVerification(BuildContext context) async {
    final navigator = Navigator.of(context);
    final provider = context.read<VerificationProvider>()..reset();
    if (!await confirmIdMatches(context, provider)) return;
    if (!context.mounted) return;
    provider.reset();
    await navigator.push(
      MaterialPageRoute(
        builder: (_) => ChangeNotifierProvider.value(
          value: provider,
          child: const FaceVerificationInstructionsScreen(),
        ),
      ),
    );
  }

  /// Asks the backend to read the saved ID (POST /id-check) until it matches
  /// the profile or the user gives up. An unreadable or mismatched ID shows
  /// the result screen, whose "Retake ID Photo" / "Submit a Different ID"
  /// replaces the ID and pops `true`, and the new ID is checked again from
  /// the start. None of this uses a face verification attempt, and passing
  /// it is not verification: only the selfie step can verify the account.
  ///
  /// Returns true when the selfie may be taken.
  static Future<bool> confirmIdMatches(
    BuildContext context,
    VerificationProvider provider,
  ) async {
    final navigator = Navigator.of(context);
    while (true) {
      final matched = await _withProgress(context, provider.checkId);
      if (matched) return true;
      if (!context.mounted) return false;

      // Already verified, locked, or the ID needs replacing: show why.
      final again = await navigator.push<bool>(
        MaterialPageRoute(
          builder: (_) => ChangeNotifierProvider.value(
            value: provider,
            child: const FaceVerificationResultScreen(idCheck: true),
          ),
        ),
      );
      if (again != true || !context.mounted) return false;
    }
  }

  /// Runs [task] behind a non-dismissible "Checking your ID..." dialog.
  static Future<bool> _withProgress(
    BuildContext context,
    Future<bool> Function() task,
  ) async {
    final rootNavigator = Navigator.of(context, rootNavigator: true);
    unawaited(
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => const PopScope(
          canPop: false,
          child: AlertDialog(
            content: Row(
              children: [
                CircularProgressIndicator(),
                SizedBox(width: 20),
                Expanded(child: Text('Checking your ID...')),
              ],
            ),
          ),
        ),
      ),
    );
    try {
      return await task();
    } finally {
      rootNavigator.pop();
    }
  }

  /// "Verify Now" / gate button: ID then selfie, or straight to the selfie
  /// when the ID is already on file.
  static Future<void> startForStage(
    BuildContext context,
    AccountVerificationStage stage,
  ) {
    return stage.needsIdUpload
        ? start(context)
        : startFaceVerification(context);
  }
}

/// Result of [IdentityVerificationFlow.checkIdOnFile].
enum IdOnFile {
  /// Both ID photos are saved.
  saved,

  /// No (complete) ID submission.
  none,

  /// The check itself failed (connection or Firestore error).
  unknown,
}
