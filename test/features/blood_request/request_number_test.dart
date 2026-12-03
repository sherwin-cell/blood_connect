import 'package:blood_connect/features/blood_request/domain/request_progress.dart';
import 'package:blood_connect/features/blood_request/domain/request_summary.dart';
import 'package:blood_connect/features/history/domain/history_entries.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

/// Request number BR-YYYY-NNNNNN (assigned by blood_connect_backend): the
/// request ID shown on Activity, Request Details, the Cancellation Request
/// Sent screen, History and the donor card.
void main() {
  final created = Timestamp.fromDate(DateTime(2026, 11, 30, 18, 56));

  test('the stored request number is shown', () {
    expect(
      requestReference('9zkAbc', DateTime(2026, 11, 30), 'BR-2026-000123'),
      'BR-2026-000123',
    );
  });

  test('until it is assigned, the older reference is shown', () {
    expect(
      requestReference('9zkAbc', DateTime(2026, 11, 30), null),
      'BR-20261130-9ZK',
    );
    // Anything that is not a real request number is ignored.
    for (final bad in ['', 'BC-2026-000001', '#9ZKABC', 42]) {
      expect(
        requestReference('9zkAbc', DateTime(2026, 11, 30), bad),
        'BR-20261130-9ZK',
        reason: '$bad',
      );
    }
  });

  test('requester screens (Activity, details, cancellation) use it', () {
    final p = RequestProgress.fromFirestore('9zkAbc', {
      'status': 'cancellation_requested',
      'bloodType': 'O+',
      'createdAt': created,
      'requestNumber': 'BR-2026-000123',
    });
    expect(p.reference, 'BR-2026-000123');
  });

  test('donor card and History use it', () {
    expect(
      RequestSummary.fromFirestore('9zkAbc', {
        'status': 'active',
        'bloodType': 'O+',
        'createdAt': created,
        'requestNumber': 'BR-2026-000123',
      }).reference,
      'BR-2026-000123',
    );
    expect(
      RequestHistoryEntry.fromFirestore('9zkAbc', {
        'status': 'cancelled',
        'bloodType': 'O+',
        'createdAt': created,
        'requestNumber': 'BR-2026-000123',
      })?.reference,
      'BR-2026-000123',
    );
  });
}
