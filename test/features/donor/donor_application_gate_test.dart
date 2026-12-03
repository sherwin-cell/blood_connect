import 'package:blood_connect/features/donor/domain/donor_application_gate.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  String? reason(Map<String, dynamic>? d) =>
      DonorApplicationGate.blockReason(d);

  test('no application yet: may apply', () {
    expect(reason(null), isNull);
  });

  test('approved donor resting after a donation cannot apply again', () {
    expect(
      reason({
        'donorStatus': 'approved',
        'isDonor': true,
        'donorActivationStatus': 'active',
        'nextEligibleDonationDate': '2027-03-03',
      }),
      contains('already a blood donor'),
    );
  });

  test('approved, pending or under cancellation review cannot apply', () {
    for (final s in ['approved', 'pending', 'cancellation_requested']) {
      expect(reason({'donorStatus': s}), isNotNull, reason: s);
    }
  });

  test('rejected or cancelled: only when PRC allowed reapplication', () {
    for (final s in ['rejected', 'cancelled']) {
      expect(reason({'donorStatus': s}), isNotNull, reason: s);
      expect(
        reason({'donorStatus': s, 'reapplicationAllowed': true}),
        isNull,
        reason: s,
      );
    }
  });

  test('a donor who stopped donating is sent to PRC', () {
    expect(
      reason({'donorStatus': 'approved', 'donorActivationStatus': 'withdrawn'}),
      contains('PRC-Sorsogon'),
    );
  });
}
