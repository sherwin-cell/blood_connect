import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/constants/statuses.dart';

/// Step 4 (Ready for Pickup, partial fulfillment): the release records PRC
/// keeps on `blood_requests/{id}` (admin portal only; firestore.rules keep
/// requesters from writing them). The app only reads and displays them.
///
/// Same formulas as blood-connect-admin `src/services/firestore/
/// fulfillment.js` and blood_connect_backend `prc_stock/model.py`, checked
/// against the same table (`test/fixtures/fulfillment_cases.json`):
///
/// * remaining = N - Rs - Rd (what the requester has not received)
/// * outstanding = N - S - Rs - Rd (what must still come from donors)
/// * coverage = confirmed donors + collected offers PRC has not assessed
///   (1 expected each) + allocated donor units not released yet
/// * stillNeeded = outstanding - coverage (new donors still needed)
class FulfillmentQuantities {
  const FulfillmentQuantities({
    required this.requested,
    required this.reservedStock,
    required this.releasedFromStock,
    required this.releasedFromDonors,
    required this.confirmedDonors,
    required this.unassessed,
    required this.allocatedOpen,
    required this.readyStock,
    required this.readyDonor,
  });

  final int requested;
  final int reservedStock;
  final int releasedFromStock;
  final int releasedFromDonors;
  final int confirmedDonors;
  final int unassessed;
  final int allocatedOpen;
  final int readyStock;
  final int readyDonor;

  int get released => releasedFromStock + releasedFromDonors;
  int get readyTotal => readyStock + readyDonor;
  int get remaining => _floor(requested - released);
  int get outstanding => _floor(requested - reservedStock - released);
  int get coverage => confirmedDonors + unassessed + allocatedOpen;
  int get stillNeeded => _floor(outstanding - coverage);

  static int _floor(int v) => v < 0 ? 0 : v;

  /// A stored count: a whole number of 0 or more; anything else is 0.
  static int count(dynamic v) => v is int && v >= 0 ? v : 0;

  static int unitsRequested(Map<String, dynamic> request) {
    final v = request['unitsRequired'] ?? request['unitsNeeded'];
    final n = v is num ? v.toInt() : int.tryParse('${v ?? ''}');
    return n == null || n < 1 ? 1 : n;
  }

  /// [offers]: `[{id, status}]`; empty when only the request is known (the
  /// requester's own screens, which do not need donor coverage).
  factory FulfillmentQuantities.of(
    Map<String, dynamic> request, {
    List<Map<String, dynamic>> offers = const [],
  }) {
    final stock = request['prcStock'];
    final reservedRaw = stock is Map ? stock['reservedUnits'] : null;
    final f = request['fulfillment'];
    final pickup = request['pickup'];
    final collections = request['donorCollections'];
    final records = <String, Map>{
      if (collections is Map)
        for (final e in collections.entries)
          if (e.value is Map) '${e.key}': e.value as Map,
    };

    var confirmed = 0, unassessed = 0;
    for (final offer in offers) {
      final s = offer['status']?.toString().trim().toLowerCase();
      if (s == OfferStatus.approved || s == OfferStatus.legacyAccepted) {
        confirmed++;
      } else if (s == OfferStatus.donated &&
          !records.containsKey(offer['id'])) {
        unassessed++;
      }
    }
    var allocatedOpen = 0, readyDonor = 0;
    for (final c in records.values) {
      allocatedOpen += count(c['allocatedUnits']) - count(c['releasedUnits']);
      readyDonor += count(c['readyUnits']);
    }
    return FulfillmentQuantities(
      requested: unitsRequested(request),
      reservedStock: reservedRaw is num && reservedRaw > 0
          ? reservedRaw.toInt()
          : 0,
      releasedFromStock: f is Map ? count(f['releasedFromStock']) : 0,
      releasedFromDonors: f is Map ? count(f['releasedFromDonors']) : 0,
      confirmedDonors: confirmed,
      unassessed: unassessed,
      allocatedOpen: allocatedOpen,
      readyStock: pickup is Map ? count(pickup['fromStock']) : 0,
      readyDonor: readyDonor,
    );
  }
}

/// The current pickup while units are ready (`blood_requests/{id}.pickup`).
class PickupWindow {
  const PickupWindow({
    required this.units,
    required this.instructions,
    this.readyAt,
    this.windowHours = defaultHours,
  });

  /// The approved "12-hour reservation period"; each extension adds 12.
  static const defaultHours = 12;

  final int units;
  final String instructions;

  /// Server time PRC marked the blood ready (null until the server sets it).
  final DateTime? readyAt;
  final int windowHours;

  /// readyAt + windowHours; null until readyAt is known.
  DateTime? get deadline => readyAt?.add(Duration(hours: windowHours));

  bool isOverdue(DateTime now) => deadline != null && now.isAfter(deadline!);

  static PickupWindow? of(Map<String, dynamic> request) {
    final raw = request['pickup'];
    if (raw is! Map) return null;
    final q = FulfillmentQuantities.of(request);
    final readyAt = raw['readyAt'];
    final hours = FulfillmentQuantities.count(raw['windowHours']);
    return PickupWindow(
      units: q.readyTotal,
      instructions: raw['instructions']?.toString().trim() ?? '',
      readyAt: readyAt is Timestamp
          ? readyAt.toDate()
          : readyAt is DateTime
          ? readyAt
          : null,
      windowHours: hours > 0 ? hours : defaultHours,
    );
  }
}

/// Requested, released and remaining units of a request, for "2 of 3 units
/// released" and "Completed — Partially Fulfilled". Null when PRC has no
/// release record (requests closed before Step 4 stay plain "Fulfilled":
/// no count is assumed).
class FulfillmentProgress {
  const FulfillmentProgress({required this.requested, required this.released});

  final int requested;
  final int released;

  int get remaining => released >= requested ? 0 : requested - released;

  /// Fewer units released than requested (closing short).
  bool get isShort => released < requested;

  /// Some, but not all, units released.
  bool get isPartial => released > 0 && released < requested;

  /// "Completed — Partially Fulfilled" when some units were released,
  /// "Closed — No Units Released" when none were.
  String get closingLabel => released > 0 ? partialLabel : noneReleasedLabel;

  /// "2 of 3 units released"
  String get releasedText =>
      '$released of ${requested == 1 ? '1 unit' : '$requested units'} released';

  static const partialLabel = 'Completed — Partially Fulfilled';
  static const noneReleasedLabel = 'Closed — No Units Released';

  static FulfillmentProgress? of(Map<String, dynamic> request) {
    if (request['fulfillment'] is! Map) return null;
    final q = FulfillmentQuantities.of(request);
    return FulfillmentProgress(requested: q.requested, released: q.released);
  }

  /// Fulfilled with some, but not all, units released.
  static bool isPartiallyFulfilled(Map<String, dynamic> request) {
    final status = request['status']?.toString().trim().toLowerCase();
    final p = of(request);
    return status == RequestStatus.fulfilled && p != null && p.isPartial;
  }
}
