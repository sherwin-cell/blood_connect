import 'dart:async';
import 'dart:convert';

import 'package:blood_connect/core/services/member_id_service.dart';
import 'package:blood_connect/features/profile/domain/user_profile_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

MemberIdService service(
  http.Client client, {
  String baseUrl = 'https://api.test',
  Duration retryAfter = const Duration(minutes: 1),
}) => MemberIdService(
  client: client,
  idToken: () async => 'token',
  baseUrl: baseUrl,
  retryAfter: retryAfter,
);

http.Response ok(String id) => http.Response(
  jsonEncode({
    'memberId': id,
    'registrationYear': 2026,
    'memberSequence': 1,
    'created': true,
  }),
  200,
);

void main() {
  group('MemberIdService', () {
    test('asks the backend with the user token and returns the ID', () async {
      late http.Request sent;
      final api = service(
        MockClient((request) async {
          sent = request;
          return ok('BC-2026-000001');
        }),
      );
      expect(await api.ensureAssigned('u1'), 'BC-2026-000001');
      expect(sent.method, 'POST');
      expect(sent.url.toString(), 'https://api.test/api/account/member-id');
      expect(sent.headers['Authorization'], 'Bearer token');
      // The app sends no ID or number of its own.
      expect(sent.body, isEmpty);
    });

    test('concurrent calls share one request; none after success', () async {
      var calls = 0;
      final gate = Completer<void>();
      final api = service(
        MockClient((_) async {
          calls++;
          await gate.future;
          return ok('BC-2026-000002');
        }),
      );
      final first = api.ensureAssigned('u1');
      final second = api.ensureAssigned('u1');
      gate.complete();
      expect(await first, 'BC-2026-000002');
      expect(await second, 'BC-2026-000002');
      expect(calls, 1);
      await api.ensureAssigned('u1');
      expect(calls, 1);
    });

    test('a failure never throws and is retried only after a pause', () async {
      var calls = 0;
      final api = service(
        MockClient((_) async {
          calls++;
          return http.Response('{"code":"member_id_unavailable"}', 503);
        }),
      );
      expect(await api.ensureAssigned('u1'), isNull);
      expect(await api.ensureAssigned('u1'), isNull);
      expect(calls, 1);

      final retrying = service(
        MockClient((_) async {
          calls++;
          throw http.ClientException('offline');
        }),
        retryAfter: Duration.zero,
      );
      expect(await retrying.ensureAssigned('u1'), isNull);
      expect(await retrying.ensureAssigned('u1'), isNull);
      expect(calls, 3);
    });

    test('does nothing without a backend URL or a user', () async {
      var calls = 0;
      final client = MockClient((_) async {
        calls++;
        return ok('BC-2026-000001');
      });
      expect(await service(client, baseUrl: '').ensureAssigned('u1'), isNull);
      expect(await service(client).ensureAssigned(''), isNull);
      expect(calls, 0);
    });
  });

  group('UserProfile member ID', () {
    test('reads the backend fields', () {
      final profile = UserProfile.fromFirestore({
        'uid': 'u1',
        'email': 'a@b.c',
        'phoneNumber': '0917',
        'bloodType': 'O+',
        'memberId': 'BC-2026-000001',
        'registrationYear': 2026,
        'memberSequence': 1,
      });
      expect(profile.memberId, 'BC-2026-000001');
      expect(profile.registrationYear, 2026);
      expect(profile.memberSequence, 1);
      expect(profile.hasMemberId, isTrue);
      expect(profile.memberIdLabel, 'BC-2026-000001');
      // Never written back by the app.
      expect(profile.toMap().containsKey('memberId'), isFalse);
    });

    test('shows pending until assigned', () {
      final profile = UserProfile.fromFirestore({
        'uid': 'u1',
        'email': 'a@b.c',
        'phoneNumber': '0917',
        'bloodType': 'O+',
      });
      expect(profile.hasMemberId, isFalse);
      expect(profile.memberIdLabel, 'Member ID pending');
    });

    test('a blank or non-string memberId counts as not assigned', () {
      for (final value in ['', '   ', 42, null]) {
        final profile = UserProfile.fromFirestore({
          'uid': 'u1',
          'email': 'a@b.c',
          'phoneNumber': '0917',
          'bloodType': 'O+',
          'memberId': value,
        });
        expect(profile.hasMemberId, isFalse, reason: '$value');
      }
    });
  });
}
