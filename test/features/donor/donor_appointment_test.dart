import 'package:blood_connect/features/donor/domain/donor_appointment.dart';
import 'package:blood_connect/features/donor/presentation/widgets/donor_appointment_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Official Workflow §3.3: walk in, or book a visit. The donor does not
/// choose a day: PRC confirms, and the visit is the day after confirming.
void main() {
  final now = DateTime(2026, 12, 2, 10);

  test('time labels and Philippine dates', () {
    expect(appointmentTimeLabel('08:00', '15:00'), '8:00 AM - 3:00 PM');
    expect(isoDate(now), '2026-12-02');
  });

  Widget section(Map<String, dynamic> data, {List<String>? calls}) =>
      MaterialApp(
        home: Scaffold(
          body: DonorAppointmentSection(
            data: data,
            now: () => now,
            book: () async {
              calls?.add('book');
              return 'Visit booked.';
            },
            cancel: () async {
              calls?.add('cancel');
              return 'Cancelled.';
            },
          ),
        ),
      );

  testWidgets('books a visit without choosing a day, and can cancel it', (
    tester,
  ) async {
    final calls = <String>[];
    await tester.pumpWidget(
      section({'applicationStatus': 'approved'}, calls: calls),
    );
    expect(find.textContaining('Walk in: no booking needed'), findsOne);
    await tester.tap(find.byKey(const ValueKey('bookAppointment')));
    await tester.pumpAndSettle();
    expect(find.textContaining('the day after PRC confirms'), findsOne);
    await tester.tap(find.byKey(const ValueKey('confirmBookVisit')));
    await tester.pumpAndSettle();
    expect(calls, ['book']);

    await tester.pumpWidget(
      section({
        'appointment': {'status': 'requested'},
      }, calls: calls),
    );
    expect(find.textContaining('waiting for PRC to confirm'), findsOne);
    await tester.tap(find.byKey(const ValueKey('cancelBooking')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('confirmCancelBooking')));
    await tester.pumpAndSettle();
    expect(calls, ['book', 'cancel']);
  });

  testWidgets('confirmed for tomorrow, or later with a reminder', (
    tester,
  ) async {
    await tester.pumpWidget(
      section({
        'appointment': {
          'status': 'scheduled',
          'date': '2026-12-03',
          'time': '8:00 AM - 3:00 PM',
        },
      }),
    );
    expect(find.text('Appointment confirmed'), findsOne);
    expect(find.textContaining('tomorrow, Thursday, December 3'), findsOne);

    await tester.pumpWidget(
      section({
        'appointment': {
          'status': 'scheduled',
          'date': '2026-12-07',
          'time': '8:00 AM - 3:00 PM',
        },
      }),
    );
    expect(find.textContaining('on Monday, December 7'), findsOne);
    expect(find.textContaining('reminder the day before'), findsOne);
  });

  testWidgets('PRC cancelled the day: shows why and offers another visit', (
    tester,
  ) async {
    await tester.pumpWidget(
      section({
        'appointment': {
          'status': 'cancelled',
          'date': '2026-12-08',
          'reason': 'PRC emergency meeting',
        },
      }),
    );
    expect(find.textContaining('PRC emergency meeting'), findsOne);
    expect(find.text('Book Another Visit'), findsOne);
  });
}
