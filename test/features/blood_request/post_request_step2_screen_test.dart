import 'package:blood_connect/features/blood_request/presentation/screens/post_request_step2_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Widget buildScreen() => const MaterialApp(
    home: PostRequestStep2Screen(
      patientName: 'JUAN DELA CRUZ',
      patientAge: 30,
      patientBirthday: '1996-01-01',
      patientSex: 'Male',
      contactNumber: '09123456789',
      relativeName: 'MARIA DELA CRUZ',
      relationship: 'Family Member',
    ),
  );

  Finder bloodTypeField() => find.byKey(const ValueKey('bloodTypeField'));
  Finder unitsField() => find.byKey(const ValueKey('unitsField'));
  Finder componentField() => find.byKey(const ValueKey('componentField'));

  Future<void> selectOption(
    WidgetTester tester,
    Finder field,
    String option,
  ) async {
    await tester.ensureVisible(field);
    await tester.tap(field);
    await tester.pumpAndSettle();
    await tester.tap(find.text(option).last);
    await tester.pumpAndSettle();
  }

  Future<void> enterUnits(WidgetTester tester, String units) async {
    await tester.ensureVisible(unitsField());
    await tester.enterText(unitsField(), units);
    await tester.pumpAndSettle();
  }

  Future<void> pickNeededByDate(WidgetTester tester) async {
    final neededBy = find.byKey(const ValueKey('neededByField'));
    await tester.ensureVisible(neededBy);
    await tester.tap(neededBy);
    await tester.pumpAndSettle();
    expect(find.text('Blood needed by'), findsOneWidget);
    // Shared needed-by sheet: a quick choice, then confirm.
    await tester.tap(find.text('Tomorrow'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('datePickerConfirm')));
    await tester.pumpAndSettle();
  }

  testWidgets(
    'Blood Type and other fields stay selected after picking a Needed By date',
    (tester) async {
      tester.view.physicalSize = const Size(1200, 2600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(buildScreen());

      await selectOption(tester, bloodTypeField(), 'B+');
      // Units and component from the BRF (Official Workflow §2.1);
      // hemoglobin is not asked for.
      await enterUnits(tester, '2');
      await selectOption(tester, componentField(), 'Platelets');
      expect(
        find.textContaining('Hemoglobin', findRichText: true),
        findsNothing,
      );

      expect(
        find.descendant(of: bloodTypeField(), matching: find.text('B+')),
        findsOneWidget,
      );
      expect(find.text('Select date'), findsOneWidget);

      await pickNeededByDate(tester);

      // The date is set ...
      expect(find.text('Select date'), findsNothing);
      // ... and nothing entered before it was reset.
      expect(
        find.descendant(of: bloodTypeField(), matching: find.text('B+')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: unitsField(), matching: find.text('2')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: componentField(), matching: find.text('Platelets')),
        findsOneWidget,
      );

      // Changing the date again still keeps the Blood Type.
      await pickNeededByDate(tester);
      expect(
        find.descendant(of: bloodTypeField(), matching: find.text('B+')),
        findsOneWidget,
      );
    },
  );

  testWidgets('units and component are required before Next', (tester) async {
    tester.view.physicalSize = const Size(1200, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(buildScreen());
    await selectOption(tester, bloodTypeField(), 'O-');

    Future<void> tapNext() async {
      final next = find.text('Next: Hospital Info');
      await tester.ensureVisible(next);
      await tester.tap(next);
      await tester.pump();
    }

    await tapNext();
    expect(
      find.text('Please enter the number of units needed'),
      findsOneWidget,
    );

    Future<void> clearSnackBars() async {
      ScaffoldMessenger.of(
        tester.element(find.byType(Scaffold)),
      ).clearSnackBars();
      await tester.pumpAndSettle();
    }

    // Typed, not picked: only whole numbers 1-20 are accepted.
    await clearSnackBars();
    await enterUnits(tester, '0');
    await tapNext();
    expect(find.text('Units needed must be from 1 to 20'), findsOneWidget);

    await clearSnackBars();
    await enterUnits(tester, '21');
    await tapNext();
    expect(find.text('Units needed must be from 1 to 20'), findsOneWidget);

    await clearSnackBars();
    await enterUnits(tester, '1');
    await tapNext();
    expect(find.text('Please select the blood component'), findsOneWidget);
  });
}
