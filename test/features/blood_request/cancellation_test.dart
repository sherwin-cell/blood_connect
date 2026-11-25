import 'dart:async';

import 'package:blood_connect/core/constants/statuses.dart';
import 'package:blood_connect/features/blood_request/domain/request_cancellation.dart';
import 'package:blood_connect/features/blood_request/domain/request_progress.dart';
import 'package:blood_connect/features/blood_request/presentation/screens/cancel_blood_request_screen.dart';
import 'package:blood_connect/features/blood_request/presentation/screens/my_request_details_screen.dart';
import 'package:blood_connect/features/history/domain/history_entries.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// X2 (Chapter 3, Sprint 9): requesters cancel directly until PRC commits
/// blood; after that they send a cancellation request that PRC reviews.
void main() {
  Map<String, dynamic> request(String status, [Map<String, dynamic>? extra]) =>
      {
        'status': status,
        'bloodType': 'O+',
        'unitsRequired': 2,
        'requesterId': 'u1',
        'createdAt': Timestamp.fromDate(DateTime(2026, 11, 24, 9)),
        ...?extra,
      };

  group('When PRC review is needed (same table as rules and admin)', () {
    final cases =
        <(String, Map<String, dynamic>, List<CancellationReviewReason>)>[
          ('nothing committed', request('active'), []),
          ('pending review', request('pending'), []),
          (
            'notice log only',
            request('active', {
              'prcStockNotices': [
                {'reservedUnits': 2},
              ],
            }),
            [],
          ),
          (
            'reservation of 0',
            request('active', {
              'prcStock': {'reservedUnits': 0},
            }),
            [],
          ),
          (
            'reservation missing',
            request('active', {
              'prcStock': {'pickupInstructions': 'x'},
            }),
            [],
          ),
          (
            'reservation as text',
            request('active', {
              'prcStock': {'reservedUnits': '2'},
            }),
            [],
          ),
          (
            'current reservation',
            request('active', {
              'prcStock': {'reservedUnits': 2},
            }),
            [CancellationReviewReason.prcStock],
          ),
          (
            'confirmed donor code',
            request('active', {
              'matchedDonorCodes': ['DNR-0001'],
            }),
            [CancellationReviewReason.confirmedDonor],
          ),
          (
            'matched',
            request('matched'),
            [CancellationReviewReason.confirmedDonor],
          ),
          (
            'ready for pickup',
            request('ready_for_pickup'),
            [CancellationReviewReason.readyForPickup],
          ),
        ];
    for (final (label, data, reasons) in cases) {
      test(label, () {
        expect(RequestCancellation.reviewReasons(data), reasons);
        expect(RequestCancellation.needsReview(data), reasons.isNotEmpty);
      });
    }
  });

  group('Cancellation request states', () {
    final pending = {
      'reason': 'Transferred',
      'status': 'pending',
      'requestedBy': 'u1',
      'requestedAt': Timestamp.fromDate(DateTime(2026, 11, 25, 8)),
    };

    test('pending only while the request is in progress', () {
      expect(
        RequestCancellation.pending(
          request('matched', {'cancellationRequest': pending}),
        )?.reason,
        'Transferred',
      );
      expect(
        RequestCancellation.pending(
          request('fulfilled', {'cancellationRequest': pending}),
        ),
        isNull,
      );
    });

    test('declined carries PRC note', () {
      final data = request('matched', {
        'cancellationRequest': {
          ...pending,
          'status': 'declined',
          'decisionNote': 'Blood is processed.',
        },
      });
      expect(
        RequestCancellation.declined(data)?.decisionNote,
        'Blood is processed.',
      );
      expect(RequestCancellation.pending(data), isNull);
    });

    test('approved by PRC vs cancelled directly', () {
      final approved = request('cancelled', {
        'cancellationRequest': {...pending, 'status': 'approved'},
        'cancelledBy': 'prc-admin',
        'cancellationReason': 'Transferred',
      });
      expect(RequestCancellation.approvedByPrc(approved), isTrue);
      expect(
        RequestCancellation.approvedByPrc(
          request('cancelled', {'cancelledBy': 'u1'}),
        ),
        isFalse,
      );
      final p = RequestProgress.fromFirestore('r1', approved);
      expect(
        p.calloutMessage,
        'PRC-Sorsogon approved your cancellation request: Transferred',
      );
    });

    test('Activity chip and callout while PRC reviews', () {
      final p = RequestProgress.fromFirestore(
        'r1',
        request('matched', {'cancellationRequest': pending}),
      );
      expect(p.chipLabel, 'Cancellation Requested');
      expect(p.tone, ProgressTone.amber);
      expect(p.calloutTitle, 'Cancellation Requested');
      expect(p.calloutMessage, contains('stays open until PRC decides'));
    });
  });

  group('Request Details cancel card', () {
    Future<void> pump(
      WidgetTester tester,
      Map<String, dynamic> data, {
      List<String>? direct,
      List<String>? asked,
    }) async {
      tester.view.physicalSize = const Size(1200, 3600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: MyRequestDetailsScreen(
            requestId: 'r1',
            userId: 'u1',
            request: Stream.value(data),
            offers: Stream.value(const []),
            cancel: (reason) async => direct?.add(reason),
            requestCancellation: (reason) async => asked?.add(reason),
            onBackToActivity: (_) {},
          ),
        ),
      );
      await tester.pump();
    }

    Future<void> chooseReasonAndSubmit(WidgetTester tester) async {
      await tester.tap(find.byKey(const Key('open-cancel')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(CancellationReasons.bloodAvailable));
      await tester.pump();
      await tester.ensureVisible(find.byType(ElevatedButton));
      await tester.tap(find.byType(ElevatedButton));
      await tester.pumpAndSettle();
    }

    testWidgets('nothing committed: direct cancellation', (tester) async {
      final direct = <String>[];
      final asked = <String>[];
      await pump(tester, request('active'), direct: direct, asked: asked);
      expect(find.text('Cancel Request'), findsWidgets);
      expect(find.byKey(const Key('cancellation-review-notice')), findsNothing);

      await chooseReasonAndSubmit(tester);
      expect(direct, [CancellationReasons.bloodAvailable]);
      expect(asked, isEmpty);
      expect(find.text('Request Cancelled'), findsOneWidget);
    });

    testWidgets('blood committed: asks PRC, explains why', (tester) async {
      final direct = <String>[];
      final asked = <String>[];
      await pump(
        tester,
        request('matched', {
          'matchedDonorCodes': ['DNR-0001'],
          'prcStock': {'reservedUnits': 1},
        }),
        direct: direct,
        asked: asked,
      );
      expect(
        find.byKey(const Key('cancellation-review-notice')),
        findsOneWidget,
      );
      expect(find.text('• A donor has been confirmed by PRC'), findsOneWidget);
      expect(
        find.text('• PRC has reserved blood for this request'),
        findsOneWidget,
      );
      expect(find.text('Request Cancellation'), findsOneWidget);

      await tester.tap(find.byKey(const Key('open-cancel')));
      await tester.pumpAndSettle();
      expect(find.text('Send Cancellation Request'), findsOneWidget);
      await tester.tap(find.text(CancellationReasons.bloodAvailable));
      await tester.pump();
      await tester.ensureVisible(find.byType(ElevatedButton));
      await tester.tap(find.byType(ElevatedButton));
      await tester.pumpAndSettle();

      expect(asked, [CancellationReasons.bloodAvailable]);
      expect(direct, isEmpty);
      expect(find.text('Cancellation Request Sent'), findsOneWidget);
      expect(find.text('Waiting for PRC'), findsOneWidget);
    });

    testWidgets('pending: shows the request, no cancel button', (tester) async {
      await pump(
        tester,
        request('matched', {
          'cancellationRequest': {
            'reason': 'Transferred to another hospital',
            'status': 'pending',
            'requestedBy': 'u1',
            'requestedAt': Timestamp.fromDate(DateTime(2026, 11, 25, 8)),
          },
        }),
      );
      expect(find.byKey(const Key('cancellation-pending')), findsOneWidget);
      expect(find.text('Transferred to another hospital'), findsOneWidget);
      expect(find.byKey(const Key('open-cancel')), findsNothing);
      expect(find.text('Cancellation Requested'), findsWidgets);
    });

    testWidgets('declined: PRC note, may ask again', (tester) async {
      await pump(
        tester,
        request('matched', {
          'cancellationRequest': {
            'reason': 'x',
            'status': 'declined',
            'decisionNote': 'The blood is already processed for the patient.',
          },
        }),
      );
      expect(find.byKey(const Key('cancellation-declined')), findsOneWidget);
      expect(
        find.text('The blood is already processed for the patient.'),
        findsOneWidget,
      );
      expect(find.text('Ask PRC Again'), findsOneWidget);
    });
  });

  group('Donor labels for offers closed by a cancellation', () {
    test('My Offers chip', () {
      expect(
        OfferStatus.label('rejected', rejectionReason: 'request_cancelled'),
        'Request cancelled',
      );
      expect(OfferStatus.label('rejected'), 'Not selected');
      expect(
        OfferStatus.label('rejected', rejectionReason: 'request_fulfilled'),
        'Not selected',
      );
    });

    test('History entry', () {
      final entry = DonationHistoryEntry.fromOffer('o1', {
        'status': 'rejected',
        'rejectionReason': 'request_cancelled',
        'requestBloodType': 'O+',
      });
      expect(entry?.closedByCancellation, isTrue);
      final declined = DonationHistoryEntry.fromOffer('o2', {
        'status': 'rejected',
      });
      expect(declined?.closedByCancellation, isFalse);
    });
  });
}
