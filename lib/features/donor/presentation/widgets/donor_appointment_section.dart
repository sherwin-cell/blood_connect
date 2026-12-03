import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../data/appointment_api.dart';
import '../../domain/donor_appointment.dart';

/// On My Donor Application for an approved applicant: walk in, or book a
/// visit in the app (Official Workflow §3.3). The donor does not choose a
/// day: PRC confirms the booking, and the visit is the next day PRC is open
/// after confirming (owner decision 2026-12-02). A visit later than
/// tomorrow also gets a reminder the day before. If PRC cancels that day,
/// the donor is told why and can book another visit.
class DonorAppointmentSection extends StatelessWidget {
  const DonorAppointmentSection({
    super.key,
    required this.data,
    this.cancel,
    this.book,
    this.now,
  });

  final Map<String, dynamic> data;

  /// Test seams.
  final Future<String> Function()? cancel;
  final Future<String> Function()? book;
  final DateTime Function()? now;

  static const Color _green = Color(0xFF2E7D32);

  String _day(String date) {
    final d = DateTime.tryParse(date);
    return d == null ? date : DateFormat('EEEE, MMMM d').format(d);
  }

  Future<void> _run(
    BuildContext context,
    Future<String> Function() action,
  ) async {
    try {
      final message = await action();
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(message)));
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
        );
      }
    }
  }

  Future<void> _book(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Book a visit?'),
        content: const Text(
          'PRC-Sorsogon will confirm your visit and notify you right away.\n\n'
          'Your visit day is the day after PRC confirms (Monday to Friday, '
          '8:00 AM - 3:00 PM). For example, if PRC confirms today, you go '
          'tomorrow.\n\nBring your valid ID.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialog).pop(false),
            child: const Text('Back'),
          ),
          FilledButton(
            key: const ValueKey('confirmBookVisit'),
            style: FilledButton.styleFrom(backgroundColor: _green),
            onPressed: () => Navigator.of(dialog).pop(true),
            child: const Text('Book Visit'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    await _run(context, book ?? AppointmentApi().requestVisit);
  }

  Future<void> _cancel(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Cancel your visit?'),
        content: const Text(
          'Your place is given back so another donor can use it.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialog).pop(false),
            child: const Text('Keep it'),
          ),
          TextButton(
            key: const ValueKey('confirmCancelBooking'),
            onPressed: () => Navigator.of(dialog).pop(true),
            child: Text(
              'Cancel visit',
              style: TextStyle(color: Colors.red.shade700),
            ),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    await _run(context, cancel ?? AppointmentApi().cancel);
  }

  @override
  Widget build(BuildContext context) {
    final nowPh = now?.call() ?? philippinesNow();
    final today = isoDate(nowPh);
    final tomorrow = isoDate(DateTime(nowPh.year, nowPh.month, nowPh.day + 1));
    final a = DonorAppointment.of(data);
    final active = a != null && a.isActive(today);

    Widget card({
      required Color color,
      required IconData icon,
      required String title,
      required String text,
      List<Widget> actions = const [],
    }) => Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, color: color),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(fontWeight: FontWeight.bold, color: color),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(text, style: const TextStyle(fontSize: 13, height: 1.4)),
          if (actions.isNotEmpty) ...[const SizedBox(height: 10), ...actions],
        ],
      ),
    );

    final cancelButton = OutlinedButton(
      key: const ValueKey('cancelBooking'),
      onPressed: () => _cancel(context),
      style: OutlinedButton.styleFrom(foregroundColor: Colors.red.shade700),
      child: const Text('Cancel Visit'),
    );

    if (active && a.isConfirmed) {
      final isTomorrow = a.date == tomorrow;
      return card(
        color: _green,
        icon: Icons.event_available,
        title: 'Appointment confirmed',
        text:
            'Come to PRC-Sorsogon ${isTomorrow ? 'tomorrow, ' : 'on '}'
            '${_day(a.date)}${a.time.isEmpty ? '' : ', ${a.time}'}.\n'
            '${a.location}\nBring your valid ID.'
            '${isTomorrow ? '' : ' You will get a reminder the day before.'}',
        actions: [cancelButton],
      );
    }
    if (active) {
      return card(
        color: const Color(0xFFB45309),
        icon: Icons.hourglass_top_rounded,
        title: 'Visit booked: waiting for PRC to confirm',
        text: a.date.isEmpty
            ? 'PRC will confirm your visit and notify you. Your visit day is '
                  'the day after PRC confirms.'
            : '${_day(a.date)}\n${a.time}\nPRC will confirm your booking.',
        actions: [cancelButton],
      );
    }

    final last = a == null
        ? null
        : switch (a.status) {
            'declined' =>
              'PRC could not confirm your last booking${a.reason.isEmpty ? '.' : ': ${a.reason}'}',
            'cancelled' when a.reason.isNotEmpty =>
              'Your visit${a.date.isEmpty ? '' : ' on ${_day(a.date)}'} was cancelled by PRC: ${a.reason}',
            'completed' =>
              a.isWalkIn
                  ? 'Walk-in visit recorded on ${_day(a.date)}.'
                  : 'Visit on ${_day(a.date)} completed.',
            'no_show' => 'You missed your visit on ${_day(a.date)}.',
            _ => null,
          };
    // PRC cancelled or declined it: offer another visit right away.
    final rebook =
        a != null &&
        (a.status == 'declined' ||
            (a.status == 'cancelled' && a.reason.isNotEmpty));

    return card(
      color: rebook ? const Color(0xFFB71C1C) : _green,
      icon: rebook ? Icons.event_busy : Icons.calendar_month_outlined,
      title: rebook
          ? 'PRC cannot see you on that day'
          : 'Visit PRC-Sorsogon for screening',
      text:
          '${last == null ? '' : '$last\n\n'}'
          '${rebook ? 'You can book another visit, walk in, or do nothing for now.\n\n' : ''}'
          'Walk in: no booking needed. Visit PRC-Sorsogon Monday to Friday, '
          '8:00 AM - 3:00 PM, and bring your valid ID.\n'
          'Or book a visit: PRC confirms it, and you go the day after they '
          'confirm.',
      actions: [
        ElevatedButton.icon(
          key: const ValueKey('bookAppointment'),
          onPressed: () => _book(context),
          icon: const Icon(Icons.event),
          label: Text(rebook ? 'Book Another Visit' : 'Book a Visit'),
          style: ElevatedButton.styleFrom(
            backgroundColor: _green,
            foregroundColor: Colors.white,
          ),
        ),
      ],
    );
  }
}
