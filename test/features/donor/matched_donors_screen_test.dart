import 'package:blood_connect/features/blood_request/domain/request_progress.dart';
import 'package:blood_connect/features/donor/domain/request_match.dart';
import 'package:blood_connect/features/donor/presentation/screens/matched_donor_detail_screen.dart';
import 'package:blood_connect/features/donor/presentation/screens/matched_donors_screen.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Timestamp _ts(int day, [int hour = 9]) =>
    Timestamp.fromDate(DateTime(2026, 11, day, hour));

// Requests as the requester reads them: the backend's anonymised
// matchedDonors / pendingDonorResponses (W21), never the offers.
final _matchedRequest = <String, dynamic>{
  'userId': 'u1',
  'status': 'matched',
  'bloodType': 'A+',
  'unitsRequired': 2,
  'hospitalName': 'Sorsogon Provincial Hospital',
  'createdAt': _ts(15),
  'reviewedAt': _ts(15, 11),
  'matchedDonors': [
    {
      'code': 'DNR-0023',
      'bloodType': 'A+',
      'status': 'matched',
      'confirmedAt': _ts(16, 10),
      'donatedAt': null,
    },
  ],
  'pendingDonorResponses': 0,
};

final _requests = <MapEntry<String, Map<String, dynamic>>>[
  MapEntry('reqMatched', _matchedRequest),
  MapEntry('reqPending', {
    'userId': 'u1',
    'status': 'active',
    'bloodType': 'O-',
    'unitsRequired': 1,
    'createdAt': _ts(14),
    'matchedDonors': <Map<String, dynamic>>[],
    'pendingDonorResponses': 1,
  }),
  // Approved, no donor has responded (fields not written yet).
  MapEntry('reqNone', {
    'userId': 'u1',
    'status': 'approved',
    'bloodType': 'B+',
    'unitsRequired': 1,
    'createdAt': _ts(13),
  }),
  // Not approved yet: not listed.
  MapEntry('reqReview', {
    'userId': 'u1',
    'status': 'pending',
    'bloodType': 'AB+',
    'createdAt': _ts(16),
  }),
];

Widget _detail(Map<String, dynamic> request, [String id = 'reqMatched']) =>
    MaterialApp(
      home: MatchedDonorDetailScreen(
        requestId: id,
        request: Stream.value(request),
      ),
    );

