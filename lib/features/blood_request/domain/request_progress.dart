import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';

import '../../../core/constants/statuses.dart';
import '../../history/domain/history_entries.dart';
import 'request_cancellation.dart';
import 'request_fulfillment.dart';

/// How a step of the Request Progress timeline is drawn.
enum ProgressStepState { done, active, upcoming, stopped }

/// Colour family for chips and callouts.
enum ProgressTone { amber, blue, green, red, grey }

class ProgressStep {
  const ProgressStep(this.title, this.subtitle, this.state);

  final String title;
  final String subtitle;
  final ProgressStepState state;
}

/// A blood request as the requester sees it in Activity and Request
/// Details: chip label, status callout and the 5-step progress, all derived
/// from the live `status` and PRC's release records (PRC drives every change
/// after submission).
class RequestProgress {
  RequestProgress._({
    required this.id,
    required this.data,
    required this.status,
    required this.now,
  });

  /// [now] decides whether the pickup deadline has passed (tests pass one).
  factory RequestProgress.fromFirestore(
    String id,
    Map<String, dynamic> data, {
    DateTime? now,
  }) => RequestProgress._(
    id: id,
    data: data,
    status:
        data['status']?.toString().trim().toLowerCase() ??
        RequestStatus.pending,
    now: now ?? DateTime.now(),
  );

  final String id;
  final Map<String, dynamic> data;
  final String status;
  final DateTime now;

  // --- Step 4: pickup window and partial fulfillment -----------------------

  String get _readyStepSubtitle {
    final p = pickup;
    if (p != null && p.deadline != null) {
      return isPickupOverdue
          ? 'Pickup time passed (${formatDeadline(p.deadline!)}). PRC will contact you.'
          : '${unitsLabel(p.units)} ready. Pick up by ${formatDeadline(p.deadline!)}.';
    }
    return releasedText ??
        'PRC confirms the blood is ready and how to pick it up.';
  }

  /// Units ready, PRC's instructions and the deadline while blood is ready.
  PickupWindow? get pickup =>
      status == RequestStatus.readyForPickup ? PickupWindow.of(data) : null;

  bool get isPickupOverdue => pickup?.isOverdue(now) ?? false;

  /// Requested / released / remaining once PRC records releases (null for
  /// requests without a release record, e.g. closed before Step 4).
  FulfillmentProgress? get fulfillment => FulfillmentProgress.of(data);

  /// Fulfilled with fewer units released than requested (closing short):
  /// "Completed — Partially Fulfilled" or "Closed — No Units Released".
  bool get isClosedShort =>
      status == RequestStatus.fulfilled && (fulfillment?.isShort ?? false);

  /// Closed short with some units released.
  bool get isPartiallyFulfilled =>
      status == RequestStatus.fulfilled && (fulfillment?.isPartial ?? false);

  /// "2 of 3 units released", once anything was released.
  String? get releasedText {
    final f = fulfillment;
    return f != null && f.released > 0 ? f.releasedText : null;
  }

  static String formatDeadline(DateTime d) =>
      DateFormat('MMM d, h:mm a').format(d);

  static const prc = 'PRC-Sorsogon';

  /// Requests shown in the Activity tab: still in progress, or rejected
  /// (the requester may read the reason and submit again). Everything else
  /// is in History.
  static bool showInActivity(String? status) {
    final s = status?.trim().toLowerCase();
    return RequestStatus.isInProgress(s) || s == RequestStatus.rejected;
  }

  String? _text(String key) {
    final v = data[key];
    if (v == null) return null;
    final s = v.toString().trim();
    return s.isEmpty ? null : s;
  }

  static DateTime? _date(dynamic v) {
    if (v is Timestamp) return v.toDate();
    if (v is DateTime) return v;
    return null;
  }

  DateTime? get createdAt => _date(data['createdAt']);
  DateTime? get neededBy =>
      _date(data['neededByDate'] ?? data['requiredDate'] ?? data['neededBy']);

