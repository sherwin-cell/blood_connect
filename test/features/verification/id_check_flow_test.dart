import 'dart:convert';
import 'dart:io';

import 'package:blood_connect/features/verification/data/services/face_verification_api.dart';
import 'package:blood_connect/features/verification/domain/repositories/i_verification_repository.dart';
import 'package:blood_connect/features/verification/presentation/provider/verification_provider.dart';
import 'package:blood_connect/features/verification/presentation/screens/face_verification_result_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

/// Answers POST /id-check from a queue, like the backend would.
class _FakeApi extends FaceVerificationApi {
  _FakeApi(this.answers) : super(baseUrl: 'https://api.test');

  final List<FaceVerificationOutcome> answers;
  int idChecks = 0;
  int selfies = 0;

  @override
  Future<FaceVerificationOutcome> checkId() async => answers[idChecks++];

  @override
  Future<FaceVerificationOutcome> verifySelfie(File selfie) async {
    selfies++;
    throw StateError('no selfie should be sent during the ID check');
  }
}

/// The ID check never touches the repository.
class _UnusedRepository implements IVerificationRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('unexpected ${invocation.memberName}');
}

FaceVerificationOutcome _answer(
  int status,
  String code, {
  bool passed = false,
  bool retakeId = false,
  int remaining = 3,
  int? idRemaining,
  String? faceLockedUntil,
}) => FaceVerificationOutcome.fromResponse(
  status,
  jsonEncode({
    'passed': passed,
    'code': code,
    'message': 'backend says $code',
    'attemptsRemaining': remaining,
    'retakeId': retakeId,
    'alreadyVerified': code == 'already_verified',
    'idAttemptsRemaining': ?idRemaining,
    'faceLockedUntil': ?faceLockedUntil,
  }),
);

final _unreadable = _answer(
  422,
  'id_number_unreadable',
  retakeId: true,
  idRemaining: 2,
);
final _matched = _answer(200, 'id_matched', idRemaining: 3);
final _idCheckLimit = FaceVerificationOutcome.fromResponse(
  429,
  jsonEncode({
    'passed': false,
    'code': 'id_check_limit',
    'message':
        'Your ID could not be verified 3 times, so ID verification is locked '
        'until Nov 30, 2026 at 10:00 AM (Philippine time). Your face verification '
        'attempts are not affected.',
    'nextAvailableAt': '2026-11-30T02:00:00+00:00',
    'idLockedUntil': '2026-11-30T02:00:00+00:00',
    'idAttemptsRemaining': 0,
    'attemptsRemaining': 3,
    'retakeId': false,
  }),
);
// The ID passes while face verification is locked.
final _matchedButFaceLocked = _answer(
  200,
  'id_matched',
  remaining: 0,
  idRemaining: 3,
  faceLockedUntil: '2026-11-30T02:00:00+00:00',
);

VerificationProvider _provider(_FakeApi api) => VerificationProvider(
  repository: _UnusedRepository(),
  api: api,
  isSignedIn: () => true,
);

