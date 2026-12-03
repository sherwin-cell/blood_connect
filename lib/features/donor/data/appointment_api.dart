import 'dart:async';
import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

import '../../../core/config/api_config.dart';

/// Booking and cancelling donor appointments through blood_connect_backend,
/// which holds the place in one transaction (Official Workflow §3.3).
/// Throws an [Exception] whose message can be shown to the donor.
class AppointmentApi {
  AppointmentApi({http.Client? client, Future<String?> Function()? token})
    : _client = client ?? http.Client(),
      _token =
          token ??
          (() async => FirebaseAuth.instance.currentUser?.getIdToken());

  final http.Client _client;
  final Future<String?> Function() _token;

  /// Book a visit; PRC's confirmation sets the day (the day after).
  Future<String> requestVisit() => _post('/api/appointments/book', {});

  Future<String> book(String slotId) =>
      _post('/api/appointments/book', {'slotId': slotId});

  Future<String> cancel() => _post('/api/appointments/cancel', const {});

  Future<String> _post(String path, Map<String, dynamic> body) async {
    if (!ApiConfig.isConfigured) {
      throw Exception('The Blood-Connect server is not set up in this build.');
    }
    final token = await _token();
    if (token == null || token.isEmpty) {
      throw Exception('Please sign in again.');
    }
    final http.Response response;
    try {
      response = await _client
          .post(
            ApiConfig.endpoint(path),
            headers: {
              'Authorization': 'Bearer $token',
              'Content-Type': 'application/json',
            },
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 20));
    } on TimeoutException {
      throw Exception('The server took too long. Please try again.');
    } catch (_) {
      throw Exception('Could not reach the server. Check your connection.');
    }
    String message = '';
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map) {
        message = (decoded['message'] ?? decoded['detail'] ?? '').toString();
      }
    } catch (_) {}
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return message.isEmpty ? 'Done.' : message;
    }
    throw Exception(
      message.isEmpty ? 'Something went wrong. Please try again.' : message,
    );
  }
}

/// Donation-first matching (Official Workflow §4.4): the donor assigns an
/// already-collected donation that PRC confirmed available to one matching
/// approved request. blood_connect_backend does it in one transaction, so a
/// donation can never go to two requests.
class DonationApi extends AppointmentApi {
  DonationApi({super.client, super.token});

  Future<String> respond({
    required String donationId,
    required String requestId,
  }) => _post('/api/donations/respond', {
    'donationId': donationId,
    'requestId': requestId,
  });
}
