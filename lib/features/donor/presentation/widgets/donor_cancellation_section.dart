import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../domain/donor_cancellation.dart';
import '../../domain/donor_participation.dart';
import 'donor_participation_section.dart';

/// On My Donor Application: ask PRC to cancel the application (reason
/// required), or see that PRC is reviewing / declined / confirmed it
/// (Official Workflow §3.2, W12).
class DonorCancellationSection extends StatelessWidget {
  const DonorCancellationSection({
    super.key,
    required this.data,
    this.send,
    this.currentUid,
  });

  final Map<String, dynamic> data;

  /// Test seams.
  final Future<void> Function(String reason, String previousStatus)? send;
  final String? Function()? currentUid;

  static const Color _amber = Color(0xFFB45309);

  Future<void> _sendRequest(String reason, String previousStatus) {
    final custom = send;
    if (custom != null) return custom(reason, previousStatus);
    final uid = (currentUid ?? () => FirebaseAuth.instance.currentUser?.uid)();
    if (uid == null) throw Exception('Please sign in again.');
    return DonorCancellation.request(
      FirebaseFirestore.instance,
      uid: uid,
      reason: reason,
      previousStatus: previousStatus,
    );
  }

  @override
  Widget build(BuildContext context) {
    final pending = DonorCancellation.pending(data);
    if (pending != null) {
      return _Banner(
        key: const ValueKey('donorCancellationPending'),
        color: _amber,
        icon: Icons.hourglass_top_rounded,
        title: 'Cancellation requested',
        text:
            'PRC-Sorsogon is reviewing your request. Your application is '
            'cancelled only after PRC confirms, and you will be notified.\n'
            'Reason: ${pending['reason'] ?? '—'}',
      );
    }

    final approved = DonorCancellation.approved(data);
    if (approved != null) {
      final note = (approved['decisionNote'] ?? '').toString().trim();
      final again = data['reapplicationAllowed'] == true;
      return _Banner(
        key: const ValueKey('donorCancellationApproved'),
        color: Colors.grey.shade700,
        icon: Icons.cancel_outlined,
        title: 'Application cancelled',
        text:
            'PRC-Sorsogon confirmed the cancellation. It stays in your '
            'History.${note.isEmpty ? '' : '\nPRC note: $note'}\n'
            '${again ? 'PRC allows you to apply again.' : 'You may apply again only if PRC allows it.'}',
      );
    }

    // Active donors (screened and collected): pause or stop donating.
    if (DonorCancellation.isActiveDonor(data) ||
        DonorParticipation.isWithdrawn(data)) {
      return DonorParticipationSection(data: data);
    }
    if (!DonorCancellation.canRequest(data)) return const SizedBox.shrink();
    final declined = DonorCancellation.declined(data);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (declined != null) ...[
          _Banner(
            key: const ValueKey('donorCancellationDeclined'),
            color: Colors.blueGrey,
            icon: Icons.info_outline,
            title: 'Cancellation request declined',
            text:
                'PRC-Sorsogon kept your application open.'
                '${(declined['decisionNote'] ?? '').toString().trim().isEmpty ? '' : '\nPRC note: ${declined['decisionNote']}'}',
          ),
          const SizedBox(height: 8),
        ],
        OutlinedButton.icon(
          key: const ValueKey('requestDonorCancellation'),
          onPressed: () => _openDialog(context),
          icon: const Icon(Icons.cancel_outlined),
          label: const Text('Request Cancellation'),
          style: OutlinedButton.styleFrom(
            foregroundColor: Colors.red.shade700,
            side: BorderSide(color: Colors.red.shade200),
            padding: const EdgeInsets.symmetric(vertical: 12),
          ),
        ),
      ],
    );
  }

  Future<void> _openDialog(BuildContext context) async {
    final previous = DonorCancellation.statusOf(data);
    final sent = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _CancellationSheet(
        onSend: (reason) => _sendRequest(reason, previous),
      ),
    );
    if (sent == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Cancellation request sent. PRC-Sorsogon will review it.',
          ),
        ),
      );
    }
  }
}

class _CancellationSheet extends StatefulWidget {
  const _CancellationSheet({required this.onSend});

  final Future<void> Function(String reason) onSend;

  @override
  State<_CancellationSheet> createState() => _CancellationSheetState();
}

class _CancellationSheetState extends State<_CancellationSheet> {
  String? _reason;
  final _details = TextEditingController();
  bool _sending = false;
  String? _error;

  @override
  void dispose() {
    _details.dispose();
    super.dispose();
  }

  bool get _valid =>
      _reason != null &&
      (_reason != DonorCancellation.other || _details.text.trim().isNotEmpty);

  Future<void> _submit() async {
    if (!_valid || _sending) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await widget.onSend(
        DonorCancellation.reasonText(_reason!, _details.text),
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _error = 'Could not send the request. Please try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          16,
          20,
          16 + MediaQuery.of(context).viewInsets.bottom,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Request cancellation',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 4),
              const Text(
                'PRC-Sorsogon reviews your request. Your application is '
                'cancelled only after PRC confirms. A reason is required.',
                style: TextStyle(fontSize: 13, color: Colors.black54),
              ),
              const SizedBox(height: 12),
              RadioGroup<String>(
                groupValue: _reason,
                onChanged: (v) => setState(() => _reason = v),
                child: Column(
                  children: [
                    for (final r in DonorCancellation.reasons)
                      RadioListTile<String>(
                        value: r,
                        title: Text(r, style: const TextStyle(fontSize: 14)),
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                      ),
                  ],
                ),
              ),
              if (_reason == DonorCancellation.other)
                TextField(
                  key: const ValueKey('donorCancellationDetails'),
                  controller: _details,
                  maxLength: 300,
                  maxLines: 3,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    labelText: 'Please describe your reason',
                    border: OutlineInputBorder(),
                  ),
                ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    _error!,
                    style: TextStyle(color: Colors.red.shade700),
                  ),
                ),
              const SizedBox(height: 8),
              ElevatedButton(
                key: const ValueKey('sendDonorCancellation'),
                onPressed: _valid && !_sending ? _submit : null,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.red.shade700,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                child: Text(
                  _sending ? 'Sending...' : 'Send Cancellation Request',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({
    super.key,
    required this.color,
    required this.icon,
    required this.title,
    required this.text,
  });

  final Color color;
  final IconData icon;
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(fontWeight: FontWeight.bold, color: color),
                ),
                const SizedBox(height: 2),
                Text(text, style: const TextStyle(fontSize: 12, height: 1.35)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