  /// BR-YYYY-NNNNNN (see [requestReference]).
  String get reference =>
      requestReference(id, createdAt, data['requestNumber']);
  String get bloodType => (_text('bloodType') ?? '—').toUpperCase();

  int get units {
    final v = data['unitsRequired'] ?? data['unitsNeeded'];
    if (v is num) return v.toInt();
    return int.tryParse('$v') ?? 1;
  }

  /// False for requests submitted without units (app builds where the
  /// requester did not enter them); PRC then sets them from the BRF.
  bool get hasUnits =>
      data['unitsRequired'] != null || data['unitsNeeded'] != null;

  /// Units still needed: after a partial release on an open request, the
  /// units not yet released, with what was released ("1 unit (1 of 2
  /// released)"). Otherwise the units requested.
  String get unitsText {
    if (!hasUnits) return 'To be set by PRC';
    final f = fulfillment;
    if (f != null &&
        f.released > 0 &&
        f.remaining > 0 &&
        RequestStatus.isInProgress(status)) {
      return '${unitsLabel(f.remaining)} (${f.released} of $units released)';
    }
    return unitsLabel(units);
  }

  String get hospital =>
      _text('hospitalName') ?? _text('hospital') ?? 'Not specified';

  /// "Municipality, Sorsogon" from the hospital municipality (requests
  /// since the Sorsogon municipality field); older ones may have neither.
  String get location {
    final municipality = _text('hospitalMunicipality');
    if (municipality != null) {
      return '$municipality, ${_text('hospitalProvince') ?? 'Sorsogon'}';
    }
    return _text('hospitalAddress') ??
        _text('hospitalLocation') ??
        'Not specified';
  }

  /// Required time "HH:mm", when the requester specified one.
  String? get neededByTime => _text('neededByTime');

  /// Blood-Connect stores urgency as `urgency: 'Urgent' | 'Normal'`.
  bool get isUrgent => data['urgency'] == RequestUrgency.urgent;
  String get urgencyText => isUrgent ? 'Urgent' : 'Normal';

  String? get component => _text('component');
  String? get patientName => _text('patientName');
  String? get notes => _text('notes');
  String? get rejectionReason =>
      _text('rejectionReason') ?? _text('adminNotes');
  String? get cancellationReason => _text('cancellationReason');

  // --- Blood availability (Official Workflow §2.2) -------------------------

  /// Units PRC reserved from its own stock for this request.
  int get reservedUnits {
    final stock = data['prcStock'];
    final v = stock is Map ? stock['reservedUnits'] : null;
    return v is num ? v.toInt() : 0;
  }

  int get _released => fulfillment?.released ?? 0;

  /// Units not covered by PRC stock or releases: what donors would cover.
  int get outstandingUnits =>
      (units - reservedUnits - _released).clamp(0, units);

  /// PRC authorized donor matching (§2.2 B). Requests approved before this
  /// existed have no donorMatching and were open to donors (legacy).
  bool get matchingAuthorized {
    final m = data['donorMatching'];
    if (m is! Map) return true;
    return m['status']?.toString().trim().toLowerCase() == 'authorized';
  }

  bool get _isApprovedOpen =>
      status == RequestStatus.approved || status == RequestStatus.active;

  /// Approved and PRC's stock covers every unit still needed.
  bool get coveredByPrcStock =>
      _isApprovedOpen && reservedUnits > 0 && outstandingUnits == 0;

  /// Approved, donors asked for the outstanding units.
  bool get lookingForDonors =>
      _isApprovedOpen && outstandingUnits > 0 && matchingAuthorized;

  /// Units ready now plus released: the rest is still being arranged.
  int get _unitsStillComing {
    final p = pickup;
    if (p == null) return 0;
    return (units - _released - p.units).clamp(0, units);
  }

  /// Confirmed donors listed for the requester (Matched Donors, W21).
  int get _confirmedDonors {
    final list = data['matchedDonors'];
    return list is List ? list.length : 0;
  }

