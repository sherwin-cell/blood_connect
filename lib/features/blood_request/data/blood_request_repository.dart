import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/constants/statuses.dart';
import '../domain/request_cancellation.dart';

/// Requester-side actions on `blood_requests`.
///
/// PRC controls approval, donor matching and fulfilment from the admin app.
/// The requester may only ask PRC to cancel their own in-progress request.
class BloodRequestRepository {
  BloodRequestRepository({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  /// Asks PRC to cancel [requestId] on behalf of its owner [userId]
  /// (W8, Official Workflow §2.3 and §9). Every cancellation needs a reason
  /// and PRC review: the request becomes `cancellation_requested` and is
  /// cancelled only after PRC confirms. The current status (and the donor
  /// summary's status, when PRC has published one) is saved in
  /// `cancellationRequest` so PRC can restore it if it declines. In the same
  /// write the donor summary moves to `cancellation_requested`, so donors
  /// stop seeing the request while PRC reviews it.
  Future<void> requestCancellation({
    required String requestId,
    required String userId,
    required String reason,
  }) async {
    final requestRef = _firestore.collection('blood_requests').doc(requestId);
    final summaryRef = _firestore
        .collection('request_summaries')
        .doc(requestId);
    final trimmedReason = reason.trim();
    if (trimmedReason.isEmpty) {
      throw Exception('Please give a reason for cancelling.');
    }

    await _firestore.runTransaction((tx) async {
      final request = await tx.get(requestRef);
      final summary = await tx.get(summaryRef);
      final data = request.data();
      if (data == null) throw Exception('This blood request no longer exists.');

      final ownerId = data['requesterId'] ?? data['userId'];
      if (ownerId != userId) {
        throw Exception('You can only cancel your own blood request.');
      }
      final status = data['status']?.toString();
      if (RequestCancellation.pending(data) != null) {
        throw Exception('PRC is already reviewing your cancellation request.');
      }
      if (!RequestStatus.canBeCancelled(status)) {
        throw Exception(
          'This request is already ${RequestStatus.label(status).toLowerCase()}.',
        );
      }

      final summaryStatus = summary.exists
          ? (summary.data()?['status'] ?? '').toString()
          : null;

      tx.update(requestRef, {
        'status': RequestStatus.cancellationRequested,
        'cancellationRequest': {
          'reason': trimmedReason,
          'requestedAt': FieldValue.serverTimestamp(),
          'requestedBy': userId,
          'status': 'pending',
          'previousStatus': status,
          'previousSummaryStatus': ?summaryStatus,
        },
        'updatedAt': FieldValue.serverTimestamp(),
      });

      if (summary.exists) {
        tx.update(summaryRef, {
          'status': RequestStatus.cancellationRequested,
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }
    });
  }
}
