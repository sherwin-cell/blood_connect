import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';

/// The filter tabs on the Notifications screen.
enum NotificationTab {
  requests('My Requests'),
  donations('Donations'),
  announcements('Announcements'),
  accountAndChat('Account & Chat');

  const NotificationTab(this.label);
  final String label;
}

/// What a notification is about: picks its icon and colour.
enum NotificationKind {
  request,
  pickup,
  application,
  appointment,
  donation,
  account,
  chat,
  announcement,
  other,
}

enum DateGroup {
  today('Today'),
  yesterday('Yesterday'),
  thisWeek('This week'),
  earlier('Earlier');

  const DateGroup(this.label);
  final String label;
}

typedef NotificationSection = ({
  DateGroup group,
  List<NotificationEntry> entries,
});

/// One `notifications/{id}` record as the Notifications screen shows it.
/// The `type` values are blood_connect_backend's NotificationType.
class NotificationEntry {
  const NotificationEntry({
    required this.id,
    required this.type,
    required this.title,
    required this.message,
    required this.isRead,
    required this.time,
    required this.data,
  });

  final String id;
  final String? type;
  final String title;
  final String message;
  final bool isRead;
  final DateTime time;

  /// The raw record, for NotificationRouter.
  final Map<String, dynamic> data;

  NotificationTab? get tab => tabOf(type);
  NotificationKind get kind => kindOf(type);

  factory NotificationEntry.fromMap(
    String id,
    Map<String, dynamic> data, {
    DateTime? now,
  }) {
    final ts = data['timestamp'];
    return NotificationEntry(
      id: id,
      type: data['type']?.toString(),
      title: (data['title'] ?? 'Notification').toString(),
      message: (data['message'] ?? '').toString(),
      isRead: data['isRead'] == true,
      // Just written: the server time is not back yet.
      time: ts is Timestamp ? ts.toDate() : (now ?? DateTime.now()),
      data: data,
    );
  }

  static const _pickup = {
    'prc_stock_available',
    'request_ready_for_pickup',
    'request_pickup_extended',
    'request_units_released',
    'request_stock_returned',
    'request_no_longer_ready',
  };
  static const _requestOther = {
    'request_submitted',
    'request_approved',
    'request_rejected',
    'request_fulfilled',
    'request_expired',
    'request_cancellation_approved',
    'request_cancellation_declined',
    'offer_received',
    'offer_confirmed_for_requester',
  };
  static const _application = {
    'donor_application_approved',
    'donor_application_rejected',
    'donor_cancellation_approved',
    'donor_cancellation_declined',
    'donor_withdrawal_approved',
    'donor_withdrawal_declined',
  };
  static const _appointment = {
    'donor_appointment',
    'donor_appointment_reminder',
  };
  static const _donation = {
    'donation_recorded',
    'donation_available',
    'donation_not_usable',
    'offer_not_used',
    'donor_screening_result',
    'request_open',
    'request_closed_for_donor',
    'offer_approved',
    'offer_rejected',
    'offer_donated',
  };

  static NotificationKind kindOf(String? type) {
    final t = type?.trim().toLowerCase() ?? '';
    if (_pickup.contains(t)) return NotificationKind.pickup;
    if (_requestOther.contains(t)) return NotificationKind.request;
    if (_application.contains(t)) return NotificationKind.application;
    if (_appointment.contains(t)) return NotificationKind.appointment;
    if (_donation.contains(t)) return NotificationKind.donation;
    if (t.startsWith('id_verification')) return NotificationKind.account;
    if (t == 'chat_message') return NotificationKind.chat;
    if (t == 'announcement') return NotificationKind.announcement;
    return NotificationKind.other;
  }

  /// The tab a type is listed under (every type is also under All); null
  /// for an unknown type, which shows under All only.
  static NotificationTab? tabOf(String? type) => switch (kindOf(type)) {
    NotificationKind.request ||
    NotificationKind.pickup => NotificationTab.requests,
    NotificationKind.application ||
    NotificationKind.appointment ||
    NotificationKind.donation => NotificationTab.donations,
    NotificationKind.announcement => NotificationTab.announcements,
    NotificationKind.account ||
    NotificationKind.chat => NotificationTab.accountAndChat,
    NotificationKind.other => null,
  };

  static DateTime _day(DateTime t) => DateTime(t.year, t.month, t.day);

  static DateGroup groupOf(DateTime time, DateTime now) {
    final days = _day(now).difference(_day(time)).inDays;
    if (days <= 0) return DateGroup.today;
    if (days == 1) return DateGroup.yesterday;
    if (days < 7) return DateGroup.thisWeek;
    return DateGroup.earlier;
  }

  static String timeLabel(DateTime time, DateTime now) => switch (groupOf(
    time,
    now,
  )) {
    DateGroup.today || DateGroup.yesterday => DateFormat('h:mm a').format(time),
    DateGroup.thisWeek => DateFormat('EEE, h:mm a').format(time),
    DateGroup.earlier =>
      time.year == now.year
          ? DateFormat('MMM d').format(time)
          : DateFormat('MMM d, y').format(time),
  };

  /// Today, Yesterday, This week, Earlier, each newest first; empty
  /// groups are left out.
  static List<NotificationSection> sections(
    Iterable<NotificationEntry> entries,
    DateTime now,
  ) {
    final sorted = [...entries]..sort((a, b) => b.time.compareTo(a.time));
    return [
      for (final g in DateGroup.values)
        if (sorted.any((e) => groupOf(e.time, now) == g))
          (
            group: g,
            entries: [
              for (final e in sorted)
                if (groupOf(e.time, now) == g) e,
            ],
          ),
    ];
  }
}