  /// Units neither released nor ready now, while the request is still open
  /// and some blood was already readied or released ("partial").
  int get unitsStillToCome {
    if (!RequestStatus.isInProgress(status) ||
        status == RequestStatus.cancellationRequested) {
      return 0;
    }
    final ready = pickup?.units ?? 0;
    if (ready == 0 && _released == 0) return 0;
    return (units - _released - ready).clamp(0, units);
  }

  /// The extra progress step for a partial ready / release: what the
  /// requester can collect now and that the rest comes later.
  ProgressStep? get remainingUnitsStep {
    final rest = unitsStillToCome;
    if (rest == 0) return null;
    final restText = unitsLabel(rest);
    final ready = pickup?.units ?? 0;
    final now = ready > 0
        ? 'You can pick up ${unitsLabel(ready)} now. '
        : '${releasedText![0].toUpperCase()}${releasedText!.substring(1)}. ';
    final later = _confirmedDonors > 0 || status == RequestStatus.matched
        ? 'A donor was confirmed for the other $restText; you will be '
              'notified when it is ready for pickup.'
        : matchingAuthorized && outstandingUnits > 0
        ? 'The other $restText will come from a donor. You will be notified '
              'when PRC approves a donor and the blood is ready for pickup.'
        : 'PRC is arranging the other $restText. You will be notified when '
              'it is ready for pickup.';
    return ProgressStep(
      'Remaining $restText',
      '$now$later',
      ProgressStepState.active,
    );
  }

  bool get canCancel => RequestStatus.canBeCancelled(status);
  bool get isRejected => status == RequestStatus.rejected;

  /// Cancellation (W8): what PRC has already committed (shown while asking),
  /// the request waiting for PRC, and PRC's latest decline.
  List<CancellationReviewReason> get cancellationReviewReasons =>
      RequestCancellation.reviewReasons(data);
  CancellationRequest? get pendingCancellation =>
      RequestCancellation.pending(data);
  CancellationRequest? get declinedCancellation =>
      RequestCancellation.declined(data);
  bool get cancellationApprovedByPrc => RequestCancellation.approvedByPrc(data);

  /// Donor offers exist only once PRC opened the request to donors.
  bool get hasOffersStage =>
      status != RequestStatus.pending && status != RequestStatus.rejected;

  String get chipLabel =>
      pendingCancellation != null ? 'Cancellation Requested' : _statusChipLabel;

  String get _statusChipLabel => switch (status) {
    RequestStatus.pending => 'Under Review',
    RequestStatus.approved || RequestStatus.active =>
      coveredByPrcStock
          ? 'Blood Reserved at PRC'
          : lookingForDonors
          ? 'Finding Donors'
          : 'Approved',
    // "matched" is not a workflow status: confirmed donors cover the units.
    RequestStatus.matched => 'Donors Confirmed',
    RequestStatus.readyForPickup =>
      isPickupOverdue ? 'Pickup Time Passed' : 'Ready for Pickup',
    RequestStatus.cancellationRequested => 'Cancellation Requested',
    RequestStatus.fulfilled =>
      isClosedShort ? fulfillment!.closingLabel : 'Fulfilled',
    RequestStatus.rejected => 'Not Approved',
    RequestStatus.cancelled => 'Cancelled',
    RequestStatus.expired => 'Expired',
    _ => RequestStatus.label(status),
  };

  ProgressTone get tone =>
      pendingCancellation != null ? ProgressTone.amber : _statusTone;

  ProgressTone get _statusTone => switch (status) {
    RequestStatus.pending => ProgressTone.amber,
    RequestStatus.cancellationRequested => ProgressTone.amber,
    RequestStatus.approved || RequestStatus.active => ProgressTone.blue,
    RequestStatus.readyForPickup =>
      isPickupOverdue ? ProgressTone.amber : ProgressTone.green,
    RequestStatus.fulfilled =>
      isClosedShort ? ProgressTone.amber : ProgressTone.green,
    RequestStatus.matched => ProgressTone.green,
    RequestStatus.rejected => ProgressTone.red,
    _ => ProgressTone.grey,
  };

