import 'dart:async';

import 'package:blood_connect/features/blood_request/domain/request_summary.dart';
import 'package:blood_connect/features/blood_request/presentation/screens/blood_request_detail_screen.dart';
import 'package:blood_connect/features/donor/presentation/donor_offer_state.dart';
import 'package:blood_connect/features/donor/presentation/screens/compatible_requests_screen.dart';
import 'package:blood_connect/features/referral/presentation/refer_friend_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// BR-13 (Chapter 3, Sprint 7): requests for a different blood type show
/// limited information (no hospital) and Refer a Friend instead of the
/// willingness-to-donate button.
void main() {
  const hospital = 'Sorsogon Provincial Hospital';

  RequestSummary request(String id, String bloodType) => RequestSummary(
    id: id,
    status: 'active',
    bloodType: bloodType,
    units: 2,
    urgency: 'Urgent',
    hospitalName: hospital,
    neededBy: DateTime(2026, 12, 1),
  );

  DonorOfferState donor(String? bloodType) => DonorOfferState(
    donor: {
      'donorStatus': 'approved',
      'isDonor': true,
      'isAvailableForDonation': true,
      'nextEligibleDonationDate': '2025-01-15',
      'bloodType': ?bloodType,
    },
    // Donation-first matching: an available donation of the donor's type.
    availableDonations: [
      if (bloodType != null) {'id': 'don1', 'confirmedBloodType': bloodType},
    ],
  );

  Future<void> pumpDetail(
    WidgetTester tester,
    RequestSummary r,
    Stream<DonorOfferState> state,
  ) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: BloodRequestDetailScreen(
          requestId: r.id,
          summary: Stream.value(r),
          offerState: state,
          offer: (_) async {},
        ),
      ),
    );
    await tester.pump();
  }

  group('Request detail', () {
    testWidgets('same blood type: hospital and Respond are shown', (
      tester,
    ) async {
      await pumpDetail(tester, request('r1', 'A+'), Stream.value(donor('A+')));

      expect(find.textContaining(hospital), findsWidgets);
      expect(find.text('Respond with My Donated Blood'), findsOneWidget);
      expect(find.byKey(const Key('refer-a-friend')), findsNothing);
      // The title is the hospital, so the ID gets its own row.
      expect(find.text('Request ID'), findsOneWidget);
    });

    testWidgets('different blood type: hospital hidden, Refer a Friend shown', (
      tester,
    ) async {
      await pumpDetail(tester, request('r2', 'O-'), Stream.value(donor('A+')));

      expect(find.textContaining(hospital), findsNothing);
      expect(find.text('Hidden: different blood type'), findsOneWidget);
      expect(find.text('Respond with My Donated Blood'), findsNothing);
      expect(find.byKey(const Key('refer-a-friend')), findsOneWidget);
      // Non-identifying details stay visible.
      expect(find.text('O-'), findsWidgets);
      expect(find.text('2 units'), findsWidgets);
      // The ID is the title here; no duplicate Request ID row.
      expect(find.text(request('r2', 'O-').reference), findsOneWidget);
      expect(find.text('Request ID'), findsNothing);

      await tester.tap(find.byKey(const Key('refer-a-friend')));
      await tester.pumpAndSettle();
      expect(find.byType(ReferFriendScreen), findsOneWidget);
    });

    testWidgets('donor with no recorded blood type sees the limited view', (
      tester,
    ) async {
      await pumpDetail(tester, request('r3', 'B+'), Stream.value(donor(null)));

      expect(find.textContaining(hospital), findsNothing);
      expect(find.byKey(const Key('refer-a-friend')), findsOneWidget);
      expect(
        find.textContaining("PRC hasn't recorded your blood type yet."),
        findsOneWidget,
      );
      expect(find.text('Hidden: blood type not recorded'), findsOneWidget);
      expect(find.textContaining('does not match'), findsNothing);
    });

    testWidgets('hospital never shows before the donor state has loaded', (
      tester,
    ) async {
      final pending = StreamController<DonorOfferState>();
      addTearDown(pending.close);
      await pumpDetail(tester, request('r4', 'A+'), pending.stream);

      expect(find.textContaining(hospital), findsNothing);
      // A neutral message while loading: no mismatch claim, no actions yet.
      expect(find.text('Checking your donor details…'), findsOneWidget);
      expect(find.textContaining('does not match'), findsNothing);
      expect(find.byKey(const Key('refer-a-friend')), findsNothing);
      expect(find.text('Respond with My Donated Blood'), findsNothing);

      pending.add(donor('A+'));
      await tester.pump();
      expect(find.textContaining(hospital), findsWidgets);
      expect(find.text('Checking your donor details…'), findsNothing);
      expect(find.text('Respond with My Donated Blood'), findsOneWidget);
    });
  });

  testWidgets('List: locked rows show no hospital and offer Refer', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: CompatibleRequestsScreen(
          donorBloodType: 'A+',
          requests: Stream.value([
            request('match', 'A+'),
            request('lock', 'O-'),
          ]),
          offerState: Stream.value(donor('A+')),
          offer: (_) async {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining(hospital), findsNothing);
    expect(find.byKey(const Key('refer-lock')), findsOneWidget);
    expect(find.byKey(const Key('refer-match')), findsNothing);

    await tester.tap(find.byKey(const Key('refer-lock')));
    await tester.pumpAndSettle();
    expect(find.byType(ReferFriendScreen), findsOneWidget);
  });
}
