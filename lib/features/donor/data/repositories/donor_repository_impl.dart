import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../../core/constants/statuses.dart';
import '../../../blood_request/domain/request_summary.dart';

/// Donor-side reads and writes.
///
/// Donors only see `request_summaries` (anonymised by PRC); full
/// `blood_requests` are readable only by their owner and PRC.
class DonorRepositoryImpl {
  DonorRepositoryImpl({FirebaseFirestore? firestore}) : _db = firestore;

  final FirebaseFirestore? _db;

  // Resolved lazily so screens can be built in tests without Firebase.
  FirebaseFirestore get _firestore => _db ?? FirebaseFirestore.instance;

  // ================================================================
  // DONOR -> OPEN REQUESTS (anonymised summaries)
  // ================================================================

  /// Every request listed for donors, newest first (callers keep those that
  /// are [RequestSummary.isOpen]: a Ready for Pickup request only while
  /// donors are still needed). Donors offer only on their own blood type
  /// (enforced by firestore.rules); the rest are shown read-only. Sorted
  /// here so no extra composite index is needed.
  Stream<List<RequestSummary>> openSummaries() => _firestore
      .collection('request_summaries')
      .where('status', whereIn: RequestStatus.listedForDonors)
      .snapshots()
      .map((s) {
        final list = [
          for (final d in s.docs) RequestSummary.fromFirestore(d.id, d.data()),
        ];
        final epoch = DateTime.fromMillisecondsSinceEpoch(0);
        list.sort(
          (a, b) => (b.createdAt ?? epoch).compareTo(a.createdAt ?? epoch),
        );
        return list;
      });

  /// One summary, live (null once PRC removes it).
  Stream<RequestSummary?> watchSummary(String requestId) => _firestore
      .collection('request_summaries')
      .doc(requestId)
      .snapshots()
      .map(
        (d) => d.data() == null
            ? null
            : RequestSummary.fromFirestore(d.id, d.data()!),
      );

  /// Ids of the user's own requests, so they are not offered to them.
  Stream<Set<String>> ownRequestIds(String uid) => _firestore
      .collection('blood_requests')
      .where('userId', isEqualTo: uid)
      .snapshots()
      .map((s) => {for (final d in s.docs) d.id});

  /// The donor's own `donors/{uid}` record, live.
  Stream<Map<String, dynamic>?> watchDonor(String uid) =>
      _firestore.collection('donors').doc(uid).snapshots().map((d) => d.data());

  /// The donor's donations PRC confirmed available for matching
  /// (Official Workflow §3.6), oldest first, each with its `id`.
  Stream<List<Map<String, dynamic>>> watchAvailableDonations(String uid) =>
      _firestore
          .collection('donations')
          .where('userId', isEqualTo: uid)
          .where('availabilityStatus', isEqualTo: 'available')
          .snapshots()
          .map(
            (s) => s.docs.map((d) => {'id': d.id, ...d.data()}).toList()
              ..sort(
                (a, b) => '${a['collectionDate']}'.compareTo(
                  '${b['collectionDate']}',
                ),
              ),
          );

  // Offers are created only by blood_connect_backend (POST
  // /api/donations/respond, DonationApi): the donor responds with an
  // already-collected donation (Official Workflow §4.4). The old "offer to
  // donate" promise is closed in firestore.rules.

  Future<void> withdrawOffer({
    required String requestId,
    required String offerId,
  }) async {
    final offerRef = _firestore
        .collection('blood_requests')
        .doc(requestId)
        .collection('offers')
        .doc(offerId);

    await _firestore.runTransaction((tx) async {
      final snapshot = await tx.get(offerRef);
      final status = snapshot.data()?['status']?.toString();

      if (!snapshot.exists) {
        throw Exception('This offer no longer exists.');
      }
      if (!OfferStatus.isActive(status)) {
        throw Exception('This offer can no longer be withdrawn.');
      }

      tx.update(offerRef, {
        'status': OfferStatus.withdrawn,
        'withdrawnAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
  }

  // ================================================================
  // DONOR -> MY OFFERS
  // ================================================================

  /// All offers made by [donorId], newest first.
  ///
  /// Uses a collection-group query on `offers`; sorted on the client so
  /// only the single-field `donorId` collection-group index is needed.
  Stream<List<QueryDocumentSnapshot<Map<String, dynamic>>>> streamMyOffers(
    String donorId,
  ) {
    return _firestore
        .collectionGroup('offers')
        .where('donorId', isEqualTo: donorId)
        .snapshots()
        .map((snapshot) {
          final docs = snapshot.docs.toList();
          docs.sort((a, b) {
            final at = a.data()['createdAt'];
            final bt = b.data()['createdAt'];
            if (at is! Timestamp) return -1;
            if (bt is! Timestamp) return 1;
            return bt.compareTo(at);
          });
          return docs;
        });
  }
}
