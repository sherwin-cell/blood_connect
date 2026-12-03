import 'package:blood_connect/features/dashboard/presentation/views/activity_tab_view.dart';
import 'package:blood_connect/features/donor/domain/donor_activity_summary.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Official Workflow §6.1 #7: donors follow their application review,
/// appointments, completed donations and assignment status in Activity.
void main() {
  group('application', () {
    test('an activated donor reads as Active Donor', () {
      expect(
        DonorActivitySummary.applicationLabel({
          'applicationStatus': 'approved',
          'isDonor': true,
        }),
        'Active Donor',
      );
      expect(
        DonorActivitySummary.applicationLabel({
          'applicationStatus': 'approved',
        }),
        'Approved',
      );
      expect(
        DonorActivitySummary.applicationLabel({'applicationStatus': 'pending'}),
        'Pending review',
      );
    });
  });

  group('visit', () {
    Map<String, dynamic> donor(Map<String, dynamic> appointment) => {
      'appointment': appointment,
    };

    test('confirmed visit with day and time', () {
      final v = DonorActivitySummary.visit(
        donor({
          'status': 'scheduled',
          'date': '2026-12-14',
          'time': '8:00 AM - 3:00 PM',
        }),
      )!;
      expect(v.value, 'Confirmed');
      expect(v.detail, 'Dec 14, 2026 · 8:00 AM - 3:00 PM');
    });

    test('other statuses', () {
      String? label(Map<String, dynamic> a) =>
          DonorActivitySummary.visit(donor(a))?.value;
      expect(label({'status': 'requested'}), 'Waiting for PRC to confirm');
      expect(label({'status': 'completed'}), 'Visit recorded');
      expect(
        label({'status': 'completed', 'type': 'walk_in'}),
        'Walk-in visit recorded',
      );
      expect(label({'status': 'no_show'}), 'Missed');
      expect(label({'status': 'cancelled'}), 'Cancelled by PRC');
      expect(label({'status': 'declined'}), 'Not confirmed');
    });

    test('moved visit says so, with PRC\'s reason', () {
      final v = DonorActivitySummary.visit(
        donor({
          'status': 'scheduled',
          'date': '2026-12-14',
          'reason': 'Blood drive',
          'movedFrom': {'date': '2026-12-08'},
        }),
      )!;
      expect(v.value, 'Moved by PRC');
      expect(v.detail, contains('Blood drive'));
    });

    test('none when the donor never booked', () {
      expect(DonorActivitySummary.visit({}), isNull);
    });
  });

  group('latest donation', () {
    test('newest donation with its PRC status', () {
      final d = DonorActivitySummary.latestDonation([
        {'collectionDate': '2026-09-01', 'availabilityStatus': 'released'},
        {'collectionDate': '2026-12-08', 'availabilityStatus': 'available'},
      ])!;
      expect(d.value, 'Available – choose a request');
      expect(d.detail, 'Donated Dec 8, 2026');
    });

    test('every availability has a label', () {
      String label(String s) => DonorActivitySummary.latestDonation([
        {'collectionDate': '2026-12-08', 'availabilityStatus': s},
      ])!.value;
      expect(label('pending_lab'), 'Waiting for lab results');
      expect(label('assigned'), 'Assigned to a request');
      expect(label('released'), 'Released by PRC');
      expect(label('prc_stock'), 'Added to PRC blood supply');
      expect(label('not_usable'), 'Not usable for matching');
    });

    test('none before the first donation', () {
      expect(DonorActivitySummary.latestDonation(const []), isNull);
    });
  });

  testWidgets('Activity card shows the visit and the latest donation', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DonorProgressCard(
            visit: DonorActivitySummary.visit({
              'appointment': {'status': 'scheduled', 'date': '2026-12-14'},
            }),
            donation: DonorActivitySummary.latestDonation([
              {
                'collectionDate': '2026-12-08',
                'availabilityStatus': 'assigned',
              },
            ]),
          ),
        ),
      ),
    );
    expect(find.text('PRC visit'), findsOneWidget);
    expect(find.text('Confirmed'), findsOneWidget);
    expect(find.text('Latest donation'), findsOneWidget);
    expect(find.text('Assigned to a request'), findsOneWidget);

    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: DonorProgressCard())),
    );
    expect(find.text('PRC visit'), findsNothing);
  });
}
