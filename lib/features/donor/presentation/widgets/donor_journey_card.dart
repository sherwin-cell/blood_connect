import 'package:flutter/material.dart';

import '../../domain/donor_journey.dart';

const _green = Color(0xFF2E7D32);
const _greenSoft = Color(0xFFE8F5E9);
const _ink = Color(0xFF1F1F1F);
const _muted = Color(0xFF6B6B6B);

/// Colors for the status chip and the "What's next" box.
({Color fg, Color bg, IconData icon}) _toneStyle(JourneyTone tone) =>
    switch (tone) {
      JourneyTone.action => (
        fg: _green,
        bg: _greenSoft,
        icon: Icons.arrow_forward_rounded,
      ),
      JourneyTone.success => (
        fg: _green,
        bg: _greenSoft,
        icon: Icons.favorite_rounded,
      ),
      JourneyTone.waiting => (
        fg: const Color(0xFFB45309),
        bg: const Color(0xFFFFF7E6),
        icon: Icons.hourglass_top_rounded,
      ),
      JourneyTone.stopped => (
        fg: const Color(0xFF6B6B6B),
        bg: const Color(0xFFF2F2F3),
        icon: Icons.info_outline_rounded,
      ),
    };

/// Top of My Donor Application: where the donor is in the five-step journey
/// and what happens next (Official Workflow §3).
class DonorJourneyCard extends StatelessWidget {
  const DonorJourneyCard({
    super.key,
    required this.journey,
    this.submitted,
    this.confirmedBloodType,
  });

  final DonorJourney journey;

  /// "Dec 1, 2026", when the application was sent.
  final String? submitted;
  final String? confirmedBloodType;

  @override
  Widget build(BuildContext context) {
    final style = _toneStyle(journey.tone);
    return Container(
      key: const Key('donor-journey-card'),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFEDEDED)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0F000000),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: const BoxDecoration(
                  color: _greenSoft,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.bloodtype_rounded,
                  color: _green,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'YOUR DONOR JOURNEY',
                      style: TextStyle(
                        fontSize: 10,
                        letterSpacing: 0.8,
                        fontWeight: FontWeight.w700,
                        color: _muted,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      journey.title,
                      key: const Key('donor-journey-title'),
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: _ink,
                      ),
                    ),
                  ],
                ),
              ),
              if (confirmedBloodType != null)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFDECEA),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    confirmedBloodType!,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w900,
                      color: Color(0xFFC62828),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 18),
          _JourneySteps(journey: journey),
          const SizedBox(height: 16),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: style.bg,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(style.icon, size: 18, color: style.fg),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        journey.ending == null ? "What's next" : 'Status',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: style.fg,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        journey.next,
                        key: const Key('donor-journey-next'),
                        style: const TextStyle(
                          fontSize: 13,
                          height: 1.35,
                          color: _ink,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (submitted != null) ...[
            const SizedBox(height: 10),
            Text(
              'Application sent $submitted',
              style: const TextStyle(fontSize: 11, color: _muted),
            ),
          ],
        ],
      ),
    );
  }
}

/// Five dots joined by a line: done (check), current (ring), ahead (grey),
/// or a stop mark where the journey ended.
class _JourneySteps extends StatelessWidget {
  const _JourneySteps({required this.journey});

  final DonorJourney journey;

  @override
  Widget build(BuildContext context) {
    final stopped = journey.ending != null;
    return Semantics(
      label:
          'Step ${journey.current + 1} of ${donorJourneyStages.length}: '
          '${donorJourneyStages[journey.current]}',
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < donorJourneyStages.length; i++)
            Expanded(
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: i == 0
                            ? const SizedBox()
                            : Container(
                                height: 3,
                                color:
                                    i <= journey.current &&
                                        !(stopped && i == journey.current)
                                    ? _green
                                    : const Color(0xFFE3E3E3),
                              ),
                      ),
                      _Dot(index: i, journey: journey),
                      Expanded(
                        child: i == donorJourneyStages.length - 1
                            ? const SizedBox()
                            : Container(
                                height: 3,
                                color: i < journey.current
                                    ? _green
                                    : const Color(0xFFE3E3E3),
                              ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    stopped && i == journey.current
                        ? journey.ending!
                        : donorJourneyStages[i],
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    style: TextStyle(
                      fontSize: 10,
                      height: 1.2,
                      fontWeight: i == journey.current
                          ? FontWeight.w800
                          : FontWeight.w500,
                      color: stopped && i == journey.current
                          ? const Color(0xFFC62828)
                          : i <= journey.current
                          ? _ink
                          : const Color(0xFF9E9E9E),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot({required this.index, required this.journey});

  final int index;
  final DonorJourney journey;

  @override
  Widget build(BuildContext context) {
    final stoppedHere = journey.ending != null && index == journey.current;
    final passed =
        index < journey.current || (journey.done && index == journey.current);
    final current = index == journey.current;

    if (stoppedHere) {
      return Container(
        width: 26,
        height: 26,
        decoration: const BoxDecoration(
          color: Color(0xFFC62828),
          shape: BoxShape.circle,
        ),
        child: const Icon(Icons.close_rounded, size: 16, color: Colors.white),
      );
    }
    if (passed) {
      return Container(
        width: 26,
        height: 26,
        decoration: const BoxDecoration(color: _green, shape: BoxShape.circle),
        child: Icon(
          index == donorJourneyStages.length - 1
              ? Icons.favorite_rounded
              : Icons.check_rounded,
          size: 15,
          color: Colors.white,
        ),
      );
    }
    if (current) {
      return Container(
        width: 26,
        height: 26,
        decoration: BoxDecoration(
          color: Colors.white,
          shape: BoxShape.circle,
          border: Border.all(color: _green, width: 3),
        ),
        child: Center(
          child: Container(
            width: 8,
            height: 8,
            decoration: const BoxDecoration(
              color: _green,
              shape: BoxShape.circle,
            ),
          ),
        ),
      );
    }
    return Container(
      width: 26,
      height: 26,
      decoration: BoxDecoration(
        color: const Color(0xFFF2F2F3),
        shape: BoxShape.circle,
        border: Border.all(color: const Color(0xFFE3E3E3)),
      ),
      child: Center(
        child: Text(
          '${index + 1}',
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: Color(0xFF9E9E9E),
          ),
        ),
      ),
    );
  }
}
