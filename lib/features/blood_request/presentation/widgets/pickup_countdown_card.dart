import 'dart:async';

import 'package:flutter/material.dart';

import '../../../history/domain/history_entries.dart';
import '../../domain/request_fulfillment.dart';
import '../../domain/request_progress.dart';

/// "11 h 42 min" / "35 min" / "less than a minute".
String pickupTimeLeft(Duration left) {
  if (left.inMinutes < 1) return 'less than a minute';
  final h = left.inHours;
  final m = left.inMinutes % 60;
  if (h == 0) return '$m min';
  return m == 0 ? '$h h' : '$h h $m min';
}

/// Live 12-hour pickup countdown while blood is Ready for Pickup: units
/// ready, time left, the deadline, and whether PRC extended it. Updates every
/// 30 seconds. When time runs out it says PRC will contact the requester;
/// nothing is cancelled automatically (PRC decides).
class PickupCountdownCard extends StatefulWidget {
  const PickupCountdownCard(this.progress, {super.key, this.clock});

  final RequestProgress progress;

  /// Tests pass a fixed clock.
  final DateTime Function()? clock;

  @override
  State<PickupCountdownCard> createState() => _PickupCountdownCardState();
}

class _PickupCountdownCardState extends State<PickupCountdownCard> {
  Timer? _timer;

  DateTime _now() => (widget.clock ?? DateTime.now)();

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => mounted ? setState(() {}) : null,
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pickup = widget.progress.pickup;
    final deadline = pickup?.deadline;
    if (pickup == null || deadline == null) return const SizedBox.shrink();

    final left = deadline.difference(_now());
    final overdue = left.isNegative;
    final extended = pickup.windowHours > PickupWindow.defaultHours;
    final color = overdue ? Colors.amber.shade900 : Colors.teal.shade800;
    final background = overdue ? Colors.amber.shade50 : Colors.teal.shade50;
    final units = pickup.units > 0 ? unitsLabel(pickup.units) : 'Your blood';

    return Container(
      key: const ValueKey('pickupCountdownCard'),
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            overdue
                ? 'Pickup time has passed'
                : '$units ready at ${RequestProgress.prc}',
            style: TextStyle(fontWeight: FontWeight.bold, color: color),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Icon(Icons.timer_outlined, color: color, size: 28),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  overdue
                      ? '${RequestProgress.prc} will contact you.'
                      : '${pickupTimeLeft(left)} left',
                  key: const ValueKey('pickupTimeLeft'),
                  style: TextStyle(
                    fontSize: overdue ? 15 : 24,
                    fontWeight: FontWeight.w800,
                    color: color,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '${overdue ? 'The pickup time ended' : 'Pick up by'} '
            '${RequestProgress.formatDeadline(deadline)}'
            '${extended ? ' (extended by PRC)' : ''}.',
            style: const TextStyle(fontSize: 13, color: Colors.black87),
          ),
        ],
      ),
    );
  }
}
