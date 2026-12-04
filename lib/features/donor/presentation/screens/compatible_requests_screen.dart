import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../../blood_request/domain/request_summary.dart';
import '../../../blood_request/presentation/screens/blood_request_detail_screen.dart';
import '../../../blood_request/presentation/widgets/request_progress_widgets.dart';
import '../../data/repositories/donor_repository_impl.dart';
import '../donor_offer_state.dart';

const _green = Color(0xFF2E7D32);
const _softGreen = Color(0xFFE8F5E9);

/// The approved requests a donor's available donations can support
/// (Official Workflow §4.2-§4.3): open, not the donor's own, and needing the
/// PRC-confirmed blood type of one of those donations. Nearest date first.
class BloodRequestLists {
  BloodRequestLists._();

  static List<RequestSummary> matched(
    List<RequestSummary> all, {
    required Set<String> donationTypes,
    Set<String> ownRequestIds = const {},
  }) {
    final types = {for (final t in donationTypes) t.trim().toUpperCase()};
    return [
      for (final r in all)
        if (r.isOpen &&
            !ownRequestIds.contains(r.id) &&
            types.contains(r.bloodType.trim().toUpperCase()))
          r,
    ]..sort(compare);
  }

  static final _far = DateTime(9999);
  static final _epoch = DateTime.fromMillisecondsSinceEpoch(0);

  /// Nearest required date first, then newest.
  static int compare(RequestSummary a, RequestSummary b) {
    final c = (a.neededBy ?? _far).compareTo(b.neededBy ?? _far);
    if (c != 0) return c;
    return (b.createdAt ?? _epoch).compareTo(a.createdAt ?? _epoch);
  }
}

/// Matching Center > Blood Requests (Official Workflow §4.3, §6.1 #8).
///
/// Lists only approved requests that match the donor's already-collected,
/// PRC-confirmed available donations. A donor with no available donation
/// sees why, and no requests: Blood-Connect does not match a requester with
/// someone who has only expressed willingness to donate (§4.1). Requests
/// open [BloodRequestDetailScreen], where the donor responds via
/// [DonationApi.respond].
class CompatibleRequestsScreen extends StatefulWidget {
  const CompatibleRequestsScreen({
    super.key,
    this.requests,
    this.offerState,
    this.offer,
  });

  /// Test hooks; default to Firestore.
  final Stream<List<RequestSummary>>? requests;
  final Stream<DonorOfferState>? offerState;
  final Future<void> Function(String requestId)? offer;

  /// Matched requests shown before "View more".
  static const collapsedCount = 2;

  @override
  State<CompatibleRequestsScreen> createState() =>
      _CompatibleRequestsScreenState();
}

class _CompatibleRequestsScreenState extends State<CompatibleRequestsScreen> {
  DonorRepositoryImpl? _repo;
  DonorRepositoryImpl get _repository => _repo ??= DonorRepositoryImpl();

  late final Stream<List<RequestSummary>> _requests =
      widget.requests ?? _repository.openSummaries();
  late final Stream<DonorOfferState>? _state =
      widget.offerState ?? _defaultState();

  bool _expanded = false;

  Stream<DonorOfferState>? _defaultState() {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    return uid == null
        ? null
        : DonorOfferState.watch(uid, repository: _repository);
  }

