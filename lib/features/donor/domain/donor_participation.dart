import 'package:cloud_firestore/cloud_firestore.dart';

/// An active donor (screened, collected, activated by PRC) who does not want
/// to donate:
///
/// - Pause donating (temporary, the donor's own choice, no PRC approval):
///   `donors/{uid}.donorPause = {paused: true, since, until?}`. While paused
///   the donor is not alerted to blood requests and cannot respond.
///   Resuming sets `paused: false`. A PRC medical hold is separate and stays.
/// - Stop being a donor (permanent, PRC confirms):
///   `donors/{uid}.withdrawalRequest = {reason, requestedAt, requestedBy,
///   status: pending | approved | declined, decidedAt?, decidedBy?,
///   decisionNote?}`. While pending the donor cannot respond; when PRC
///   confirms, the donor becomes inactive (`donorActivationStatus:
///   withdrawn`). Donation history is kept.
abstract final class DonorParticipation {
  static const stopReasons = <String>[
    'I no longer want to donate blood.',
    'I have a health concern.',
    'I moved outside Sorsogon.',
    'Other (please specify)',
  ];
  static const other = 'Other (please specify)';

  /// Pause lengths offered to the donor (null = until I resume).
  static const pauseChoices = <(String, int?)>[
    ('For 1 month', 30),
    ('For 3 months', 90),
    ('Until I resume', null),
  ];

  static Map<String, dynamic>? _map(dynamic v) =>
      v is Map ? Map<String, dynamic>.from(v) : null;

  static DateTime? _date(dynamic v) => v is Timestamp
      ? v.toDate()
      : v is DateTime
      ? v
      : null;

  /// Paused now (a pause with a past end date has ended).
  static bool isPaused(Map<String, dynamic> donor, {DateTime? now}) {
    final pause = _map(donor['donorPause']);
    if (pause?['paused'] != true) return false;
    final until = _date(pause?['until']);
    return until == null || until.isAfter(now ?? DateTime.now());
  }

  static DateTime? pausedUntil(Map<String, dynamic> donor) =>
      _date(_map(donor['donorPause'])?['until']);

  static Map<String, dynamic>? withdrawal(Map<String, dynamic> donor) =>
      _map(donor['withdrawalRequest']);

  static bool withdrawalPending(Map<String, dynamic> donor) =>
      withdrawal(donor)?['status'] == 'pending';

  static bool isWithdrawn(Map<String, dynamic> donor) =>
      donor['donorActivationStatus']?.toString().trim().toLowerCase() ==
      'withdrawn';

  static String reasonText(String chosen, String details) =>
      chosen == other ? 'Other: ${details.trim()}' : chosen;

  static DocumentReference<Map<String, dynamic>> _ref(
    FirebaseFirestore firestore,
    String uid,
  ) => firestore.collection('donors').doc(uid);

  static Future<void> pause(
    FirebaseFirestore firestore,
    String uid, {
    int? days,
  }) => _ref(firestore, uid).update({
    'donorPause': {
      'paused': true,
      'since': FieldValue.serverTimestamp(),
      'until': days == null
          ? null
          : Timestamp.fromDate(DateTime.now().add(Duration(days: days))),
    },
    'updatedAt': FieldValue.serverTimestamp(),
  });

  static Future<void> resume(FirebaseFirestore firestore, String uid) =>
      _ref(firestore, uid).update({
        'donorPause': {
          'paused': false,
          'since': FieldValue.serverTimestamp(),
          'until': null,
        },
        'updatedAt': FieldValue.serverTimestamp(),
      });

  static Future<void> requestStop(
    FirebaseFirestore firestore,
    String uid,
    String reason,
  ) => _ref(firestore, uid).update({
    'withdrawalRequest': {
      'reason': reason.trim(),
      'requestedAt': FieldValue.serverTimestamp(),
      'requestedBy': uid,
      'status': 'pending',
    },
    'updatedAt': FieldValue.serverTimestamp(),
  });
}
