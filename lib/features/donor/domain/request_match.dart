import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/constants/statuses.dart';
import '../../blood_request/domain/request_progress.dart';

/// Where donor matching stands for one approved blood request.
enum MatchState {
  /// PRC assigned at least one donor (or marked the request matched).
  matched,

  /// Donors responded and are waiting for PRC review.
  inProgress,

  /// No donor has responded yet.
  noMatch,
}

DateTime? _date(dynamic v) {
  if (v is Timestamp) return v.toDate();
  if (v is DateTime) return v;
  return null;
}

/// A donor assigned to a request, as the requester may see them (Official
/// Workflow §4.6): an anonymised code, blood type and matching or donation
/// status. Never the donor's name, contact, photo or account ID.
///
/// Read from blood_requests/{id}.matchedDonors, which blood_connect_backend
/// (notifications/matched_donors.py) builds from the offers PRC confirmed.
/// Requesters cannot read offers themselves (firestore.rules, W21).
class MatchedDonor {
  const MatchedDonor({
    required this.code,
    required this.bloodType,
    required this.donated,
    this.bloodTypeConfirmed = false,
    this.confirmedAt,
    this.donatedAt,
  });

  factory MatchedDonor.fromEntry(Map<String, dynamic> data) {
    final blood = (data['bloodType'] ?? '—').toString().trim().toUpperCase();
    return MatchedDonor(
      code: donorCode(data['code']),
      bloodType: blood.isEmpty ? '—' : blood,
      donated: data['status']?.toString().trim().toLowerCase() == donatedStatus,
      bloodTypeConfirmed: data['bloodTypeConfirmed'] == true,
      confirmedAt: _date(data['confirmedAt']),
      donatedAt: _date(data['donatedAt']),
    );
  }

  /// matchedDonors[].status values (backend matched_donors.py).
  static const matchedStatus = 'matched';
  static const donatedStatus = 'donated';

  /// The PRC-assigned code, e.g. "DNR-0023", or null while PRC has not
  /// assigned one yet.
  final String? code;
  final String bloodType;

  /// The type comes from PRC's blood typing of the donation (§3.4, §4.6).
  final bool bloodTypeConfirmed;
  final bool donated;
  final DateTime? confirmedAt;
  final DateTime? donatedAt;

  /// Shown in place of a code PRC has not assigned yet.
  static const pendingCodeLabel = 'Code pending';

  /// [code], or [pendingCodeLabel] while there is none.
  String get displayCode => code ?? pendingCodeLabel;

  bool get hasCode => code != null;

  /// The offer's stored `donorCode` when it is a real PRC code, else null.
  ///
  /// Codes are assigned in sequence (DNR-0001, DNR-0002, ...; more digits
  /// after DNR-9999) from counters/donorCodes by the admin portal, or by the
  /// backend as a safety net. The app never makes one up: a locally
  /// derived code could equal another donor's real code, so the requester
  /// would see, and PRC would search for, the wrong donor.
  static String? donorCode(dynamic stored) {
    final s = stored?.toString().trim().toUpperCase() ?? '';
    return RegExp(r'^DNR-\d{4,}$').hasMatch(s) ? s : null;
  }
}

/// An approved blood request with the donors assigned to it.
class RequestMatch {
  RequestMatch(this.request)
    : donors = [
        for (final entry in _list(request.data['matchedDonors']))
          MatchedDonor.fromEntry(entry),
      ]..sort(_byConfirmed),
      pendingResponses = _count(request.data['pendingDonorResponses']);

  final RequestProgress request;
  final List<MatchedDonor> donors;

  /// Donor responses still waiting for PRC (a count only; who they are is
  /// never shown to the requester).
  final int pendingResponses;

  static List<Map<String, dynamic>> _list(dynamic value) => [
    if (value is List)
      for (final e in value)
        if (e is Map) Map<String, dynamic>.from(e),
  ];

  static int _count(dynamic value) =>
      value is num && value > 0 ? value.toInt() : 0;

  /// Statuses PRC reached after approving the request: the ones listed in
  /// Matched Donors.
  static const listedStatuses = [
    RequestStatus.approved,
    RequestStatus.active,
    RequestStatus.matched,
    RequestStatus.readyForPickup,
    RequestStatus.fulfilled,
  ];

  static bool isListed(String? status) =>
      listedStatuses.contains(status?.trim().toLowerCase());

  static int _byConfirmed(MatchedDonor a, MatchedDonor b) {
    final x = a.confirmedAt, y = b.confirmedAt;
    if (x == null || y == null) return x == null ? (y == null ? 0 : 1) : -1;
    return x.compareTo(y);
  }

  String get status => request.status;

  /// PRC approved the request but has not authorized donor matching yet
  /// (Official Workflow §2.2 B): donors are not asked until it does.
  /// Requests approved before this existed have no donorMatching.
  bool get awaitingMatchingAuthorization {
    final matching = request.data['donorMatching'];
    return matching is Map &&
        matching['status']?.toString().trim().toLowerCase() != 'authorized';
  }

  MatchState get state {
    if (donors.isNotEmpty ||
        status == RequestStatus.matched ||
        status == RequestStatus.fulfilled) {
      return MatchState.matched;
    }
    return pendingResponses > 0 ? MatchState.inProgress : MatchState.noMatch;
  }

  /// PRC fulfilled the request, or every confirmed donor has donated.
  bool get isCompleted =>
      status == RequestStatus.fulfilled ||
      (donors.isNotEmpty && donors.every((d) => d.donated));

  DateTime? get approvedAt => _date(request.data['reviewedAt']);

  DateTime? get matchedAt =>
      donors.map((d) => d.confirmedAt).nonNulls.firstOrNull ??
      _date(request.data['matchedAt']);

  DateTime? get completedAt {
    final fulfilled = _date(request.data['fulfilledAt']);
    if (fulfilled != null) return fulfilled;
    final donated = donors.map((d) => d.donatedAt).nonNulls.toList()..sort();
    return donated.lastOrNull;
  }

  /// List badge label.
  String get stateLabel => switch (state) {
    MatchState.matched => 'Matched Donor',
    MatchState.inProgress => 'Matching in Progress',
    MatchState.noMatch => 'No Match Yet',
  };

  /// Detail screen status pill.
  String get detailLabel => isCompleted
      ? 'Donation Completed'
      : state == MatchState.matched
      ? 'Donor Matched'
      : stateLabel;
}
