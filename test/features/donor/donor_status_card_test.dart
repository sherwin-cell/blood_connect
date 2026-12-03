import 'package:blood_connect/features/dashboard/presentation/views/history_tab_view.dart';
import 'package:blood_connect/features/donor/domain/donor_status_card.dart';
import 'package:blood_connect/features/history/domain/history_entries.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// BR-15 (Chapter 1, Scope and Definition of Terms): the Donor Status Card
/// shows the confirmed blood type, last donation date, donation status,
/// matching status and next eligible donation date from PRC records.
void main() {
  Map<String, dynamic> activeDonor({
    String bloodType = 'O+',
    bool available = true,
    String? availability,
    String? next = '2026-03-01',
    String? last = '2025-12-01',
  }) => {
    'donorStatus': 'approved',
    'isDonor': true,
    'bloodType': bloodType,
    'isAvailableForDonation': available,
    'donationAvailabilityStatus': ?availability,
    'nextEligibleDonationDate': ?next,
    'lastDonationDate': ?last,
  };

  DonorStatusCardData card(
    Map<String, dynamic>? donor, [
    List<Map<String, dynamic>> offers = const [],
  ]) => DonorStatusCardData.from(donor: donor, offers: offers, entries: []);

  group('DonorStatusCardData', () {
    test('activated donor: PRC values', () {
      final c = card(activeDonor());
      expect(c.bloodType, 'O+');
      expect(c.bloodTypeNote, 'Confirmed by PRC');
      expect(c.donationStatus.value, 'Available to donate');
      expect(c.matchingStatus.value, 'No active match');
      expect(c.nextEligible, DateTime(2026, 3, 1));
      expect(c.lastDonation, DateTime(2025, 12, 1));
    });

    test('donation status follows the application and PRC availability', () {
      expect(
        card({
          'donorStatus': 'pending',
          'bloodType': 'A+',
        }).donationStatus.value,
        'Application under review',
      );
      expect(
        card({'donorStatus': 'rejected'}).donationStatus.value,
        'Application not approved',
      );
      expect(
        card({
          'donorStatus': 'approved',
          'isDonor': false,
        }).donationStatus.value,
        'Approved, awaiting screening',
      );
      expect(
        card(
          activeDonor(available: false, availability: 'on_interval'),
        ).donationStatus.value,
        'On donation interval',
      );
      expect(
        card(
          activeDonor(available: false, availability: 'medical_hold'),
        ).donationStatus.value,
        'On hold by PRC',
      );
      expect(
        card(activeDonor(available: false)).donationStatus.value,
        'Not available',
      );
    });

    test('blood type: declared vs confirmed vs unknown', () {
      expect(
        card({'donorStatus': 'pending', 'bloodType': 'b-'}).bloodTypeNote,
        startsWith('Declared'),
      );
      final unknown = card({'donorStatus': 'pending', 'bloodType': 'Unknown'});
      expect(unknown.bloodType, 'Not yet known');
    });

    test('a recorded donation shows Donation Completed (§3.6)', () {
      final c = card({
        ...activeDonor(available: false, availability: 'on_interval'),
        'donationStatus': 'completed',
      });
      expect(c.donationStatus.value, 'Donation Completed');
      expect(c.donationStatus.tone, DonorStatusTone.positive);
      // PRC's hold still wins.
      expect(
        card({
          ...activeDonor(available: false, availability: 'medical_hold'),
          'donationStatus': 'completed',
        }).donationStatus.value,
        'On hold by PRC',
      );
    });

    test('matching status follows donation responses (§4.5)', () {
      expect(
        card(activeDonor(), [
          {'status': 'donated', 'source': 'donation'},
        ]).matchingStatus.value,
        'Assigned to a request',
      );
      expect(
        card(activeDonor(), [
          {'status': 'not_used', 'source': 'donation'},
        ]).matchingStatus.value,
        'No active match',
      );
      expect(
        card(activeDonor(), [
          {'status': 'pending'},
        ]).matchingStatus.value,
        'Waiting for PRC',
      );
    });

    test('PRC-confirmed blood type wins over the application (§3.4)', () {
      // Applied with "I don't know my blood type yet"; PRC typed it at the
      // visit. Approved but not yet activated (first donation pending lab).
      final typed = card({
        'donorStatus': 'approved',
        'bloodType': 'Unknown',
        'confirmedBloodType': 'ab-',
      });
      expect(typed.bloodType, 'AB-');
      expect(typed.bloodTypeNote, 'Confirmed by PRC');

      // PRC's blood typing differs from what the applicant declared.
      final corrected = card({
        ...activeDonor(bloodType: 'A+'),
        'confirmedBloodType': 'O+',
      });
      expect(corrected.bloodType, 'O+');
      expect(corrected.bloodTypeNote, 'Confirmed by PRC');
    });

    test('matching status: confirmed beats pending beats none', () {
      expect(
        card(activeDonor(), [
          {'status': 'pending'},
          {'status': 'approved'},
        ]).matchingStatus.value,
        'Confirmed by PRC',
      );
      expect(
        card(activeDonor(), [
          {'status': 'pending'},
          {'status': 'rejected'},
        ]).matchingStatus.value,
        'Waiting for PRC',
      );
      expect(
        card(activeDonor(), [
          {'status': 'donated'},
          {'status': 'withdrawn'},
        ]).matchingStatus.value,
        'No active match',
      );
    });

    test('next eligible date is never estimated', () {
      // PRC has not recorded a next eligible date: shown as missing, even
      // though there is a last donation date.
      final c = card(activeDonor(next: null));
      expect(c.nextEligible, isNull);
      expect(c.lastDonation, DateTime(2025, 12, 1));
    });

    test('last donation uses the latest completed donation record', () {
      final entries = DonationHistoryEntry.combine(
        uid: 'u1',
        offers: [
          MapEntry('o1', {
            'status': 'donated',
            'donorId': 'u1',
            'donatedAt': Timestamp.fromDate(DateTime(2026, 1, 20)),
          }),
        ],
      );
      final c = DonorStatusCardData.from(
        donor: activeDonor(last: '2025-12-01'),
        offers: const [],
        entries: entries,
      );
      expect(c.lastDonation, DateTime(2026, 1, 20));
    });
  });

  testWidgets('History shows the Donor Status Card above donation history', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final DonationHistory history = (
      entries: const [],
      summary: const DonationSummary(completedCount: 0),
      status: card(activeDonor(), [
        {'status': 'pending'},
      ]),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HistoryView(
            requests: Stream.value(const []),
            donations: Stream.value(history),
            initialSection: HistorySection.donations,
            today: DateTime(2026, 2, 1),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('donor-status-card')), findsOneWidget);
    expect(find.text('Donor Status Card'), findsOneWidget);
    expect(find.text('Confirmed by PRC'), findsOneWidget);
    expect(find.text('Available to donate'), findsOneWidget);
    expect(find.text('Waiting for PRC'), findsOneWidget);
    expect(find.text('Mar 1, 2026'), findsOneWidget);
    expect(find.text('Dec 1, 2025'), findsOneWidget);
    // The next eligible date is shown once, on the card, not again below it.
    expect(find.text('Next Eligible Donation'), findsOneWidget);
    expect(find.text('Next Eligible Donation Date'), findsNothing);
    expect(find.text('Total Completed Donations'), findsOneWidget);
  });

  testWidgets('No card for users who never applied as a donor', (tester) async {
    final DonationHistory history = (
      entries: const [],
      summary: const DonationSummary(completedCount: 0),
      status: null,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HistoryView(
            requests: Stream.value(const []),
            donations: Stream.value(history),
            initialSection: HistorySection.donations,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('donor-status-card')), findsNothing);
    // Without the card, the summary bar keeps the next eligible date.
    expect(find.text('Next Eligible Donation Date'), findsOneWidget);
  });
}
