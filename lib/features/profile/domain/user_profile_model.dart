import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/constants/statuses.dart';
import 'notification_preferences.dart';

class UserProfile {
  final String uid;
  final String email;
  final String fullName;
  final String phoneNumber;
  final String? gender;
  final DateTime? birthDate;
  final String bloodType;
  final String? province;
  final String? municipality;
  final String? barangay;
  final String? purok;
  final String? nationality;

  /// Profile picture chosen by the user (Cloudinary URL).
  final String? photoUrl;

  /// Verification selfie, used as the avatar until a photo is chosen.
  final String? selfieImageUrl;

  final NotificationPreferences notificationPreferences;

  /// Account identity verification: the backend matched the selfie with the
  /// ID, or a PRC admin approved the account. Read-only for the app.
  final bool faceVerified;

  /// `faceVerification.result` written by the backend or a PRC admin:
  /// 'verified', 'failed', 'approved_by_admin' or 'rejected_by_admin'.
  final String? faceVerificationResult;

  /// The last face check did not pass and PRC has not approved the account.
  bool get faceVerificationFailed =>
      !faceVerified &&
      (faceVerificationResult == FaceVerificationResult.failed ||
          faceVerificationResult == FaceVerificationResult.rejectedByAdmin);

  /// Member ID, e.g. BC-2026-000001. Assigned once by the backend after
  /// registration and never changed; null until assigned.
  final String? memberId;
  final int? registrationYear;
  final int? memberSequence;

  final bool profileCompleted;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  UserProfile({
    required this.uid,
    required this.email,
    this.fullName = '',
    required this.phoneNumber,
    this.gender,
    this.birthDate,
    required this.bloodType,
    this.province,
    this.municipality,
    this.barangay,
    this.purok,
    this.nationality,
    this.photoUrl,
    this.selfieImageUrl,
    this.notificationPreferences = const NotificationPreferences(),
    this.faceVerified = false,
    this.faceVerificationResult,
    this.memberId,
    this.registrationYear,
    this.memberSequence,
    this.profileCompleted = false,
    this.createdAt,
    this.updatedAt,
  });

  bool get isVerified => faceVerified;

  bool get hasMemberId => memberId != null && memberId!.trim().isNotEmpty;

  /// What to show where the Member ID appears (profile header, home card).
  String get memberIdLabel => hasMemberId ? memberId! : 'Member ID pending';

  /// The picture to show for this user: their photo, else the selfie.
  String? get avatarUrl {
    for (final url in [photoUrl, selfieImageUrl]) {
      if (url != null && url.trim().isNotEmpty) return url;
    }
    return null;
  }

  /// "Purok 3, Burabod, Sorsogon City, Sorsogon" from the parts present.
  String get formattedAddress {
    final purokText = purok?.trim() ?? '';
    final parts = [
      if (purokText.isNotEmpty)
        purokText.toLowerCase().startsWith('purok')
            ? purokText
            : 'Purok $purokText',
      for (final part in [barangay, municipality, province])
        if (part != null && part.trim().isNotEmpty) part.trim(),
    ];
    return parts.join(', ');
  }

  factory UserProfile.fromFirestore(Map<String, dynamic> json) {
    DateTime? parseDate(dynamic field) {
      if (field is Timestamp) return field.toDate();
      if (field is String && field.isNotEmpty) {
        return DateTime.tryParse(field);
      }
      return null;
    }

    // Only the backend (or a PRC admin) sets faceVerified; there is no
    // fallback to the old client-reported verificationStatus.
    final faceVerified = json['faceVerified'] == true;
    final faceVerification = json['faceVerification'];
    final faceVerificationResult = faceVerification is Map
        ? faceVerification['result'] as String?
        : null;

    return UserProfile(
      uid: json['uid'] as String? ?? '',
      email: json['email'] as String? ?? '',
      fullName:
          (json['fullName'] ?? json['fullname'] ?? json['name'] ?? '')
              as String,
      phoneNumber: json['phoneNumber'] as String? ?? '',
      gender: json['gender'] as String?,
      // Complete Profile and Edit Profile store `birthday` (YYYY-MM-DD).
      birthDate: parseDate(json['birthDate'] ?? json['birthday']),
      bloodType: json['bloodType'] as String? ?? '',
      province: json['province'] as String?,
      municipality: json['municipality'] as String?,
      barangay: json['barangay'] as String?,
      purok: json['purok'] as String?,
      nationality: json['nationality'] as String?,
      photoUrl: json['photoUrl'] as String?,
      selfieImageUrl: faceVerification is Map
          ? faceVerification['selfieImageUrl'] as String?
          : null,
      notificationPreferences: NotificationPreferences.fromMap(
        json[NotificationPreferences.field],
      ),
      faceVerified: faceVerified,
      faceVerificationResult: faceVerificationResult,
      memberId: json['memberId'] is String ? json['memberId'] as String : null,
      registrationYear: json['registrationYear'] is int
          ? json['registrationYear'] as int
          : null,
      memberSequence: json['memberSequence'] is int
          ? json['memberSequence'] as int
          : null,
      profileCompleted:
          (json['profileCompleted'] ?? json['isProfileComplete']) as bool? ??
          false,
      createdAt: parseDate(json['createdAt']),
      updatedAt: parseDate(json['updatedAt']),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'uid': uid,
      'email': email,
      'fullName': fullName,
      'phoneNumber': phoneNumber,
      if (gender != null) 'gender': gender,
      if (birthDate != null) 'birthDate': birthDate!.toIso8601String(),
      'bloodType': bloodType,
      if (province != null) 'province': province,
      if (municipality != null) 'municipality': municipality,
      if (barangay != null) 'barangay': barangay,
      if (photoUrl != null) 'photoUrl': photoUrl,
      'faceVerified': faceVerified,
      'profileCompleted': profileCompleted,
    };
  }
}
