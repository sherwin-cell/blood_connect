import 'dart:io';

import '../../../../core/constants/statuses.dart';
import '../../../../core/services/firestore_service.dart';
import '../../domain/entities/id_submission_failure.dart';
import '../../domain/entities/request_id_verification_data.dart';
import '../../domain/repositories/i_verification_repository.dart';
import '../../domain/services/id_profile_matcher.dart';
import '../../../../core/services/secure_upload_api.dart';
import '../services/face_detector_service.dart';
import '../services/face_verification_api.dart';
import '../services/id_text_recognition_service.dart';

/// Confirms a just-saved ID submission on the SERVER, retrying briefly.
///
/// The local view of the document (shared with any open listener) can still
/// show the state from before the save for a moment, which used to fail an
/// ID that had in fact been saved. Returns normally once the server has the
/// complete submission; throws [IdSubmissionException] (notConfirmed) if it
/// still does not after every try. Errors from the read itself propagate.
Future<void> confirmSavedIdSubmission(
  Future<String?> Function() readFromServer, {
  List<Duration> retryDelays = const [
    Duration(milliseconds: 300),
    Duration(milliseconds: 700),
  ],
  Future<void> Function(Duration) wait = Future<void>.delayed,
}) async {
  for (var attempt = 0; ; attempt++) {
    if (await readFromServer() == IdVerificationStatus.submitted) return;
    if (attempt >= retryDelays.length) {
      throw const IdSubmissionException(IdSubmissionFailure.notConfirmed);
    }
    await wait(retryDelays[attempt]);
  }
}

class VerificationRepositoryImpl implements IVerificationRepository {
  final FaceDetectorService faceDetectorService;
  final SecureUploadApi secureUploadApi;
  final FirestoreService firestoreService;

  /// Created on first use (ML Kit), or injected in tests.
  IdTextRecognitionService? textRecognition;

  /// Withdraws the saved ID through the backend.
  final FaceVerificationApi faceVerificationApi;

  VerificationRepositoryImpl({
    required this.faceDetectorService,
    required this.secureUploadApi,
    required this.firestoreService,
    this.textRecognition,
    FaceVerificationApi? faceVerificationApi,
  }) : faceVerificationApi = faceVerificationApi ?? FaceVerificationApi();

  IdTextRecognitionService get _reader =>
      textRecognition ??= IdTextRecognitionService();

  @override
  Future<IdProfileCheckResult> checkIdAgainstProfile({
    required String userId,
    required String frontIdPath,
  }) async {
    final profile = await firestoreService.getUserProfile(userId);
    final lines = await _reader.readLines(File(frontIdPath));
    return IdProfileMatcher.check(
      fullName: profile?.fullName,
      birthDate: profile?.birthDate,
      idTextLines: lines,
    );
  }

  /// The backend removes it (POST /api/verification/withdraw-id): the live
  /// Firestore rules let only PRC admins delete an ID submission. Throws
  /// [IdWithdrawException] with a message for the user when it could not.
  @override
  Future<void> withdrawIdSubmission(String userId) async {
    final outcome = await faceVerificationApi.withdrawId();
    if (outcome.code == FaceVerificationCode.idWithdrawn) return;
    throw IdWithdrawException(
      outcome.isServerProblem
          ? 'Could not reach the server to remove your previous ID. '
                'Check your connection and try again.'
          : outcome.message,
    );
  }

  @override
  Future<bool> detectFace(File imageFile) async {
    return await faceDetectorService.hasValidFace(imageFile);
  }

  @override
  Future<int> countFaces(File imageFile) async {
    return await faceDetectorService.countFaces(imageFile);
  }

  @override
  Future<File?> cropPrimaryFace(File imageFile) async {
    return await faceDetectorService.cropPrimaryFace(imageFile);
  }

  @override
  Future<({String frontUrl, String? backUrl})> uploadRequestIdImages({
    required String frontIdPath,
    String? backIdPath,
  }) async {
    // Private uploads through the backend: these are secure:// references,
    // not public links (see SecureUploadApi).
    final frontUrl = await secureUploadApi.upload(
      File(frontIdPath),
      SecureUploadKind.idFront,
    );

    String? backUrl;

    if (backIdPath != null && backIdPath.isNotEmpty) {
      backUrl = await secureUploadApi.upload(
        File(backIdPath),
        SecureUploadKind.idBack,
      );
    }

    return (frontUrl: frontUrl, backUrl: backUrl);
  }

  @override
  Future<String?> getIdVerificationStatus(String userId) async {
    return await firestoreService.getIdVerificationStatus(userId);
  }

  // ==========================================
  // ONE-TIME ID SUBMISSION
  // ==========================================

  @override
  Future<String> saveOrUpdateIdSubmission({
    required String userId,
    required RequestIdVerificationData data,
  }) async {
    // Step 1: Check whether the user already
    // has a saved ID submission.
    //
    // This also recognizes legacy records
    // previously marked "approved".

    final existingSubmission = await firestoreService
        .getLatestSavedIdSubmissionForUser(userId);

    if (existingSubmission != null) {
      final frontUrl = existingSubmission['frontIdImageUrl'];

      final backUrl = existingSubmission['backIdImageUrl'];

      final hasFront = frontUrl is String && frontUrl.trim().isNotEmpty;

      final hasBack = backUrl is String && backUrl.trim().isNotEmpty;

      if (hasFront && hasBack) {
        // Reuse the original submission.
        // Do not upload images again.
        // Do not overwrite the saved ID.

        return userId;
      }

      // An incomplete record should not be
      // silently replaced or treated as valid.
      throw const IdSubmissionException(
        IdSubmissionFailure.unfinishedEarlierUpload,
      );
    }

    // Step 2: Validate the local ID images.

    final frontPath = data.frontIdImage;
    final backPath = data.backIdImage;

    if (frontPath == null || frontPath.trim().isEmpty) {
      throw const IdSubmissionException(IdSubmissionFailure.frontPhotoMissing);
    }

    if (backPath == null || backPath.trim().isEmpty) {
      throw const IdSubmissionException(IdSubmissionFailure.backPhotoMissing);
    }

    final frontFile = File(frontPath);
    final backFile = File(backPath);

    if (!await frontFile.exists() ||
        await frontFile.length() == 0 ||
        !await backFile.exists() ||
        await backFile.length() == 0) {
      throw const IdSubmissionException(IdSubmissionFailure.photoUnusable);
    }

    // Step 3: Upload only for first-time users.

    final uploadedUrls = await uploadRequestIdImages(
      frontIdPath: frontPath,
      backIdPath: backPath,
    );

    // Step 4: Save one ID record in Firestore.
    //
    // FirestoreService must enforce
    // create-once behavior atomically.

    final submissionId = await firestoreService.saveIdVerificationSubmission(
      userId: userId,
      frontUrl: uploadedUrls.frontUrl,
      backUrl: uploadedUrls.backUrl,
      data: data,
    );

    // Step 5: Confirm on the server (not the local view) that the complete
    // submission is there. Saving it is not identity approval.
    await confirmSavedIdSubmission(
      () => firestoreService.getIdVerificationStatus(userId, fromServer: true),
    );
    return submissionId;
  }
}

/// The saved ID could not be withdrawn; [message] is shown to the user.
class IdWithdrawException implements Exception {
  const IdWithdrawException(this.message);

  final String message;

  @override
  String toString() => 'IdWithdrawException: $message';
}
