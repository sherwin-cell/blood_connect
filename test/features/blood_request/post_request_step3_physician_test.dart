import 'package:blood_connect/features/blood_request/presentation/screens/post_request_step3_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('"Same as the attending physician" reuses the name above', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: PostRequestStep3Screen(
          patientName: 'JUAN DELA CRUZ',
          patientAge: 30,
          patientBirthday: '1996-01-01',
          patientSex: 'Male',
          contactNumber: '09123456789',
          relativeName: 'JUAN DELA CRUZ',
          relationship: 'Self',
          bloodType: 'O+',
          unitsRequired: 1,
          component: 'Whole Blood',
          urgency: 'Normal',
          neededByDate: DateTime(2026, 12, 10),
          notes: '',
        ),
      ),
    );
    await tester.pumpAndSettle();

    final requestingFirst = find.byKey(
      const ValueKey('requestingPhysicianFullNameField'),
    );
    expect(requestingFirst, findsOneWidget);

    // One "Full Name (First Middle Last)" box per physician.
    await tester.enterText(
      find.byKey(const ValueKey('attendingPhysicianFullNameField')),
      'ANA REYES',
    );
    final checkbox = find.byKey(const ValueKey('sameAsAttendingCheckbox'));
    await tester.ensureVisible(checkbox);
    await tester.tap(checkbox);
    await tester.pumpAndSettle();

    // The requesting physician's name fields go away; the name above shows.
    expect(requestingFirst, findsNothing);
    expect(
      find.byWidgetPredicate((w) => w is Text && w.data == 'ANA REYES'),
      findsOneWidget,
    );

    // Unchecking brings the fields back.
    await tester.tap(checkbox);
    await tester.pumpAndSettle();
    expect(requestingFirst, findsOneWidget);
  });
}
