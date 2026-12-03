import 'package:blood_connect/features/dashboard/presentation/views/history_tab_view.dart';
import 'package:blood_connect/features/history/domain/donor_application_history.dart';
import 'package:blood_connect/features/history/domain/history_entries.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Official Workflow §3.2: previous applications and the cancelled
/// application remain available in History.
void main() {
  final firstApplied = Timestamp.fromMillisecondsSinceEpoch(1764720000000);
  final secondApplied = Timestamp.fromMillisecondsSinceEpoch(1767398400000);

  Map<String, dynamic> closed(String outcome, Timestamp applied) => {
    'userId': 'u1',
    'outcome': outcome,
    'reason': outcome == 'rejected' ? 'Low hemoglobin.' : 'Moved away.',
    'reapplicationAllowed': true,
    'bloodType': 'Unknown',
    'applicationKey': '${applied.millisecondsSinceEpoch}',
    'appliedAt': applied,
    'decidedAt': Timestamp.fromMillisecondsSinceEpoch(
      applied.millisecondsSinceEpoch + 86400000,
    ),
  };

  group('DonorApplicationHistoryEntry.combine', () {
    test('lists the open application and every closed one, newest first', () {
      final entries = DonorApplicationHistoryEntry.combine(
        uid: 'u1',
        donor: {
          'applicationStatus': 'pending',
          'bloodType': 'B+',
          'appliedForDonorAt': secondApplied,
        },
        history: [MapEntry('u1_1764720000000', closed('rejected', firstApplied))],
      );
      expect([for (final e in entries) e.status], ['pending', 'rejected']);
      expect(entries.first.isCurrent, isTrue);
      expect(entries.last.reason, 'Low hemoglobin.');
      expect(entries.last.reapplicationAllowed, isTrue);
    });

    test('a closed latest application is not listed twice', () {
      final entries = DonorApplicationHistoryEntry.combine(
        uid: 'u1',
        donor: {
          'applicationStatus': 'cancelled',
          'appliedForDonorAt': firstApplied,
          'cancellationRequest': {'reason': 'Moved away.'},
        },
        history: [MapEntry('u1_1764720000000', closed('cancelled', firstApplied))],
      );
      expect(entries, hasLength(1));
      expect(entries.single.status, 'cancelled');
    });

    test('an older closed application without a copy still shows', () {
      final entries = DonorApplicationHistoryEntry.combine(
        uid: 'u1',
        donor: {
          'applicationStatus': 'rejected',
          'rejectionReason': 'Underweight.',
          'reapplicationAllowed': false,
          'appliedForDonorAt': firstApplied,
        },
        history: const [],
      );
      expect(entries.single.status, 'rejected');
      expect(entries.single.reason, 'Underweight.');
      expect(entries.single.reapplicationAllowed, isFalse);
    });

    test('an activated donor reads as active', () {
      final entries = DonorApplicationHistoryEntry.combine(
        uid: 'u1',
        donor: {'applicationStatus': 'approved', 'isDonor': true},
        history: const [],
      );
      expect(entries.single.status, 'active');
    });

    test('PRC-confirmed blood type is kept next to the declared one', () {
      final entries = DonorApplicationHistoryEntry.combine(
        uid: 'u1',
        donor: {
          'applicationStatus': 'approved',
          'isDonor': true,
          'bloodType': 'Unknown',
          'confirmedBloodType': 'ab-',
          'appliedForDonorAt': secondApplied,
        },
        history: [
          MapEntry('u1_1764720000000', {
            ...closed('rejected', firstApplied),
            'confirmedBloodType': 'O+',
          }),
        ],
      );
      expect(entries.first.confirmedBloodType, 'AB-');
      expect(entries.first.declaredBloodType, 'Unknown');
      expect(entries.last.confirmedBloodType, 'O+');
    });

    test('nothing when the user never applied', () {
      expect(
        DonorApplicationHistoryEntry.combine(uid: 'u1', donor: null, history: const []),
        isEmpty,
      );
    });
  });

  testWidgets('History has a Donor Application tab with past applications', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final entries = DonorApplicationHistoryEntry.combine(
      uid: 'u1',
      donor: {
        'applicationStatus': 'pending',
        'bloodType': 'Unknown',
        'confirmedBloodType': 'B+',
        'appliedForDonorAt': secondApplied,
      },
      history: [MapEntry('u1_1764720000000', closed('rejected', firstApplied))],
    );
    const DonationHistory donations = (
      entries: <DonationHistoryEntry>[],
      summary: DonationSummary(completedCount: 0),
      status: null,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HistoryView(
            requests: Stream.value(const []),
            donations: Stream.value(donations),
            applications: Stream.value(entries),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Donor Application'));
    await tester.pumpAndSettle();

    expect(find.text('Under Review'), findsOneWidget);
    expect(find.text('Not Approved'), findsOneWidget);

    expect(find.text('Blood type: B+ (confirmed by PRC)'), findsOneWidget);
    expect(find.text('Blood type: not known yet'), findsOneWidget);

    await tester.tap(find.text('Not Approved'));
    await tester.pumpAndSettle();
    expect(find.text('Low hemoglobin.'), findsOneWidget);
    expect(find.text('Yes'), findsOneWidget);
  });
}
