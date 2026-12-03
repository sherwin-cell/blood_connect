import 'dart:async';
import 'dart:io';

import 'package:blood_connect/core/constants/statuses.dart';
import 'package:blood_connect/core/services/secure_upload_api.dart';
import 'package:blood_connect/features/verification/data/repositories/verification_repository_impl.dart';
import 'package:blood_connect/features/verification/domain/entities/id_submission_failure.dart';
import 'package:blood_connect/features/verification/domain/entities/request_id_verification_data.dart';
import 'package:blood_connect/features/verification/domain/repositories/i_verification_repository.dart';
import 'package:blood_connect/features/verification/domain/services/id_profile_matcher.dart';
import 'package:blood_connect/features/verification/presentation/provider/request_id_verification_provider.dart';
import 'package:blood_connect/features/verification/presentation/screens/review_id_screen.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

/// A repository whose save step fails (or succeeds) as the test says.
class _FakeRepository implements IVerificationRepository {
  _FakeRepository({this.saveError, this.idCheck = IdProfileCheckResult.match});

  Object? saveError;
  IdProfileCheckResult idCheck;
  int saves = 0;

  @override
  Future<String?> getIdVerificationStatus(String userId) async => null;

  @override
  Future<IdProfileCheckResult> checkIdAgainstProfile({
    required String userId,
    required String frontIdPath,
  }) async => idCheck;

