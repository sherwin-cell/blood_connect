import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';

import '../../../../core/config/api_config.dart';

/// What the backend decided about the saved ID or a selfie. Mirrors the JSON
/// returned by POST /api/verification/id-check and POST /api/verification/face
/// in blood_connect_backend.
class FaceVerificationOutcome {
  const FaceVerificationOutcome({
    required this.statusCode,
    required this.code,
    required this.message,
    this.passed = false,
    this.alreadyVerified = false,
    this.score,
    this.attemptsRemaining,
    this.savedForReview = false,
    this.lockedUntil,
    this.retakeId = false,
    this.nextAvailableAt,
    this.idAttemptsRemaining,
    this.faceLockedUntil,
    this.idIssues = const {},
  });

  /// POST /id-check: which ID fields have a problem, e.g.
  /// {"name": "mismatch", "address": "unreadable"}. Fields: name, birthday,
  /// address, idNumber; problems: "mismatch" (a different value is printed)
  /// or "unreadable" (it could not be read; never uses an attempt).
  final Map<String, String> idIssues;

  bool hasIdIssue(String field, String problem) => idIssues[field] == problem;

  /// HTTP status, or 0 when the request never reached the server.
  final int statusCode;
  final String code;
  final String message;
  final bool passed;
  final bool alreadyVerified;
  final double? score;
  final int? attemptsRemaining;

  /// The backend kept this selfie so PRC can compare it with the ID.
  final bool savedForReview;

  /// When the lockout after too many failed attempts ends (HTTP 429 only).
  final DateTime? lockedUntil;

  /// The backend could not read the ID photo (`retakeId` in the response).
  final bool retakeId;

  /// The ID could not be read (blurry, glare, ID number or ID face not found):
  /// a clearer photo of the same ID fixes it. Never uses a face attempt.
  bool get idImageUnreadable =>
      retakeId ||
      const {
        FaceVerificationCode.idUnreadable,
        FaceVerificationCode.idNumberUnreadable,
        FaceVerificationCode.birthdayUnreadable,
        FaceVerificationCode.nameUnreadable,
        FaceVerificationCode.addressUnreadable,
        FaceVerificationCode.noFaceInId,
      }.contains(code);

  /// POST /id-check: the ID matches the profile, so the selfie may be taken.
  /// This is not verification ([passed] stays false).
  bool get idMatched =>
      statusCode == 200 && code == FaceVerificationCode.idMatched;

  /// When ID verification unlocks (`id_check_limit` only).
  final DateTime? nextAvailableAt;

  /// Unsuccessful ID checks left before the 24-hour ID lock (POST /id-check).
  /// Separate from [attemptsRemaining], which is face attempts.
  final int? idAttemptsRemaining;

  /// POST /id-check while face verification is locked: the ID can still pass,
  /// but the selfie must wait until this time. The passed ID stays valid.
  final DateTime? faceLockedUntil;

  /// Too many failed face attempts: the account is locked (HTTP 429). Not
  /// the separate ID-check limit, which is also a 429.
  bool get limitReached =>
      !idCheckLimitReached &&
      (statusCode == 429 || code == FaceVerificationCode.attemptLimit);

  /// ID verification is locked after too many unsuccessful ID checks (HTTP
  /// 429 `id_check_limit`). Separate from the face lock; no face attempts used.
  bool get idCheckLimitReached => code == FaceVerificationCode.idCheckLimit;

  /// POST /face without a passed ID for the current photo and profile (409).
  /// The ID check must run first; nothing was counted.
  bool get idCheckRequired => code == FaceVerificationCode.idCheckRequired;

  /// The ID passed (or had passed) but face verification is locked.
  bool get faceLockedAfterIdCheck => idMatched && faceLockedUntil != null;

  /// The server (or the connection to it) failed, not the user's photo.
  /// None of these count as a failed attempt.
  bool get isServerProblem =>
      statusCode == 0 ||
      statusCode >= 500 ||
      const {
        FaceVerificationCode.notConfigured,
        FaceVerificationCode.network,
        FaceVerificationCode.serverError,
        'not_configured',
        'matcher_unavailable',
        'id_image_unavailable',
        'upload_failed',
        FaceVerificationCode.identityCheckUnavailable,
        FaceVerificationCode.serverBusy,
      }.contains(code);

  /// The saved ID cannot verify this account (it does not match the profile,
  /// could not be read, its ID number or photo could not be read, its image
  /// cannot be used, or it belongs to another account). Another selfie will
  /// not help: the user must submit a clearer or different ID (or correct
  /// their profile). There is no manual PRC review.
  bool get needsNewId =>
      idImageUnreadable ||
      const {
        FaceVerificationCode.idProfileMismatch,
        FaceVerificationCode.idResubmitRequired,
        FaceVerificationCode.duplicateId,
        FaceVerificationCode.invalidIdImageUrl,
      }.contains(code);

