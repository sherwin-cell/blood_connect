import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/constants/statuses.dart';
import '../../history/domain/history_entries.dart';

/// `request_summaries/{requestId}`: the anonymised, donor-facing copy of a
/// blood request that PRC publishes on approval (blood-connect-admin) and
/// the backend keeps in sync (expiry, cancellation, account deletion).
///
/// It never contains the patient's identity, the requester's contact
/// details, the diagnosis or the Blood Request Form, so donors read this and
/// never `blood_requests` (which only the owner and PRC may read).
///
/// The donor card shows exactly the Official Workflow §4.3 items: System
/// Request ID, Blood Type Needed, Urgency Level, Units Needed, Hospital,
/// General Location, Required Date and Required Time (when specified). The
/// blood component stays in the BRF for PRC and is not on the card.
class RequestSummary {
  const RequestSummary({
    required this.id,
    required this.status,
    required this.bloodType,
    required this.units,
    this.urgency,
    this.hospitalName,
    this.generalLocation,
    this.neededByTime,
    this.neededBy,
    this.createdAt,
    this.acceptingOffers,
    this.requestNumber,
  });

  final String id;
  final String status;
  final String bloodType;
  final int units;
  final String? urgency;

  /// Copied by PRC on approval; older summaries may not have it.
  final String? hospitalName;

  /// "Municipality, Sorsogon" (the hospital's municipality, D5); older
  /// summaries do not have it.
  final String? generalLocation;
  final DateTime? neededBy;

  /// Required time "HH:mm", only when the requester specified one.
  final String? neededByTime;
  final DateTime? createdAt;

  /// Written by PRC (admin portal and backend) since Step 4: open to donors
  /// AND units still needed from new donors. Null on older summaries, which
  /// fall back to the status and outstanding units.
  final bool? acceptingOffers;

  /// BR-YYYY-NNNNNN, the System Request ID donors see (Official Workflow
  /// §4.3). Copied by PRC and the backend; older summaries may lack it.
  final String? requestNumber;

  static String? _text(dynamic v) {
    if (v == null) return null;
    final s = v.toString().trim();
    return s.isEmpty ? null : s;
  }

  static DateTime? _date(dynamic v) => v is Timestamp ? v.toDate() : null;

  /// [units] is what donors are asked for: `outstandingUnits` (units left
  /// after PRC's reserved stock, written by the admin portal and backend),
  /// or `unitsRequired` on summaries published before that field existed.
  factory RequestSummary.fromFirestore(String id, Map<String, dynamic> data) {
    int? whole(dynamic v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');
    final outstanding = whole(data['outstandingUnits']);
    final required = whole(data['unitsRequired']) ?? 1;
    return RequestSummary(
      id: id,
      status: _text(data['status'])?.toLowerCase() ?? '',
      bloodType: (_text(data['bloodType']) ?? '').toUpperCase(),
      units: outstanding == null ? required : outstanding.clamp(0, required),
      urgency: _text(data['urgency']),
      hospitalName: _text(data['hospitalName']),
      generalLocation: _text(data['generalLocation']),
      neededBy: _date(data['neededByDate']),
      neededByTime: _text(data['neededByTime']),
      createdAt: _date(data['createdAt']),
      acceptingOffers: data['acceptingOffers'] is bool
          ? data['acceptingOffers'] as bool
          : null,
      requestNumber: _text(data['requestNumber']),
    );
  }

  /// Open to donor offers. Visibility follows the units still needed, not
  /// the status alone: a Ready for Pickup request (some units ready) stays
  /// open while PRC still needs donors for the rest. firestore.rules check
  /// the same `acceptingOffers` before accepting an offer on it.
  bool get isOpen {
    if (acceptingOffers != null) {
      return acceptingOffers! &&
          RequestStatus.listedForDonors.contains(status) &&
          units > 0;
    }
    // Older summaries: PRC opened it and PRC's stock does not already cover
    // every unit.
    return RequestStatus.isOpenToDonors(status) && units > 0;
  }

  bool get isUrgent => urgency == RequestUrgency.urgent;
  String get hospital => hospitalName ?? 'Hospital shared by PRC';

  /// "BR-2026-000123", the same request number the requester and PRC see.
  String get reference => requestReference(id, createdAt, requestNumber);

  /// "A+ · 1 unit"
  String get typeAndUnits => '$bloodType · ${unitsLabel(units)}';

  /// Fields copied onto a new offer so the donor's offer list can show
  /// them without reading the request.
  Map<String, dynamic> offerFields() => {
    'requestBloodType': bloodType,
    'urgency': urgency,
    'neededByDate': neededBy == null ? null : Timestamp.fromDate(neededBy!),
    'hospitalName': hospitalName,
  };
}