  @override
  Future<String> saveOrUpdateIdSubmission({
    required String userId,
    required RequestIdVerificationData data,
  }) async {
    saves++;
    final error = saveError;
    if (error != null) throw error;
    return userId;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('unexpected ${invocation.memberName}');
}

late Directory _dir;

Future<RequestIdVerificationProvider> _readyProvider(
  _FakeRepository repo,
) async {
  final provider = RequestIdVerificationProvider(
    repository: repo,
    userId: 'u1',
  );
  final front = File('${_dir.path}/front.jpg')..writeAsStringSync('front');
  final back = File('${_dir.path}/back.jpg')..writeAsStringSync('back');
  provider.selectIdType("Driver's License");
  await provider.processIdCard(front);
  await provider.processBackIdCard(back);
  return provider;
}

FirebaseException _firebase(String code) =>
    FirebaseException(plugin: 'cloud_firestore', code: code);

void main() {
  setUp(() => _dir = Directory.systemTemp.createTempSync('id_submission_'));
  tearDown(() => _dir.deleteSync(recursive: true));

  group('IdSubmissionFailure.fromError', () {
    final cases = <String, (Object, IdSubmissionFailure)>{
      'typed exception': (
        const IdSubmissionException(IdSubmissionFailure.backPhotoMissing),
        IdSubmissionFailure.backPhotoMissing,
      ),
      'upload, no connection': (
        const SecureUploadException('x', isNetwork: true),
        IdSubmissionFailure.noConnection,
      ),
      'upload, signed out': (
        const SecureUploadException('x', statusCode: 401),
        IdSubmissionFailure.sessionExpired,
      ),
      'upload, server error': (
        const SecureUploadException('x', statusCode: 500),
        IdSubmissionFailure.uploadFailed,
      ),
      'upload, not set up': (
        const SecureUploadException('x'),
        IdSubmissionFailure.uploadFailed,
      ),
      'rules denied': (
        _firebase('permission-denied'),
        IdSubmissionFailure.notAllowed,
      ),
      'not signed in': (
        _firebase('unauthenticated'),
        IdSubmissionFailure.sessionExpired,
      ),
      'firestore offline': (
        _firebase('unavailable'),
        IdSubmissionFailure.noConnection,
      ),
      'firestore timeout': (
        _firebase('deadline-exceeded'),
        IdSubmissionFailure.noConnection,
      ),
      'other firestore error': (
        _firebase('aborted'),
        IdSubmissionFailure.unknown,
      ),
      'socket': (
        const SocketException('down'),
        IdSubmissionFailure.noConnection,
      ),
      'timeout': (TimeoutException('slow'), IdSubmissionFailure.noConnection),
      'anything else': (StateError('x'), IdSubmissionFailure.unknown),
    };
    cases.forEach((name, value) {
      test(
        name,
        () => expect(IdSubmissionFailure.fromError(value.$1), value.$2),
      );
    });
  });

  group('messages', () {
    test('are plain, actionable, and never internal or about PRC review', () {
      for (final failure in IdSubmissionFailure.values) {
        expect(failure.message, isNotEmpty, reason: failure.name);
        expect(failure.title, isNotEmpty, reason: failure.name);
        for (final banned in [
          'PRC',
          'Firestore',
          'firestore',
          'id_verifications',
          'Exception',
          'Bad state',
          'HTTP',
          'secure://',
          'null',
        ]) {
          expect(
            failure.message.contains(banned),
            isFalse,
            reason: '${failure.name} mentions "$banned"',
          );
        }
      }
    });

    test('each action has a button label', () {
      expect(IdSubmissionFailure.noConnection.actionLabel, 'Try Again');
      expect(
        IdSubmissionFailure.frontPhotoMissing.actionLabel,
        'Retake Photos',
      );
      expect(IdSubmissionFailure.profileIncomplete.actionLabel, 'Go Back');
    });
  });

  group('confirmSavedIdSubmission (server read after save)', () {
    test('a record already on the server is confirmed at once', () async {
      final waits = <Duration>[];
      await confirmSavedIdSubmission(
        () async => IdVerificationStatus.submitted,
        wait: (d) async => waits.add(d),
      );
      expect(waits, isEmpty);
    });

    test(
      'a slow server is retried, then confirmed (the bug seen on the phone)',
      () async {
        final answers = [null, null, IdVerificationStatus.submitted];
        final waits = <Duration>[];
        var reads = 0;
        await confirmSavedIdSubmission(
          () async => answers[reads++],
          wait: (d) async => waits.add(d),
        );
        expect(reads, 3);
        expect(waits, const [
          Duration(milliseconds: 300),
          Duration(milliseconds: 700),
        ]);
      },
    );

    test('never confirmed: notConfirmed after 3 reads', () async {
      var reads = 0;
      await expectLater(
        confirmSavedIdSubmission(() async {
          reads++;
          return null;
        }, wait: (_) async {}),
        throwsA(
          isA<IdSubmissionException>().having(
            (e) => e.failure,
            'failure',
            IdSubmissionFailure.notConfirmed,
          ),
        ),
      );
      expect(reads, 3);
    });

    test('a failing read is reported as itself (e.g. offline)', () async {
      await expectLater(
        confirmSavedIdSubmission(
          () async => throw _firebase('unavailable'),
          wait: (_) async {},
        ),
        throwsA(isA<FirebaseException>()),
      );
    });
  });

  group('RequestIdVerificationProvider.confirmAndSubmit', () {
    test('success: no failure, ID marked submitted', () async {
      final provider = await _readyProvider(_FakeRepository());
      expect(await provider.confirmAndSubmit(), isTrue);
      expect(provider.submissionFailure, isNull);
      expect(provider.errorMessage, isNull);
      expect(provider.hasSubmittedId, isTrue);
    });

    final saveErrors = <IdSubmissionFailure, Object>{
      IdSubmissionFailure.notConfirmed: const IdSubmissionException(
        IdSubmissionFailure.notConfirmed,
      ),
      IdSubmissionFailure.noConnection: const SecureUploadException(
        'x',
        isNetwork: true,
      ),
      IdSubmissionFailure.uploadFailed: const SecureUploadException(
        'x',
        statusCode: 502,
      ),
      IdSubmissionFailure.sessionExpired: const SecureUploadException(
        'x',
        statusCode: 401,
      ),
      IdSubmissionFailure.notAllowed: _firebase('permission-denied'),
      IdSubmissionFailure.unfinishedEarlierUpload: const IdSubmissionException(
        IdSubmissionFailure.unfinishedEarlierUpload,
      ),
      IdSubmissionFailure.backPhotoMissing: const IdSubmissionException(
        IdSubmissionFailure.backPhotoMissing,
      ),
      IdSubmissionFailure.photoUnusable: const IdSubmissionException(
        IdSubmissionFailure.photoUnusable,
      ),
      IdSubmissionFailure.unknown: StateError('surprise'),
    };
    saveErrors.forEach((expected, error) {
      test('save fails -> ${expected.name}', () async {
        final provider = await _readyProvider(
          _FakeRepository(saveError: error),
        );
        expect(await provider.confirmAndSubmit(), isFalse);
        expect(provider.submissionFailure, expected);
        expect(provider.errorMessage, expected.message);
        expect(provider.hasSubmittedId, isFalse);
      });
    });

    test('the device ID check stops before uploading', () async {
      for (final (check, expected) in [
        (IdProfileCheckResult.unreadable, IdSubmissionFailure.idUnreadable),
        (
          IdProfileCheckResult.profileIncomplete,
          IdSubmissionFailure.profileIncomplete,
        ),
        (IdProfileCheckResult.nameMismatch, IdSubmissionFailure.idMismatch),
      ]) {
        final repo = _FakeRepository(idCheck: check);
        final provider = await _readyProvider(repo);
        expect(await provider.confirmAndSubmit(), isFalse);
        expect(provider.submissionFailure, expected, reason: check.name);
        expect(repo.saves, 0, reason: 'nothing uploaded for ${check.name}');
      }
    });

    test('a retry after a failure clears the old reason', () async {
      final repo = _FakeRepository(
        saveError: const IdSubmissionException(
          IdSubmissionFailure.notConfirmed,
        ),
      );
      final provider = await _readyProvider(repo);
      expect(await provider.confirmAndSubmit(), isFalse);
      repo.saveError = null;
      expect(await provider.confirmAndSubmit(), isTrue);
      expect(provider.submissionFailure, isNull);
    });
  });

  group('ReviewIdScreen', () {
    Future<RequestIdVerificationProvider> pumpAndSubmit(
      WidgetTester tester,
      _FakeRepository repo,
    ) async {
      final provider = (await tester.runAsync(() => _readyProvider(repo)))!;
      await tester.pumpWidget(
        MaterialApp(
          home: ChangeNotifierProvider.value(
            value: provider,
            child: const ReviewIdScreen(),
          ),
        ),
      );
      await tester.tap(find.text('Confirm ID'));
      await tester.pump();
      await tester.pump();
      return provider;
    }

    final shown = <IdSubmissionFailure, Object>{
      IdSubmissionFailure.noConnection: const SecureUploadException(
        'x',
        isNetwork: true,
      ),
      IdSubmissionFailure.notConfirmed: const IdSubmissionException(
        IdSubmissionFailure.notConfirmed,
      ),
      IdSubmissionFailure.uploadFailed: const SecureUploadException(
        'x',
        statusCode: 500,
      ),
      IdSubmissionFailure.sessionExpired: const SecureUploadException(
        'x',
        statusCode: 401,
      ),
      IdSubmissionFailure.photoUnusable: const IdSubmissionException(
        IdSubmissionFailure.photoUnusable,
      ),
    };
    shown.forEach((failure, error) {
      testWidgets('shows the reason and next step: ${failure.name}', (
        tester,
      ) async {
        await pumpAndSubmit(tester, _FakeRepository(saveError: error));

        expect(find.byKey(const ValueKey('review-id-failure')), findsOneWidget);
        expect(find.text(failure.title), findsOneWidget);
        expect(find.text(failure.message), findsOneWidget);
        expect(find.text(failure.actionLabel), findsOneWidget);
        // The old generic text is gone.
        expect(find.textContaining('Failed to submit ID'), findsNothing);
        expect(find.textContaining('SUBMISSION FAILED'), findsNothing);
        expect(find.textContaining('could not be confirmed'), findsNothing);
      });
    });

    testWidgets(
      'Try Again submits again and the notice disappears on success',
      (tester) async {
        final repo = _FakeRepository(
          saveError: const IdSubmissionException(
            IdSubmissionFailure.notConfirmed,
          ),
        );
        await pumpAndSubmit(tester, repo);
        expect(find.text('Try Again'), findsOneWidget);
        repo.saveError = null;
        await tester.tap(find.text('Try Again'));
        await tester.pump();
        await tester.pump();
        expect(repo.saves, 2);
        expect(find.byKey(const ValueKey('review-id-failure')), findsNothing);
      },
    );

    testWidgets('a mismatch keeps its own notice (no duplicate failure box)', (
      tester,
    ) async {
      await pumpAndSubmit(
        tester,
        _FakeRepository(idCheck: IdProfileCheckResult.nameMismatch),
      );
      expect(find.byKey(const ValueKey('review-id-mismatch')), findsOneWidget);
      expect(find.byKey(const ValueKey('review-id-failure')), findsNothing);
    });
  });
}