  void _open(RequestSummary request) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => BloodRequestDetailScreen(
          requestId: request.id,
          summary: widget.requests == null ? null : Stream.value(request),
          offerState: widget.offerState,
          offer: widget.offer,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF9F9F9),
      appBar: AppBar(
        toolbarHeight: 72,
        backgroundColor: Colors.transparent,
        elevation: 0,
        foregroundColor: Colors.black87,
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Blood Requests',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            SizedBox(height: 2),
            Text(
              'Approved requests that match your donated blood.',
              style: TextStyle(fontSize: 12, color: Colors.black54),
            ),
          ],
        ),
      ),
      body: StreamBuilder<DonorOfferState>(
        stream: _state,
        builder: (context, stateSnap) {
          final state = stateSnap.data;
          final children = <Widget>[
            const _HelpBanner(),
            const SizedBox(height: 16),
          ];

          if (state == null) {
            children.add(_loading());
          } else if (state.blockingReason != null) {
            // No available donation (or not taking part): no requests.
            children.add(_Notice(state.blockingReason!));
          } else {
            children.add(
              StreamBuilder<List<RequestSummary>>(
                stream: _requests,
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    debugPrint('Blood requests failed: ${snapshot.error}');
                    return const _Notice(
                      'Could not load blood requests. Please try again later.',
                    );
                  }
                  if (!snapshot.hasData) return _loading();
                  final matched = BloodRequestLists.matched(
                    snapshot.data!,
                    donationTypes: _donationTypes(state),
                    ownRequestIds: state.ownRequestIds,
                  );
                  return _matchedCard(matched, state);
                },
              ),
            );
          }

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: children,
          );
        },
      ),
    );
  }

  static Set<String> _donationTypes(DonorOfferState state) => {
    for (final d in state.availableDonations)
      if ((d['confirmedBloodType'] ?? '').toString().trim().isNotEmpty)
        d['confirmedBloodType'].toString().trim().toUpperCase(),
  };

  Widget _loading() => const Padding(
    padding: EdgeInsets.all(32),
    child: Center(child: CircularProgressIndicator(color: requestRed)),
  );

  Widget _matchedCard(List<RequestSummary> matched, DonorOfferState state) {
    const limit = CompatibleRequestsScreen.collapsedCount;
    final hidden = matched.length - limit;
    final shown = _expanded || hidden <= 0 ? matched : matched.take(limit);
    final types = (_donationTypes(state).toList()..sort()).join(', ');
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _softGreen,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _green.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.check_circle, color: _green),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Matched Blood Requests',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: _green,
                      ),
                    ),
                    Text(
                      'Requests that need your donated $types blood.',
                      style: const TextStyle(
                        fontSize: 12,
                        color: Colors.black54,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (matched.isEmpty)
            Text(
              'No approved request needs $types blood right now. We will '
              'notify you when one does.',
              style: const TextStyle(fontSize: 13, color: Colors.black54),
            )
          else
            for (final r in shown)
              _MatchedRow(
                request: r,
                chosen: state.hasOffered(r.id),
                onTap: () => _open(r),
              ),
          if (hidden > 0)
            TextButton.icon(
              onPressed: () => setState(() => _expanded = !_expanded),
              style: TextButton.styleFrom(foregroundColor: _green),
              icon: Icon(_expanded ? Icons.expand_less : Icons.expand_more),
              label: Text(_expanded ? 'Show less' : 'View more ($hidden)'),
            ),
        ],
      ),
    );
  }
}

class _HelpBanner extends StatelessWidget {
  const _HelpBanner();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: requestSoftRed,
      borderRadius: BorderRadius.circular(14),
    ),
    child: const Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.favorite, color: requestRed),
        SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Help Save Lives!',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: requestRed,
                ),
              ),
              SizedBox(height: 4),
              Text(
                'After you give blood at PRC-Sorsogon and PRC confirms it is '
                'available, the approved requests it can support are listed '
                'here. Choose the one you want your donation to go to.',
                style: TextStyle(fontSize: 13),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _MatchedRow extends StatelessWidget {
  const _MatchedRow({
    required this.request,
    required this.chosen,
    required this.onTap,
  });

  final RequestSummary request;
  final bool chosen;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              const _Drop(),
              const SizedBox(width: 12),
              Expanded(child: _RowText(request)),
              if (chosen)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: _softGreen,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.check, size: 14, color: _green),
                      SizedBox(width: 4),
                      Text(
                        'Request Chosen',
                        style: TextStyle(
                          fontSize: 11,
                          color: _green,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              const Icon(Icons.chevron_right, color: Colors.black45),
            ],
          ),
        ),
      ),
    ),
  );
}

class _RowText extends StatelessWidget {
  const _RowText(this.request);

  final RequestSummary request;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          Flexible(
            child: Text(
              request.reference,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
          if (request.isUrgent) ...[
            const SizedBox(width: 6),
            const UrgentBadge(),
          ],
        ],
      ),
      const SizedBox(height: 2),
      Text(
        request.typeAndUnits,
        style: const TextStyle(fontSize: 12, color: Colors.black54),
      ),
    ],
  );
}

class _Drop extends StatelessWidget {
  const _Drop();

  @override
  Widget build(BuildContext context) => Container(
    width: 40,
    height: 40,
    decoration: const BoxDecoration(
      color: requestSoftRed,
      shape: BoxShape.circle,
    ),
    child: const Icon(Icons.water_drop, color: requestRed, size: 22),
  );
}

class _Notice extends StatelessWidget {
  const _Notice(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: const Color(0xFFFFF4E0),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(Icons.info_outline, color: Color(0xFFB26A00), size: 20),
        const SizedBox(width: 8),
        Expanded(child: Text(text, style: const TextStyle(fontSize: 13))),
      ],
    ),
  );
}
