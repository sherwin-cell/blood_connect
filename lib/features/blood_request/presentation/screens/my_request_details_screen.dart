import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../../../core/constants/statuses.dart';
import '../../../donor/domain/request_match.dart';
import '../../../donor/presentation/screens/matched_donor_detail_screen.dart';
import '../../../history/domain/history_entries.dart';
import '../../../verification/presentation/verification_gate.dart';
import '../../data/blood_request_repository.dart';
import '../../domain/request_progress.dart';
import '../widgets/request_progress_widgets.dart';
import 'cancel_blood_request_screen.dart';
import 'post_blood_request_welcome_screen.dart';
import '../widgets/pickup_countdown_card.dart';

/// Requester's view of one of their blood requests (Activity > View Request
/// Details).
///
/// PRC approves the request, confirms or declines donor offers and marks
/// the request fulfilled from the admin app (Item 5); here the requester
/// follows the status, sees offers read-only and may ask PRC to cancel while
/// the request is still in progress (the only change firestore.rules allow).
class MyRequestDetailsScreen extends StatefulWidget {
  const MyRequestDetailsScreen({
    super.key,
    required this.requestId,
    required this.userId,
    this.request,
    this.requestCancellation,
    this.onBackToActivity,
  });

  final String requestId;
  final String userId;

  /// Test hooks; default to Firestore.
  final Stream<Map<String, dynamic>?>? request;
  final Future<void> Function(String reason)? requestCancellation;

  /// Test hook for the Request Cancelled screen's Back to Activity button.
  final void Function(BuildContext context)? onBackToActivity;

  @override
  State<MyRequestDetailsScreen> createState() => _MyRequestDetailsScreenState();
}

class _MyRequestDetailsScreenState extends State<MyRequestDetailsScreen> {
  BloodRequestRepository? _repo;
  BloodRequestRepository get _repository => _repo ??= BloodRequestRepository();

  late final Stream<Map<String, dynamic>?> _request =
      widget.request ??
      FirebaseFirestore.instance
          .collection('blood_requests')
          .doc(widget.requestId)
          .snapshots()
          .map((d) => d.data());

  Future<void> _requestCancellation(String reason) {
    final hook = widget.requestCancellation;
    if (hook != null) return hook(reason);
    return _repository.requestCancellation(
      requestId: widget.requestId,
      userId: widget.userId,
      reason: reason,
    );
  }

  /// Cancel Request screen, then Cancellation Request Sent (which replaces
  /// it). Every cancellation is reviewed by PRC (W8, Official Workflow §2.3).
  void _openCancel(RequestProgress progress) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => CancelBloodRequestScreen(
          reference: progress.reference,
          cancel: _requestCancellation,
          reviewReasons: progress.cancellationReviewReasons,
          onBackToActivity: widget.onBackToActivity,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF9F9F9),
      appBar: AppBar(
        title: const Text(
          'Request Details',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        foregroundColor: Colors.black87,
      ),
      body: StreamBuilder<Map<String, dynamic>?>(
        stream: _request,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(child: Text('Could not load this request.'));
          }
          if (!snapshot.hasData &&
              snapshot.connectionState == ConnectionState.waiting) {
            return const Center(
              child: CircularProgressIndicator(color: requestRed),
            );
          }
          final data = snapshot.data;
          if (data == null) {
            return const Center(child: Text('This request no longer exists.'));
          }
          final p = RequestProgress.fromFirestore(widget.requestId, data);
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
            children: [
              _Header(progress: p),
              const SizedBox(height: 16),
              // Live 12-hour pickup countdown while blood is ready.
              if (p.pickup?.deadline != null) ...[
                PickupCountdownCard(p),
                const SizedBox(height: 12),
              ],
              RequestStatusCallout(p, heading: 'Current Status'),
              const SizedBox(height: 16),
              RequestCardShell(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const RequestSectionTitle('Request Progress'),
                    RequestProgressTimeline(steps: p.steps),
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
                        ...RequestInfoRows.basic(p),
                        if (p.fulfillment != null) ...[
                          (
                            'Units Released',
                            RequestInfoRows.value(p.fulfillment!.releasedText),
                          ),
                          if (p.fulfillment!.remaining > 0)
                            (
                              p.status == RequestStatus.fulfilled
                                  ? 'Not Released'
                                  : 'Not Yet Released',
                              RequestInfoRows.value(
                                unitsLabel(p.fulfillment!.remaining),
                              ),
                            ),
                        ],
                        if (p.component != null)
                          ('Component', RequestInfoRows.value(p.component!)),
                        if (p.patientName != null)
                          ('Patient', RequestInfoRows.value(p.patientName!)),
                        (
                          'Submitted',
                          RequestInfoRows.value(formatRequestDate(p.createdAt)),
                        ),
                        if (p.notes != null)
                          ('Notes', RequestInfoRows.value(p.notes!)),
                      ],
                    ),
                  ],
                ),
              ),
              if (p.hasOffersStage) ...[
                const SizedBox(height: 16),
                _OffersCard(
                  match: RequestMatch(p),
                  onOpen: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) =>
                          MatchedDonorDetailScreen(requestId: widget.requestId),
                    ),
                  ),
                ),
              ],
              if (p.isRejected) ...[
                const SizedBox(height: 16),
                RequestCardShell(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const RequestSectionTitle('Submit Again'),
                      const Text(
                        'Fix the issue PRC described above and submit a new '
                        'request.',
                        style: TextStyle(fontSize: 13, color: Colors.black54),
                      ),
                      const SizedBox(height: 12),
                      ElevatedButton(
                        // Same identity check as Home, before the form.
                        onPressed: () {
                          final uid = FirebaseAuth.instance.currentUser?.uid;
                          if (uid == null) return;
                          VerificationGate.open(
                            context,
                            userId: uid,
                            destination: const PostBloodRequestWelcomeScreen(),
                            actionName: 'apply for a blood request',
                          );
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: requestRed,
                          foregroundColor: Colors.white,
                        ),
                        child: const Text('Submit a New Request'),
                      ),
                    ],
                  ),
                ),
              ],
              // Cancel button, or the cancellation PRC is reviewing.
              if (p.canCancel || p.pendingCancellation != null) ...[
                const SizedBox(height: 16),
                _CancelCard(progress: p, onOpen: () => _openCancel(p)),
              ],
            ],
          );
        },
      ),
    );
  }
}

