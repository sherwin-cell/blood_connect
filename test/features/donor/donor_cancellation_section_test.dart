import 'package:blood_connect/features/donor/presentation/widgets/donor_cancellation_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Donor application cancellation (Official Workflow §3.2, W12).
void main() {
  Widget host(Map<String, dynamic> data, {List<List<String>>? sent}) =>
      MaterialApp(
        home: Scaffold(
          body: DonorCancellationSection(
            data: data,
            send: (reason, previous) async => sent?.add([reason, previous]),
          ),
        ),
      );

  testWidgets('an approved applicant asks to cancel with a reason', (
    tester,
  ) async {
    final sent = <List<String>>[];
    await tester.pumpWidget(
      host({'applicationStatus': 'approved'}, sent: sent),
    );
    await tester.tap(find.byKey(const ValueKey('requestDonorCancellation')));
    await tester.pumpAndSettle();

    final send = find.byKey(const ValueKey('sendDonorCancellation'));
    expect(
      tester.widget<ElevatedButton>(send).onPressed,
      isNull,
    ); // reason first
    await tester.tap(find.text('I moved outside Sorsogon.'));
    await tester.pumpAndSettle();
    await tester.tap(send);
    await tester.pumpAndSettle();

    expect(sent, [
      ['I moved outside Sorsogon.', 'approved'],
    ]);
  });

  testWidgets('"Other" needs details', (tester) async {
    final sent = <List<String>>[];
    await tester.pumpWidget(host({'applicationStatus': 'pending'}, sent: sent));
    await tester.tap(find.byKey(const ValueKey('requestDonorCancellation')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Other (please specify)'));
    await tester.pumpAndSettle();
    final send = find.byKey(const ValueKey('sendDonorCancellation'));
    expect(tester.widget<ElevatedButton>(send).onPressed, isNull);
    await tester.enterText(
      find.byKey(const ValueKey('donorCancellationDetails')),
      'Working abroad',
    );
    await tester.pumpAndSettle();
    await tester.tap(send);
    await tester.pumpAndSettle();
    expect(sent.single, ['Other: Working abroad', 'pending']);
  });

  testWidgets('shows PRC is reviewing, then the outcome', (tester) async {
    await tester.pumpWidget(
      host({
        'applicationStatus': 'cancellation_requested',
        'cancellationRequest': {'status': 'pending', 'reason': 'Health'},
      }),
    );
    expect(find.byKey(const ValueKey('donorCancellationPending')), findsOne);
    expect(
      find.byKey(const ValueKey('requestDonorCancellation')),
      findsNothing,
    );

    await tester.pumpWidget(
      host({
        'applicationStatus': 'cancelled',
        'reapplicationAllowed': true,
        'cancellationRequest': {'status': 'approved'},
      }),
    );
    expect(
      find.text('PRC allows you to apply again.', findRichText: true),
      findsNothing,
    ); // part of a longer text
    expect(find.byKey(const ValueKey('donorCancellationApproved')), findsOne);
  });

  testWidgets('an active donor cannot cancel the application', (tester) async {
    await tester.pumpWidget(
      host({
        'applicationStatus': 'approved',
        'isDonor': true,
        'donorActivationStatus': 'active',
      }),
    );
    expect(
      find.byKey(const ValueKey('requestDonorCancellation')),
      findsNothing,
    );
    // Active donors get Pause / Stop instead (donor_participation_section).
    expect(find.byKey(const ValueKey('pauseDonating')), findsOne);
  });

  testWidgets('a rejected application cannot be cancelled', (tester) async {
    await tester.pumpWidget(host({'applicationStatus': 'rejected'}));
    expect(
      find.byKey(const ValueKey('requestDonorCancellation')),
      findsNothing,
    );
  });
}
