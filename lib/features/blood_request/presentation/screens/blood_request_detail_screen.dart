import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../../donor/data/repositories/donor_repository_impl.dart';
import '../../../donor/data/appointment_api.dart';
import '../../../donor/presentation/donor_offer_state.dart';
import '../../../referral/presentation/refer_friend_screen.dart';
import '../../domain/request_summary.dart';
import '../widgets/request_progress_widgets.dart';

/// Donor-facing view of one open blood request (from a "new matching
/// request" notification, Urgent Requests or the Blood Requests list).
///
/// Shows only the anonymised `request_summaries` entry: no patient name,
/// requester contact or documents. PRC shares contact details after it
/// confirms a donor.
class BloodRequestDetailScreen extends StatefulWidget {
  const BloodRequestDetailScreen({
    super.key,
    required this.requestId,
    this.summary,
    this.offerState,
    this.offer,
  });

  final String requestId;

  /// Test hooks; default to Firestore.
  final Stream<RequestSummary?>? summary;
  final Stream<DonorOfferState>? offerState;
  final Future<void> Function(String requestId)? offer;

  @override
  State<BloodRequestDetailScreen> createState() =>
      _BloodRequestDetailScreenState();
}

class _BloodRequestDetailScreenState extends State<BloodRequestDetailScreen> {
  DonorRepositoryImpl? _repo;
  DonorRepositoryImpl get _repository => _repo ??= DonorRepositoryImpl();

  late final Stream<RequestSummary?> _summary =
      widget.summary ?? _repository.watchSummary(widget.requestId);
  late final Stream<DonorOfferState>? _state =
      widget.offerState ?? _defaultState();

  bool _submitting = false;

  Stream<DonorOfferState>? _defaultState() {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    return uid == null
        ? null
        : DonorOfferState.watch(uid, repository: _repository);
  }

