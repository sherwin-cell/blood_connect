import '../../../core/constants/statuses.dart';
import '../../history/domain/history_entries.dart';

/// Visual tone for a Donor Status Card value.
enum DonorStatusTone { positive, waiting, blocked, neutral }

/// One labelled value on the card.
typedef DonorStatusItem = ({String value, DonorStatusTone tone});

/// What the Donor Status Card shows (Chapter 1, Scope and Definition of
/// Terms): confirmed blood type, last donation date, donation status,
/// matching status and next eligible donation date, all from PRC records:
/// `donors/{uid}` and the donor's offers. Nothing is estimated here.
class DonorStatusCardData {
  const DonorStatusCardData({
    required this.bloodType,
    required this.bloodTypeNote,
    required this.lastDonation,
    required this.donationStatus,
    required this.matchingStatus,
    required this.nextEligible,
  });

  final String bloodType;

  /// Whether PRC has confirmed the blood type (activated donors).
  final String bloodTypeNote;

  /// Latest completed donation PRC recorded, or null.
  final DateTime? lastDonation;
  final DonorStatusItem donationStatus;
  final DonorStatusItem matchingStatus;

  /// PRC's `nextEligibleDonationDate`, or null when PRC has not recorded one.
  final DateTime? nextEligible;

  /// [donor] is `donors/{uid}` (null when the user never applied);
  /// [offers] are the donor's offers; [entries] their donation history.
  factory DonorStatusCardData.from({
    required Map<String, dynamic>? donor,
    required Iterable<Map<String, dynamic>> offers,
    required List<DonationHistoryEntry> entries,
  }) {
    // PRC's blood typing at the visit (§3.4) wins over the application,
    // where the applicant may have answered "I don't know my blood type".
    final confirmedType = (donor?['confirmedBloodType'] ?? '')
        .toString()
        .trim();
    final declaredType = (donor?['bloodType'] ?? '').toString().trim();
    final rawType = confirmedType.isNotEmpty ? confirmedType : declaredType;
    final known = rawType.isNotEmpty && rawType.toLowerCase() != 'unknown';
    // Older activated donors have no confirmedBloodType: PRC confirmed the
    // application's type when activating them.
    final activated = confirmedType.isNotEmpty || donor?['isDonor'] == true;

    DateTime? last = readHistoryDate(donor?['lastDonationDate']);
    for (final e in entries) {
      final d = e.date;
      if (e.isCompleted && d != null && (last == null || d.isAfter(last))) {
        last = d;
      }
    }

    return DonorStatusCardData(
      bloodType: known ? rawType.toUpperCase() : 'Not yet known',
      bloodTypeNote: !known
          ? 'PRC records it during screening or your first donation.'
          : activated
          ? 'Confirmed by PRC'
          : 'Declared in your application; PRC confirms it at screening.',
      lastDonation: last,
      donationStatus: _donationStatus(donor),
      matchingStatus: _matchingStatus(offers),
      nextEligible: donor == null
          ? null
          : DonorEligibility.nextEligibleDate(donor),
    );
  }

  static DonorStatusItem _donationStatus(Map<String, dynamic>? donor) {
    if (donor == null) {
      return (value: 'Not a donor yet', tone: DonorStatusTone.neutral);
    }
    final application =
        (donor['donorStatus'] ?? donor['applicationStatus'] ?? donor['status'])
            ?.toString()
            .trim()
            .toLowerCase();
    if (application == DonorStatus.rejected) {
      return (value: 'Application not approved', tone: DonorStatusTone.blocked);
    }
    if (application == DonorStatus.cancellationRequested) {
      return (value: 'Cancellation requested', tone: DonorStatusTone.waiting);
    }
    if (application == DonorStatus.cancelled) {
      return (value: 'Application cancelled', tone: DonorStatusTone.blocked);
    }
    if (application != DonorStatus.approved) {
      return (value: 'Application under review', tone: DonorStatusTone.waiting);
    }
    if (donor['isDonor'] != true) {
      return (
        value: 'Approved, awaiting screening',
        tone: DonorStatusTone.waiting,
      );
    }
    final availability = donor['donationAvailabilityStatus']
        ?.toString()
        .trim();
    // Same meaning as the admin portal's "Medical Hold".
    if (availability == 'medical_hold') {
      return (value: 'On hold by PRC', tone: DonorStatusTone.blocked);
    }
    // PRC recorded a completed donation (Official Workflow §3.6): shown as
    // Donation Completed, with the last donation and next eligible date on
    // the card, even while the donor rests before the next visit.
    if (donor['donationStatus']?.toString().trim().toLowerCase() ==
        'completed') {
      return (value: 'Donation Completed', tone: DonorStatusTone.positive);
    }
    if (availability == 'on_interval') {
      return (value: 'On donation interval', tone: DonorStatusTone.waiting);
    }
    return donor['isAvailableForDonation'] == true
        ? (value: 'Available to donate', tone: DonorStatusTone.positive)
        : (value: 'Not available', tone: DonorStatusTone.blocked);
  }

  static DonorStatusItem _matchingStatus(
    Iterable<Map<String, dynamic>> offers,
  ) {
    final statuses = [
      for (final o in offers) o['status']?.toString().trim().toLowerCase(),
    ];
    // The donor's donated blood is assigned to a request they chose
    // (Official Workflow §4.4-§4.5).
    final assigned = offers.any(
      (o) =>
          o['status']?.toString().trim().toLowerCase() == OfferStatus.donated &&
          o['source']?.toString().trim().toLowerCase() ==
              OfferStatus.sourceDonation,
    );
    if (assigned) {
      return (value: 'Assigned to a request', tone: DonorStatusTone.positive);
    }
    // Older offers, made before donors responded with donated blood.
    if (statuses.any(
      (s) => s == OfferStatus.approved || s == OfferStatus.legacyAccepted,
    )) {
      return (value: 'Confirmed by PRC', tone: DonorStatusTone.positive);
    }
    if (statuses.contains(OfferStatus.pending)) {
      return (value: 'Waiting for PRC', tone: DonorStatusTone.waiting);
    }
    return (value: 'No active match', tone: DonorStatusTone.neutral);
  }
}
