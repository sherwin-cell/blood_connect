// 2026-11-29: when the app cannot find out whether an ID is saved (no
// connection, Firestore error), it shows a retry message. It must never treat
// that as "no ID" and start another upload over an ID that is already saved.

import 'dart:io';

import 'package:blood_connect/core/constants/statuses.dart';
import 'package:blood_connect/features/profile/domain/user_profile_model.dart';
import 'package:blood_connect/features/verification/domain/entities/request_id_verification_data.dart';
import 'package:blood_connect/features/verification/domain/repositories/i_verification_repository.dart';
import 'package:blood_connect/features/verification/domain/services/id_profile_matcher.dart';
import 'package:blood_connect/features/verification/presentation/identity_verification_flow.dart';
import 'package:blood_connect/features/verification/presentation/verification_gate.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

/// getIdVerificationStatus answers each entry of [answers] in turn: a status
/// string, null (no ID), or an Exception (the read failed).
class _ScriptedRepository implements IVerificationRepository {
  _ScriptedRepository(this.answers);

  final List<Object?> answers;
  int reads = 0;

  @override
  Future<String?> getIdVerificationStatus(String userId) async {
    final answer = answers[reads < answers.length ? reads : answers.length - 1];
    reads++;
    if (answer is Exception) throw answer;
    return answer as String?;
  }

  @override
  Future<bool> detectFace(File imageFile) async => true;

  @override
  Future<int> countFaces(File imageFile) async => 1;

  @override
  Future<File?> cropPrimaryFace(File imageFile) async => imageFile;

  @override
  Future<({String frontUrl, String? backUrl})> uploadRequestIdImages({
    required String frontIdPath,
    String? backIdPath,
  }) async => throw UnimplementedError();

  @override
  Future<String> saveOrUpdateIdSubmission({
    required String userId,
    required RequestIdVerificationData data,
  }) async => throw UnimplementedError();

  @override
  Future<IdProfileCheckResult> checkIdAgainstProfile({
    required String userId,
    required String frontIdPath,
  }) async => IdProfileCheckResult.match;

  @override
  Future<void> withdrawIdSubmission(String userId) async {}
}

final _offline = Exception(
  '[cloud_firestore/unavailable] The service is currently unavailable.',
);

void main() {
  group('checkIdOnFile', () {
    test('saved, none and unknown are told apart', () async {
      expect(
        await IdentityVerificationFlow.checkIdOnFile(
          _ScriptedRepository([IdVerificationStatus.submitted]),
          'u1',
        ),
        IdOnFile.saved,
      );
      expect(
        await IdentityVerificationFlow.checkIdOnFile(
          _ScriptedRepository([null]),
          'u1',
        ),
        IdOnFile.none,
      );
      expect(
        await IdentityVerificationFlow.checkIdOnFile(
          _ScriptedRepository([_offline]),
          'u1',
        ),
        IdOnFile.unknown,
      );
      // hasIdOnFile stays true only for a known saved ID.
      expect(
        await IdentityVerificationFlow.hasIdOnFile(
          _ScriptedRepository([_offline]),
          'u1',
        ),
        isFalse,
      );
    });
  });

  group('ensureIdOnFileFor', () {
    late int uploads;
    late bool? result;

    Future<void> run(
      WidgetTester tester,
      _ScriptedRepository repository,
    ) async {
      uploads = 0;
      result = null;
      await tester.pumpWidget(
        Provider<IVerificationRepository>.value(
          value: repository,
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () async {
                    result = await IdentityVerificationFlow.ensureIdOnFileFor(
                      context,
                      'u1',
                      startUpload: (_) async {
                        uploads++;
                        return true;
                      },
                    );
                  },
                  child: const Text('Verify Now'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Verify Now'));
      await tester.pumpAndSettle();
    }

    testWidgets('a failed check shows a retry message and starts no upload', (
      tester,
    ) async {
      await run(tester, _ScriptedRepository([_offline]));
      expect(result, isFalse);
      expect(uploads, 0);
      expect(
        find.text(IdentityVerificationFlow.cannotCheckIdMessage),
        findsOneWidget,
      );
    });

    testWidgets('a saved ID needs no upload', (tester) async {
      await run(tester, _ScriptedRepository([IdVerificationStatus.submitted]));
      expect(result, isTrue);
      expect(uploads, 0);
    });

    testWidgets('no ID: the upload runs, then the saved ID is confirmed', (
      tester,
    ) async {
      await run(
        tester,
        _ScriptedRepository([null, IdVerificationStatus.submitted]),
      );
      expect(uploads, 1);
      expect(result, isTrue);
    });

    testWidgets(
      'no ID, upload done, confirmation fails: retry message, not "not saved"',
      (tester) async {
        await run(tester, _ScriptedRepository([null, _offline]));
        expect(uploads, 1);
        expect(result, isFalse);
        expect(
          find.text(IdentityVerificationFlow.cannotCheckIdMessage),
          findsOneWidget,
        );
        expect(find.textContaining('could not be saved'), findsNothing);
      },
    );
  });

  testWidgets(
    'verification gate: a failed check shows a retry message, no upload offer',
    (tester) async {
      const formKey = ValueKey('form');
      await tester.pumpWidget(
        Provider<IVerificationRepository>.value(
          value: _ScriptedRepository([_offline]),
          child: MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: ElevatedButton(
                  onPressed: () => VerificationGate.open(
                    context,
                    userId: 'u1',
                    profile: UserProfile(
                      uid: 'u1',
                      email: 'u1@example.test',
                      phoneNumber: '09123456789',
                      bloodType: 'A+',
                      faceVerified: true,
                    ),
                    destination: const Scaffold(
                      key: formKey,
                      body: Text('Form'),
                    ),
                    actionName: 'request blood',
                  ),
                  child: const Text('Request Blood'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Request Blood'));
      await tester.pumpAndSettle();
      expect(
        find.text(IdentityVerificationFlow.cannotCheckIdMessage),
        findsOneWidget,
      );
      expect(find.text('ID Submission Required'), findsNothing);
      expect(find.text('Submit Valid ID'), findsNothing);
      expect(find.byKey(formKey), findsNothing);
    },
  );
}