  String get calloutTitle => pendingCancellation != null
      ? 'Cancellation Requested'
      : _statusCalloutTitle;

  String get _statusCalloutTitle => switch (status) {
    RequestStatus.pending => 'Checking Blood Availability',
    RequestStatus.approved || RequestStatus.active =>
      coveredByPrcStock
          ? 'Blood Reserved at PRC'
          : lookingForDonors
          ? 'Looking for Donors'
          : 'Request Approved',
    RequestStatus.matched => 'Donors Confirmed',
    RequestStatus.readyForPickup =>
      isPickupOverdue ? 'Pickup Time Has Passed' : 'Blood Ready for Pickup',
    RequestStatus.cancellationRequested => 'Cancellation Requested',
    RequestStatus.fulfilled =>
      isClosedShort ? fulfillment!.closingLabel : 'Request Fulfilled',
    RequestStatus.rejected => 'Request Not Approved',
    RequestStatus.cancelled => 'Request Cancelled',
    RequestStatus.expired => 'Request Expired',
    _ => RequestStatus.label(status),
  };

  String get calloutMessage {
    if (pendingCancellation != null) {
      return '$prc is reviewing your cancellation request. Donors cannot '
          'respond to your request while PRC reviews it. Your request is '
          'cancelled only after PRC confirms, and you will be notified.';
    }
    if (cancellationApprovedByPrc) {
      final base = cancellationReason == null
          ? '$prc approved your cancellation request.'
          : '$prc approved your cancellation request: $cancellationReason';
      if (releasedText == null) return base;
      final sentence = base.endsWith('.') ? base : '$base.';
      return '$sentence ${releasedText![0].toUpperCase()}${releasedText!.substring(1)} '
          'before it was cancelled.';
    }
    final released = releasedText;
    final message = _statusCalloutMessage;
    // Partial releases on a request that is still open: say so.
    if (released != null &&
        RequestStatus.isInProgress(status) &&
        status != RequestStatus.readyForPickup) {
      return '$message So far: $released.';
    }
    return message;
  }

  String get _readyMessage {
    final p = pickup;
    if (p == null) return '$prc has blood ready for release.';
    final units = p.units > 0 ? unitsLabel(p.units) : 'Blood';
    final released = releasedText == null ? '' : ' ${releasedText!} so far.';
    if (isPickupOverdue) {
      return 'Pickup time has passed. PRC will contact you.$released';
    }
    final deadline = p.deadline == null
        ? ''
        : ' Pick up by ${formatDeadline(p.deadline!)}.';
    final instructions = p.instructions.isEmpty ? '' : ' ${p.instructions}';
    final coming = _unitsStillComing;
    final rest = coming == 0
        ? ''
        : ' The other ${unitsLabel(coming)} ${coming == 1 ? 'is' : 'are'} '
              'still being arranged; you will be notified when ready.';
    return '$units ready at $prc.$deadline$rest$instructions$released';
  }

  String get _approvedMessage {
    final stock = reservedUnits > 0
        ? '$prc reserved ${unitsLabel(reservedUnits)} from its blood stock'
        : null;
    if (coveredByPrcStock) {
      return '$stock for your request. Wait for the Ready for Pickup notice '
          'before going to PRC.';
    }
    if (lookingForDonors) {
      final donors =
          'asked donors with a matching blood type for '
          '${unitsLabel(outstandingUnits)}';
      return '${stock == null ? '$prc approved your request and $donors' : '$stock and $donors'}. '
          'You will be notified when the blood is ready for pickup.';
    }
    return '$prc approved your request and is checking its blood stock. If '
        'PRC needs donors, it asks donors with a matching blood type. You '
        'will be notified.';
  }

