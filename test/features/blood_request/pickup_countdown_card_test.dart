import 'package:blood_connect/features/blood_request/domain/request_progress.dart';
import 'package:blood_connect/features/blood_request/presentation/widgets/pickup_countdown_card.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final readyAt = DateTime(2026, 12, 2, 8); // deadline 8:00 PM

  RequestProgress ready({int windowHours = 12}) =>
      RequestProgress.fromFirestore('r1', {
        'status': 'ready_for_pickup',
        'unitsRequired': 1,
        'prcStock': {'reservedUnits': 1},
        'pickup': {
          'fromStock': 1,
          'readyAt': Timestamp.fromDate(readyAt),
          'windowHours': windowHours,
        },
      });

  Future<void> pump(WidgetTester tester, RequestProgress p, DateTime now) =>
      tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: PickupCountdownCard(p, clock: () => now)),
        ),
      );

  test('time left wording', () {
    expect(
      pickupTimeLeft(const Duration(hours: 11, minutes: 42)),
      '11 h 42 min',
    );
    expect(pickupTimeLeft(const Duration(hours: 3)), '3 h');
    expect(pickupTimeLeft(const Duration(minutes: 35)), '35 min');
    expect(pickupTimeLeft(const Duration(seconds: 20)), 'less than a minute');
  });

  testWidgets('counts down to the 12-hour deadline', (tester) async {
    await pump(tester, ready(), DateTime(2026, 12, 2, 8, 18));
    expect(find.text('1 unit ready at PRC-Sorsogon'), findsOneWidget);
    expect(find.text('11 h 42 min left'), findsOneWidget);
    expect(find.text('Pick up by Dec 2, 8:00 PM.'), findsOneWidget);
  });

  testWidgets('shows an extension by PRC', (tester) async {
    await pump(tester, ready(windowHours: 24), DateTime(2026, 12, 2, 21));
    expect(find.text('11 h left'), findsOneWidget);
    expect(
      find.text('Pick up by Dec 3, 8:00 AM (extended by PRC).'),
      findsOneWidget,
    );
  });

  testWidgets('after the deadline: PRC will contact you, nothing automatic', (
    tester,
  ) async {
    await pump(tester, ready(), DateTime(2026, 12, 2, 20, 30));
    expect(find.text('Pickup time has passed'), findsOneWidget);
    expect(find.text('PRC-Sorsogon will contact you.'), findsOneWidget);
  });
}
