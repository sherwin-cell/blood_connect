import 'donor_appointment.dart';
import 'donor_participation.dart';

/// Where the applicant is in the donor journey (Official Workflow §3), shown
/// at the top of My Donor Application. Same five stages PRC sees in the admin
/// portal (blood-connect-admin features/donors/donorJourney.js), with the
/// next step written for the donor.
///
///   0 Applied · 1 PRC review · 2 Visit · 3 Screening & donation · 4 Active donor
const List<String> donorJourneyStages = [
  'Applied',
  'PRC review',
  'Visit',
  'Screening & donation',
  'Active donor',
];

enum JourneyTone { waiting, action, success, stopped }

class DonorJourney {
  const DonorJourney({
    required this.current,
    required this.title,
    required this.next,
    required this.tone,
    this.ending,
    this.done = false,
  });

  /// Index in [donorJourneyStages].
  final int current;

  /// Short status, e.g. "Waiting for PRC review".
  final String title;

  /// What happens next, in the donor's words.
  final String next;
  final JourneyTone tone;

  /// Set when the journey stopped: "Rejected", "Cancelled", "Stopped donating".
  final String? ending;

  /// Reached Active donor.
  final bool done;

  static String _norm(dynamic v) => (v ?? '').toString().trim().toLowerCase();

  static Map<String, dynamic> _map(dynamic v) =>
      v is Map ? Map<String, dynamic>.from(v) : const {};

  static String _status(Map<String, dynamic> d) => _norm(
    d['applicationStatus'] ?? d['donorStatus'] ?? d['status'] ?? 'pending',
  );

  /// The visit happened: a completed appointment, or PRC recorded screening.
  static bool _visited(Map<String, dynamic> d) =>
      _norm(_map(d['appointment'])['status']) == 'completed' ||
      _norm(d['screeningStatus']).isNotEmpty ||
      d['lastScreening'] != null ||
      d['screening'] != null;

  static bool _active(Map<String, dynamic> d) =>
      d['isDonor'] == true || _norm(d['donorActivationStatus']) == 'active';

  /// "Dec 12" or "Dec 12, 2027" from 'YYYY-MM-DD'.
  static String dayLabel(String ymd, {DateTime? now}) {
    final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(ymd);
    if (m == null) return ymd;
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final year = int.parse(m[1]!);
    final label = '${months[int.parse(m[2]!) - 1]} ${int.parse(m[3]!)}';
    return year == (now ?? philippinesNow()).year ? label : '$label, $year';
  }

  static String _again(Map<String, dynamic> d) =>
      d['reapplicationAllowed'] == true
      ? 'PRC allows you to apply again.'
      : 'Ask PRC through Chat with PRC if you want to apply again.';

