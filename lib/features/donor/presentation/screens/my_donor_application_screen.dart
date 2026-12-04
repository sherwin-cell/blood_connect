import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../domain/donor_appointment.dart';
import '../../domain/donor_journey.dart';
import '../../domain/donor_screening_questions.dart';
import '../widgets/donation_status_section.dart';
import '../widgets/donor_appointment_section.dart';
import '../widgets/donor_cancellation_section.dart';
import '../widgets/donor_journey_card.dart';
import '../../../../core/constants/statuses.dart';

/// Shown on the review screen before submission (Official Workflow §3.1).
const String donorApplicationReadOnlyWarning =
    'Please review your information carefully. You cannot make changes after '
    'submitting your application.';

/// Shown on the submitted application (Official Workflow §3.1).
const String donorApplicationReadOnlyNotice =
    'This application is read-only. You can view the information you '
    'submitted, but you cannot edit it. If something needs to be corrected, '
    'follow the instructions of PRC-Sorsogon (you can reach them through '
    'Chat with PRC).';

/// Read-only view of the applicant's submitted Donor Application
/// (donors/{uid}). The applicant may view it but cannot edit it; the
/// Firestore rules enforce the same (§3.1, §9 Read-Only Donor Application).
class MyDonorApplicationScreen extends StatelessWidget {
  const MyDonorApplicationScreen({
    super.key,
    required this.userId,
    this.applicationStream,
  });

  final String userId;

  /// Test seam; defaults to donors/{userId}.
  final Stream<Map<String, dynamic>?>? applicationStream;

  static const Color donorGreen = Color(0xFF2E7D32);

  Stream<Map<String, dynamic>?> _stream() =>
      applicationStream ??
      FirebaseFirestore.instance
          .collection('donors')
          .doc(userId)
          .snapshots()
          .map((d) => d.data());

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7F7F8),
      appBar: AppBar(
        title: const Text(
          'My Donor Application',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        backgroundColor: Colors.white,
        foregroundColor: Colors.black87,
        elevation: 0,
      ),
      body: StreamBuilder<Map<String, dynamic>?>(
        stream: _stream(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const _Message('Could not load your application.');
          }
          if (snapshot.connectionState == ConnectionState.waiting &&
              !snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final data = snapshot.data;
          if (data == null) {
            return const _Message('You have not applied as a donor yet.');
          }
          return _ApplicationBody(data: data);
        },
      ),
    );
  }
}

class _ApplicationBody extends StatelessWidget {
  const _ApplicationBody({required this.data});

  final Map<String, dynamic> data;

  static const _personalLabels = <String, String>{
    'fullName': 'Full Name',
    'birthday': 'Birthday',
    'age': 'Age',
    'civilStatus': 'Civil Status',
    'sex': 'Sex',
    'permanentAddress': 'Permanent Address',
    'officeAddress': 'Office Address',
    'nationality': 'Nationality',
    'religion': 'Religion',
    'education': 'Education',
    'occupation': 'Occupation',
    'telephone': 'Telephone',
    'mobileNo': 'Mobile No.',
    'email': 'Email',
  };

  String _status() => DonorStatus.label(
    (data['applicationStatus'] ?? data['donorStatus'] ?? data['status'])
        ?.toString(),
  );

  /// The applicant's own answer; "Unknown" is shown as the workflow puts it.
  static String _declaredType(dynamic v) {
    final t = _text(v);
    return t.toLowerCase() == 'unknown' ? 'Unknown (PRC will confirm)' : t;
  }

  static String _text(dynamic v) {
    if (v == null) return '—';
    if (v is Timestamp) return _date(v.toDate());
    if (v is DateTime) return _date(v);
    final s = v.toString().trim();
    return s.isEmpty ? '—' : s;
  }

