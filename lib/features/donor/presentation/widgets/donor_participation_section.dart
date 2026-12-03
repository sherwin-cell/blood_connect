import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../domain/donor_participation.dart';

/// For an active donor on My Donor Application: "Pause donating" (their own
/// choice, no PRC approval) and "Stop being a donor" (PRC confirms).
class DonorParticipationSection extends StatelessWidget {
  const DonorParticipationSection({
    super.key,
    required this.data,
    this.onPause,
    this.onResume,
    this.onStop,
  });

  final Map<String, dynamic> data;

  /// Test seams.
  final Future<void> Function(int? days)? onPause;
  final Future<void> Function()? onResume;
  final Future<void> Function(String reason)? onStop;

  static String? _uid() => FirebaseAuth.instance.currentUser?.uid;

  Future<void> _pause(int? days) async {
    if (onPause != null) return onPause!(days);
    final uid = _uid();
    if (uid == null) throw Exception('Please sign in again.');
    return DonorParticipation.pause(
      FirebaseFirestore.instance,
      uid,
      days: days,
    );
  }

  Future<void> _resume() async {
    if (onResume != null) return onResume!();
    final uid = _uid();
    if (uid == null) throw Exception('Please sign in again.');
    return DonorParticipation.resume(FirebaseFirestore.instance, uid);
  }

  Future<void> _stop(String reason) async {
    if (onStop != null) return onStop!(reason);
    final uid = _uid();
    if (uid == null) throw Exception('Please sign in again.');
    return DonorParticipation.requestStop(
      FirebaseFirestore.instance,
      uid,
      reason,
    );
  }

  void _snack(BuildContext context, String text) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (DonorParticipation.isWithdrawn(data)) {
      final note = (DonorParticipation.withdrawal(data)?['decisionNote'] ?? '')
          .toString()
          .trim();
      return _Box(
        key: const ValueKey('donorWithdrawn'),
        color: Colors.grey.shade700,
        icon: Icons.person_off_outlined,
        title: 'You are no longer an active donor',
        text:
            'PRC-Sorsogon confirmed your request to stop being a donor. Your '
            'donation history is kept.${note.isEmpty ? '' : '\nPRC note: $note'}',
      );
    }

    if (DonorParticipation.withdrawalPending(data)) {
      return _Box(
        key: const ValueKey('donorWithdrawalPending'),
        color: const Color(0xFFB45309),
        icon: Icons.hourglass_top_rounded,
        title: 'Request to stop being a donor sent',
        text:
            'PRC-Sorsogon is reviewing it. Until then you are not alerted to '
            'blood requests and cannot respond.\n'
            'Reason: ${DonorParticipation.withdrawal(data)?['reason'] ?? '—'}',
      );
    }

