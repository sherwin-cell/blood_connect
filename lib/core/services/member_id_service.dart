import 'dart:async';
import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../config/api_config.dart';

/// Asks blood_connect_backend for the signed-in user's Member ID
/// (BC-YYYY-000001) via POST /api/account/member-id.
///
/// The backend assigns it once, in a transaction, from the yearly counter;
/// the app can never choose or change it (Firestore rules forbid writing
/// the member fields). Calling again returns the same ID, so this is safe
/// to call after registration, after Google sign-in and whenever a signed-in
/// profile still has no ID (e.g. the backend was unreachable earlier).
///
/// Never throws and never blocks sign-up: a failed call is retried later.
class MemberIdService {
  MemberIdService({
    http.Client? client,
    Future<String?> Function()? idToken,
    String? baseUrl,
    this.timeout = const Duration(seconds: 20),
    this.retryAfter = const Duration(minutes: 1),
  }) : _client = client ?? http.Client(),
       _idToken = idToken ?? _currentUserToken,
       _baseUrl = baseUrl ?? ApiConfig.baseUrl;

  static final MemberIdService instance = MemberIdService();

  final http.Client _client;
  final Future<String?> Function() _idToken;
  final String _baseUrl;
  final Duration timeout;

  /// Minimum wait before asking again for a user after a failed call.
  final Duration retryAfter;

  final Map<String, Future<String?>> _inFlight = {};
  final Map<String, DateTime> _lastFailure = {};
  final Set<String> _done = {};

  static Future<String?> _currentUserToken() async =>
      FirebaseAuth.instance.currentUser?.getIdToken();

  /// Ensures [uid] (the signed-in user) has a Member ID. Returns it, or null
  /// when it could not be assigned right now. Concurrent calls share one
  /// request; after a success no further requests are made this session.
  Future<String?> ensureAssigned(String uid) {
    if (uid.isEmpty || _baseUrl.trim().isEmpty || _done.contains(uid)) {
      return Future.value(null);
    }
    final failedAt = _lastFailure[uid];
    if (failedAt != null && DateTime.now().difference(failedAt) < retryAfter) {
      return Future.value(null);
    }
    // Block body on purpose: remove() returns this very future, and
    // whenComplete would wait on it (a deadlock) if it were returned.
    return _inFlight[uid] ??= _request(uid).whenComplete(() {
      _inFlight.remove(uid);
    });
  }

  Future<String?> _request(String uid) async {
    try {
      final token = await _idToken();
      if (token == null || token.isEmpty) return null;
      final response = await _client
          .post(
            ApiConfig.endpoint('/api/account/member-id', base: _baseUrl),
            headers: {'Authorization': 'Bearer $token'},
          )
          .timeout(timeout);
      final body = jsonDecode(response.body);
      final memberId = body is Map ? body['memberId'] : null;
      if (response.statusCode == 200 && memberId is String) {
        _done.add(uid);
        _lastFailure.remove(uid);
        return memberId;
      }
      debugPrint('Member ID not assigned (HTTP ${response.statusCode}).');
    } catch (error) {
      debugPrint('Member ID request failed: $error');
    }
    _lastFailure[uid] = DateTime.now();
    return null;
  }
}
