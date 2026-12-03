import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/constants/statuses.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/streams.dart';
import '../../blood_request/domain/request_summary.dart';
import '../data/repositories/donor_repository_impl.dart';

/// What the signed-in user may do on donor-facing request screens.
///
/// Donation-first matching (Official Workflow §4.1-§4.5): a donor responds
/// with an already-collected donation PRC confirmed available, and only to
/// requests for that donation's PRC-confirmed blood type. The 3-month rest
/// stops giving new blood, not choosing a request for blood already given.
class DonorOfferState {
  const DonorOfferState({
    required this.donor,
    this.activeOfferRequestIds = const {},
    this.ownRequestIds = const {},
    this.availableDonations = const [],
  });

  /// The donor's donations PRC confirmed available (`donations`, with `id`).
  final List<Map<String, dynamic>> availableDonations;

  /// `donors/{uid}`, or null when the user never applied.
  final Map<String, dynamic>? donor;

  /// Requests the donor has a pending or confirmed offer on.
  final Set<String> activeOfferRequestIds;

  /// The user's own requests (never offered to them).
  final Set<String> ownRequestIds;

  /// The PRC-confirmed blood type (§3.4), else the one in the application.
  String get bloodType {
    final confirmed = (donor?['confirmedBloodType'] ?? '').toString().trim();
    final own = (donor?['bloodType'] ?? '').toString().trim();
    return (confirmed.isNotEmpty ? confirmed : own).toUpperCase();
  }

  static String _type(Map<String, dynamic> donation) =>
      (donation['confirmedBloodType'] ?? '').toString().trim().toUpperCase();

  /// The donation this donor would assign to [request]: the oldest
  /// available one of the request's blood type, or null.
  Map<String, dynamic>? donationFor(RequestSummary request) {
    for (final d in availableDonations) {
      if (_type(d) == request.bloodType.trim().toUpperCase()) return d;
    }
    return null;
  }

  /// Why this donor cannot respond at all right now, or null.
  String? get blockingReason {
    final d = donor;
    if (d == null) {
      return 'Apply as a blood donor. After you give blood at PRC and PRC '
          'confirms it, you can choose a request for it.';
    }
    if ((d['donorActivationStatus'] ?? '').toString() == 'withdrawn') {
      return 'You are no longer an active donor.';
    }
    final withdrawal = d['withdrawalRequest'];
    if (withdrawal is Map && withdrawal['status'] == 'pending') {
      return 'Your request to stop being a donor is with PRC-Sorsogon.';
    }
    if (availableDonations.isEmpty) {
      return 'Matching requests open after you give blood at PRC-Sorsogon '
          'and PRC confirms your donation is available.';
    }
    return null;
  }

  bool hasOffered(String requestId) =>
      activeOfferRequestIds.contains(requestId);

  /// Why this donor cannot offer on [request], or null when they can.
  String? reasonFor(RequestSummary request) {
    if (ownRequestIds.contains(request.id)) {
      return 'This is your own blood request.';
    }
    if (hasOffered(request.id)) {
      return 'You chose this request. PRC will process your donated blood.';
    }
    if (!request.isOpen) {
      return 'This request no longer needs donor blood.';
    }
    final blocked = blockingReason;
    if (blocked != null) return blocked;
    if (donationFor(request) == null) {
      final types = {for (final d in availableDonations) _type(d)}.join(', ');
      return 'Your donated blood is $types; this request needs '
          '${request.bloodType}.';
    }
    return null;
  }

  /// Live state for [uid]: donor record, active offers and own requests.
  static Stream<DonorOfferState> watch(
    String uid, {
    DonorRepositoryImpl? repository,
  }) {
    final repo = repository ?? DonorRepositoryImpl();
    return combineLatest2(
      () => combineLatest2(
        () => repo.watchDonor(uid),
        () => repo.streamMyOffers(uid),
        (donor, offers) => (donor, offers),
      ),
      () => combineLatest2(
        () => repo.ownRequestIds(uid),
        // A refused donations query (e.g. rules not deployed yet) must not
        // wipe the whole state: the donor's own requests would then be
        // listed as matches. No donations is the safe fallback.
        () => _orEmpty(
          repo.watchAvailableDonations(uid),
          const <Map<String, dynamic>>[],
        ),
        (own, donations) => (own, donations),
      ),
      (pair, more) => DonorOfferState(
        donor: pair.$1,
        activeOfferRequestIds: {
          for (final offer in pair.$2)
            if (OfferStatus.isActive(offer.data()['status']?.toString()) ||
                offer.data()['status'] == 'donated')
              (offer.data()['requestId'] ?? offer.reference.parent.parent!.id)
                  .toString(),
        },
        ownRequestIds: more.$1,
        availableDonations: more.$2,
      ),
    );
  }
}

/// [source], or [fallback] once when it fails (the error is not passed on).
Stream<T> _orEmpty<T>(Stream<T> source, T fallback) => source.transform(
  StreamTransformer<T, T>.fromHandlers(
    handleError: (error, stack, sink) => sink.add(fallback),
  ),
);

/// Medical eligibility notice shown before every offer. True to continue.
Future<bool> confirmMedicalNotice(BuildContext context) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: const Row(
        children: [
          Icon(Icons.warning_amber_rounded, color: Colors.amber, size: 28),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              'Give your donated blood to this request?',
              style: TextStyle(fontSize: 18),
            ),
          ),
        ],
      ),
      content: const Text(
        'Your blood donated at PRC-Sorsogon will be assigned to this '
        'request. It can go to only one request, so you cannot change it '
        'afterwards. PRC handles the testing, processing and release.',
        style: TextStyle(fontSize: 14, color: Colors.black87),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('Cancel', style: TextStyle(color: Colors.grey)),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.primaryRed,
            foregroundColor: Colors.white,
          ),
          onPressed: () => Navigator.pop(dialogContext, true),
          child: const Text('Respond'),
        ),
      ],
    ),
  );
  return ok == true;
}
