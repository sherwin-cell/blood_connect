import '../../../core/constants/statuses.dart';

/// Whether the user may start a NEW donor application (Official Workflow
/// §3.1-3.2).
///
/// One donor application per person: donors/{uid} holds it. An approved
/// donor never applies again; after the rest period (nextEligibleDonationDate)
/// they book their next visit from My Donor Application with the same
/// application. A new application is allowed only when there is none yet, or
/// PRC rejected or cancelled the current one and allowed reapplication. The
/// same rule is enforced on submit (FirestoreService._submitDonorApplication)
/// and in firestore.rules; this check only stops the user before the form.
abstract final class DonorApplicationGate {
  /// A user-facing reason the user cannot start a new application, or null.
  static String? blockReason(Map<String, dynamic>? donor) {
    if (donor == null) return null;
    final status =
        (donor['applicationStatus'] ?? donor['donorStatus'] ?? donor['status'])
            ?.toString()
            .trim()
            .toLowerCase() ??
        '';
    if (status.isEmpty) return null;

    if ((donor['donorActivationStatus'] ?? '').toString() == 'withdrawn') {
      return 'You stopped being a donor. To donate again, please contact '
          'PRC-Sorsogon through Chat with PRC.';
    }
    switch (status) {
      case DonorStatus.approved:
        return donor['isDonor'] == true
            ? 'You are already a blood donor, so you do not need a new '
                  'application. When you can donate again, book your next '
                  'visit or walk in from My Donor Application.'
            : 'Your donor application is approved. Visit PRC-Sorsogon for '
                  'screening from My Donor Application.';
      case DonorStatus.pending:
        return 'Your donor application is waiting for PRC review.';
      case DonorStatus.cancellationRequested:
        return 'PRC is reviewing your request to cancel your donor '
            'application.';
      case DonorStatus.rejected:
      case DonorStatus.cancelled:
        return donor['reapplicationAllowed'] == true
            ? null
            : 'PRC has not allowed a new donor application. See My Donor '
                  'Application for details.';
      default:
        return 'You already have a donor application.';
    }
  }
}