  /// Respond (Official Workflow §4.4): assign the donor's available
  /// donation of this blood type to this request.
  Future<void> _offer(RequestSummary request, DonorOfferState state) async {
    if (!await confirmMedicalNotice(context) || !mounted) return;
    setState(() => _submitting = true);
    Object? error;
    String message =
        'Thank you! Your donated blood is now assigned to this request.';
    try {
      final offer = widget.offer;
      if (offer != null) {
        await offer(widget.requestId);
      } else {
        message = await DonationApi().respond(
          donationId: state.donationFor(request)!['id'].toString(),
          requestId: widget.requestId,
        );
      }
    } catch (e) {
      error = e;
    }
    if (!mounted) return;
    setState(() => _submitting = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          error == null
              ? message
              : error.toString().replaceFirst('Exception: ', ''),
        ),
        backgroundColor: error == null ? Colors.green : Colors.red,
      ),
    );
  }

  /// How much of [request] this donor may see.
  ///
  /// Requests for a different blood type (or for a donor whose type is not
  /// recorded yet, who is excluded from matching) are shown with limited
  /// information and Refer a Friend instead of the offer button
  /// (Chapter 3, Sprint 7). While the donor's state is loading the view is
  /// limited too, so the hospital never flashes on screen.
  ///
  /// Scope: this is the approved BR-13 implementation, enforced in the app
  /// UI. The request_summaries documents (and their Firestore rules) are
  /// unchanged; database-level protection of the hospital name is outside
  /// the approved implementation scope, not an unfinished requirement.
  static RequestAccess accessFor(
    RequestSummary request,
    DonorOfferState? state,
  ) {
    if (state == null) return RequestAccess.checking;
    final donorType = state.bloodType;
    if (donorType.isEmpty) return RequestAccess.noBloodType;
    return request.bloodType == donorType
        ? RequestAccess.full
        : RequestAccess.differentBloodType;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF9F9F9),
      appBar: AppBar(
        title: const Text(
          'Blood Request',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        foregroundColor: Colors.black87,
      ),
      // The donor's state decides how much of the request is shown, so it
      // wraps the whole body: nothing sensitive renders before it is known.
      body: StreamBuilder<DonorOfferState>(
        stream: _state,
        builder: (context, stateSnap) => StreamBuilder<RequestSummary?>(
          stream: _summary,
          builder: (context, snapshot) => _body(snapshot, stateSnap.data),
        ),
      ),
    );
  }

  Widget _body(
    AsyncSnapshot<RequestSummary?> snapshot,
    DonorOfferState? state,
  ) {
    if (snapshot.hasError) {
      return const Center(child: Text('Could not load this request.'));
    }
    if (!snapshot.hasData &&
        snapshot.connectionState == ConnectionState.waiting) {
      return const Center(child: CircularProgressIndicator(color: requestRed));
    }
    final r = snapshot.data;
    if (r == null) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'This blood request is no longer available.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    final access = accessFor(r, state);
    final restricted = access != RequestAccess.full;
    final hospitalText = switch (access) {
      RequestAccess.full => r.hospital,
      RequestAccess.checking => 'Hidden while we check',
      RequestAccess.noBloodType => 'Hidden: blood type not recorded',
      RequestAccess.differentBloodType => 'Hidden: different blood type',
    };
    final unitsText = '${r.units} ${r.units == 1 ? 'unit' : 'units'}';

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
      children: [
        RequestCardShell(
          child: Row(
            children: [
              BloodTypeBadge(r.bloodType, size: 60),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      restricted ? r.reference : r.hospital,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      unitsText,
                      style: const TextStyle(color: Colors.black54),
                    ),
                    if (r.isUrgent) ...[
                      const SizedBox(height: 6),
                      const UrgentBadge(),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        RequestCardShell(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const RequestSectionTitle('Request Information'),
              RequestInfoRows(
                rows: [
                  // Official Workflow §4.3, in its order. A limited view
                  // already shows the ID as its title.
                  if (!restricted)
                    ('Request ID', RequestInfoRows.value(r.reference)),
                  ('Blood Type Needed', RequestInfoRows.value(r.bloodType)),
                  (
                    'Urgency Level',
                    r.isUrgent
                        ? const Align(
                            alignment: Alignment.centerLeft,
                            child: UrgentBadge(),
                          )
                        : RequestInfoRows.value('Normal'),
                  ),
                  ('Units Needed', RequestInfoRows.value(unitsText)),
                  ('Hospital', RequestInfoRows.value(hospitalText)),
                  (
                    'General Location',
                    RequestInfoRows.value(r.generalLocation ?? 'Not specified'),
                  ),
                  (
                    'Required Date',
                    RequestInfoRows.value(formatRequestDate(r.neededBy)),
                  ),
                  if (r.neededByTime != null)
                    ('Required Time', RequestInfoRows.value(r.neededByTime!)),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        _InfoBanner(
          key: const Key('request-access-banner'),
          icon: switch (access) {
            RequestAccess.full => Icons.shield_outlined,
            RequestAccess.checking => null,
            _ => Icons.lock_outline,
          },
          text: switch (access) {
            RequestAccess.full =>
              'For the patient\'s privacy, only limited details are shown. '
                  'PRC-Sorsogon coordinates everything; donors and requesters '
                  'never contact each other.',
            RequestAccess.checking => 'Checking your donor details…',
            RequestAccess.noBloodType =>
              'PRC hasn\'t recorded your blood type yet. Until it does, '
                  'request details are hidden and you cannot respond with '
                  'donated blood. You can still help by inviting friends to '
                  'Blood-Connect.',
            RequestAccess.differentBloodType =>
              'This request needs ${r.bloodType} blood, which does not '
                  'match your PRC-confirmed blood type, so its details are '
                  'hidden and you cannot respond with your donated blood. '
                  'You can still help by inviting friends to Blood-Connect.',
          },
        ),
        const SizedBox(height: 20),
        if (access == RequestAccess.checking)
          const SizedBox.shrink()
        else if (restricted)
          SizedBox(
            height: 52,
            child: OutlinedButton.icon(
              key: const Key('refer-a-friend'),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const ReferFriendScreen()),
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: requestRed,
                side: const BorderSide(color: requestRed),
              ),
              icon: const Icon(Icons.group_add_outlined),
              label: const Text('Refer a Friend'),
            ),
          )
        else
          _offerSection(r, state),
      ],
    );
  }

  Widget _offerSection(RequestSummary r, DonorOfferState? state) {
    final reason = state?.reasonFor(r);
    final offered = state?.hasOffered(r.id) ?? false;
    final canOffer = state != null && reason == null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (reason != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(
              reason,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: offered ? Colors.green.shade700 : Colors.black54,
              ),
            ),
          ),
        SizedBox(
          height: 52,
          child: ElevatedButton.icon(
            onPressed: canOffer && !_submitting ? () => _offer(r, state) : null,
            style: ElevatedButton.styleFrom(
              backgroundColor: requestRed,
              foregroundColor: Colors.white,
            ),
            icon: _submitting
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : Icon(offered ? Icons.check : Icons.volunteer_activism),
            label: Text(
              offered ? 'Request Chosen' : 'Respond with My Donated Blood',
            ),
          ),
        ),
      ],
    );
  }
}

/// What a donor may see of a request: see [BloodRequestDetailScreen.accessFor].
enum RequestAccess { checking, noBloodType, differentBloodType, full }

class _InfoBanner extends StatelessWidget {
  const _InfoBanner({super.key, required this.icon, required this.text});

  /// Null shows a small progress indicator (still checking).
  final IconData? icon;
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: requestSoftRed,
      borderRadius: BorderRadius.circular(14),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (icon != null)
          Icon(icon, color: requestRed)
        else
          const Padding(
            padding: EdgeInsets.all(2),
            child: SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: requestRed,
              ),
            ),
          ),
        const SizedBox(width: 10),
        Expanded(child: Text(text, style: const TextStyle(fontSize: 13))),
      ],
    ),
  );
}