  /// The profile lacks the full name or date of birth the ID is checked
  /// against.
  bool get profileIncomplete => code == FaceVerificationCode.profileIncomplete;

  /// No ID on file yet; the user must upload their ID first.
  bool get idRequired => code == FaceVerificationCode.idRequired;

  /// The user can take another selfie now.
  bool get canRetry =>
      !passed &&
      !limitReached &&
      !idCheckLimitReached &&
      !idCheckRequired &&
      !idRequired &&
      !needsNewId &&
      !profileIncomplete &&
      code != FaceVerificationCode.noFaceInId &&
      code != FaceVerificationCode.invalidIdImageUrl &&
      (attemptsRemaining == null || attemptsRemaining! > 0);

  factory FaceVerificationOutcome.fromResponse(int statusCode, String body) {
    Map<String, dynamic> json = const {};
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) json = decoded;
    } catch (_) {
      // Non-JSON error page (proxy, crash): fall through to generic text.
    }

    final code =
        (json['code'] as String?) ??
        (statusCode == 429
            ? FaceVerificationCode.attemptLimit
            : statusCode == 401
            ? FaceVerificationCode.unauthenticated
            : FaceVerificationCode.serverError);

    return FaceVerificationOutcome(
      statusCode: statusCode,
      code: code,
      message:
          (json['message'] as String?) ??
          (json['detail'] is String ? json['detail'] as String : null) ??
          _fallbackMessage(code),
      passed: json['passed'] == true && statusCode == 200,
      alreadyVerified: json['alreadyVerified'] == true,
      score: (json['score'] as num?)?.toDouble(),
      attemptsRemaining: (json['attemptsRemaining'] as num?)?.toInt(),
      savedForReview: json['savedForReview'] == true,
      lockedUntil: DateTime.tryParse((json['lockedUntil'] as String?) ?? ''),
      retakeId: json['retakeId'] == true,
      nextAvailableAt: DateTime.tryParse(
        (json['nextAvailableAt'] as String?) ?? '',
      ),
      idAttemptsRemaining: (json['idAttemptsRemaining'] as num?)?.toInt(),
      faceLockedUntil: DateTime.tryParse(
        (json['faceLockedUntil'] as String?) ?? '',
      ),
      idIssues: {
        for (final entry in ((json['idIssues'] as Map?) ?? const {}).entries)
          if (entry.key is String && entry.value is String)
            entry.key as String: entry.value as String,
      },
    );
  }

  factory FaceVerificationOutcome.local(String code, String message) =>
      FaceVerificationOutcome(statusCode: 0, code: code, message: message);

  static String _fallbackMessage(String code) {
    switch (code) {
      case FaceVerificationCode.attemptLimit:
        return 'Too many failed face verification attempts. '
            'Try again after the time shown.';
      case FaceVerificationCode.idCheckLimit:
        return 'ID verification is locked after too many unsuccessful ID '
            'checks. Try again after the time shown.';
      case FaceVerificationCode.idCheckRequired:
        return 'Check your ID first, then take your selfie.';
      case FaceVerificationCode.unauthenticated:
        return 'Your session expired. Please log in again.';
      default:
        return 'Face verification is not available right now. '
            'Please try again later.';
    }
  }
}

/// `code` values from the backend, plus a few the app adds itself.
abstract final class FaceVerificationCode {
  static const verified = 'verified';
  static const notMatched = 'not_matched';
  static const alreadyVerified = 'already_verified';
  static const idRequired = 'id_required';
  static const invalidIdImageUrl = 'invalid_id_image_url';
  static const attemptLimit = 'attempt_limit';
  static const noFaceInSelfie = 'no_face_in_selfie';
  static const noFaceInId = 'no_face_in_id';
  static const idProfileMismatch = 'id_profile_mismatch';
  static const idUnreadable = 'id_unreadable';
  static const idNumberUnreadable = 'id_number_unreadable';
  static const birthdayUnreadable = 'birthday_unreadable';
  static const idWithdrawn = 'id_withdrawn';
  static const nameUnreadable = 'name_unreadable';
  static const addressUnreadable = 'address_unreadable';
  static const idResubmitRequired = 'id_resubmit_required';
  static const duplicateId = 'duplicate_id';
  static const profileIncomplete = 'profile_incomplete';
  static const identityCheckUnavailable = 'identity_check_unavailable';
  static const idMatched = 'id_matched';
  static const idCheckLimit = 'id_check_limit';
  static const idCheckRequired = 'id_check_required';