  static DonorJourney of(Map<String, dynamic> d, {DateTime? now}) {
    final nowPh = now ?? philippinesNow();
    final today = isoDate(nowPh);
    final status = _status(d);
    final visited = _visited(d);

    if (status == 'rejected') {
      return DonorJourney(
        current: 1,
        ending: 'Rejected',
        tone: JourneyTone.stopped,
        title: 'Application not approved',
        next: 'PRC did not approve this application. ${_again(d)}',
      );
    }
    if (status == 'cancelled') {
      return DonorJourney(
        current: visited ? 3 : 2,
        ending: 'Cancelled',
        tone: JourneyTone.stopped,
        title: 'Application cancelled',
        next: 'PRC cancelled this application at your request. ${_again(d)}',
      );
    }
    if (DonorParticipation.isWithdrawn(d)) {
      return const DonorJourney(
        current: 4,
        ending: 'Stopped donating',
        tone: JourneyTone.stopped,
        title: 'No longer a donor',
        next:
            'You stopped being a donor. Thank you for every donation you gave. '
            'Your donation history is kept.',
      );
    }
    if (status == 'cancellation_requested') {
      final previous = _norm(_map(d['cancellationRequest'])['previousStatus']);
      return DonorJourney(
        current: previous == 'approved' ? (visited ? 3 : 2) : 1,
        tone: JourneyTone.waiting,
        title: 'Cancellation requested',
        next:
            'You asked PRC to cancel this application. PRC will confirm it or '
            'keep your application.',
      );
    }
    if (status == 'pending' || status.isEmpty) {
      return const DonorJourney(
        current: 1,
        tone: JourneyTone.waiting,
        title: 'Waiting for PRC review',
        next:
            'PRC is checking your application and ID. You will get a '
            'notification when they decide.',
      );
    }

    // Approved from here on.
    if (_active(d)) {
      if (DonorParticipation.withdrawalPending(d)) {
        return const DonorJourney(
          current: 4,
          done: true,
          tone: JourneyTone.waiting,
          title: 'Active donor',
          next: 'You asked to stop being a donor. PRC will confirm it.',
        );
      }
      if (DonorParticipation.isPaused(d)) {
        return const DonorJourney(
          current: 4,
          done: true,
          tone: JourneyTone.waiting,
          title: 'Active donor · paused',
          next:
              'You paused donating, so you get no donation requests. You can '
              'resume below.',
        );
      }
      final appointment = DonorAppointment.of(d);
      if (appointment != null && appointment.isActive(today)) {
        return DonorJourney(
          current: 4,
          done: true,
          tone: JourneyTone.action,
          title: 'Active donor',
          next: _visitText(appointment, nowPh),
        );
      }
      final next = (d['nextEligibleDonationDate'] ?? '').toString();
      if (RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(next) &&
          next.compareTo(today) > 0) {
        return DonorJourney(
          current: 4,
          done: true,
          tone: JourneyTone.success,
          title: 'Active donor · resting',
          next:
              'Thank you for donating! You can give blood again from '
              '${dayLabel(next, now: nowPh)}.',
        );
      }
      return const DonorJourney(
        current: 4,
        done: true,
        tone: JourneyTone.success,
        title: 'Active donor',
        next:
            'You can book your next visit, and respond to matching blood '
            'requests with your available donated blood.',
      );
    }

    if (visited) {
      final last = _map(d['lastScreening']);
      final result = _norm(last['result']);
      if (result == 'deferred') {
        final until = (last['deferredUntil'] ?? '').toString();
        return DonorJourney(
          current: 3,
          tone: JourneyTone.waiting,
          title: 'Donation deferred',
          next: until.isEmpty
              ? 'PRC deferred your donation. Follow PRC\'s advice before your next visit.'
              : 'PRC deferred your donation until ${dayLabel(until, now: nowPh)}. '
                    'You can book a new visit after that.',
        );
      }
      if (result == 'ineligible') {
        return const DonorJourney(
          current: 3,
          tone: JourneyTone.stopped,
          title: 'Not eligible to donate',
          next:
              'PRC found that you cannot donate. Ask PRC if you have questions.',
        );
      }
      return const DonorJourney(
        current: 3,
        tone: JourneyTone.waiting,
        title: 'Screening & donation',
        next:
            'Thank you for visiting! PRC is recording your screening and '
            'donation. You become an Active Donor after your first donation.',
      );
    }

    final appointment = DonorAppointment.of(d);
    if (appointment != null && appointment.isActive(today)) {
      return DonorJourney(
        current: 2,
        tone: appointment.isConfirmed
            ? JourneyTone.action
            : JourneyTone.waiting,
        title: appointment.isConfirmed ? 'Visit confirmed' : 'Visit requested',
        next: _visitText(appointment, nowPh),
      );
    }
    return const DonorJourney(
      current: 2,
      tone: JourneyTone.action,
      title: 'Approved · book your visit',
      next:
          'PRC approved your application. Book a visit below or walk in to '
          'PRC-Sorsogon for screening and your first donation.',
    );
  }

  static String _visitText(DonorAppointment a, DateTime nowPh) {
    if (a.isRequested || a.date.isEmpty) {
      return 'PRC will confirm your visit day. You will get a notification.';
    }
    final time = a.time.isEmpty ? '' : ', ${a.time}';
    return 'Your visit is on ${dayLabel(a.date, now: nowPh)}$time at '
        '${a.location}. Bring a valid ID.';
  }
}
