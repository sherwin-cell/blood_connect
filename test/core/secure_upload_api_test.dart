import 'dart:convert';
import 'dart:io';

import 'package:blood_connect/core/services/secure_upload_api.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  late File photo;

  setUp(() {
    final dir = Directory.systemTemp.createTempSync('secure_upload_test_');
    addTearDown(() => dir.deleteSync(recursive: true));
    photo = File('${dir.path}/form.jpg')
      ..writeAsBytesSync([0xFF, 0xD8, 0xFF, 0xE0, 0x00]);
  });

  SecureUploadApi api(
    MockClient client, {
    String baseUrl = 'http://api.test',
  }) => SecureUploadApi(
    client: client,
    idToken: () async => 'token-1',
    baseUrl: baseUrl,
  );

  test(
    'uploads to /api/files/<kind> with the ID token and returns the ref',
    () async {
      late http.BaseRequest seen;
      final client = MockClient((request) async {
        seen = request;
        return http.Response(
          jsonEncode({
            'code': 'uploaded',
            'ref': 'secure://image/f/u1/brf/a.jpg',
          }),
          200,
        );
      });

      final ref = await api(
        client,
      ).upload(photo, SecureUploadKind.bloodRequestForm);

      expect(ref, 'secure://image/f/u1/brf/a.jpg');
      expect(seen.url.toString(), 'http://api.test/api/files/brf');
      expect(seen.headers['Authorization'], 'Bearer token-1');
      // The Blood Request Form is sent as a photo, not a PDF.
      expect(
        latin1.decode((seen as http.Request).bodyBytes),
        contains('content-type: image/jpeg'),
      );
    },
  );

  test('surfaces the backend message on failure', () async {
    final client = MockClient(
      (_) async => http.Response(
        jsonEncode({
          'code': 'invalid_file_type',
          'message': 'The file must be a JPEG or PNG photo.',
        }),
        400,
      ),
    );

    expect(
      () => api(client).upload(photo, SecureUploadKind.bloodRequestForm),
      throwsA(
        isA<SecureUploadException>()
            .having(
              (e) => e.message,
              'message',
              'The file must be a JPEG or PNG photo.',
            )
            .having((e) => e.statusCode, 'statusCode', 400),
      ),
    );
  });

  test('rejects a success response without a secure:// ref', () async {
    final client = MockClient(
      (_) async => http.Response(
        jsonEncode({'ref': 'https://public.example/x.jpg'}),
        200,
      ),
    );

    expect(
      () => api(client).upload(photo, SecureUploadKind.bloodRequestForm),
      throwsA(isA<SecureUploadException>()),
    );
  });

  test('explains a build without API_BASE_URL', () async {
    final client = MockClient((_) async => fail('must not call the network'));

    expect(
      () => api(client, baseUrl: '').upload(photo, SecureUploadKind.idFront),
      throwsA(
        isA<SecureUploadException>().having(
          (e) => e.message,
          'message',
          contains('API_BASE_URL'),
        ),
      ),
    );
  });
}
