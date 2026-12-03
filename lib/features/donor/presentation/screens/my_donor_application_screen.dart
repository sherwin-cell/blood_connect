import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../domain/donor_appointment.dart';
import '../../domain/donor_screening_questions.dart';
import '../widgets/donation_status_section.dart';
import '../widgets/donor_appointment_section.dart';
import '../widgets/donor_cancellation_section.dart';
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
      backgroundColor: Colors.grey.shade50,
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

  /// The status shown at the top, in the workflow's words: an approved
  /// applicant becomes an Active Donor after the first recorded donation.
  String _statusDisplay() {
    if ((data['donorActivationStatus'] ?? '').toString() == 'withdrawn') {
      return 'No Longer a Donor';
    }
    if (_status() == DonorStatus.label(DonorStatus.approved) &&
        data['isDonor'] == true) {
      return 'Active Donor';
    }
    return _status();
  }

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

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _Card(
          child: Row(
            children: [
              const Icon(
                Icons.assignment_outlined,
                color: MyDonorApplicationScreen.donorGreen,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Status: ${_statusDisplay()}',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Submitted: ${_text(data['appliedForDonorAt'] ?? data['createdAt'])}',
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
        Container(
          key: const Key('donor-application-read-only-notice'),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.blue.shade50,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Colors.blue.shade200),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.lock_outline, color: Colors.blue, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  donorApplicationReadOnlyNotice,
                  style: TextStyle(
                    color: Colors.blue.shade900,
                    fontSize: 12,
                    height: 1.3,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        const _SectionTitle('Personal Information'),
        _Card(
          child: Column(
            children: [
              for (final e in _personalLabels.entries)
                _Row(e.value, _text(data[e.key])),
            ],
          ),
        ),
        const SizedBox(height: 16),
        const _SectionTitle('Blood Type & Donation History'),
        _Card(
          child: Column(
            children: [
              _Row(
                'PRC-confirmed blood type',
                _text(data['confirmedBloodType']) == '—'
                    ? 'Not yet confirmed'
                    : _text(data['confirmedBloodType']),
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
        ),
        const SizedBox(height: 16),
        const _SectionTitle('Health Screening Answers'),
        _Card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final q in donorScreeningQuestions)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(q.value, style: const TextStyle(fontSize: 12)),
                      const SizedBox(height: 2),
                      Text(
                        _yesNo(answers['${q.key}'] ?? answers[q.key]),
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        const _SectionTitle('Valid ID'),
        _Card(
          child: _Row(
            'Valid ID',
            hasId ? 'Attached from Account Verification' : 'No ID attached',
          ),
        ),
        const SizedBox(height: 16),
        // At the bottom, after the application details: ask PRC to cancel
        // (or the state of that request, §3.2, W12); an active donor's
        // Pause / Stop being a donor is shown here as well.
        DonorCancellationSection(data: data),
        const SizedBox(height: 24),
      ],
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(
      text,
      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
    ),
  );
}

class _Card extends StatelessWidget {
  const _Card({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: Colors.grey.shade200),
    ),
    child: child,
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
