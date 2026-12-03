import 'package:blood_connect/features/blood_request/domain/request_summary.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

/// The donor card carries the Official Workflow §4.3 items, no component.
void main() {
  test('reads General Location and Required Time; ignores a component', () {
    final s = RequestSummary.fromFirestore('r1', {
      'status': 'active',
      'bloodType': 'a+',
      'unitsRequired': 2,
      'outstandingUnits': 1,
      'urgency': 'Urgent',
      'hospitalName': 'Bulan Medicare Hospital',
      'generalLocation': 'Bulan, Sorsogon',
      'neededByDate': Timestamp.fromDate(DateTime(2026, 12, 5)),
      'neededByTime': '08:30',
      'component': 'Packed RBC', // old summaries: never shown
      'requestNumber': 'BR-2026-000123',
    });
    expect(s.generalLocation, 'Bulan, Sorsogon');
    expect(s.neededByTime, '08:30');
    expect(s.units, 1);
    expect(s.reference, 'BR-2026-000123');
  });

  test('offers copy no blood component', () {
    final s = RequestSummary.fromFirestore('r1', {
      'status': 'active',
      'bloodType': 'O+',
      'component': 'Whole Blood',
    });
    expect(s.offerFields().containsKey('component'), isFalse);
  });

  test('older summaries without location or time', () {
    final s = RequestSummary.fromFirestore('r1', {'status': 'active'});
    expect(s.generalLocation, isNull);
    expect(s.neededByTime, isNull);
  });
}
