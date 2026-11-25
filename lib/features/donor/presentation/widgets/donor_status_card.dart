import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../domain/donor_status_card.dart';

/// The Donor Status Card (Chapter 1): the donor's PRC-recorded blood type,
/// last donation, donation status, matching status and next eligible date.
class DonorStatusCard extends StatelessWidget {
  const DonorStatusCard({super.key, required this.data});

  final DonorStatusCardData data;

  static const _red = Color(0xFFC62828);

  static String _date(DateTime? d, String whenMissing) =>
      d == null ? whenMissing : DateFormat('MMM d, yyyy').format(d);

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('donor-status-card'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFEDEDED)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.badge_outlined, color: _red),
              SizedBox(width: 8),
              Text(
                'Donor Status Card',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 56,
                height: 56,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: const Color(0xFFFDECEC),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  data.bloodType.length <= 3 ? data.bloodType : '?',
                  style: const TextStyle(
                    color: _red,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Blood Type',
                      style: TextStyle(fontSize: 12, color: Colors.black54),
                    ),
                    Text(
                      data.bloodType,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      data.bloodTypeNote,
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
          const Divider(height: 24),
          _Row('Donation Status', data.donationStatus),
          _Row('Matching Status', data.matchingStatus),
          _Row('Last Donation', (
            value: _date(data.lastDonation, 'No donation recorded yet'),
            tone: DonorStatusTone.neutral,
          )),
          _Row('Next Eligible Donation', (
            value: _date(data.nextEligible, 'Not recorded by PRC yet'),
            tone: DonorStatusTone.neutral,
          )),
          const SizedBox(height: 4),
          const Text(
            'Based on PRC records. PRC confirms your eligibility at screening '
            'before every donation.',
            style: TextStyle(fontSize: 11, color: Colors.black45),
          ),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row(this.label, this.item);

  final String label;
  final DonorStatusItem item;

  Color get _color => switch (item.tone) {
    DonorStatusTone.positive => Colors.green.shade700,
    DonorStatusTone.waiting => Colors.orange.shade800,
    DonorStatusTone.blocked => const Color(0xFFC62828),
    DonorStatusTone.neutral => Colors.black87,
  };

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 5,
          child: Text(
            label,
            style: const TextStyle(fontSize: 13, color: Colors.black54),
          ),
        ),
        Expanded(
          flex: 6,
          child: Text(
            item.value,
            textAlign: TextAlign.right,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: _color,
            ),
          ),
        ),
      ],
    ),
  );
}
