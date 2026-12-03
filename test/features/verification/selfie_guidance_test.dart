import 'package:blood_connect/features/verification/presentation/screens/face_verification_instructions_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The guide shown right before the selfie camera opens (2026-11-29).
void main() {
  Future<void> pumpGuide(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      const MaterialApp(home: FaceVerificationInstructionsScreen()),
    );
  }

  test('covers every approved instruction', () {
    final text = selfieGuidance
        .map((tip) => '${tip.title} ${tip.subtitle}')
        .join(' ')
        .toLowerCase();
    expect(text, contains("arm's length"));
    expect(text, contains('entire head'));
    expect(text, contains('inside the camera frame'));
    expect(text, contains('well-lit'));
    expect(text, contains('strong light behind you'));
    expect(text, contains('keep your face visible'));
    expect(text, contains('look toward the camera'));
    expect(text, contains('covers your face'));
    expect(selfieGuidance, hasLength(6));
  });

  test('never says a smile is required; a natural expression is fine', () {
    final all = [
      for (final tip in selfieGuidance) ...[tip.title, tip.subtitle],
      naturalExpressionNote,
    ].join(' ').toLowerCase();
    expect(all, isNot(contains('smile')));
    expect(all, isNot(contains('smiling')));
    expect(
      naturalExpressionNote.toLowerCase(),
      contains('natural facial expression'),
    );
  });

  testWidgets('shows all six tips and the note before the camera', (
    tester,
  ) async {
    await pumpGuide(tester, const Size(1080, 2400));
    expect(find.text('Before You Take Your Selfie'), findsOneWidget);
    for (final tip in selfieGuidance) {
      await tester.scrollUntilVisible(find.text(tip.title), 100);
      expect(find.text(tip.title), findsOneWidget);
      expect(find.text(tip.subtitle), findsOneWidget);
    }
    await tester.scrollUntilVisible(find.text(naturalExpressionNote), 100);
    expect(find.text(naturalExpressionNote), findsOneWidget);
    expect(
      find.text('I Understand, Start Identity Verification'),
      findsOneWidget,
    );
  });

  testWidgets('fits a small phone without overflow (it scrolls)', (
    tester,
  ) async {
    await pumpGuide(tester, const Size(320, 568));
    expect(tester.takeException(), isNull);
    await tester.scrollUntilVisible(
      find.text('I Understand, Start Identity Verification'),
      100,
    );
    expect(tester.takeException(), isNull);
  });
}
