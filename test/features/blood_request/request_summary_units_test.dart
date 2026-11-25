import 'package:blood_connect/features/blood_request/domain/request_summary.dart';
import 'package:blood_connect/features/donor/presentation/screens/compatible_requests_screen.dart';
import 'package:flutter_test/flutter_test.dart';

/// BR-05 / PB-12 (Chapter 1, Scope: "Matching applies to the outstanding
/// units"): donors see and respond to only the units PRC's stock does not
/// cover.
void main() {
  RequestSummary summary(Map<String, dynamic> extra, [String id = 'r1']) =>
      RequestSummary.fromFirestore(id, {
        'status': 'active',
        'bloodType': 'A+',
        'unitsRequired': 3,
        ...extra,
      });

  test('donors are asked for the outstanding units', () {
    final r = summary({'outstandingUnits': 1});
    expect(r.units, 1);
    expect(r.typeAndUnits, 'A+ · 1 unit');
    expect(r.isOpen, isTrue);
  });

  test('older summaries without outstandingUnits use unitsRequired', () {
    expect(summary({}).units, 3);
  });

  test('outstanding units never exceed the units requested', () {
    expect(summary({'outstandingUnits': 9}).units, 3);
  });

  test('a request PRC stock fully covers is not open to donors', () {
    final covered = summary({'outstandingUnits': 0});
    expect(covered.units, 0);
    expect(covered.isOpen, isFalse);

    final lists = BloodRequestLists.from([
      covered,
      summary({'outstandingUnits': 2}, 'r2'),
    ], donorBloodType: 'A+');
    expect([for (final r in lists.matched) r.id], ['r2']);
  });
}
