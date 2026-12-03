import 'dart:io';

import 'package:blood_connect/features/verification/domain/repositories/i_verification_repository.dart';
import 'package:blood_connect/features/verification/presentation/provider/request_id_verification_provider.dart';
import 'package:blood_connect/features/verification/presentation/screens/capture_id_screen.dart';
import 'package:blood_connect/features/verification/presentation/widgets/id_photo_face_check.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _UnusedRepository implements IVerificationRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('unexpected ${invocation.memberName}');
}

final _photo = File('id-front.jpg'); // never read: the detector is faked

/// A button that runs the same steps as CaptureIdScreen after a photo is
/// taken, and records whether the photo would be uploaded.
class _Harness extends StatefulWidget {
  const _Harness({required this.detect, this.allowUseAnyway = false});
  final Future<bool> Function(File) detect;
  final bool allowUseAnyway;

  @override
  State<_Harness> createState() => _HarnessState();
}

class _HarnessState extends State<_Harness> {
  String state = 'idle';

  Future<void> _run() async {
    final result = await checkIdPhotoFace(widget.detect, _photo);
    if (!mounted) return;
    final go = await confirmIdPhotoFace(
      context,
      result,
      allowUseAnyway: widget.allowUseAnyway,
    );
    setState(() => state = go ? 'uploaded' : 'retake');
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      ElevatedButton(onPressed: _run, child: const Text('Take photo')),
      Text('state: $state'),
    ],
  );
}

Future<void> _pumpHarness(
  WidgetTester tester,
  Future<bool> Function(File) detect, {
  bool allowUseAnyway = false,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: _Harness(detect: detect, allowUseAnyway: allowUseAnyway),
      ),
    ),
  );
  await tester.tap(find.text('Take photo'));
  await tester.pumpAndSettle();
}

void main() {
  group('checkIdPhotoFace', () {
    test('maps the detector result, and an error to unknown', () async {
      expect(
        await checkIdPhotoFace((_) async => true, _photo),
        IdPhotoFaceResult.faceFound,
      );
      expect(
        await checkIdPhotoFace((_) async => false, _photo),
        IdPhotoFaceResult.noFace,
      );
      expect(
        await checkIdPhotoFace(
          (_) async => throw Exception('ML Kit failed'),
          _photo,
        ),
        IdPhotoFaceResult.unknown,
      );
    });
  });

  group('on-device ID face check', () {
    testWidgets('no face: the warning is shown and the photo is not uploaded', (
      tester,
    ) async {
      await _pumpHarness(tester, (_) async => false);

      expect(find.text('No Face Found'), findsOneWidget);
      expect(find.text(kIdNoFaceWarning), findsOneWidget);
      expect(
        find.text('Use This Photo'),
        findsNothing,
      ); // first time: retake only
      await tester.tap(find.text('Retake Photo'));
      await tester.pumpAndSettle();
      expect(find.text('state: retake'), findsOneWidget);
      expect(find.textContaining('PRC'), findsNothing);
    });

    testWidgets('a face lets the user continue, without a dialog', (
      tester,
    ) async {
      await _pumpHarness(tester, (_) async => true);

      expect(find.text('No Face Found'), findsNothing);
      expect(find.text('state: uploaded'), findsOneWidget);
    });

    testWidgets(
      'a detector error does not block the upload (the backend checks)',
      (tester) async {
        await _pumpHarness(
          tester,
          (_) async => throw Exception('ML Kit failed'),
        );

        expect(find.text('No Face Found'), findsNothing);
        expect(find.text('state: uploaded'), findsOneWidget);
      },
    );

    testWidgets('flagged again: the user may use the photo anyway', (
      tester,
    ) async {
      await _pumpHarness(tester, (_) async => false, allowUseAnyway: true);

      expect(find.text('Use This Photo'), findsOneWidget);
      expect(find.text('Retake Photo'), findsOneWidget);
      await tester.tap(find.text('Use This Photo'));
      await tester.pumpAndSettle();
      expect(find.text('state: uploaded'), findsOneWidget);
    });
  });

  group('CaptureIdScreen guidance', () {
    testWidgets('is shown while the camera opens, and stays shown', (
      tester,
    ) async {
      final provider = RequestIdVerificationProvider(
        repository: _UnusedRepository(),
        userId: 'u1',
      );
      await tester.pumpWidget(
        MaterialApp(
          home: ChangeNotifierProvider.value(
            value: provider,
            child: const CaptureIdScreen(),
          ),
        ),
      );

      // Before the camera opens (the first frame, with the spinner).
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text(kIdFaceGuidance), findsOneWidget);

      // Whatever state the screen is in later (there is no camera in tests,
      // so it never reaches the live preview), the guidance is still shown.
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text(kIdFaceGuidance), findsOneWidget);
      }
      // The live preview needs a real camera: DEVICE_TEST_CHECKLIST.md 4b.
    });

    test('the guidance wording', () {
      expect(
        kIdFaceGuidance,
        'Your face must be visible on the ID photo: uncovered, sharp and well '
        'lit. Keep the whole ID in the frame.',
      );
    });
  });
}
