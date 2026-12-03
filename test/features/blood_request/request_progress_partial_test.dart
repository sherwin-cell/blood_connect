import 'package:blood_connect/features/blood_request/domain/request_progress.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

/// Request Progress when only some units are ready or released: a
/// "Remaining" step says what to collect now and that the rest comes later.
void main() {
  final readyAt = Timestamp.fromDate(DateTime(2026, 12, 2, 9));

  RequestProgress request(Map<String, dynamic> data) =>
      RequestProgress.fromFirestore('r1', {
        'unitsRequired': 2,
        'bloodType': 'A+',
        ...data,
      }, now: DateTime(2026, 12, 2, 10));

  test('1 of 2 ready, donor authorized for the other: pick up 1 now', () {
    final p = request({
      'status': 'ready_for_pickup',
      'prcStock': {'reservedUnits': 1},
      'donorMatching': {'status': 'authorized', 'units': 1},
      'pickup': {'fromStock': 1, 'readyAt': readyAt, 'windowHours': 12},
    });
    final step = p.steps.firstWhere((s) => s.title.startsWith('Remaining'));
    expect(step.title, 'Remaining 1 unit');
    expect(
      step.subtitle,
      'You can pick up 1 unit now. The other 1 unit will come from a donor. '
      'You will be notified when PRC approves a donor and the blood is ready '
      'for pickup.',
    );
    expect(step.state, ProgressStepState.active);
  });

  test(
    'after the first unit is released, a confirmed donor covers the rest',
    () {
      final p = request({
        'status': 'active',
        'donorMatching': {'status': 'authorized', 'units': 1},
        'fulfillment': {'releasedFromStock': 1, 'releasedFromDonors': 0},
        'matchedDonors': [
          {'code': 'DNR-0001', 'bloodType': 'A+', 'status': 'matched'},
        ],
      });
      final step = p.steps.firstWhere((s) => s.title.startsWith('Remaining'));
      expect(
        step.subtitle,
        startsWith('1 of 2 units released. A donor was confirmed'),
      );
    },
  );

  test('Units Needed shows what is still needed after a release', () {
    final open = request({
      'status': 'active',
      'fulfillment': {'releasedFromStock': 1, 'releasedFromDonors': 0},
    });
    expect(open.unitsText, '1 unit (1 of 2 released)');
    // Nothing released yet, or closed: the units requested.
    expect(request({'status': 'active'}).unitsText, '2 units');
    expect(
      request({
        'status': 'fulfilled',
        'fulfillment': {'releasedFromStock': 2, 'releasedFromDonors': 0},
      }).unitsText,
      '2 units',
    );
  });

  test(
    'no Remaining step when every unit is ready, or nothing is ready yet',
    () {
      final allReady = request({
        'status': 'ready_for_pickup',
        'pickup': {'fromStock': 2, 'readyAt': readyAt, 'windowHours': 12},
      });
      expect(allReady.remainingUnitsStep, isNull);
      expect(request({'status': 'active'}).remainingUnitsStep, isNull);
      expect(allReady.steps.length, 5);
    },
  );
}
