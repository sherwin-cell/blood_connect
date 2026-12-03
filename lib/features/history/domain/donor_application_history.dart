import 'history_entries.dart';

/// One donor application in History (Official Workflow §3.2: "Previous
/// applications remain available in History"; "The cancelled application
/// remains in History").
///
/// donors/{uid} holds the latest application; reapplying replaces it. PRC
/// keeps a copy of every application it closes (rejected, or cancellation
/// confirmed) in `donor_application_history/{uid}_{applicationKey}`, written
/// by the admin portal. The key is the submission time in milliseconds.
class DonorApplicationHistoryEntry {
  const DonorApplicationHistoryEntry({
    required this.id,
    required this.status,
    required this.isCurrent,
    this.appliedAt,
    this.decidedAt,
    this.reason,
    this.prcNote,
    this.reapplicationAllowed,
    this.declaredBloodType,
    this.confirmedBloodType,
  });

  final String id;

  /// pending, approved, active, cancellation_requested, rejected,
  /// cancelled or withdrawn.
  final String status;

  /// The application in donors/{uid} (it opens My Donor Application).
  final bool isCurrent;
  final DateTime? appliedAt;

  /// When PRC rejected it or confirmed its cancellation.
  final DateTime? decidedAt;

  /// The rejection reason, or the applicant's reason for cancelling.
  final String? reason;

  /// PRC's note when it confirmed a cancellation.
  final String? prcNote;

  /// Whether PRC allowed a new application (closed applications only).
  final bool? reapplicationAllowed;

  /// The blood type the applicant declared ("Unknown" when not known).
  final String? declaredBloodType;

  /// The blood type PRC confirmed by blood typing at the visit (§3.4), or
  /// null when PRC has not typed the applicant (yet).
  final String? confirmedBloodType;

  bool get isClosed => status == 'rejected' || status == 'cancelled';

  static String? _text(dynamic value) {
    final s = value?.toString().trim();
    return (s == null || s.isEmpty) ? null : s;
  }

  /// A real blood type, upper case; never "Unknown".
  static String? _bloodType(dynamic value) {
    final t = _text(value)?.toUpperCase();
    return (t == null || t == 'UNKNOWN') ? null : t;
  }

  /// The submission time in ms, as the admin portal computes it.
  static String applicationKeyOf(Map<String, dynamic> donor) {
    final date =
        readHistoryDate(donor['appliedForDonorAt']) ??
        readHistoryDate(donor['createdAt']);
    return '${date?.millisecondsSinceEpoch ?? 0}';
  }

  static String _currentStatus(Map<String, dynamic> donor) {
    if ((donor['donorActivationStatus'] ?? '').toString() == 'withdrawn') {
      return 'withdrawn';
    }
    final status =
        _text(
          donor['applicationStatus'] ?? donor['donorStatus'] ?? donor['status'],
        )?.toLowerCase() ??
        'pending';
    if (status == 'approved' && donor['isDonor'] == true) return 'active';
    return status;
  }

  static DonorApplicationHistoryEntry _fromCopy(
    String id,
    Map<String, dynamic> data,
  ) => DonorApplicationHistoryEntry(
    id: id,
    status: _text(data['outcome'])?.toLowerCase() ?? 'rejected',
    isCurrent: false,
    appliedAt: readHistoryDate(data['appliedAt']),
    decidedAt: readHistoryDate(data['decidedAt']),
    reason: _text(data['reason']),
    prcNote: _text(data['prcNote']),
    reapplicationAllowed: data['reapplicationAllowed'] is bool
        ? data['reapplicationAllowed'] as bool
        : null,
    declaredBloodType: _text(data['bloodType']),
    confirmedBloodType: _bloodType(data['confirmedBloodType']),
  );

  static DonorApplicationHistoryEntry _fromCurrent(
    String uid,
    Map<String, dynamic> donor,
  ) {
    final status = _currentStatus(donor);
    final cancellation = donor['cancellationRequest'];
    final cancel = cancellation is Map ? cancellation : const {};
    return DonorApplicationHistoryEntry(
      id: '${uid}_${applicationKeyOf(donor)}',
      status: status,
      isCurrent: true,
      appliedAt:
          readHistoryDate(donor['appliedForDonorAt']) ??
          readHistoryDate(donor['createdAt']),
      decidedAt: switch (status) {
        'rejected' => readHistoryDate(donor['reviewedAt']),
        'cancelled' => readHistoryDate(donor['cancelledAt']),
        _ => null,
      },
      reason: switch (status) {
        'rejected' => _text(donor['rejectionReason']),
        'cancelled' || 'cancellation_requested' => _text(cancel['reason']),
        _ => null,
      },
      prcNote: status == 'cancelled' ? _text(cancel['decisionNote']) : null,
      reapplicationAllowed:
          (status == 'rejected' || status == 'cancelled') &&
              donor['reapplicationAllowed'] is bool
          ? donor['reapplicationAllowed'] as bool
          : null,
      declaredBloodType: _text(donor['bloodType']),
      confirmedBloodType: _bloodType(donor['confirmedBloodType']),
    );
  }

  /// The latest application ([donor], null if the user never applied) and
  /// PRC's copies of closed ones, newest first. A closed latest application
  /// that PRC already copied is listed once.
  static List<DonorApplicationHistoryEntry> combine({
    required String uid,
    required Map<String, dynamic>? donor,
    required Iterable<MapEntry<String, Map<String, dynamic>>> history,
  }) {
    final copies = [for (final h in history) _fromCopy(h.key, h.value)];
    final entries = [...copies];
    if (donor != null) {
      final current = _fromCurrent(uid, donor);
      final alreadyCopied =
          current.isClosed && copies.any((c) => c.id == current.id);
      if (!alreadyCopied) entries.add(current);
    }
    final epoch = DateTime.fromMillisecondsSinceEpoch(0);
    entries.sort((a, b) {
      final byDate = (b.appliedAt ?? epoch).compareTo(a.appliedAt ?? epoch);
      if (byDate != 0) return byDate;
      return a.isCurrent == b.isCurrent ? 0 : (a.isCurrent ? -1 : 1);
    });
    return entries;
  }
}
