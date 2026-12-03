import 'dart:io';
import '../entities/request_id_verification_data.dart';
import '../services/id_profile_matcher.dart';

abstract class IVerificationRepository {
  /// Check if a face exists in the captured selfie file
  Future<bool> detectFace(File imageFile);

  /// Count faces in an image (selfie).
  Future<int> countFaces(File imageFile);

  /// Crop the primary face from an image (selfie pre-check before upload).
  Future<File?> cropPrimaryFace(File imageFile);

  /// Uploads ID images privately through the backend and returns their
  /// secure:// references. Does not write Firestore.
  Future<({String frontUrl, String? backUrl})> uploadRequestIdImages({
    required String frontIdPath,
    String? backIdPath,
  });

  /// Get the user's current ID verification status ('pending', 'approved', 'rejected', or null)
  Future<String?> getIdVerificationStatus(String userId);

  /// Save or update the ID verification submission and return the submission ID.
  Future<String> saveOrUpdateIdSubmission({
    required String userId,
    required RequestIdVerificationData data,
  });

  /// Reads the front of the ID on-device and compares its name with the
  /// user's saved profile. Quick feedback only: the backend
  /// repeats the check on the uploaded ID (and reads its ID number there)
  /// before verifying.
  Future<IdProfileCheckResult> checkIdAgainstProfile({
    required String userId,
    required String frontIdPath,
  });

  /// Removes the user's own unverified ID submission so a different ID can
  /// be sent (allowed by firestore.rules only while the user is unverified).
  Future<void> withdrawIdSubmission(String userId);
}
