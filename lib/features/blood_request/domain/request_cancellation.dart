import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/constants/statuses.dart';
import 'request_fulfillment.dart';

/// Why cancelling a request needs PRC's review (X2, Chapter 3 Sprint 9).
enum CancellationReviewReason {
  confirmedDonor('A donor has been confirmed by PRC'),
  prcStock('PRC has reserved blood for this request'),
  readyForPickup('Blood is ready for pickup'),
  unitsReleased('Blood has already been released for this request');

  const CancellationReviewReason(this.label);
  final String label;
}

/// The requester's cancellation request while PRC reviews it, and PRC's
/// decision (blood_requests/{id}.cancellationRequest).
enum CancellationRequestStatus { pending, approved, declined }

class CancellationRequest {
  const CancellationRequest({
    required this.status,
    required this.reason,
    this.requestedAt,
    this.decidedAt,
    this.decisionNote,
  });

  static CancellationRequest? fromRequest(Map<String, dynamic> data) {
    final raw = data['cancellationRequest'];
    if (raw is! Map) return null;
    final status = switch (raw['status']?.toString().trim().toLowerCase()) {
      'pending' => CancellationRequestStatus.pending,
      'approved' => CancellationRequestStatus.approved,
      'declined' => CancellationRequestStatus.declined,
      _ => null,
    };
    if (status == null) return null;
    final note = raw['decisionNote']?.toString().trim();
    return CancellationRequest(
      status: status,
      reason: raw['reason']?.toString().trim() ?? '',
      requestedAt: _date(raw['requestedAt']),
      decidedAt: _date(raw['decidedAt']),
      decisionNote: note == null || note.isEmpty ? null : note,
    );
  }

  final CancellationRequestStatus status;
  final String reason;
  final DateTime? requestedAt;
  final DateTime? decidedAt;
  final String? decisionNote;

  static DateTime? _date(dynamic v) => v is Timestamp
      ? v.toDate()
      : v is DateTime
      ? v
      : null;
}

/// Every cancellation goes to PRC review (Official Workflow §2.3, §9): the
/// request becomes `cancellation_requested` until PRC confirms (cancelled)
/// or declines (back to `cancellationRequest.previousStatus`).
/// Same as the admin portal (cancellationReviewReasons, pendingCancellationOf).
abstract final class RequestCancellation {
  /// What PRC has already committed to the request, shown to the requester
  /// and to PRC when it reviews the cancellation: a confirmed donor
  /// (matchedDonorCodes, kept even if that donor later withdrew; or status
  /// matched), a CURRENT PRC stock reservation (prcStock.reservedUnits is a
  /// number > 0), blood ready for pickup, or units already released
  /// (Step 4). Empty when nothing is committed yet; PRC still reviews.
  static List<CancellationReviewReason> reviewReasons(
    Map<String, dynamic> data,
  ) {
    final status = data['status']?.toString().trim().toLowerCase() ?? '';
    final codes = data['matchedDonorCodes'];
    final stock = data['prcStock'];
    final reserved = stock is Map ? stock['reservedUnits'] : null;
    return [
      if ((codes is List && codes.isNotEmpty) ||
          status == RequestStatus.matched)
        CancellationReviewReason.confirmedDonor,
      if (reserved is num && reserved > 0) CancellationReviewReason.prcStock,
      if (status == RequestStatus.readyForPickup)
        CancellationReviewReason.readyForPickup,
      if (FulfillmentQuantities.of(data).released > 0)
        CancellationReviewReason.unitsReleased,
    ];
  }

  /// The cancellation request waiting for PRC, or null. Requests asked
  /// before W8 kept their status with a pending cancellationRequest; they
  /// still count until PRC decides.
  static CancellationRequest? pending(Map<String, dynamic> data) {
    final status = data['status']?.toString().trim().toLowerCase();
    final request = CancellationRequest.fromRequest(data);
    return request?.status == CancellationRequestStatus.pending &&
            (status == RequestStatus.cancellationRequested ||
                RequestStatus.canBeCancelled(status))
        ? request
        : null;
  }

  /// PRC's latest decline while the request is still open, or null.
  static CancellationRequest? declined(Map<String, dynamic> data) {
    final status = data['status']?.toString();
    final request = CancellationRequest.fromRequest(data);
    return request?.status == CancellationRequestStatus.declined &&
            RequestStatus.canBeCancelled(status)
        ? request
        : null;
  }

  /// The request was cancelled because PRC approved the requester's
  /// cancellation request (cancelledBy is the PRC admin).
  static bool approvedByPrc(Map<String, dynamic> data) {
    final request = CancellationRequest.fromRequest(data);
    final owner = data['requesterId'] ?? data['userId'];
    return data['status'] == RequestStatus.cancelled &&
        request?.status == CancellationRequestStatus.approved &&
        data['cancelledBy'] != null &&
        data['cancelledBy'] != owner;
  }
}
