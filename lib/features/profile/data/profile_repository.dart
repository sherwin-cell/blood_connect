import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../../verification/data/services/cloudinary_service.dart';
import '../domain/birthday.dart';
import '../domain/notification_preferences.dart';
import '../domain/user_profile_model.dart';

/// Personal details the user may change from Edit Profile.
class PersonalInfoUpdate {
  const PersonalInfoUpdate({
    this.fullName,
    required this.phoneNumber,
    this.birthDate,
    this.gender,
    this.nationality,
    this.purok,
    this.barangay,
    this.municipality,
    this.province,
  });

  /// Null leaves `fullName` untouched: it is locked once the account is
  /// verified (firestore.rules), so a verified user's save never sends it.
  final String? fullName;
  final String phoneNumber;

  /// Set only for the one-time entry on an older account with no saved
  /// birthday. Null means `birthday` is left untouched (never cleared):
  /// firestore.rules lets the owner set it once and never change it.
  final DateTime? birthDate;
  final String? gender;
  final String? nationality;
  final String? purok;
  final String? barangay;
  final String? municipality;
  final String? province;

  /// The only `users/{uid}` keys Edit Profile writes. None of them is in
  /// the protected list of the owner update rule in firestore.rules;
  /// `birthday` may only be set while it is empty.
  static const editableFields = {
    'fullName',
    'phoneNumber',
    'birthday',
    'gender',
    'nationality',
    'purok',
    'barangay',
    'municipality',
    'province',
  };

  /// Firestore fields; blank optional values are removed, not stored empty.
  Map<String, Object> toFirestore() {
    String? clean(String? v) =>
        (v == null || v.trim().isEmpty) ? null : v.trim();
    final b = birthDate;
    final name = fullName;
    final data = <String, Object>{
      if (name != null) 'fullName': name.trim(),
      'phoneNumber': phoneNumber.trim(),
    };
    void put(String key, String? value) =>
        data[key] = clean(value) ?? FieldValue.delete();
    if (b != null) data['birthday'] = Birthday.format(b);
    put('gender', gender);
    put('nationality', nationality);
    put('purok', purok);
    put('barangay', barangay);
    put('municipality', municipality);
    put('province', province);
    return data;
  }
}

abstract class ProfileRepository {
  Stream<UserProfile?> watch(String uid);
  Future<void> updatePersonalInfo(String uid, PersonalInfoUpdate update);

  /// Uploads the picture and stores its URL as `photoUrl`; returns the URL.
  Future<String> updateProfilePhoto(String uid, File photo);
  Future<void> updateNotificationPreferences(
    String uid,
    NotificationPreferences preferences,
  );
}

class FirestoreProfileRepository implements ProfileRepository {
  FirestoreProfileRepository({this.firestore, CloudinaryService? cloudinary})
    : _cloudinary = cloudinary ?? CloudinaryService();

  /// Defaults to [FirebaseFirestore.instance], resolved on first use.
  final FirebaseFirestore? firestore;
  final CloudinaryService _cloudinary;

  // Resolved lazily so screens can be built in tests without Firebase.
  DocumentReference<Map<String, dynamic>> _user(String uid) =>
      (firestore ?? FirebaseFirestore.instance).collection('users').doc(uid);

  @override
  Stream<UserProfile?> watch(String uid) => _user(uid).snapshots().map(
    (doc) => doc.exists && doc.data() != null
        ? UserProfile.fromFirestore({...doc.data()!, 'uid': doc.id})
        : null,
  );

  @override
  Future<void> updatePersonalInfo(String uid, PersonalInfoUpdate update) =>
      _user(uid).update({
        ...update.toFirestore(),
        'updatedAt': FieldValue.serverTimestamp(),
      });

  @override
  Future<String> updateProfilePhoto(String uid, File photo) async {
    final url = await _cloudinary.uploadImage(photo);
    await _user(
      uid,
    ).update({'photoUrl': url, 'updatedAt': FieldValue.serverTimestamp()});
    return url;
  }

  @override
  Future<void> updateNotificationPreferences(
    String uid,
    NotificationPreferences preferences,
  ) => _user(uid).update({
    NotificationPreferences.field: preferences.toMap(),
    'updatedAt': FieldValue.serverTimestamp(),
  });
}
