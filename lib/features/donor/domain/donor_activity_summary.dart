import 'package:intl/intl.dart';

import '../../../core/constants/statuses.dart';
import 'donor_appointment.dart';

/// One line of the donor's progress in Activity: a value and an optional
/// detail under it.
typedef DonorActivityLine = ({String value, String? detail});

/// What Activity › Donation shows about the donor besides their donation
/// responses (Official Workflow §6.1 #7): the application review, the PRC
/// visit (appointment or walk-in) and the latest donation PRC recorded.
class DonorActivitySummary {
  DonorActivitySummary._();

  /// The application status; an activated donor reads "Active Donor".
  static String applicationLabel(Map<String, dynamic> donor) {
    final status =
        (donor['applicationStatus'] ?? donor['donorStatus'] ?? donor['status'])
            ?.toString()
            .trim()
            .toLowerCase();
    if (status == DonorStatus.approved && donor['isDonor'] == true) {
      return 'Active Donor';
    }
    return DonorStatus.label(status);
  }

  static String _day(String iso) {
    final d = DateTime.tryParse(iso);
    return d == null ? iso : DateFormat('MMM d, y').format(d);
  }

  /// The donor's latest visit, or null when they never booked or walked in.
  static DonorActivityLine? visit(Map<String, dynamic> donor) {
    final a = DonorAppointment.of(donor);
    if (a == null) return null;
    final when = [
      if (a.date.isNotEmpty) _day(a.date),
      if (a.time.isNotEmpty) a.time,
    ].join(' · ');
    final movedFrom = a.data['movedFrom'];
    final moved =
        a.isConfirmed &&
        movedFrom is Map &&
        (movedFrom['date'] ?? '').toString() != a.date;
    final value = moved
        ? 'Moved by PRC'
        : switch (a.status) {
            'requested' => 'Waiting for PRC to confirm',
            'scheduled' => 'Confirmed',
            'completed' =>
              a.isWalkIn ? 'Walk-in visit recorded' : 'Visit recorded',
            'no_show' => 'Missed',
            'cancelled' => 'Cancelled by PRC',
            'declined' => 'Not confirmed',
            _ => a.status,
          };
    final reason = (moved || a.status == 'cancelled' || a.status == 'declined')
        ? a.reason
        : '';
    final detail = [
      if (when.isNotEmpty) when,
      if (reason.isNotEmpty) reason,
    ].join(' — ');
    return (value: value, detail: detail.isEmpty ? null : detail);
  }

  /// PRC's status of a recorded donation (`donations.availabilityStatus`).
  static String availabilityLabel(String? status) =>
      switch (status?.trim().toLowerCase()) {
        'pending_lab' => 'Waiting for lab results',
        'available' => 'Available – choose a request',
        'assigned' => 'Assigned to a request',
        'released' => 'Released by PRC',
        'prc_stock' => 'Added to PRC blood supply',
        'not_usable' => 'Not usable for matching',
        _ => 'Recorded by PRC',
      };

  /// The newest donation PRC recorded, or null before the first one.
  static DonorActivityLine? latestDonation(
    Iterable<Map<String, dynamic>> donations,
  ) {
    Map<String, dynamic>? latest;
    for (final d in donations) {
      if (latest == null ||
          '${d['collectionDate']}'.compareTo('${latest['collectionDate']}') >
              0) {
        latest = d;
      }
    }
    if (latest == null) return null;
    final date = (latest['collectionDate'] ?? '').toString();
    return (
      value: availabilityLabel(latest['availabilityStatus']?.toString()),
      detail: date.isEmpty ? null : 'Donated ${_day(date)}',
    );
  }
}