/// Cancel Request card (W8): ask PRC to cancel, waiting for PRC, or PRC's
/// decline with its note (the requester may ask again).
class _CancelCard extends StatelessWidget {
  const _CancelCard({required this.progress, required this.onOpen});

  final RequestProgress progress;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final pending = progress.pendingCancellation;
    final declined = progress.declinedCancellation;
    final reasons = progress.cancellationReviewReasons;

    if (pending != null) {
      return RequestCardShell(
        key: const Key('cancellation-pending'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const RequestSectionTitle('Cancellation Requested'),
            const Text(
              'PRC is reviewing your cancellation request. Donors cannot '
              'respond to your request while PRC reviews it. It is cancelled '
              'only after PRC confirms, and you will be notified.',
              style: TextStyle(fontSize: 13, color: Colors.black54),
            ),
            const SizedBox(height: 10),
            _ReasonBox(label: 'Your reason', text: pending.reason),
            if (pending.requestedAt != null) ...[
              const SizedBox(height: 8),
              Text(
                'Sent ${formatRequestDate(pending.requestedAt)}',
                style: const TextStyle(fontSize: 12, color: Colors.black45),
              ),
            ],
          ],
        ),
      );
    }

    return RequestCardShell(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const RequestSectionTitle('Cancel Request'),
          if (declined != null) ...[
            Container(
              key: const Key('cancellation-declined'),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFF5F5F5),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'PRC kept your request open',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                  ),
                  if (declined.decisionNote != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      declined.decisionNote!,
                      style: const TextStyle(fontSize: 13),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
          const Text(
            'No longer need blood? Ask PRC to cancel the request. A reason '
            'is required, and the request is cancelled only after PRC '
            'confirms.',
            style: TextStyle(fontSize: 13, color: Colors.black54),
          ),
          if (reasons.isNotEmpty) ...[
            const SizedBox(height: 10),
            CancellationReviewNotice(reasons: reasons),
          ],
          const SizedBox(height: 12),
          OutlinedButton.icon(
            key: const Key('open-cancel'),
            onPressed: onOpen,
            style: OutlinedButton.styleFrom(
              foregroundColor: requestRed,
              side: const BorderSide(color: requestRed),
              minimumSize: const Size.fromHeight(46),
            ),
            icon: const Icon(Icons.cancel_outlined),
            label: Text(
              declined != null ? 'Ask PRC Again' : 'Request Cancellation',
            ),
          ),
        ],
      ),
    );
  }
}

class _ReasonBox extends StatelessWidget {
  const _ReasonBox({required this.label, required this.text});

  final String label;
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: requestSoftRed,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.bold,
            color: requestRed,
          ),
        ),
        const SizedBox(height: 4),
        Text(text, style: const TextStyle(fontSize: 13)),
      ],
    ),
  );
}

class _Header extends StatelessWidget {
  const _Header({required this.progress});

  final RequestProgress progress;

  @override
  Widget build(BuildContext context) {
    return RequestCardShell(
      child: Row(
        children: [
          BloodTypeBadge(progress.bloodType, size: 60),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  progress.reference,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 2),
                const Text(
                  'Blood Request',
                  style: TextStyle(fontSize: 13, color: Colors.black54),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    RequestStatusChip(progress),
                    if (progress.isUrgent) const UrgentBadge(),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Read-only summary of the donors assigned to the request (Official
/// Workflow §4.6): counts only, from the request's anonymised matchedDonors.
/// The requester never reads the donors' offers (firestore.rules, W21).
class _OffersCard extends StatelessWidget {
  const _OffersCard({required this.match, required this.onOpen});

  final RequestMatch match;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final assigned = match.donors.length;
    final waiting = match.pendingResponses;
    final summary = assigned == 0 && waiting == 0
        ? 'No donor has responded yet.'
        : '$assigned ${assigned == 1 ? 'donor' : 'donors'} assigned by PRC'
              '${waiting > 0 ? ' · $waiting waiting for PRC' : ''}';
    return RequestCardShell(
      padding: EdgeInsets.zero,
      child: ListTile(
        onTap: onOpen,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        leading: const Icon(
          Icons.volunteer_activism_outlined,
          color: requestRed,
        ),
        title: const Text(
          'Matched Donor',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: Text(
          '$summary\nPRC confirms the donor; you see an anonymised code.',
        ),
        isThreeLine: true,
        trailing: const Icon(Icons.chevron_right),
      ),
    );
  }
}
