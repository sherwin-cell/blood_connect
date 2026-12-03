import 'package:blood_connect/features/history/domain/history_entries.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // An applicant who answered "I don't know"; PRC confirmed A+ at the visit.
  final donor = <String, dynamic>{
    'bloodType': 'Unknown',
    'confirmedBloodType': 'A+',
    'collection': {
      'status': 'completed',
      'date': '2026-12-03',
      'units': 1,
      'donationId': 'u1_2026-12-03',
    },
  };
  final record = MapEntry('u1_2026-12-03', <String, dynamic>{
    'donorId': 'u1',
    'userId': 'u1',
    'confirmedBloodType': 'A+',
    'collectionDate': '2026-12-03',
    'units': 1,
    'outcome': 'completed',
    'donationType': 'whole_blood',
    'availabilityStatus': 'available',
  });

  test('a recorded donation shows the PRC-confirmed blood type', () {
    final list = DonationHistoryEntry.combine(
      uid: 'u1',
      offers: const [],
      donor: donor,
      donations: [record],
    );
    expect(list, hasLength(1)); // not listed twice with the activation
    expect(list.single.bloodType, 'A+');
    expect(list.single.donationType, 'Whole Blood');
    expect(list.single.source, DonationSource.donationRecord);
  });

  test('activation entry never shows the word Unknown', () {
    final list = DonationHistoryEntry.combine(
      uid: 'u1',
      offers: const [],
      donor: donor,
    );
    expect(list.single.bloodType, 'A+');
    final unconfirmed = DonationHistoryEntry.combine(
      uid: 'u1',
      offers: const [],
      donor: {...donor}..remove('confirmedBloodType'),
    );
    expect(unconfirmed.single.bloodType, 'Not yet confirmed');
  });

  test('a response with a donation is not listed twice', () {
    final list = DonationHistoryEntry.combine(
      uid: 'u1',
      offers: [
        const MapEntry('u1_2026-12-03', {
          'status': 'donated',
          'donationId': 'u1_2026-12-03',
          'confirmedBloodType': 'A+',
        }),
      ],
      donations: [
        MapEntry(record.key, {...record.value, 'allocatedRequestId': 'r9'}),
      ],
    );
    expect(list, hasLength(1));
    expect(list.single.requestId, 'r9');
  });
}
