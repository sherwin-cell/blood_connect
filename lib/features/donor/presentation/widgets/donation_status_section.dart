import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

/// The result of the donor's last PRC visit (Official Workflow §3.4-§3.6):
/// "Donation Completed" with the date, the PRC-confirmed blood type and the
/// next eligible donation date; or, when the last screening was not passed,
/// when they can come back. PRC records these in the admin portal.
class DonationStatusSection extends StatelessWidget {
  const DonationStatusSection({super.key, required this.data});

  final Map<String, dynamic> data;

  static String _text(dynamic v) => (v ?? '').toString().trim();

  static String _day(String date) {
    final d = DateTime.tryParse(date);
    return d == null ? date : DateFormat('MMMM d, y').format(d);
  }

  @override
  Widget build(BuildContext context) {
    final lastDonation = _text(data['lastDonationDate']);
    final next = _text(data['nextEligibleDonationDate']);
    final type = _text(data['confirmedBloodType']);
    final screening = data['lastScreening'] is Map
        ? Map<String, dynamic>.from(data['lastScreening'] as Map)
        : const <String, dynamic>{};
    final result = _text(screening['result']).toLowerCase();
    final screenedOn = _text(screening['date']);
    // A screening after the last donation that was not passed.
    final notPassedLater =
        (result == 'deferred' || result == 'ineligible') &&
        (lastDonation.isEmpty || screenedOn.compareTo(lastDonation) >= 0);

    Widget card(Color color, IconData icon, String title, List<String> lines) =>
        Container(
          key: ValueKey('donationStatus-$title'),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.07),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: color.withValues(alpha: 0.3)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(icon, color: color),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      title,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: color,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              for (final line in lines)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    line,
                    style: const TextStyle(fontSize: 13, height: 1.4),
                  ),
                ),
            ],
          ),
        );

    if (notPassedLater && result == 'ineligible') {
      return card(
        Colors.grey.shade700,
        Icons.info_outline,
        'PRC screening: not able to donate',
        const [
          'PRC found that you cannot donate blood at this time.',
          'For questions, contact PRC through Chat with PRC.',
        ],
      );
    }
    if (notPassedLater) {
      final until = _text(screening['deferredUntil']);
      return card(const Color(0xFFB45309), Icons.schedule, 'Not today', [
        'PRC asked you to come back later.',
        if (until.isNotEmpty) 'You can donate again from ${_day(until)}.',
      ]);
    }
    if (lastDonation.isEmpty) return const SizedBox.shrink();
    return card(
      const Color(0xFF2E7D32),
      Icons.volunteer_activism,
      'Donation Completed',
      [
        'Thank you! Your donation on ${_day(lastDonation)} is recorded.',
        if (type.isNotEmpty) 'PRC-confirmed blood type: $type',
        if (next.isNotEmpty)
          'You can give blood again from ${_day(next)}. Your body needs '
              'this time to make new blood.',
      ],
    );
  }
}
