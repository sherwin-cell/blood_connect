import 'dart:convert';
import 'dart:io';

import 'package:blood_connect/features/verification/data/services/face_verification_api.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// Response bodies as POST /api/verification/id-check sends them.
String _body(
  String code, {
  bool passed = false,
  bool retakeId = false,
  int? remaining,
}) => jsonEncode({
  'passed': passed,
  'code': code,
  'message': 'message for $code',
  'attemptsRemaining': remaining,
  'retakeId': retakeId,
});

FaceVerificationOutcome _outcome(
  int status,
  String code, {
  bool retakeId = false,
}) => FaceVerificationOutcome.fromResponse(
  status,
  _body(code, retakeId: retakeId),
);

void main() {
  group('checkId request', () {
    test('posts to /api/verification/id-check with the ID token', () async {
      late http.Request sent;
      final api = FaceVerificationApi(
        baseUrl: 'https://api.test/',
        idToken: () async => 'token-1',
        client: MockClient((request) async {
          sent = request;
          return http.Response(_body('id_matched', remaining: 3), 200);
        }),
      );

      final outcome = await api.checkId();

      expect(sent.method, 'POST');
      expect(sent.url.toString(), 'https://api.test/api/verification/id-check');
      expect(sent.headers['Authorization'], 'Bearer token-1');
      expect(outcome.idMatched, isTrue);
      // Matching the ID is not verification.
      expect(outcome.passed, isFalse);
      expect(outcome.attemptsRemaining, 3);
    });

    test('is not sent without a signed-in user', () async {
      var calls = 0;
      final api = FaceVerificationApi(
        baseUrl: 'https://api.test',
        idToken: () async => null,
        client: MockClient((_) async {
          calls++;
          return http.Response('', 200);
        }),
      );

      final outcome = await api.checkId();

      expect(calls, 0);
      expect(outcome.code, FaceVerificationCode.unauthenticated);
      expect(outcome.idMatched, isFalse);
    });

    test(
      'a connection failure is a server problem, not an ID problem',
      () async {
        final api = FaceVerificationApi(
          baseUrl: 'https://api.test',
          idToken: () async => 't',
          client: MockClient(
            (_) async => throw http.ClientException('offline'),
          ),
        );

        final outcome = await api.checkId();

        expect(outcome.isServerProblem, isTrue);
        expect(outcome.needsNewId, isFalse);
      },
    );

    test(
      'withdrawId posts to /api/verification/withdraw-id with the ID token',
      () async {
        late http.Request sent;
        final api = FaceVerificationApi(
          baseUrl: 'https://api.test',
          idToken: () async => 'token-2',
          client: MockClient((request) async {
            sent = request;
            return http.Response(_body(FaceVerificationCode.idWithdrawn), 200);
          }),
        );

        final outcome = await api.withdrawId();

        expect(sent.method, 'POST');
        expect(sent.url.path, '/api/verification/withdraw-id');
        expect(sent.headers['Authorization'], 'Bearer token-2');
        expect(outcome.code, FaceVerificationCode.idWithdrawn);
        expect(outcome.passed, isFalse);
      },
    );

    test('withdrawId offline is a server problem', () async {
      final api = FaceVerificationApi(
        baseUrl: 'https://api.test',
        idToken: () async => 't',
        client: MockClient((_) async => throw http.ClientException('offline')),
      );
      expect((await api.withdrawId()).isServerProblem, isTrue);
    });

    test(
      'verifySelfie still posts the selfie to /api/verification/face',
      () async {
        final dir = await Directory.systemTemp.createTemp('selfie');
        final selfie = File('${dir.path}/s.jpg')
          ..writeAsBytesSync([0xff, 0xd8, 0xff]);
        late http.BaseRequest sent;
        final api = FaceVerificationApi(
          baseUrl: 'https://api.test',
          idToken: () async => 't',
          client: MockClient((request) async {
            sent = request;
            return http.Response(_body('verified', passed: true), 200);
          }),
        );

        final outcome = await api.verifySelfie(selfie);

        expect(sent.url.path, '/api/verification/face');
        expect(outcome.passed, isTrue);
        await dir.delete(recursive: true);
      },
    );
  });

  group('unreadable ID outcomes', () {
    for (final code in [
      FaceVerificationCode.idNumberUnreadable,
      FaceVerificationCode.idUnreadable,
      FaceVerificationCode.birthdayUnreadable,
      FaceVerificationCode.nameUnreadable,
      FaceVerificationCode.addressUnreadable,
      FaceVerificationCode.noFaceInId,
    ]) {
      test('$code asks for a retake of the ID, not another selfie', () {
        final outcome = _outcome(422, code, retakeId: true);
        expect(outcome.idImageUnreadable, isTrue);
        expect(outcome.needsNewId, isTrue);
        expect(outcome.canRetry, isFalse);
        expect(outcome.passed, isFalse);
        expect(outcome.isServerProblem, isFalse);
      });
    }

    test('the retakeId flag alone marks the ID unreadable', () {
      final outcome = _outcome(422, 'some_future_code', retakeId: true);
      expect(outcome.idImageUnreadable, isTrue);
      expect(outcome.needsNewId, isTrue);
    });

    test('a mismatched or duplicate ID needs a different ID, not a retake', () {
      for (final code in [
        FaceVerificationCode.idProfileMismatch,
        FaceVerificationCode.duplicateId,
      ]) {
        final outcome = _outcome(
          code == FaceVerificationCode.duplicateId ? 409 : 422,
          code,
        );
        expect(outcome.needsNewId, isTrue, reason: code);
        expect(outcome.idImageUnreadable, isFalse, reason: code);
      }
    });

    test('an unusable saved ID image can be resubmitted (no PRC review)', () {
      final outcome = _outcome(422, FaceVerificationCode.invalidIdImageUrl);
      expect(outcome.needsNewId, isTrue);
      expect(outcome.canRetry, isFalse);
    });

    test('the ID-check limit is its own 429, not the face lock', () {
      final outcome = FaceVerificationOutcome.fromResponse(
        429,
        jsonEncode({
          'passed': false,
          'code': 'id_check_limit',
          'message': 'You can check it again after Nov 30, 2026 at 10:00 AM.',
          'nextAvailableAt': '2026-11-30T02:00:00+00:00',
          'attemptsRemaining': 3,
          'retakeId': false,
        }),
      );
      expect(outcome.idCheckLimitReached, isTrue);
      expect(outcome.limitReached, isFalse); // not "Account Locked"
      expect(outcome.lockedUntil, isNull);
      expect(outcome.nextAvailableAt, DateTime.utc(2026, 11, 30, 2));
      expect(outcome.attemptsRemaining, 3);
      expect(outcome.canRetry, isFalse);
      expect(outcome.isServerProblem, isFalse);
    });

    test('ID and face attempts are reported separately', () {
      final outcome = FaceVerificationOutcome.fromResponse(
        422,
        jsonEncode({
          'code': 'id_profile_mismatch',
          'attemptsRemaining': 3,
          'idAttemptsRemaining': 1,
        }),
      );
      expect(outcome.attemptsRemaining, 3);
      expect(outcome.idAttemptsRemaining, 1);
      expect(outcome.limitReached, isFalse);
    });

    test('id_check_required is not retryable and not an ID problem', () {
      final outcome = FaceVerificationOutcome.fromResponse(
        409,
        jsonEncode({'code': 'id_check_required', 'attemptsRemaining': 2}),
      );
      expect(outcome.idCheckRequired, isTrue);
      expect(outcome.canRetry, isFalse);
      expect(outcome.needsNewId, isFalse);
      expect(outcome.limitReached, isFalse);
    });

    test('a passed ID with a face lock is not "matched, take the selfie"', () {
      final outcome = FaceVerificationOutcome.fromResponse(
        200,
        jsonEncode({
          'code': 'id_matched',
          'attemptsRemaining': 0,
          'faceLockedUntil': '2026-11-30T02:00:00Z',
        }),
      );
      expect(outcome.idMatched, isTrue);
      expect(outcome.faceLockedAfterIdCheck, isTrue);
      expect(outcome.limitReached, isFalse);
    });

    test('the face lock is still the face lock', () {
      final outcome = FaceVerificationOutcome.fromResponse(
        429,
        jsonEncode({
          'code': 'attempt_limit',
          'lockedUntil': '2026-11-30T02:00:00Z',
        }),
      );
      expect(outcome.limitReached, isTrue);
      expect(outcome.idCheckLimitReached, isFalse);
    });

    test(
      'server_busy (503) is a retryable server problem, not an ID or face failure',
      () {
        final outcome = FaceVerificationOutcome.fromResponse(
          503,
          jsonEncode({
            'code': 'server_busy',
            'attemptsRemaining': 3,
            'idAttemptsRemaining': 3,
          }),
        );
        expect(outcome.isServerProblem, isTrue);
        expect(outcome.canRetry, isTrue);
        expect(outcome.needsNewId, isFalse);
        expect(outcome.limitReached, isFalse);
        expect(outcome.idCheckLimitReached, isFalse);
        expect(outcome.passed, isFalse);
      },
    );

    test('technical failures are not ID problems', () {
      for (final code in [
        'id_image_unavailable',
        FaceVerificationCode.identityCheckUnavailable,
        'matcher_unavailable',
      ]) {
        final outcome = _outcome(
          code == 'id_image_unavailable' ? 502 : 503,
          code,
        );
        expect(outcome.isServerProblem, isTrue, reason: code);
        expect(outcome.needsNewId, isFalse, reason: code);
      }
    });
  });
}