  String get _statusCalloutMessage => switch (status) {
    RequestStatus.pending =>
      '$prc is reviewing your request and checking the blood bank for '
          'available units. You will be notified of the result.',
    RequestStatus.approved || RequestStatus.active => _approvedMessage,
    RequestStatus.matched =>
      '$prc has confirmed donors for the units still needed and will '
          'coordinate the blood release. Wait for the Ready for Pickup notice '
          'before going to PRC.',
    RequestStatus.readyForPickup => _readyMessage,
    RequestStatus.fulfilled =>
      isPartiallyFulfilled
          ? '$prc completed this request with ${fulfillment!.releasedText}; '
                '${unitsLabel(fulfillment!.remaining)} could not be released. '
                'Contact PRC if blood is still needed.'
          : isClosedShort
          ? '$prc closed this request with no units released. '
                'Contact PRC if blood is still needed.'
          : '$prc has marked this request as fulfilled. We hope the patient '
                'recovers soon.',
    RequestStatus.rejected =>
      rejectionReason ??
          '$prc could not approve this request. You may submit a new one.',
    RequestStatus.cancelled =>
      cancellationReason == null
          ? 'This request was cancelled.'
          : 'This request was cancelled: $cancellationReason',
    RequestStatus.expired =>
      'This request was closed as expired under an earlier system rule. '
          'Submit a new request if blood is still needed.',
    _ => 'Status: ${RequestStatus.label(status)}',
  };

  /// Request Submitted → Under Review → Donor Matching (if needed) →
  /// Ready for Pickup → Fulfilled.
  List<ProgressStep> get steps {
    // The step the request is on (index into the list below; 0 is
    // Submitted). Matched waits for PRC to ready the blood, so both matched
    // and ready_for_pickup are on step 3; fulfilled completes step 4.
    final reached = switch (status) {
      RequestStatus.pending => 1,
      RequestStatus.approved || RequestStatus.active => 2,
      RequestStatus.matched || RequestStatus.readyForPickup => 3,
      RequestStatus.fulfilled => 4,
      RequestStatus.rejected => 1,
      // Closed early: show how far it got before closing.
      _ =>
        (fulfillment?.released ?? 0) > 0
            ? 3
            : data['reviewedAt'] != null
            ? 2
            : 1,
    };
    final stoppedAt = switch (status) {
      RequestStatus.rejected => 1, // review failed
      RequestStatus.cancelled || RequestStatus.expired => reached,
      _ => null,
    };

    ProgressStepState stateOf(int index) {
      if (stoppedAt != null) {
        if (index < stoppedAt) return ProgressStepState.done;
        if (index == stoppedAt) return ProgressStepState.stopped;
        return ProgressStepState.upcoming;
      }
      if (index < reached) return ProgressStepState.done;
      if (index == reached) {
        return status == RequestStatus.fulfilled
            ? ProgressStepState.done
            : ProgressStepState.active;
      }
      return ProgressStepState.upcoming;
    }

    return [
      ProgressStep(
        'Request Submitted',
        'Your request was sent to $prc.',
        ProgressStepState.done,
      ),
      ProgressStep(
        'Under Review by $prc',
        isRejected
            ? 'PRC did not approve this request.'
            : 'PRC checks your documents and blood availability.',
        stateOf(1),
      ),
      ProgressStep(
        'Blood Availability',
        coveredByPrcStock
            ? 'PRC reserved the blood from its stock.'
            : lookingForDonors
            ? 'PRC asked matching donors for ${unitsLabel(outstandingUnits)}.'
            : 'PRC uses its blood stock first and asks donors only if needed.',
        stateOf(2),
      ),
      ProgressStep('Ready for Pickup', _readyStepSubtitle, stateOf(3)),
      // Some units ready or released, others still to come.
      ?remainingUnitsStep,
      ProgressStep(
        isClosedShort ? fulfillment!.closingLabel : 'Request Fulfilled',
        isClosedShort
            ? 'PRC closed the request with ${fulfillment!.releasedText}.'
            : 'PRC releases every unit and closes the request.',
        stateOf(4),
      ),
    ];
  }
}
