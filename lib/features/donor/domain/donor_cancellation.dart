import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/constants/statuses.dart';

/// Donor application cancellation (Official Workflow §3.2, W12).
///
/// The applicant may ask PRC to cancel a submitted application (pending or
/// approved) and must give a reason. The application becomes Cancellation
/// Requested while PRC reviews it and Cancelled only after PRC confirms;
/// if PRC declines, it returns to its previous status. A cancelled
/// application stays in History, and the applicant may apply again only if
/// PRC allows it (reapplicationAllowed).
///
/// donors/{uid}.cancellationRequest = {
///   reason, requestedAt, requestedBy, status: pending | approved | declined,
///   previousStatus, decidedAt?, decidedBy?, decisionNote?
/// }
abstract final class DonorCancellation {
  static const reasons = <String>[
    'I am no longer able to donate.',
    'I have a health concern.',
    'I moved outside Sorsogon.',
    'I submitted the application by mistake.',
    'Other (please specify)',
  ];
  static const other = 'Other (please specify)';

  static String statusOf(Map<String, dynamic> data) =>
      (data['applicationStatus'] ?? data['donorStatus'] ?? data['status'] ?? '')
          .toString()
          .trim()
          .toLowerCase();

  static Map<String, dynamic>? _request(Map<String, dynamic> data) {
    final value = data['cancellationRequest'];
    return value is Map ? Map<String, dynamic>.from(value) : null;
  }

  /// The request PRC is reviewing now, if any.
  static Map<String, dynamic>? pending(Map<String, dynamic> data) {
    final r = _request(data);
    return statusOf(data) == DonorStatus.cancellationRequested &&
            r?['status'] == 'pending'
        ? r
        : null;
  }

  /// PRC's latest decline (shown on an application that is open again).
  static Map<String, dynamic>? declined(Map<String, dynamic> data) {
    final r = _request(data);
    return r?['status'] == 'declined' ? r : null;
  }

  /// PRC confirmed the cancellation.
  static Map<String, dynamic>? approved(Map<String, dynamic> data) {
    final r = _request(data);
    return statusOf(data) == DonorStatus.cancelled ? (r ?? const {}) : null;
  }

  /// PRC screened, collected and activated this donor: the application
  /// stage is over, so it can no longer be cancelled (stopping as a donor is
  /// a different request).
  static bool isActiveDonor(Map<String, dynamic> data) =>
      data['isDonor'] == true ||
      data['donorActivationStatus']?.toString().trim().toLowerCase() ==
          'active';

  /// PRC confirmed this donor's request to stop being a donor.
  static bool isWithdrawn(Map<String, dynamic> data) =>
      data['donorActivationStatus']?.toString().trim().toLowerCase() ==
      'withdrawn';

  /// Only an open application of a donor who is not active yet (pending,
  /// or approved but not yet screened and collected) can be cancelled.
  static bool canRequest(Map<String, dynamic> data) {
    final status = statusOf(data);
    return (status == DonorStatus.pending || status == DonorStatus.approved) &&
        !isActiveDonor(data) &&
        !isWithdrawn(data);
  }

  /// The reason to store: the chosen one, or "Other: " plus the details.
  static String reasonText(String chosen, String details) =>
      chosen == other ? 'Other: ${details.trim()}' : chosen;

  /// Sends the cancellation request (firestore.rules check the same shape).
  static Future<void> request(
    FirebaseFirestore firestore, {
    required String uid,
    required String reason,
    required String previousStatus,
  }) {
    return firestore.collection('donors').doc(uid).update({
      'applicationStatus': DonorStatus.cancellationRequested,
      'donorStatus': DonorStatus.cancellationRequested,
      'status': DonorStatus.cancellationRequested,
      'cancellationRequest': {
        'reason': reason.trim(),
        'requestedAt': FieldValue.serverTimestamp(),
        'requestedBy': uid,
        'status': 'pending',
        'previousStatus': previousStatus,
      },
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }
}
