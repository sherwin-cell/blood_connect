import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../../../core/constants/statuses.dart';
import '../../../donor/data/repositories/donor_repository_impl.dart';
import 'activity_helpers.dart';

/// The donor's own offers across all blood requests, with a Withdraw
/// action while PRC has not completed them. Renders nothing when the user
/// has made no offers.
class MyOffersSection extends StatefulWidget {
  const MyOffersSection({
    super.key,
    required this.donorId,
    this.showWhenEmpty = false,
  });

  final String donorId;

  /// Show an empty-state message instead of hiding the section.
  final bool showWhenEmpty;

  @override
  State<MyOffersSection> createState() => _MyOffersSectionState();
}

class _MyOffersSectionState extends State<MyOffersSection> {
  final _repository = DonorRepositoryImpl();
  late Stream<List<QueryDocumentSnapshot<Map<String, dynamic>>>> _offers;

  @override
  void initState() {
    super.initState();
    _offers = _repository.streamMyOffers(widget.donorId);
  }

  @override
  void didUpdateWidget(MyOffersSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.donorId != widget.donorId) {
      _offers = _repository.streamMyOffers(widget.donorId);
    }
  }

  Future<void> _withdraw(
    QueryDocumentSnapshot<Map<String, dynamic>> offer,
  ) async {
    final confirmed = await confirmActivityAction(
      context,
      title: 'Withdraw this older offer?',
      message:
          'This offer was made before donors responded with donated blood. '
          'PRC will see that you are no longer available for this request.',
      confirmLabel: 'Withdraw',
    );
    if (!confirmed || !mounted) return;

    final requestId =
        offer.data()['requestId'] as String? ??
        offer.reference.parent.parent!.id;

    Object? error;
    try {
      await _repository.withdrawOffer(requestId: requestId, offerId: offer.id);
    } catch (e) {
      error = e;
    }
    if (mounted) {
      showActivityResult(context, error, 'Your offer was withdrawn.');
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<QueryDocumentSnapshot<Map<String, dynamic>>>>(
      stream: _offers,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          debugPrint('My offers failed to load: ${snapshot.error}');
        }
        final offers = snapshot.data ?? const [];
        if (offers.isEmpty) {
          if (!widget.showWhenEmpty) return const SizedBox.shrink();
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 48),
            child: Center(
              child: Text(
                snapshot.connectionState == ConnectionState.waiting
                    ? 'Loading your responses...'
                    : 'You have not chosen a request for your donated '
                          'blood yet.',
                style: const TextStyle(color: Colors.grey),
              ),
            ),
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 24),
            const Text(
              'My Donation Responses',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            ...offers.map(_buildOffer),
          ],
        );
      },
    );
  }

  Widget _buildOffer(QueryDocumentSnapshot<Map<String, dynamic>> offer) {
    final data = offer.data();
    final status = data['status'] as String?;
    final neededBy = formatActivityDate(data['neededByDate']);
    // No blood component: donors never see it (Official Workflow §4.3).
    final details = [
      if (data['hospitalName'] != null) data['hospitalName'].toString(),
      if (neededBy != null) 'Needed by $neededBy',
    ].join(' · ');
    final bloodType =
        data['requestBloodType'] ?? data['donorBloodType'] ?? 'blood';

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        title: Text('$bloodType blood request'),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (details.isNotEmpty) Text(details),
            const SizedBox(height: 4),
            OfferStatusChip(
              status: status,
              rejectionReason: data['rejectionReason'] as String?,
              source: data['source'] as String?,
            ),
          ],
        ),
        trailing: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            if (OfferStatus.isActive(status))
              TextButton(
                onPressed: () => _withdraw(offer),
                child: const Text('Withdraw'),
              ),
          ],
        ),
      ),
    );
  }
}

/// Colored label for an offer status in the donor's offer list.
class OfferStatusChip extends StatelessWidget {
  const OfferStatusChip({
    super.key,
    required this.status,
    this.rejectionReason,
    this.source,
  });

  final String? status;

  /// offers/{id}.source: "donation" for a response with donated blood.
  final String? source;

  /// "request_cancelled": PRC closed the offer because the request was
  /// cancelled (X2), shown as "Request cancelled" instead of "Not selected".
  final String? rejectionReason;

  @override
  Widget build(BuildContext context) {
    final color = switch (status?.trim().toLowerCase()) {
      OfferStatus.approved || OfferStatus.legacyAccepted => Colors.green,
      OfferStatus.donated => Colors.teal,
      OfferStatus.rejected ||
      OfferStatus.withdrawn ||
      OfferStatus.notUsed => Colors.grey,
      _ => Colors.orange,
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        OfferStatus.label(
          status,
          rejectionReason: rejectionReason,
          source: source,
        ),
        style: TextStyle(
          color: color.shade800,
          fontWeight: FontWeight.w600,
          fontSize: 11,
        ),
      ),
    );
  }
}
