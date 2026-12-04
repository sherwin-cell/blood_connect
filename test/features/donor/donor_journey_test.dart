import 'package:blood_connect/features/donor/domain/donor_journey.dart';
import 'package:flutter_test/flutter_test.dart';

/// The donor journey on My Donor Application (Official Workflow §3): same
/// five stages as the admin portal, next step in the donor's words.
void main() {
  // Dec 5, 2026 09:00 in the Philippines.
  final now = DateTime(2026, 12, 5, 9);
  DonorJourney of(Map<String, dynamic> d) => DonorJourney.of(d, now: now);

  const approved = {'applicationStatus': 'approved'};

  test('pending: PRC review', () {
    final j = of({'applicationStatus': 'pending'});
    expect(j.current, 1);
    expect(j.title, 'Waiting for PRC review');
    expect(j.tone, JourneyTone.waiting);
    expect(of({}).current, 1);
  });

  test('approved without a visit: book a visit', () {
    final j = of(approved);
    expect(j.current, 2);
    expect(j.tone, JourneyTone.action);
    expect(j.next, contains('Book a visit'));
  });

  test('visit requested, then confirmed', () {
    final requested = of({
      ...approved,
      'appointment': {'status': 'requested'},
    });
    expect(requested.title, 'Visit requested');
    expect(requested.next, contains('PRC will confirm'));

    final confirmed = of({
      ...approved,
      'appointment': {
        'status': 'scheduled',
        'date': '2026-12-08',
        'time': '8:00 AM',
      },
    });
    expect(confirmed.current, 2);
    expect(confirmed.title, 'Visit confirmed');
    expect(confirmed.next, startsWith('Your visit is on Dec 8, 8:00 AM'));
  });

  test('a past booking no longer counts as the next visit', () {
    final j = of({
      ...approved,
      'appointment': {'status': 'scheduled', 'date': '2026-12-01'},
    });
    expect(j.title, 'Approved · book your visit');
  });

  test('visited: screening, deferred, not eligible', () {
    expect(of({...approved, 'screeningStatus': 'pending'}).current, 3);
    final deferred = of({
      ...approved,
      'lastScreening': {'result': 'deferred', 'deferredUntil': '2027-01-10'},
    });
    expect(deferred.title, 'Donation deferred');
    expect(deferred.next, contains('Jan 10, 2027'));
    expect(
      of({
        ...approved,
        'lastScreening': {'result': 'ineligible'},
      }).tone,
      JourneyTone.stopped,
    );
  });

  test('active donor: ready, resting, paused, wants to stop', () {
    const active = {...approved, 'isDonor': true};
    final ready = of(active);
    expect(ready.current, 4);
    expect(ready.done, isTrue);
    expect(ready.tone, JourneyTone.success);

    final resting = of({...active, 'nextEligibleDonationDate': '2027-03-01'});
    expect(resting.title, 'Active donor · resting');
    expect(resting.next, contains('Mar 1, 2027'));

    expect(
      of({
        ...active,
        'donorPause': {'paused': true},
      }).title,
      'Active donor · paused',
    );
    expect(
      of({
        ...active,
        'withdrawalRequest': {'status': 'pending'},
      }).next,
      contains('stop being a donor'),
    );
  });

  test('journeys that stopped', () {
    final rejected = of({
      'applicationStatus': 'rejected',
      'reapplicationAllowed': true,
    });
    expect(rejected.ending, 'Rejected');
    expect(rejected.current, 1);
    expect(rejected.next, contains('PRC allows you to apply again'));

    final cancelled = of({'applicationStatus': 'cancelled'});
    expect(cancelled.ending, 'Cancelled');
    expect(cancelled.next, contains('Chat with PRC'));

    final withdrawn = of({
      ...approved,
      'isDonor': false,
      'donorActivationStatus': 'withdrawn',
    });
    expect(withdrawn.ending, 'Stopped donating');
    expect(withdrawn.current, 4);
  });

  test('cancellation requested stays on the stage it came from', () {
    expect(
      of({
        'applicationStatus': 'cancellation_requested',
        'cancellationRequest': {'previousStatus': 'pending'},
      }).current,
      1,
    );
    expect(
      of({
        'applicationStatus': 'cancellation_requested',
        'cancellationRequest': {'previousStatus': 'approved'},
      }).current,
      2,
    );
  });

  test('day labels', () {
    expect(DonorJourney.dayLabel('2026-12-25', now: now), 'Dec 25');
    expect(DonorJourney.dayLabel('2027-01-02', now: now), 'Jan 2, 2027');
    expect(DonorJourney.dayLabel('soon', now: now), 'soon');
  });
}
