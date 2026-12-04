import 'package:blood_connect/features/donor/presentation/screens/my_donor_application_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// W10 (Official Workflow §3.1): the submitted Donor Application is shown
/// read-only. The screen must display what was submitted and offer no way to
/// edit it.
void main() {
  Future<void> pump(WidgetTester tester, Map<String, dynamic>? data) async {
    await tester.pumpWidget(
      MaterialApp(
        home: MyDonorApplicationScreen(
          userId: 'donor-1',
          applicationStream: Stream.value(data),
        ),
      ),
    );
    await tester.pump();
  }

  final submitted = <String, dynamic>{
    'fullName': 'Juan Dela Cruz',
    'mobileNo': '09171234567',
    'bloodType': 'O+',
    'selfReportedAvailable': true,
    'applicationStatus': 'pending',
    'eligibilityAnswers': {'1': true, '2': false},
    'frontIdImageUrl': 'private/id-front',
  };

  testWidgets('shows the submitted information and the read-only notice', (
    tester,
  ) async {
    await pump(tester, submitted);

    expect(find.text('Waiting for PRC review'), findsOneWidget);
    expect(find.byKey(const Key('donor-journey-card')), findsOneWidget);
    expect(
      find.byKey(const Key('donor-application-read-only-notice')),
      findsOneWidget,
    );
    expect(find.text(donorApplicationReadOnlyNotice), findsOneWidget);
    // Name in the section summary and in the details.
    expect(find.text('Juan Dela Cruz'), findsWidgets);

    final list = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(find.text('O+'), 200, scrollable: list);
    expect(find.text('O+'), findsOneWidget);
    final idSection = find.byKey(const Key('donor-valid-id'));
    await tester.scrollUntilVisible(idSection, 200, scrollable: list);
    await tester.tap(
      find.descendant(of: idSection, matching: find.text('Valid ID')),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Attached from Account Verification'),
      200,
      scrollable: list,
    );
    expect(find.text('Attached from Account Verification'), findsOneWidget);
  });

  testWidgets('shows screening answers, including unanswered ones', (
    tester,
  ) async {
    await pump(tester, submitted);

    // Collapsed with a summary; tap to open.
    final section = find.byKey(const Key('donor-screening-answers'));
    await tester.scrollUntilVisible(
      section,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.textContaining('1 Yes'), findsOneWidget);
    await tester.tap(find.text('Health screening answers'));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.textContaining('11. [For Females]'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Not answered'), findsWidgets);
  });

  testWidgets('offers no editing controls', (tester) async {
    await pump(tester, submitted);

    expect(find.byType(TextField), findsNothing);
    expect(find.byType(TextFormField), findsNothing);
    expect(find.byType(Checkbox), findsNothing);
    expect(find.byType(ElevatedButton), findsNothing);
    expect(find.textContaining('Edit'), findsNothing);
  });

  testWidgets('handles a user with no application', (tester) async {
    await pump(tester, null);

    expect(find.text('You have not applied as a donor yet.'), findsOneWidget);
  });

  testWidgets('journey card: approved applicant is told to book a visit', (
    tester,
  ) async {
    await pump(tester, {...submitted, 'applicationStatus': 'approved'});

    expect(find.text('Approved · book your visit'), findsOneWidget);
    expect(find.textContaining('Book a visit below'), findsOneWidget);
  });

  testWidgets('journey card: rejected shows where it stopped', (tester) async {
    await pump(tester, {
      ...submitted,
      'applicationStatus': 'rejected',
      'reapplicationAllowed': true,
    });

    expect(find.text('Application not approved'), findsOneWidget);
    expect(find.text('Rejected'), findsOneWidget);
    expect(
      find.textContaining('PRC allows you to apply again'),
      findsOneWidget,
    );
  });

  test('review-screen warning uses the Official Workflow wording', () {
    expect(
      donorApplicationReadOnlyWarning,
      'Please review your information carefully. You cannot make changes '
      'after submitting your application.',
    );
  });

  testWidgets('active donor: workflow wording and PRC-confirmed type', (
    tester,
  ) async {
    await pump(tester, {
      ...submitted,
      'applicationStatus': 'approved',
      'isDonor': true,
      'donorActivationStatus': 'active',
      'bloodType': 'Unknown',
      'confirmedBloodType': 'A+',
    });

    expect(find.byKey(const Key('donor-journey-title')), findsOneWidget);
    expect(find.text('Active donor'), findsWidgets);
    final list = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(
      find.text('PRC-confirmed blood type'),
      200,
      scrollable: list,
    );
    expect(find.text('A+'), findsWidgets);
    expect(find.text('Unknown (PRC will confirm)'), findsOneWidget);
    expect(find.text('Blood type you declared'), findsOneWidget);
  });
}
