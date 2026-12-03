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

/// W8 (Official Workflow §2.3, §9): every cancellation is a request that PRC
/// reviews. The request shows "cancellation_requested" until PRC confirms
/// (cancelled) or declines (back to its previous status).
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

  group('What PRC has already committed (same table as admin)', () {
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
      });
    }
  });

  group('cancellation_requested status (W8)', () {
    test('may be asked from every in-progress status, not twice', () {
      for (final s in [
        'pending',
        'approved',
        'active',
        'matched',
        'ready_for_pickup',
      ]) {
        expect(RequestStatus.canBeCancelled(s), isTrue, reason: s);
      }
      expect(RequestStatus.canBeCancelled('cancellation_requested'), isFalse);
      expect(RequestStatus.canBeCancelled('fulfilled'), isFalse);
      expect(RequestStatus.canBeCancelled('cancelled'), isFalse);
    });

    test('still in progress (Activity, one request at a time)', () {
      expect(RequestStatus.isInProgress('cancellation_requested'), isTrue);
      expect(RequestProgress.showInActivity('cancellation_requested'), isTrue);
      expect(RequestStatus.isOpenToDonors('cancellation_requested'), isFalse);
      expect(
        RequestStatus.listedForDonors.contains('cancellation_requested'),
        isFalse,
      );
      expect(
        RequestStatus.label('cancellation_requested'),
        'Cancellation requested',
      );
    });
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
          request('cancellation_requested', {
            'cancellationRequest': {...pending, 'previousStatus': 'matched'},
          }),
        )?.reason,
        'Transferred',
      );
      // Asked before W8: status unchanged, still pending until PRC decides.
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
        request('cancellation_requested', {
          'cancellationRequest': {...pending, 'previousStatus': 'matched'},
        }),
      );
      expect(p.chipLabel, 'Cancellation Requested');
      expect(p.tone, ProgressTone.amber);
      expect(p.calloutTitle, 'Cancellation Requested');
      expect(p.calloutMessage, contains('cancelled only after PRC confirms'));
      expect(p.calloutMessage, contains('Donors cannot respond'));
      expect(p.canCancel, isFalse);
    });
  });

  group('Request Details cancel card', () {
    Future<void> pump(
      WidgetTester tester,
      Map<String, dynamic> data, {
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

    testWidgets('nothing committed: still asks PRC (no direct cancel)', (
      tester,
    ) async {
      final asked = <String>[];
      await pump(tester, request('active'), asked: asked);
      expect(find.text('Request Cancellation'), findsOneWidget);
      // Nothing committed yet: no "PRC has already" list on the card.
      expect(find.byKey(const Key('cancellation-review-notice')), findsNothing);

      await chooseReasonAndSubmit(tester);
      expect(asked, [CancellationReasons.bloodAvailable]);
      expect(find.text('Cancellation Request Sent'), findsOneWidget);
      expect(find.text('Request Cancelled'), findsNothing);
      expect(find.text('Waiting for PRC'), findsOneWidget);
    });

    testWidgets('pending request: still asks PRC', (tester) async {
      final asked = <String>[];
      await pump(tester, request('pending'), asked: asked);
      await chooseReasonAndSubmit(tester);
      expect(asked, [CancellationReasons.bloodAvailable]);
      expect(find.text('Cancellation Request Sent'), findsOneWidget);
    });

    testWidgets('blood committed: asks PRC, lists what PRC committed', (
      tester,
    ) async {
      final asked = <String>[];
      await pump(
        tester,
        request('matched', {
          'matchedDonorCodes': ['DNR-0001'],
          'prcStock': {'reservedUnits': 1},
        }),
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
      expect(find.text('Cancellation Request Sent'), findsOneWidget);
      expect(find.text('Waiting for PRC'), findsOneWidget);
    });

    testWidgets('under review: shows the request, no cancel button', (
      tester,
    ) async {
      await pump(
        tester,
        request('cancellation_requested', {
          'cancellationRequest': {
            'reason': 'Transferred to another hospital',
            'status': 'pending',
            'requestedBy': 'u1',
            'requestedAt': Timestamp.fromDate(DateTime(2026, 11, 25, 8)),
            'previousStatus': 'matched',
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
