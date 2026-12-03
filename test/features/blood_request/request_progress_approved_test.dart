import 'package:blood_connect/features/blood_request/domain/request_progress.dart';
import 'package:flutter_test/flutter_test.dart';

/// Activity for an approved request follows Official Workflow §2.2: PRC
/// stock first, donors only after PRC authorizes donor matching.
void main() {
  RequestProgress approved(Map<String, dynamic> extra) =>
      RequestProgress.fromFirestore('r1', {
        'status': 'active',
        'unitsRequired': 2,
        'bloodType': 'A+',
        ...extra,
      });

  test('approved, matching not authorized: PRC is checking its stock', () {
    final p = approved({
      'donorMatching': {'status': 'not_authorized'},
    });
    expect(p.chipLabel, 'Approved');
    expect(p.calloutTitle, 'Request Approved');
    expect(p.calloutMessage, contains('checking its blood stock'));
    expect(p.steps[2].title, 'Blood Availability');
  });

  test('PRC stock covers every unit: blood reserved, wait for the notice', () {
    final p = approved({
      'donorMatching': {'status': 'not_authorized'},
      'prcStock': {'reservedUnits': 2},
    });
    expect(p.chipLabel, 'Blood Reserved at PRC');
    expect(
      p.calloutMessage,
      'PRC-Sorsogon reserved 2 units from its blood stock for your request. '
      'Wait for the Ready for Pickup notice before going to PRC.',
    );
  });

  test('part from stock, donors authorized for the rest', () {
    final p = approved({
      'donorMatching': {'status': 'authorized', 'units': 1},
      'prcStock': {'reservedUnits': 1},
    });
    expect(p.chipLabel, 'Finding Donors');
    expect(
      p.calloutMessage,
      'PRC-Sorsogon reserved 1 unit from its blood stock and asked donors '
      'with a matching blood type for 1 unit. You will be notified when the '
      'blood is ready for pickup.',
    );
  });

  test(
    'legacy approved request (no donorMatching) is still looking for donors',
    () {
      expect(approved({}).chipLabel, 'Finding Donors');
    },
  );
}