  static String _date(DateTime d) {
    final l = d.toLocal();
    const months = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];
    return '${months[l.month - 1]} ${l.day}, ${l.year}';
  }

  static String _yesNo(dynamic v) => switch (v) {
    true => 'Yes',
    false => 'No',
    _ => 'Not answered',
  };

  @override
  Widget build(BuildContext context) {
    final answers = (data['eligibilityAnswers'] as Map?) ?? const {};
    final hasId =
        _text(data['frontIdImageUrl']) != '—' || data['idVerification'] != null;
    final confirmed = _text(data['confirmedBloodType']);
    final submitted = _text(data['appliedForDonorAt'] ?? data['createdAt']);
    final answered = [
      for (final q in donorScreeningQuestions)
        answers['${q.key}'] ?? answers[q.key],
    ];
    final yes = answered.where((a) => a == true).length;
    final open = answered.where((a) => a is! bool).length;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        // Where the donor is and what happens next (§3).
        DonorJourneyCard(
          journey: DonorJourney.of(data),
          submitted: submitted == '—' ? null : submitted,
          confirmedBloodType: confirmed == '—' ? null : confirmed,
        ),
        const SizedBox(height: 12),
        // Donation Completed, or a deferral, from PRC's last visit (§3.6).
        DonationStatusSection(data: data),
        if (data['lastDonationDate'] != null || data['lastScreening'] != null)
          const SizedBox(height: 12),
        // Walk in, or book one of PRC's slots (§3.3); approved only.
        // Hidden during the rest period after a donation (next eligible
        // date is in the Donation Completed card above).
        if (_status() == DonorStatus.label(DonorStatus.approved) &&
            (data['donorActivationStatus'] ?? '').toString() != 'withdrawn' &&
            showVisitCard(data)) ...[
          DonorAppointmentSection(data: data),
          const SizedBox(height: 12),
        ],
        const SizedBox(height: 8),
        const _SectionTitle('Your application'),
        Container(
          key: const Key('donor-application-read-only-notice'),
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFFEEF4FF),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.lock_outline_rounded,
                color: Colors.blue.shade700,
                size: 18,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  donorApplicationReadOnlyNotice,
                  style: TextStyle(
                    color: Colors.blue.shade900,
                    fontSize: 12,
                    height: 1.35,
                  ),
                ),
              ),
            ],
          ),
        ),
        _DetailSection(
          icon: Icons.person_outline_rounded,
          title: 'Personal information',
          summary: _text(data['fullName']) == '—'
              ? null
              : _text(data['fullName']),
          initiallyExpanded: true,
          children: [
            for (final e in _personalLabels.entries)
              _Row(e.value, _text(data[e.key])),
          ],
        ),
        _DetailSection(
          icon: Icons.bloodtype_outlined,
          title: 'Blood type & donation history',
          summary: confirmed == '—'
              ? 'Declared ${_declaredType(data['bloodType'])}'
              : 'PRC-confirmed $confirmed',
          initiallyExpanded: true,
          children: [
            _Row(
              'PRC-confirmed blood type',
              confirmed == '—' ? 'Not yet confirmed' : confirmed,
            ),
            _Row('Blood type you declared', _declaredType(data['bloodType'])),
            _Row(
              'Available to donate (when you applied)',
              _yesNo(data['selfReportedAvailable']),
            ),
            _Row(
              'Last donation before applying',
              _text(data['selfReportedLastDonationDate']) == '—'
                  ? 'None'
                  : _text(data['selfReportedLastDonationDate']),
            ),
          ],
        ),
        _DetailSection(
          key: const Key('donor-screening-answers'),
          icon: Icons.medical_information_outlined,
          title: 'Health screening answers',
          summary:
              '${answered.length - open} answered · $yes Yes'
              '${open > 0 ? ' · $open not answered' : ''}',
          children: [
            for (final q in donorScreeningQuestions)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        q.value,
                        style: const TextStyle(fontSize: 12, height: 1.35),
                      ),
                    ),
                    const SizedBox(width: 10),
                    _AnswerChip(_yesNo(answers['${q.key}'] ?? answers[q.key])),
                  ],
                ),
              ),
          ],
        ),
        _DetailSection(
          key: const Key('donor-valid-id'),
          icon: Icons.badge_outlined,
          title: 'Valid ID',
          summary: hasId ? 'Attached' : 'No ID attached',
          children: [
            _Row(
              'Valid ID',
              hasId ? 'Attached from Account Verification' : 'No ID attached',
            ),
          ],
        ),
        const SizedBox(height: 16),
        // At the bottom, after the application details: ask PRC to cancel
        // (or the state of that request, §3.2, W12); an active donor's
        // Pause / Stop being a donor is shown here as well.
        DonorCancellationSection(data: data),
      ],
    );
  }
}

/// A collapsible group of application details.
class _DetailSection extends StatelessWidget {
  const _DetailSection({
    super.key,
    required this.icon,
    required this.title,
    required this.children,
    this.summary,
    this.initiallyExpanded = false,
  });

  final IconData icon;
  final String title;
  final String? summary;
  final bool initiallyExpanded;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Color(0xFFEDEDED)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          initiallyExpanded: initiallyExpanded,
          maintainState: true,
          leading: Icon(icon, color: MyDonorApplicationScreen.donorGreen),
          title: Text(
            title,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
          ),
          subtitle: summary == null
              ? null
              : Text(
                  summary!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, color: Colors.black54),
                ),
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          children: children,
        ),
      ),
    ),
  );
}

class _AnswerChip extends StatelessWidget {
  const _AnswerChip(this.answer);
  final String answer;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (answer) {
      'Yes' => (const Color(0xFFFFF3E0), const Color(0xFFB45309)),
      'No' => (const Color(0xFFE8F5E9), MyDonorApplicationScreen.donorGreen),
      _ => (const Color(0xFFF2F2F3), Colors.black54),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        answer,
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: fg),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8, left: 2),
    child: Text(
      text,
      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
    ),
  );
}

class _Row extends StatelessWidget {
  const _Row(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 130,
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: Colors.black54,
            ),
          ),
        ),
        Expanded(child: Text(value, style: const TextStyle(fontSize: 12))),
      ],
    ),
  );
}

class _Message extends StatelessWidget {
  const _Message(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Text(text, style: const TextStyle(color: Colors.grey)),
    ),
  );
}