void main() {
  group('VerificationProvider.checkId', () {
    test('an unreadable ID is reported and nothing is verified', () async {
      final api = _FakeApi([_unreadable]);
      final provider = _provider(api);

      expect(await provider.checkId(), isFalse);
      expect(provider.status, FaceVerificationStatus.failed);
      expect(provider.isFaceVerified, isFalse);
      expect(provider.outcome!.idImageUnreadable, isTrue);
      expect(provider.errorMessage, 'backend says id_number_unreadable');
      expect(api.selfies, 0);
    });

    test(
      'a resubmitted readable ID lets the selfie start, still unverified',
      () async {
        final api = _FakeApi([_unreadable, _matched]);
        final provider = _provider(api);

        expect(await provider.checkId(), isFalse);
        expect(await provider.checkId(), isTrue); // after "Retake ID Photo"
        expect(provider.status, FaceVerificationStatus.none);
        expect(provider.isFaceVerified, isFalse);
        expect(provider.errorMessage, isNull);
        expect(api.idChecks, 2);
        expect(api.selfies, 0);
      },
    );

    test('repeated unreadable IDs never use a face attempt', () async {
      final api = _FakeApi([
        _unreadable,
        _unreadable,
        _unreadable,
        _unreadable,
        _matched,
      ]);
      final provider = _provider(api);

      for (var i = 0; i < 4; i++) {
        expect(await provider.checkId(), isFalse);
        expect(provider.outcome!.attemptsRemaining, 3);
        expect(provider.status, isNot(FaceVerificationStatus.limitReached));
      }
      expect(await provider.checkId(), isTrue);
      expect(provider.outcome!.attemptsRemaining, 3);
    });

    test('an already verified user is not sent to the selfie', () async {
      final provider = _provider(
        _FakeApi([_answer(200, 'already_verified', passed: true)]),
      );

      expect(await provider.checkId(), isFalse);
      expect(provider.status, FaceVerificationStatus.verified);
    });

    test('a passed ID during a face lock does not open the selfie', () async {
      final api = _FakeApi([_matchedButFaceLocked]);
      final provider = _provider(api);

      expect(await provider.checkId(), isFalse);
      expect(provider.status, FaceVerificationStatus.limitReached);
      expect(provider.outcome!.idMatched, isTrue);
      expect(provider.outcome!.faceLockedUntil, DateTime.utc(2026, 11, 30, 2));
      expect(provider.isFaceVerified, isFalse);
      expect(api.selfies, 0);
    });

    test('the ID lock is reported, and is not the face lock', () async {
      final provider = _provider(_FakeApi([_idCheckLimit]));

      expect(await provider.checkId(), isFalse);
      expect(provider.status, FaceVerificationStatus.failed);
      expect(provider.status, isNot(FaceVerificationStatus.limitReached));
      expect(provider.outcome!.idCheckLimitReached, isTrue);
      expect(provider.outcome!.attemptsRemaining, 3);
    });

    test('a locked account is shown as locked before any selfie', () async {
      final provider = _provider(
        _FakeApi([_answer(429, 'attempt_limit', remaining: 0)]),
      );

      expect(await provider.checkId(), isFalse);
      expect(provider.status, FaceVerificationStatus.limitReached);
    });
  });

  group('FaceVerificationResultScreen', () {
    Future<void> pump(
      WidgetTester tester,
      FaceVerificationOutcome answer, {
      bool idCheck = true,
    }) async {
      final provider = _provider(_FakeApi([answer]));
      await provider.checkId();
      await tester.pumpWidget(
        MaterialApp(
          home: ChangeNotifierProvider.value(
            value: provider,
            child: FaceVerificationResultScreen(idCheck: idCheck),
          ),
        ),
      );
    }

    testWidgets('unreadable ID: explains it and offers Retake ID Photo', (
      tester,
    ) async {
      await pump(tester, _unreadable);

      expect(find.text('ID Could Not Be Read'), findsOneWidget);
      expect(find.text('backend says id_number_unreadable'), findsOneWidget);
      expect(
        find.textContaining(
          'did not use any of your face verification attempts',
        ),
        findsOneWidget,
      );
      expect(find.text('Retake ID Photo'), findsOneWidget);
      expect(find.text('Retake Selfie'), findsNothing);
      expect(find.text('Try Again'), findsNothing);
      expect(
        find.textContaining('PRC'),
        findsNothing,
      ); // no manual review fallback
    });

    testWidgets('mismatched ID: asks for a different ID, no attempt used', (
      tester,
    ) async {
      await pump(tester, _answer(422, 'id_profile_mismatch'));

      expect(find.text('ID Not Accepted'), findsOneWidget);
      expect(find.text('Submit a Different ID'), findsOneWidget);
      expect(
        find.textContaining(
          'did not use any of your face verification attempts',
        ),
        findsOneWidget,
      );
      expect(find.text('Try Again'), findsNothing);
    });

    FaceVerificationOutcome issueAnswer(
      String code,
      Map<String, String> issues,
      String message,
    ) => FaceVerificationOutcome.fromResponse(
      422,
      jsonEncode({
        'code': code,
        'message': message,
        'idIssues': issues,
        'retakeId': !issues.containsValue('mismatch'),
        'attemptsRemaining': 3,
        'idAttemptsRemaining': issues.containsValue('mismatch') ? 2 : 3,
      }),
    );

    testWidgets('address mismatch: says so, with the address hint only', (
      tester,
    ) async {
      await pump(
        tester,
        issueAnswer(
          'id_profile_mismatch',
          {'address': 'mismatch'},
          "The address on your ID (city or municipality and province) doesn't match "
              'the address in your profile. Submit your own government-issued ID, or '
              'correct your profile if it is out of date. This used one of your ID '
              'attempts.',
        ),
      );

      expect(find.text('ID Not Accepted'), findsOneWidget);
      expect(find.textContaining("The address on your ID"), findsOneWidget);
      expect(
        find.textContaining('update your city or municipality in Edit Profile'),
        findsOneWidget,
      );
      expect(
        find.textContaining('If the name in your profile is wrong'),
        findsNothing,
      );
      expect(find.textContaining('date of birth corrections'), findsNothing);
      expect(find.textContaining('2 ID attempts left'), findsOneWidget);
    });

    testWidgets('name and birthday mismatch: one hint per field', (
      tester,
    ) async {
      await pump(
        tester,
        issueAnswer(
          'id_profile_mismatch',
          {'name': 'mismatch', 'birthday': 'mismatch'},
          "The name on your ID doesn't match the name in your profile. The date of "
              "birth on your ID doesn't match your profile.",
        ),
      );

      expect(
        find.textContaining('If the name in your profile is wrong'),
        findsOneWidget,
      );
      expect(find.textContaining('date of birth corrections'), findsOneWidget);
      expect(
        find.textContaining('update your city or municipality'),
        findsNothing,
      );
    });

    testWidgets(
      'unreadable name and address: ID Could Not Be Read, no attempt used',
      (tester) async {
        await pump(
          tester,
          issueAnswer(
            'id_unreadable',
            {'name': 'unreadable', 'address': 'unreadable'},
            "We couldn't read the name on your ID. We couldn't read the address on your "
                'ID. Retake the photo of the front of your ID. This did not use any of '
                'your ID or face verification attempts.',
          ),
        );

        expect(find.text('ID Could Not Be Read'), findsOneWidget);
        expect(
          find.textContaining("We couldn't read the name on your ID."),
          findsOneWidget,
        );
        expect(find.text('Retake ID Photo'), findsOneWidget);
        expect(find.textContaining('3 ID attempts left'), findsOneWidget);
      },
    );

    testWidgets(
      'server problem during the ID check: Try Again, not Retake Selfie',
      (tester) async {
        await pump(tester, _answer(503, 'identity_check_unavailable'));

        expect(find.text('Please Try Again'), findsOneWidget);
        expect(find.text('Try Again'), findsOneWidget);
        expect(find.text('Retake Selfie'), findsNothing);
        expect(
          find.textContaining(
            'did not count as an ID or face verification attempt',
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'busy server (503 server_busy) at the selfie step: clear retry',
      (tester) async {
        final busy = FaceVerificationOutcome.fromResponse(
          503,
          jsonEncode({
            'code': 'server_busy',
            'message':
                'The server is busy right now. Please try again in a moment. '
                'This did not count as an attempt.',
            'attemptsRemaining': 2,
          }),
        );
        await pump(tester, busy, idCheck: false);

        expect(find.text('Please Try Again'), findsOneWidget);
        expect(
          find.textContaining('The server is busy right now'),
          findsOneWidget,
        );
        expect(
          find.textContaining('not with your ID or selfie'),
          findsOneWidget,
        );
        expect(
          find.text('You still have 2 face verification attempts.'),
          findsOneWidget,
        );
        expect(find.text('Try Again'), findsOneWidget);
        expect(find.text('Retake Selfie'), findsNothing);
        expect(find.text('Not Verified Yet'), findsNothing);
        expect(find.textContaining('before a 24-hour lock'), findsNothing);
      },
    );

    testWidgets('a 503 without a JSON body still gets the retry screen', (
      tester,
    ) async {
      await pump(
        tester,
        FaceVerificationOutcome.fromResponse(503, 'Service Unavailable'),
        idCheck: false,
      );

      expect(find.text('Please Try Again'), findsOneWidget);
      expect(find.text('Try Again'), findsOneWidget);
    });

    testWidgets(
      'no usable face on the ID: ID Could Not Be Read, not a face failure',
      (tester) async {
        await pump(
          tester,
          _answer(422, 'no_face_in_id', retakeId: true, idRemaining: 2),
        );

        expect(find.text('ID Could Not Be Read'), findsOneWidget);
        expect(find.text('Retake ID Photo'), findsOneWidget);
        expect(find.textContaining('2 ID attempts left'), findsOneWidget);
        expect(find.text('Retake Selfie'), findsNothing);
      },
    );

    testWidgets('ID lock: shows the unlock time and no retry buttons', (
      tester,
    ) async {
      await pump(tester, _idCheckLimit);

      expect(find.text('ID Verification Locked'), findsOneWidget);
      expect(
        find.textContaining('Nov 30, 2026 at 10:00 AM (Philippine time)'),
        findsOneWidget,
      );
      expect(
        find.textContaining(
          'did not use any of your face verification attempts',
        ),
        findsOneWidget,
      );
      expect(find.text('Account Locked'), findsNothing);
      expect(find.text('Retake ID Photo'), findsNothing);
      expect(find.text('Try Again'), findsNothing);
      expect(find.text('Go to Dashboard'), findsOneWidget);
    });

    testWidgets('unsuccessful ID check shows the ID attempts left', (
      tester,
    ) async {
      await pump(tester, _unreadable);

      expect(
        find.textContaining(
          '2 ID attempts left before ID verification is locked',
        ),
        findsOneWidget,
      );
    });

    testWidgets(
      'passed ID during a face lock: locked screen, ID stays verified',
      (tester) async {
        await pump(tester, _matchedButFaceLocked);

        expect(find.text('Account Locked'), findsOneWidget);
        expect(find.textContaining('Your ID is verified'), findsOneWidget);
        expect(
          find.textContaining('without submitting your ID again'),
          findsOneWidget,
        );
        expect(find.textContaining('You can try again after'), findsOneWidget);
        expect(find.text('Retake Selfie'), findsNothing);
        expect(find.text('Retake ID Photo'), findsNothing);
        expect(find.text('ID Verification Locked'), findsNothing);
      },
    );

    testWidgets('face step without a passed ID: check the ID first', (
      tester,
    ) async {
      await pump(tester, _answer(409, 'id_check_required'), idCheck: false);

      expect(find.text('Check Your ID First'), findsOneWidget);
      expect(find.text('Retake Selfie'), findsNothing);
      expect(find.text('Account Locked'), findsNothing);
    });

    testWidgets('unreadable ID after a selfie also offers Retake ID Photo', (
      tester,
    ) async {
      await pump(tester, _unreadable, idCheck: false);

      expect(find.text('ID Could Not Be Read'), findsOneWidget);
      expect(find.text('Retake ID Photo'), findsOneWidget);
      expect(find.text('Retake Selfie'), findsNothing);
    });
  });
}
