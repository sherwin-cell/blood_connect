import 'package:blood_connect/features/dashboard/presentation/screens/notifications_screen.dart';
import 'package:blood_connect/features/notifications/domain/notification_entry.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('category', () {
    test('every backend type has a tab', () {
      const byTab = {
        NotificationTab.requests: [
          'request_submitted',
          'request_approved',
          'request_rejected',
          'request_fulfilled',
          'request_expired',
          'request_cancellation_approved',
          'request_cancellation_declined',
          'prc_stock_available',
          'request_ready_for_pickup',
          'request_pickup_extended',
          'request_units_released',
          'request_stock_returned',
          'request_no_longer_ready',
          'offer_received',
          'offer_confirmed_for_requester',
        ],
        NotificationTab.donations: [
          'donor_application_approved',
          'donor_application_rejected',
          'donor_cancellation_approved',
          'donor_cancellation_declined',
          'donor_withdrawal_approved',
          'donor_withdrawal_declined',
          'donation_recorded',
          'donation_available',
          'donation_not_usable',
          'offer_not_used',
          'donor_screening_result',
          'donor_appointment_reminder',
          'donor_appointment',
          'request_open',
          'request_closed_for_donor',
          'offer_approved',
          'offer_rejected',
          'offer_donated',
        ],
        NotificationTab.announcements: ['announcement'],
        NotificationTab.accountAndChat: [
          'id_verification_approved',
          'id_verification_rejected',
          'chat_message',
        ],
      };
      byTab.forEach((tab, types) {
        for (final t in types) {
          expect(NotificationEntry.tabOf(t), tab, reason: t);
          expect(
            NotificationEntry.kindOf(t),
            isNot(NotificationKind.other),
            reason: t,
          );
        }
      });
    });

    test('icons follow what happened', () {
      expect(
        NotificationEntry.kindOf('request_ready_for_pickup'),
        NotificationKind.pickup,
      );
      expect(
        NotificationEntry.kindOf('donor_appointment'),
        NotificationKind.appointment,
      );
      expect(
        NotificationEntry.kindOf('donation_available'),
        NotificationKind.donation,
      );
      expect(
        NotificationEntry.kindOf('donor_application_approved'),
        NotificationKind.application,
      );
      expect(NotificationEntry.kindOf('chat_message'), NotificationKind.chat);
      expect(NotificationEntry.kindOf(null), NotificationKind.other);
      expect(NotificationEntry.tabOf('something_old'), isNull);
    });
  });

  group('dates', () {
    final now = DateTime(2026, 12, 4, 15, 30);

    test('groups', () {
      DateGroup g(DateTime t) => NotificationEntry.groupOf(t, now);
      expect(g(DateTime(2026, 12, 4, 0, 5)), DateGroup.today);
      expect(g(DateTime(2026, 12, 3, 23, 59)), DateGroup.yesterday);
      expect(g(DateTime(2026, 11, 28)), DateGroup.thisWeek);
      expect(g(DateTime(2026, 11, 27)), DateGroup.earlier);
    });

    test('time labels', () {
      String l(DateTime t) => NotificationEntry.timeLabel(t, now);
      expect(l(DateTime(2026, 12, 4, 10, 42)), '10:42 AM');
      expect(l(DateTime(2026, 12, 3, 16, 3)), '4:03 PM');
      expect(l(DateTime(2026, 11, 30, 9)), 'Mon, 9:00 AM');
      expect(l(DateTime(2026, 11, 2)), 'Nov 2');
      expect(l(DateTime(2025, 11, 2)), 'Nov 2, 2025');
    });

    test('sections keep newest first and skip empty groups', () {
      NotificationEntry e(String id, DateTime t) => NotificationEntry(
        id: id,
        type: 'announcement',
        title: id,
        message: '',
        isRead: true,
        time: t,
        data: const {},
      );
      final sections = NotificationEntry.sections([
        e('old', DateTime(2026, 10, 1)),
        e('today2', DateTime(2026, 12, 4, 9)),
        e('today1', DateTime(2026, 12, 4, 14)),
      ], now);
      expect(
        [for (final s in sections) s.group],
        [DateGroup.today, DateGroup.earlier],
      );
      expect(
        [for (final x in sections.first.entries) x.id],
        ['today1', 'today2'],
      );
    });
  });

  test('from Firestore data; a pending server time counts as now', () {
    final e = NotificationEntry.fromMap('n1', {
      'type': 'donation_available',
      'title': 'Your donated blood is available',
      'message': 'Open Blood Requests.',
      'isRead': false,
    }, now: DateTime(2026, 12, 4));
    expect(e.time, DateTime(2026, 12, 4));
    expect(e.isRead, isFalse);
    expect(e.tab, NotificationTab.donations);
  });

  testWidgets('screen: tabs with unread counts, day groups, filtering', (
    tester,
  ) async {
    final now = DateTime(2026, 12, 4, 15);
    NotificationEntry e(
      String type,
      String title,
      DateTime t, {
      bool read = false,
    }) => NotificationEntry(
      id: title,
      type: type,
      title: title,
      message: 'msg',
      isRead: read,
      time: t,
      data: const {},
    );
    await tester.pumpWidget(
      MaterialApp(
        home: NotificationsScreen(
          now: now,
          notifications: Stream.value([
            e(
              'request_ready_for_pickup',
              'Ready for Pickup',
              DateTime(2026, 12, 4, 10, 42),
            ),
            e(
              'donation_available',
              'Blood available',
              DateTime(2026, 12, 3, 16, 3),
            ),
            e('announcement', 'Blood drive', DateTime(2026, 11, 2), read: true),
          ]),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('All · 2'), findsOneWidget);
    expect(find.text('My Requests · 1'), findsOneWidget);
    expect(find.text('Announcements'), findsOneWidget);
    expect(find.text('TODAY'), findsOneWidget);
    expect(find.text('YESTERDAY'), findsOneWidget);
    expect(find.text('EARLIER'), findsOneWidget);
    expect(find.text('10:42 AM'), findsOneWidget);
    expect(find.byKey(const Key('unread-dot')), findsNWidgets(2));
    expect(find.text('Mark all read'), findsOneWidget);

    await tester.tap(find.text('Announcements'));
    await tester.pumpAndSettle();
    expect(find.text('Blood drive'), findsOneWidget);
    expect(find.text('Ready for Pickup'), findsNothing);
    expect(find.text('Mark all read'), findsNothing);

    await tester.ensureVisible(find.text('Account & Chat'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Account & Chat'));
    await tester.pumpAndSettle();
    expect(find.text('No account or chat updates yet.'), findsOneWidget);
  });
}
