import 'dart:async';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../../core/services/secure_upload_api.dart';
import '../services/id_profile_matcher.dart';

/// What the user can do about a failed ID submission.
enum IdSubmissionAction {
  /// Submit the same photos again (connection or server trouble).
  tryAgain,

  /// Go back and take the ID photos again.
  retakePhotos,

  /// Leave the review screen (e.g. to fix the profile or sign in again).
  goBack,
}

/// Why an ID submission did not go through, in words the user can act on.
/// No internal codes, Firestore paths or stack traces, and never "PRC
/// review" for identity: verification is automatic.
enum IdSubmissionFailure {
  frontPhotoMissing(
    'Front photo missing',
    'The photo of the front of your ID is missing. Please retake it.',
    IdSubmissionAction.retakePhotos,
  ),
  backPhotoMissing(
    'Back photo missing',
    'The photo of the back of your ID is missing. Please retake it.',
    IdSubmissionAction.retakePhotos,
  ),
  photoUnusable(
    'Photo could not be used',
    'One of your ID photos could not be opened. Please retake both photos.',
    IdSubmissionAction.retakePhotos,
  ),
  idUnreadable(
    'ID could not be read',
    IdProfileMatcher.unreadableMessage,
    IdSubmissionAction.retakePhotos,
  ),
  idMismatch(
    'ID does not match your profile',
    IdProfileMatcher.mismatchMessage,
    IdSubmissionAction.retakePhotos,
  ),
  profileIncomplete(
    'Profile incomplete',
    IdProfileMatcher.profileIncompleteMessage,
    IdSubmissionAction.goBack,
  ),
  noConnection(
    'No connection',
    "We couldn't reach the server. Check your internet connection, then try "
        'again.',
    IdSubmissionAction.tryAgain,
  ),
  uploadFailed(
    'Upload failed',
    "Your ID photos couldn't be uploaded right now. Please try again in a "
        'moment.',
    IdSubmissionAction.tryAgain,
  ),
  sessionExpired(
    'Sign in again',
    'Your sign-in has expired. Please sign out, sign in again, and submit '
        'your ID once more.',
    IdSubmissionAction.goBack,
  ),
  notAllowed(
    'Not allowed right now',
    "Your account can't submit an ID right now. Sign out, sign in again, "
        'and try once more.',
    IdSubmissionAction.goBack,
  ),
  unfinishedEarlierUpload(
    'Earlier upload not finished',
    "An earlier ID upload on your account wasn't completed, so this one "
        "can't be saved. Please contact Blood-Connect support.",
    IdSubmissionAction.goBack,
  ),
  notConfirmed(
    'Not confirmed yet',
    "Your ID was sent, but we couldn't confirm it was saved. Tap Try Again: "
        "if it was saved, you won't need to upload it again.",
    IdSubmissionAction.tryAgain,
  ),
  unknown(
    'Something went wrong',
    'Something went wrong while submitting your ID. Please try again.',
    IdSubmissionAction.tryAgain,
  );

  const IdSubmissionFailure(this.title, this.message, this.action);

  final String title;
  final String message;
  final IdSubmissionAction action;

  /// The button label for [action].
  String get actionLabel => switch (action) {
    IdSubmissionAction.tryAgain => 'Try Again',
    IdSubmissionAction.retakePhotos => 'Retake Photos',
    IdSubmissionAction.goBack => 'Go Back',
  };

  /// The failure for an error thrown anywhere in the submission path.
  static IdSubmissionFailure fromError(Object error) {
    if (error is IdSubmissionException) return error.failure;
    if (error is SecureUploadException) {
      if (error.isNetwork) return noConnection;
      if (error.statusCode == 401) return sessionExpired;
      return uploadFailed;
    }
    if (error is FirebaseException) {
      return switch (error.code) {
        'permission-denied' => notAllowed,
        'unauthenticated' => sessionExpired,
        'unavailable' || 'deadline-exceeded' => noConnection,
        _ => unknown,
      };
    }
    if (error is SocketException ||
        error is TimeoutException ||
        error is HttpException) {
      return noConnection;
    }
    return unknown;
  }
}

/// Thrown by the submission path with a known [failure].
class IdSubmissionException implements Exception {
  const IdSubmissionException(this.failure);

  final IdSubmissionFailure failure;

  @override
  String toString() => 'IdSubmissionException(${failure.name})';
}
