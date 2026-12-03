import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/theme/app_theme.dart';
import '../../data/repositories/verification_repository_impl.dart';
import '../../domain/repositories/i_verification_repository.dart';
import '../identity_verification_flow.dart';
import '../provider/verification_provider.dart';

/// Shows the backend's verdict on the saved ID ([idCheck]) or on the selfie.
///
/// Pops with `true` when the user wants another try (retake the selfie, or
/// check the ID again after resubmitting it or after a server problem),
/// otherwise with `false` (back to the dashboard). A failed or locked user
/// still gets into the app, unverified: blood requests and donor features
/// stay locked until the automatic verification passes. There is no manual
/// PRC approval.
class FaceVerificationResultScreen extends StatelessWidget {
  const FaceVerificationResultScreen({super.key, this.idCheck = false});

  /// Shown after POST /id-check, before any selfie was taken: the retry
  /// button checks the ID again instead of retaking a selfie.
  final bool idCheck;

  /// The saved ID cannot verify this account: withdraw it, run the ID step
  /// again (retake or replace the photo), then pop with `true` so the new ID
  /// is read from the start. Resubmitting never verifies by itself.
  Future<void> _submitDifferentId(BuildContext context) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await context.read<IVerificationRepository>().withdrawIdSubmission(
        user.uid,
      );
    } catch (e) {
      debugPrint('Could not withdraw ID submission: $e');
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            e is IdWithdrawException
                ? e.message
                : 'Your previous ID could not be removed. Please try again.',
          ),
        ),
      );
      return;
    }
    if (!context.mounted) return;
    final ready = await IdentityVerificationFlow.ensureIdOnFile(context);
    if (!context.mounted) return;
    Navigator.of(context).pop(ready);
  }

  static const _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  /// e.g. "Dec 1, 2026 at 10:30 AM", in the phone's time zone.
  static String _formatTime(DateTime utc) {
    final local = utc.toLocal();
    final hour12 = local.hour % 12 == 0 ? 12 : local.hour % 12;
    final minute = local.minute.toString().padLeft(2, '0');
    final period = local.hour < 12 ? 'AM' : 'PM';
    return '${_months[local.month - 1]} ${local.day}, ${local.year} at '
        '$hour12:$minute $period';
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<VerificationProvider>();
    final outcome = provider.outcome;
    final status = provider.status;

    final verified = status == FaceVerificationStatus.verified;
    final limitReached = status == FaceVerificationStatus.limitReached;
    final idCheckLimit = !verified && outcome?.idCheckLimitReached == true;
    final needsNewId =
        !verified &&
        outcome?.needsNewId == true &&
        outcome?.idCheckLimitReached != true;
    final idUnreadable = needsNewId && outcome?.idImageUnreadable == true;
    // Before the selfie, only a server problem is worth simply trying again.
    final canRetry =
        !verified &&
        !limitReached &&
        !idCheckLimit &&
        (idCheck
            ? !needsNewId &&
                  outcome?.profileIncomplete != true &&
                  (outcome == null || outcome.isServerProblem)
            : (outcome?.canRetry ?? true));
    final remaining = outcome?.attemptsRemaining;
    final idRemaining = outcome?.idAttemptsRemaining;
    final idAttemptsLine = idRemaining == null || idRemaining <= 0
        ? null
        : idRemaining == 1
        ? 'You have 1 ID attempt left before ID verification is locked for 24 hours.'
        : 'You have $idRemaining ID attempts left before ID verification is '
              'locked for 24 hours.';

    final IconData icon;
    final Color color;
    final String title;
    final List<String> lines;

    if (verified) {
      icon = Icons.check_circle_rounded;
      color = Colors.green;
      title = outcome?.alreadyVerified == true
          ? 'Already Verified'
          : 'Identity Verified';
      lines = [
        'Your selfie matches your ID. You can now request blood and apply '
            'as a donor.',
      ];
    } else if (limitReached) {
      icon = Icons.hourglass_bottom_rounded;
      color = Colors.orange;
      title = 'Account Locked';
      final until = outcome?.lockedUntil ?? outcome?.faceLockedUntil;
      final idPassed = outcome?.idMatched == true;
      lines = [
        if (idPassed)
          'Your ID is verified. Face verification is locked after too many '
              'failed attempts.'
        else
          provider.errorMessage ??
              'Too many failed face verification attempts. Your account is '
                  'locked for now.',
        if (until != null) 'You can try again after ${_formatTime(until)}.',
        if (idPassed)
          'Your ID stays verified: when the lock ends, take your selfie '
              'without submitting your ID again.',
        'You can keep using Blood-Connect. Blood requests and donor features '
            'unlock once you are verified.',
      ];
    } else if (idCheckLimit) {
      icon = Icons.hourglass_bottom_rounded;
      color = Colors.orange;
      title = 'ID Verification Locked';
      final next = outcome?.nextAvailableAt;
      lines = [
        provider.errorMessage ??
            'ID verification is locked after too many unsuccessful ID checks.',
        // The backend's message already names the time (Philippine time).
        if (next != null && provider.errorMessage == null)
          'You can check your ID again after ${_formatTime(next)}.',
        'This did not use any of your face verification attempts. You can '
            'keep using Blood-Connect in the meantime.',
      ];
    } else if (outcome?.idCheckRequired == true) {
      icon = Icons.badge_outlined;
      color = AppColors.primaryRed;
      title = 'Check Your ID First';
      lines = [
        provider.errorMessage ?? 'Check your ID first, then take your selfie.',
        'Go back and tap Verify Now: your ID is checked before the selfie. '
            'This did not use any face verification attempts.',
      ];
    } else if (idUnreadable) {
      icon = Icons.document_scanner_outlined;
      color = AppColors.primaryRed;
      title = 'ID Could Not Be Read';
      lines = [
        provider.errorMessage ??
            'Your ID could not be read. Please retake the photo of the front '
                'of your ID.',
        'Tip: lay the ID flat in good light, fill the frame, and make sure '
            'your name and photo on the ID are sharp, with no glare.',
        ?idAttemptsLine,
        'This did not use any of your face verification attempts. Your '
            'account has not been verified yet.',
      ];
    } else if (needsNewId || outcome?.profileIncomplete == true) {
      icon = Icons.badge_outlined;
      color = AppColors.primaryRed;
      title = outcome?.profileIncomplete == true
          ? 'Complete Your Profile'
          : 'ID Not Accepted';
      final issues = outcome?.idIssues ?? const <String, String>{};
      lines = [
        // The backend's message names every field with a problem.
        provider.errorMessage ?? 'Your ID could not be used.',
        // What to do, per field that does not match (older backends send no
        // field list: then the general advice).
        if (needsNewId && issues.isEmpty)
          'Submit your own government-issued ID. If your profile name is '
              'wrong, correct it in Edit Profile and try again.',
        if (outcome?.hasIdIssue('name', 'mismatch') == true)
          'If the name in your profile is wrong, correct it in Edit Profile.',
        if (outcome?.hasIdIssue('birthday', 'mismatch') == true)
          'For date of birth corrections, contact PRC-Sorsogon.',
        if (outcome?.hasIdIssue('address', 'mismatch') == true)
          'If you moved, update your city or municipality in Edit Profile, or '
              'submit an ID that shows your current address.',
        ?idAttemptsLine,
        'This did not use any of your face verification attempts. Your '
            'account has not been verified.',
      ];
    } else if (outcome?.isServerProblem == true) {
      // 503 / 5xx / no connection: nothing about the ID or the selfie, and
      // nothing was counted. Say so, and offer an immediate retry.
      icon = Icons.cloud_off_rounded;
      color = Colors.orange;
      title = 'Please Try Again';
      lines = [
        provider.errorMessage ??
            'Something went wrong on our side. Please try again in a moment.',
        'This was a problem with the server or the connection, not with your '
            'ID or selfie. It did not count as an ID or face verification '
            'attempt.',
        if (remaining != null && !idCheck)
          remaining == 1
              ? 'You still have 1 face verification attempt.'
              : 'You still have $remaining face verification attempts.',
      ];
    } else {
      icon = Icons.error_outline;
      color = AppColors.primaryRed;
      title = idCheck ? 'Could Not Check Your ID' : 'Not Verified Yet';
      lines = [
        provider.errorMessage ??
            (idCheck
                ? 'Your ID could not be checked. Please try again.'
                : 'Face verification did not pass. Please try again.'),
        if (remaining != null && !idCheck)
          remaining == 1
              ? 'You have 1 attempt left before a 24-hour lock.'
              : 'You have $remaining attempts left before a 24-hour lock.',
        if (!canRetry)
          'You can keep using Blood-Connect. Blood requests and donor features '
              'unlock once you are verified.'
        else if (!idCheck)
          'Tip: face the camera in good light, without glasses or a mask.',
      ];
    }

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.of(context).pop(false);
      },
      child: Scaffold(
        backgroundColor: Colors.white,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                const Spacer(),
                Icon(icon, size: 88, color: color),
                const SizedBox(height: 20),
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                for (final line in lines) ...[
                  Text(
                    line,
                    style: const TextStyle(fontSize: 14, color: Colors.black54),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                ],
                const Spacer(),
                if (needsNewId) ...[
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: ElevatedButton(
                      key: const ValueKey('submit-different-id'),
                      onPressed: () => _submitDifferentId(context),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primaryRed,
                        foregroundColor: Colors.white,
                      ),
                      child: Text(
                        idUnreadable
                            ? 'Retake ID Photo'
                            : 'Submit a Different ID',
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
                if (canRetry) ...[
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: ElevatedButton(
                      onPressed: () => Navigator.of(context).pop(true),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primaryRed,
                        foregroundColor: Colors.white,
                      ),
                      child: Text(
                        idCheck || outcome?.isServerProblem == true
                            ? 'Try Again'
                            : 'Retake Selfie',
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: canRetry || needsNewId
                      ? OutlinedButton(
                          onPressed: () => Navigator.of(context).pop(false),
                          child: const Text('Go to Dashboard'),
                        )
                      : ElevatedButton(
                          onPressed: () => Navigator.of(context).pop(false),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: verified
                                ? Colors.green
                                : AppColors.primaryRed,
                            foregroundColor: Colors.white,
                          ),
                          child: const Text('Go to Dashboard'),
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