void main() {
  test('donor code is only ever a stored PRC code, never made up', () {
    expect(MatchedDonor.donorCode('DNR-0023'), 'DNR-0023');
    expect(MatchedDonor.donorCode(' dnr-0023 '), 'DNR-0023');
    // Sequence continues past DNR-9999.
    expect(MatchedDonor.donorCode('DNR-10000'), 'DNR-10000');

    // No code yet, or something that is not a PRC code: pending.
    for (final stored in [null, '', 'Maria', 'DNR-12', 'DNR-AB12', 42]) {
      expect(MatchedDonor.donorCode(stored), isNull, reason: '$stored');
    }

    final pending = MatchedDonor.fromEntry({'status': 'matched'});
    expect(pending.code, isNull);
    expect(pending.hasCode, isFalse);
    expect(pending.displayCode, MatchedDonor.pendingCodeLabel);

    final assigned = MatchedDonor.fromEntry({
      'status': 'matched',
      'code': 'DNR-0023',
    });
    expect(assigned.displayCode, 'DNR-0023');
  });

  test('match state comes from the anonymised fields only', () {
    RequestMatch of(Map<String, dynamic> data) =>
        RequestMatch(RequestProgress.fromFirestore('r', data));

    expect(of(_matchedRequest).state, MatchState.matched);
    expect(of(_requests[1].value).state, MatchState.inProgress);
    expect(of(_requests[2].value).state, MatchState.noMatch);
    // Junk in the fields is ignored rather than crashing.
    final junk = of({
      'status': 'active',
      'matchedDonors': 'oops',
      'pendingDonorResponses': -2,
    });
    expect(junk.donors, isEmpty);
    expect(junk.pendingResponses, 0);
  });

  testWidgets('lists approved requests with their match state', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: MatchedDonorsScreen(
          userId: 'u1',
          requests: Stream.value(_requests),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('My Blood Requests with Matched Donor'), findsOneWidget);
    expect(find.text('A+ • 2 units'), findsOneWidget);
    expect(find.text('Matched Donor'), findsOneWidget);
    expect(find.text('Matching in Progress'), findsOneWidget);
    expect(find.text('No Match Yet'), findsOneWidget);
    expect(find.textContaining('AB+'), findsNothing);
  });

  testWidgets('tapping a request opens its detail', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: MatchedDonorsScreen(
          userId: 'u1',
          requests: Stream.value(_requests),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('A+ • 2 units'));
    await tester.pumpAndSettle();

    expect(find.text('DNR-0023'), findsOneWidget);
    expect(find.text('Blood Type: A+'), findsOneWidget);
  });

  testWidgets('detail shows only the anonymised donor and the timeline', (
    tester,
  ) async {
    await tester.pumpWidget(_detail(_matchedRequest));
    await tester.pumpAndSettle();

    expect(find.text('Donor Matched'), findsNWidgets(2)); // pill + step
    expect(find.text('DNR-0023'), findsOneWidget);
    expect(find.text(MatchedDonor.pendingCodeLabel), findsNothing);
    expect(find.text('Blood Type: A+'), findsOneWidget);
    expect(find.text('Confirmed'), findsOneWidget);
    expect(find.text('Request Approved'), findsOneWidget);
    expect(find.text('Donation Completed'), findsOneWidget);
    expect(find.text('Pending'), findsOneWidget);
    expect(
      find.text('You cannot chat, contact, or respond to the donor.'),
      findsOneWidget,
    );
    expect(find.byIcon(Icons.chat_bubble_outline), findsNothing);
    expect(find.byIcon(Icons.call), findsNothing);
  });

  testWidgets('fulfilled request shows Donation Completed', (tester) async {
    await tester.pumpWidget(
      _detail({
        ..._matchedRequest,
        'status': 'fulfilled',
        'fulfilledAt': _ts(18),
        'matchedDonors': [
          {
            'code': 'DNR-0023',
            'bloodType': 'A+',
            'status': 'donated',
            'confirmedAt': _ts(16, 10),
            'donatedAt': _ts(17),
          },
        ],
      }),
    );
    await tester.pumpAndSettle();

    expect(find.text('Donation Completed'), findsNWidgets(2)); // pill + step
    expect(find.text('Pending'), findsNothing);
    expect(find.text('Nov 18, 2026 • 9:00 AM'), findsOneWidget);
  });

  testWidgets('confirmed donor without a stored code shows Code pending', (
    tester,
  ) async {
    await tester.pumpWidget(
      _detail({
        ..._matchedRequest,
        'matchedDonors': [
          {'code': null, 'bloodType': 'O+', 'status': 'matched'},
        ],
      }, 'reqNoCode'),
    );
    await tester.pumpAndSettle();

    expect(find.text(MatchedDonor.pendingCodeLabel), findsOneWidget);
    expect(
      find.text('PRC will assign an anonymous donor code shortly.'),
      findsOneWidget,
    );
    expect(find.text('Blood Type: O+'), findsOneWidget);
    // No made-up DNR code anywhere on screen.
    expect(find.textContaining('DNR-'), findsNothing);
  });

  testWidgets('waiting responses show a count, never who responded', (
    tester,
  ) async {
    await tester.pumpWidget(_detail(_requests[1].value, 'reqPending'));
    await tester.pumpAndSettle();

    expect(find.text('Matching in Progress'), findsWidgets);
    expect(find.textContaining('1 donor has'), findsOneWidget);
    expect(find.textContaining('DNR-'), findsNothing);
  });
}
