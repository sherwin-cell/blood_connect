import 'package:blood_connect/features/donor/domain/donor_appointment.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Philippine time; donor rests until 2027-03-03.
  final resting = <String, dynamic>{
    'donorStatus': 'approved',
    'isDonor': true,
    'nextEligibleDonationDate': '2027-03-03',
  };

  test('hidden during the rest period after a donation', () {
    expect(showVisitCard(resting, now: DateTime(2026, 12, 3)), isFalse);
    expect(showVisitCard(resting, now: DateTime(2027, 3, 1)), isFalse);
  });

  test('shown from the day before the next eligible date', () {
    expect(showVisitCard(resting, now: DateTime(2027, 3, 2)), isTrue);
    expect(showVisitCard(resting, now: DateTime(2027, 3, 3)), isTrue);
    expect(showVisitCard(resting, now: DateTime(2027, 6, 1)), isTrue);
  });

  test('shown when there is no next eligible date (first visit)', () {
    expect(
      showVisitCard({'donorStatus': 'approved'}, now: DateTime(2026, 12, 3)),
      isTrue,
    );
  });

  test('a booking already made is always shown', () {
    expect(
      showVisitCard({
        ...resting,
        'appointment': {'status': 'scheduled', 'date': '2026-12-10'},
      }, now: DateTime(2026, 12, 3)),
      isTrue,
    );
  });
}
