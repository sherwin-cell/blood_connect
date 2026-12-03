import 'package:blood_connect/features/donor/presentation/widgets/donation_status_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Official Workflow §3.6: "Donation Completed" with the donation details
/// and the next eligible donation date; a deferral says when to come back.
void main() {
  Widget host(Map<String, dynamic> data) => MaterialApp(
    home: Scaffold(body: DonationStatusSection(data: data)),
  );

  testWidgets('nothing before the first visit is recorded', (tester) async {
    await tester.pumpWidget(host({'applicationStatus': 'approved'}));
    expect(find.byType(Container), findsNothing);
  });

  testWidgets('Donation Completed with type and next date', (tester) async {
    await tester.pumpWidget(
      host({
        'lastDonationDate': '2026-12-08',
        'nextEligibleDonationDate': '2027-03-08',
        'confirmedBloodType': 'O+',
      }),
    );
    expect(find.text('Donation Completed'), findsOne);
    expect(find.textContaining('December 8, 2026'), findsOne);
    expect(find.text('PRC-confirmed blood type: O+'), findsOne);
    expect(find.textContaining('March 8, 2027'), findsOne);
  });

  testWidgets('a later deferral says when to come back', (tester) async {
    await tester.pumpWidget(
      host({
        'lastDonationDate': '2026-06-01',
        'lastScreening': {
          'result': 'deferred',
          'date': '2026-12-08',
          'deferredUntil': '2026-12-15',
        },
      }),
    );
    expect(find.text('Not today'), findsOne);
    expect(find.textContaining('December 15, 2026'), findsOne);
  });

  testWidgets('not eligible points to Chat with PRC', (tester) async {
    await tester.pumpWidget(
      host({
        'lastScreening': {'result': 'ineligible', 'date': '2026-12-08'},
      }),
    );
    expect(find.textContaining('Chat with PRC'), findsOne);
  });
}
