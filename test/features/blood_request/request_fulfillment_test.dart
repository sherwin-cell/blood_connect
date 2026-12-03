import 'dart:convert';
import 'dart:io';

import 'package:blood_connect/core/constants/statuses.dart';
import 'package:blood_connect/features/blood_request/domain/request_cancellation.dart';
import 'package:blood_connect/features/blood_request/domain/request_fulfillment.dart';
import 'package:blood_connect/features/blood_request/domain/request_progress.dart';
import 'package:blood_connect/features/blood_request/domain/request_summary.dart';
import 'package:blood_connect/features/history/domain/history_entries.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

/// Step 4: Ready for Pickup and partial fulfillment, as the app reads them.
void main() {
  group('shared accounting table (same cases as the portal and backend)', () {
    final table =
        jsonDecode(
              File('test/fixtures/fulfillment_cases.json').readAsStringSync(),
            )
            as Map<String, dynamic>;
    for (final raw in table['cases'] as List) {
      final c = raw as Map<String, dynamic>;
      test(c['name'], () {
        final request = Map<String, dynamic>.from(c['request'] as Map);
        final offers = [
          for (final o in c['offers'] as List)
            Map<String, dynamic>.from(o as Map),
        ];
        final q = FulfillmentQuantities.of(request, offers: offers);
        final e = c['expect'] as Map<String, dynamic>;
        expect(
          {
            'N': q.requested,
            'S': q.reservedStock,
            'Rs': q.releasedFromStock,
            'Rd': q.releasedFromDonors,
            'Cc': q.confirmedDonors,
            'unassessed': q.unassessed,
            'allocatedOpen': q.allocatedOpen,
            'coverage': q.coverage,
            'readyStock': q.readyStock,
            'readyDonor': q.readyDonor,
            'remaining': q.remaining,
            'outstanding': q.outstanding,
            'stillNeeded': q.stillNeeded,
          },
          {
            for (final k in e.keys)
              if (k != 'acceptingOffers' && !k.endsWith('Reservation')) k: e[k],
          },
        );
      });
    }
  });

  final readyAt = DateTime(2026, 11, 27, 9, 30);
  Map<String, dynamic> ready({
    int fromStock = 1,
    int windowHours = 12,
    Map<String, dynamic>? fulfillment,
  }) => {
    'status': 'ready_for_pickup',
    'bloodType': 'O+',
    'unitsRequired': 3,
    'pickup': {
      'fromStock': fromStock,
      'instructions': 'Blood bank desk, bring a valid ID.',
      'readyAt': Timestamp.fromDate(readyAt),
      'windowHours': windowHours,
    },
    'donorCollections': {
      'o': {
        'usableUnits': 1,
        'allocatedUnits': 1,
        'readyUnits': 1,
        'releasedUnits': 0,
      },
    },
    'fulfillment': ?fulfillment,
  };

  group('pickup window', () {
    test('deadline is readyAt + 12 hours; each extension adds 12', () {
      expect(
        PickupWindow.of(ready())!.deadline,
        DateTime(2026, 11, 27, 21, 30),
      );
      expect(
        PickupWindow.of(ready(windowHours: 24))!.deadline,
        DateTime(2026, 11, 28, 9, 30),
      );
      expect(PickupWindow.of(ready())!.units, 2); // 1 stock + 1 donor
    });

    test('ready callout shows units, deadline and PRC instructions', () {
      final p = RequestProgress.fromFirestore(
        'r1',
        ready(),
        now: DateTime(2026, 11, 27, 12),
      );
      expect(p.chipLabel, 'Ready for Pickup');
      expect(p.tone, ProgressTone.green);
      expect(p.calloutTitle, 'Blood Ready for Pickup');
      expect(
        p.calloutMessage,
        '2 units ready at PRC-Sorsogon. Pick up by Nov 27, 9:30 PM. '
        // 3 requested, 2 ready: the requester is told the rest is coming.
        'The other 1 unit is still being arranged; you will be notified '
        'when ready. Blood bank desk, bring a valid ID.',
      );
    });

    test('after the deadline: PRC will contact you, nothing automatic', () {
      final p = RequestProgress.fromFirestore(
        'r1',
        ready(fulfillment: {'releasedFromStock': 1, 'releasedFromDonors': 0}),
        now: DateTime(2026, 11, 27, 21, 31),
      );
      expect(p.isPickupOverdue, isTrue);
      expect(p.chipLabel, 'Pickup Time Passed');
      expect(p.tone, ProgressTone.amber);
      expect(
        p.calloutMessage,
        'Pickup time has passed. PRC will contact you. 1 of 3 units released so far.',
      );
      expect(
        p.canCancel,
        isTrue,
      ); // ready_for_pickup is cancellable (PRC review)
    });

    test('no deadline until the server records readyAt', () {
      final data = ready()..['pickup'] = {'fromStock': 1, 'instructions': 'x'};
      final p = RequestProgress.fromFirestore('r1', data);
      expect(p.pickup!.deadline, isNull);
      expect(p.isPickupOverdue, isFalse);
    });
  });

  group('5-step progress', () {
    List<ProgressStepState> states(
      String status, [
      Map<String, dynamic>? extra,
    ]) => RequestProgress.fromFirestore('r1', {
      'status': status,
      ...?extra,
    }).steps.map((s) => s.state).toList();
    const done = ProgressStepState.done,
        active = ProgressStepState.active,
        upcoming = ProgressStepState.upcoming,
        stopped = ProgressStepState.stopped;

    test('titles', () {
      expect(
        RequestProgress.fromFirestore('r', {
          'status': 'pending',
        }).steps.map((s) => s.title),
        [
          'Request Submitted',
          'Under Review by PRC-Sorsogon',
          'Blood Availability',
          'Ready for Pickup',
          'Request Fulfilled',
        ],
      );
    });

    test('each status', () {
      expect(states('pending'), [done, active, upcoming, upcoming, upcoming]);
      expect(states('active'), [done, done, active, upcoming, upcoming]);
      expect(states('matched'), [done, done, done, active, upcoming]);
      expect(states('ready_for_pickup'), [done, done, done, active, upcoming]);
      expect(states('fulfilled'), [done, done, done, done, done]);
      expect(states('rejected'), [done, stopped, upcoming, upcoming, upcoming]);
      // Cancelled after a release: stopped at Ready for Pickup.
      expect(
        states('cancelled', {
          'reviewedAt': Timestamp.now(),
          'fulfillment': {'releasedFromStock': 1, 'releasedFromDonors': 0},
        }),
        [done, done, done, stopped, upcoming],
      );
    });
  });

  group('partial fulfillment', () {
    Map<String, dynamic> fulfilled(int stock, int donors) => {
      'status': 'fulfilled',
      'bloodType': 'O+',
      'unitsRequired': 3,
      'fulfillment': {'releasedFromStock': stock, 'releasedFromDonors': donors},
    };

    test('closing short reads Completed — Partially Fulfilled with counts', () {
      final p = RequestProgress.fromFirestore('r1', fulfilled(1, 1));
      expect(p.isPartiallyFulfilled, isTrue);
      expect(p.chipLabel, 'Completed — Partially Fulfilled');
      expect(p.calloutTitle, 'Completed — Partially Fulfilled');
      expect(
        p.calloutMessage,
        contains('2 of 3 units released; 1 unit could not be released'),
      );
      expect(p.fulfillment!.remaining, 1);
      expect(p.steps.last.title, 'Completed — Partially Fulfilled');
    });

    test('closed with no units released has its own label', () {
      final p = RequestProgress.fromFirestore('r1', fulfilled(0, 0));
      expect(p.isPartiallyFulfilled, isFalse);
      expect(p.isClosedShort, isTrue);
      expect(p.chipLabel, 'Closed — No Units Released');
      expect(p.calloutTitle, 'Closed — No Units Released');
      expect(
        p.calloutMessage,
        contains('closed this request with no units released'),
      );
      expect(p.steps.last.title, 'Closed — No Units Released');
      final entry = RequestHistoryEntry.fromFirestore('r0', fulfilled(0, 0))!;
      expect(entry.statusLabel, 'Closed — No Units Released');
      expect(entry.isPartiallyFulfilled, isFalse);
    });

    test('PRC-approved cancellation after a release keeps the count', () {
      final p = RequestProgress.fromFirestore('r1', {
        'status': 'cancelled',
        'requesterId': 'u1',
        'cancelledBy': 'prc-admin',
        'cancellationReason': 'Transferred to another hospital',
        'cancellationRequest': {
          'status': 'approved',
          'reason': 'Transferred to another hospital',
        },
        'unitsRequired': 3,
        'fulfillment': {'releasedFromStock': 1, 'releasedFromDonors': 0},
      });
      expect(
        p.calloutMessage,
        'PRC-Sorsogon approved your cancellation request: Transferred to another hospital. '
        '1 of 3 units released before it was cancelled.',
      );
    });

    test('every unit released reads Fulfilled', () {
      final p = RequestProgress.fromFirestore('r1', fulfilled(2, 1));
      expect(p.isPartiallyFulfilled, isFalse);
      expect(p.chipLabel, 'Fulfilled');
    });

    test(
      'requests fulfilled before Step 4 are unchanged (no count assumed)',
      () {
        final p = RequestProgress.fromFirestore('r1', {
          'status': 'fulfilled',
          'unitsRequired': 3,
        });
        expect(p.fulfillment, isNull);
        expect(p.chipLabel, 'Fulfilled');
        expect(p.calloutTitle, 'Request Fulfilled');
      },
    );

    test('open request with partial releases says so', () {
      final p = RequestProgress.fromFirestore('r1', {
        'status': 'active',
        'unitsRequired': 3,
        'fulfillment': {'releasedFromStock': 1, 'releasedFromDonors': 0},
      });
      expect(p.calloutMessage, endsWith('So far: 1 of 3 units released.'));
    });

    test('History shows the partial label and counts', () {
      final entry = RequestHistoryEntry.fromFirestore('r1', fulfilled(2, 0))!;
      expect(entry.isPartiallyFulfilled, isTrue);
      expect(entry.statusLabel, 'Completed — Partially Fulfilled');
      expect(entry.fulfillment!.releasedText, '2 of 3 units released');
      final legacy = RequestHistoryEntry.fromFirestore('r2', {
        'status': 'fulfilled',
      })!;
      expect(legacy.fulfillment, isNull);
      expect(legacy.statusLabel, 'Fulfilled');
    });
  });

  group('cancellation with Step 4 states', () {
    test('ready_for_pickup is in progress and cancellable (PRC review)', () {
      expect(RequestStatus.canBeCancelled('ready_for_pickup'), isTrue);
      expect(RequestStatus.label('ready_for_pickup'), 'Ready for pickup');
    });

    test('released units need PRC review', () {
      expect(
        RequestCancellation.reviewReasons({
          'status': 'active',
          'fulfillment': {'releasedFromStock': 0, 'releasedFromDonors': 1},
        }),
        [CancellationReviewReason.unitsReleased],
      );
      expect(
        RequestCancellation.reviewReasons({
          'status': 'active',
          'fulfillment': {'releasedFromStock': 0, 'releasedFromDonors': 0},
        }),
        isEmpty,
      );
    });
  });

  group('donor visibility follows the units still needed', () {
    RequestSummary summary(Map<String, dynamic> data) =>
        RequestSummary.fromFirestore('r1', {
          'bloodType': 'O+',
          'unitsRequired': 3,
          'outstandingUnits': 2,
          ...data,
        });

    test('Ready for Pickup stays open while PRC still needs donors', () {
      expect(
        summary({'status': 'ready_for_pickup', 'acceptingOffers': true}).isOpen,
        isTrue,
      );
      expect(
        summary({
          'status': 'ready_for_pickup',
          'acceptingOffers': false,
        }).isOpen,
        isFalse,
      );
      // Older summary without the field: status rule (ready is not listed).
      expect(summary({'status': 'ready_for_pickup'}).isOpen, isFalse);
    });

    test(
      'acceptingOffers false closes an active summary; older ones fall back',
      () {
        expect(
          summary({'status': 'active', 'acceptingOffers': false}).isOpen,
          isFalse,
        );
        expect(summary({'status': 'active'}).isOpen, isTrue);
        expect(
          summary({'status': 'matched', 'acceptingOffers': true}).isOpen,
          isFalse,
        );
        expect(
          summary({
            'status': 'active',
            'acceptingOffers': true,
            'outstandingUnits': 0,
          }).isOpen,
          isFalse,
        );
      },
    );

    test('the donor query lists ready_for_pickup', () {
      expect(
        RequestStatus.listedForDonors,
        containsAll(['approved', 'active', 'ready_for_pickup']),
      );
    });
  });
}