  /// HTTP 503: a storage write failed (e.g. a transaction conflict). Nothing
  /// was counted; retrying is safe.
  static const serverBusy = 'server_busy';

  // App-side only.
  static const notConfigured = 'app_not_configured';
  static const network = 'network';
  static const unauthenticated = 'unauthenticated';
  static const serverError = 'server_error';
}

/// Asks the backend to check the saved ID ([checkId]) and to compare a selfie
/// with it ([verifySelfie]). No matching logic or keys in the app.
class FaceVerificationApi {
  FaceVerificationApi({
    http.Client? client,
    Future<String?> Function()? idToken,
    String? baseUrl,
    this.timeout = const Duration(seconds: 60),
  }) : _client = client ?? http.Client(),
       _idToken = idToken ?? _currentUserToken,
       _baseUrl = baseUrl ?? ApiConfig.baseUrl;

  final http.Client _client;
  final Future<String?> Function() _idToken;
  final String _baseUrl;
  final Duration timeout;

  static const path = '/api/verification/face';
  static const idCheckPath = '/api/verification/id-check';
  static const withdrawIdPath = '/api/verification/withdraw-id';

  static Future<String?> _currentUserToken() async =>
      FirebaseAuth.instance.currentUser?.getIdToken();

  /// The app-side reason a request cannot be sent, or null when it can.
  FaceVerificationOutcome? _cannotSend(String? token) {
    if (_baseUrl.trim().isEmpty) {
      return FaceVerificationOutcome.local(
        FaceVerificationCode.notConfigured,
        'Face verification is not set up in this build '
        '(missing --dart-define=API_BASE_URL).',
      );
    }
    if (token == null || token.isEmpty) {
      return FaceVerificationOutcome.local(
        FaceVerificationCode.unauthenticated,
        'Your session expired. Please log in again.',
      );
    }
    return null;
  }

  /// Reads the saved ID and matches it with the profile, before any selfie.
  /// Never uses a face verification attempt and never verifies the account.
  Future<FaceVerificationOutcome> checkId() async {
    if (_baseUrl.trim().isEmpty) return _cannotSend(null)!;
    final token = await _idToken();
    final refused = _cannotSend(token);
    if (refused != null) return refused;

    final request = http.Request(
      'POST',
      ApiConfig.endpoint(idCheckPath, base: _baseUrl),
    )..headers['Authorization'] = 'Bearer $token';
    return _send(request);
  }

  /// Removes the caller's saved ID so a different one can be submitted
  /// (the backend does it: the Firestore rules let only PRC delete it).
  /// Only while the account is not verified; uses no ID or face attempt.
  /// Success is code [FaceVerificationCode.idWithdrawn].
  Future<FaceVerificationOutcome> withdrawId() async {
    if (_baseUrl.trim().isEmpty) return _cannotSend(null)!;
    final token = await _idToken();
    final refused = _cannotSend(token);
    if (refused != null) return refused;

    final request = http.Request(
      'POST',
      ApiConfig.endpoint(withdrawIdPath, base: _baseUrl),
    )..headers['Authorization'] = 'Bearer $token';
    return _send(request);
  }

  Future<FaceVerificationOutcome> verifySelfie(File selfie) async {
    if (_baseUrl.trim().isEmpty) return _cannotSend(null)!;
    final token = await _idToken();
    final refused = _cannotSend(token);
    if (refused != null) return refused;

    final lower = selfie.path.toLowerCase();
    final request =
        http.MultipartRequest('POST', ApiConfig.endpoint(path, base: _baseUrl))
          ..headers['Authorization'] = 'Bearer $token'
          ..files.add(
            await http.MultipartFile.fromPath(
              'selfie',
              selfie.path,
              contentType: lower.endsWith('.png')
                  ? MediaType('image', 'png')
                  : MediaType('image', 'jpeg'),
            ),
          );
    return _send(request);
  }

  Future<FaceVerificationOutcome> _send(http.BaseRequest request) async {
    try {
      final streamed = await _client.send(request).timeout(timeout);
      final response = await http.Response.fromStream(streamed);
      return FaceVerificationOutcome.fromResponse(
        response.statusCode,
        response.body,
      );
    } on TimeoutException {
      return FaceVerificationOutcome.local(
        FaceVerificationCode.network,
        'The verification server took too long to respond. Please try again.',
      );
    } on SocketException {
      return FaceVerificationOutcome.local(
        FaceVerificationCode.network,
        'Could not reach the verification server. Check your connection.',
      );
    } on http.ClientException {
      return FaceVerificationOutcome.local(
        FaceVerificationCode.network,
        'Could not reach the verification server. Check your connection.',
      );
    }
  }
}