    final paused = DonorParticipation.isPaused(data);
    final until = DonorParticipation.pausedUntil(data);
    final declined =
        DonorParticipation.withdrawal(data)?['status'] == 'declined'
        ? DonorParticipation.withdrawal(data)
        : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Box(
          key: ValueKey(paused ? 'donorPaused' : 'donorActive'),
          color: paused ? const Color(0xFFB45309) : const Color(0xFF2E7D32),
          icon: paused ? Icons.pause_circle_outline : Icons.volunteer_activism,
          title: paused ? 'Donating paused' : 'You are an active donor',
          text: paused
              ? 'You are not alerted to blood requests and cannot respond '
                    '${until == null ? 'until you resume' : 'until ${DateFormat('MMM d, yyyy').format(until)}'}.'
              : 'Not able to donate for a while? Pause donating. Done '
                    'donating? Ask PRC to stop you being a donor.',
        ),
        if (declined != null) ...[
          const SizedBox(height: 8),
          _Box(
            color: Colors.blueGrey,
            icon: Icons.info_outline,
            title: 'Request to stop being a donor declined',
            text:
                'PRC-Sorsogon kept you as a donor.'
                '${(declined['decisionNote'] ?? '').toString().trim().isEmpty ? '' : '\nPRC note: ${declined['decisionNote']}'}',
          ),
        ],
        const SizedBox(height: 8),
        if (paused)
          ElevatedButton.icon(
            key: const ValueKey('resumeDonating'),
            onPressed: () async {
              await _resume();
              if (context.mounted) _snack(context, 'You can donate again.');
            },
            icon: const Icon(Icons.play_arrow_rounded),
            label: const Text('Resume Donating'),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF2E7D32),
              foregroundColor: Colors.white,
            ),
          )
        else
          OutlinedButton.icon(
            key: const ValueKey('pauseDonating'),
            onPressed: () => _choosePause(context),
            icon: const Icon(Icons.pause_circle_outline),
            label: const Text('Pause Donating'),
          ),
        const SizedBox(height: 8),
        TextButton.icon(
          key: const ValueKey('stopBeingDonor'),
          onPressed: () => _askStop(context),
          icon: const Icon(Icons.person_off_outlined),
          label: const Text('Stop Being a Donor'),
          style: TextButton.styleFrom(foregroundColor: Colors.red.shade700),
        ),
      ],
    );
  }

  Future<void> _choosePause(BuildContext context) async {
    final days = await showModalBottomSheet<(int?,)>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ListTile(
              title: Text(
                'Pause donating',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: Text(
                'You will not be alerted to blood requests and cannot respond '
                'while paused. You can resume anytime.',
              ),
            ),
            for (final (label, d) in DonorParticipation.pauseChoices)
              ListTile(
                key: ValueKey('pauseChoice-$label'),
                leading: const Icon(Icons.pause_circle_outline),
                title: Text(label),
                onTap: () => Navigator.of(sheet).pop((d,)),
              ),
          ],
        ),
      ),
    );
    if (days == null) return;
    await _pause(days.$1);
    if (context.mounted) _snack(context, 'Donating paused.');
  }

  Future<void> _askStop(BuildContext context) async {
    final reason = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => const _StopSheet(),
    );
    if (reason == null) return;
    await _stop(reason);
    if (context.mounted) {
      _snack(context, 'Request sent. PRC-Sorsogon will review it.');
    }
  }
}

class _StopSheet extends StatefulWidget {
  const _StopSheet();

  @override
  State<_StopSheet> createState() => _StopSheetState();
}

class _StopSheetState extends State<_StopSheet> {
  String? _reason;
  final _details = TextEditingController();

  @override
  void dispose() {
    _details.dispose();
    super.dispose();
  }

  bool get _valid =>
      _reason != null &&
      (_reason != DonorParticipation.other || _details.text.trim().isNotEmpty);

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
                'Stop being a donor',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 4),
              const Text(
                'PRC-Sorsogon reviews your request. Your donation history is '
                'kept. Only want a break? Use Pause Donating instead.',
                style: TextStyle(fontSize: 13, color: Colors.black54),
              ),
              const SizedBox(height: 8),
              RadioGroup<String>(
                groupValue: _reason,
                onChanged: (v) => setState(() => _reason = v),
                child: Column(
                  children: [
                    for (final r in DonorParticipation.stopReasons)
                      RadioListTile<String>(
                        value: r,
                        title: Text(r, style: const TextStyle(fontSize: 14)),
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                      ),
                  ],
                ),
              ),
              if (_reason == DonorParticipation.other)
                TextField(
                  key: const ValueKey('stopDetails'),
                  controller: _details,
                  maxLength: 300,
                  maxLines: 3,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    labelText: 'Please describe your reason',
                    border: OutlineInputBorder(),
                  ),
                ),
              const SizedBox(height: 8),
              ElevatedButton(
                key: const ValueKey('sendStopRequest'),
                onPressed: _valid
                    ? () => Navigator.of(context).pop(
                        DonorParticipation.reasonText(_reason!, _details.text),
                      )
                    : null,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.red.shade700,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                child: const Text('Send Request to PRC'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Box extends StatelessWidget {
  const _Box({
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
