import 'package:blood_connect/features/donor/presentation/widgets/donor_participation_section.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// An active donor: Pause donating (own choice) and Stop being a donor
/// (PRC confirms).
void main() {
  const active = {
    'applicationStatus': 'approved',
    'isDonor': true,
    'donorActivationStatus': 'active',
  };

  Widget host(Map<String, dynamic> data, {List<Object?>? calls}) => MaterialApp(
    home: Scaffold(
      body: SingleChildScrollView(
        child: DonorParticipationSection(
          data: data,
          onPause: (days) async => calls?.add(['pause', days]),
          onResume: () async => calls?.add('resume'),
          onStop: (reason) async => calls?.add(['stop', reason]),
        ),
      ),
    ),
  );

  testWidgets('pauses for 1 month', (tester) async {
    final calls = <Object?>[];
    await tester.pumpWidget(host(active, calls: calls));
    await tester.tap(find.byKey(const ValueKey('pauseDonating')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('pauseChoice-For 1 month')));
    await tester.pumpAndSettle();
    expect(calls, [
      ['pause', 30],
    ]);
  });

  testWidgets('a paused donor sees it and can resume', (tester) async {
    final calls = <Object?>[];
    await tester.pumpWidget(
      host({
        ...active,
        'donorPause': {'paused': true, 'until': null},
      }, calls: calls),
    );
    expect(find.byKey(const ValueKey('donorPaused')), findsOne);
    await tester.tap(find.byKey(const ValueKey('resumeDonating')));
    await tester.pumpAndSettle();
    expect(calls, ['resume']);
  });

  testWidgets('a pause that ended is over', (tester) async {
    await tester.pumpWidget(
      host({
        ...active,
        'donorPause': {
          'paused': true,
          'until': Timestamp.fromDate(DateTime(2020)),
        },
      }),
    );
    expect(find.byKey(const ValueKey('donorActive')), findsOne);
  });

  testWidgets('asks PRC to stop being a donor with a reason', (tester) async {
    final calls = <Object?>[];
    await tester.pumpWidget(host(active, calls: calls));
    await tester.tap(find.byKey(const ValueKey('stopBeingDonor')));
    await tester.pumpAndSettle();
    final send = find.byKey(const ValueKey('sendStopRequest'));
    expect(tester.widget<ElevatedButton>(send).onPressed, isNull);
    await tester.tap(find.text('I no longer want to donate blood.'));
    await tester.pumpAndSettle();
    await tester.tap(send);
    await tester.pumpAndSettle();
    expect(calls, [
      ['stop', 'I no longer want to donate blood.'],
    ]);
  });

  testWidgets('pending and confirmed requests to stop', (tester) async {
    await tester.pumpWidget(
      host({
        ...active,
        'withdrawalRequest': {'status': 'pending', 'reason': 'x'},
      }),
    );
    expect(find.byKey(const ValueKey('donorWithdrawalPending')), findsOne);
    expect(find.byKey(const ValueKey('pauseDonating')), findsNothing);

    await tester.pumpWidget(
      host({
        'applicationStatus': 'approved',
        'isDonor': false,
        'donorActivationStatus': 'withdrawn',
        'withdrawalRequest': {'status': 'approved'},
      }),
    );
    expect(find.byKey(const ValueKey('donorWithdrawn')), findsOne);
  });
}
