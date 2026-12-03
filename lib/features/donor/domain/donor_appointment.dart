import 'package:cloud_firestore/cloud_firestore.dart';

/// The donor's current appointment (`donors/{uid}.appointment`) and PRC's
/// open slots (`appointment_slots`), Official Workflow §3.3: walk-in or a
/// scheduled appointment booked in the app, which PRC confirms.
class DonorAppointment {
  const DonorAppointment(this.data);

  final Map<String, dynamic> data;

  static DonorAppointment? of(Map<String, dynamic> donor) {
    final a = donor['appointment'];
    return a is Map && (a['status'] ?? '').toString().isNotEmpty
        ? DonorAppointment(Map<String, dynamic>.from(a))
        : null;
  }

  String get status => (data['status'] ?? '').toString().trim().toLowerCase();
  String get type => (data['type'] ?? 'scheduled').toString();
  bool get isWalkIn => type == 'walk_in';
  String get date => (data['date'] ?? '').toString();
  String get time => (data['time'] ?? '').toString();
  String get location =>
      (data['location'] ?? 'PRC Sorsogon Chapter blood bank').toString();
  String get reason => (data['reason'] ?? '').toString().trim();

  bool get isRequested => status == 'requested';
  bool get isConfirmed => status == 'scheduled';

  /// Still holds a place (today or later): the donor can cancel it, and
  /// cannot book another.
  bool isActive(String today) =>
      (isRequested || isConfirmed) &&
      (date.isEmpty || date.compareTo(today) >= 0);
}

class AppointmentSlot {
  const AppointmentSlot({
    required this.id,
    required this.date,
    required this.startTime,
    required this.endTime,
    required this.capacity,
    required this.booked,
    required this.location,
    required this.status,
  });

  final String id;
  final String date;
  final String startTime;
  final String endTime;
  final int capacity;
  final int booked;
  final String location;
  final String status;

  factory AppointmentSlot.fromFirestore(String id, Map<String, dynamic> d) {
    int whole(dynamic v) => v is num ? v.toInt() : 0;
    return AppointmentSlot(
      id: id,
      date: (d['date'] ?? '').toString(),
      startTime: (d['startTime'] ?? '').toString(),
      endTime: (d['endTime'] ?? '').toString(),
      capacity: whole(d['capacity']),
      booked: whole(d['booked']),
      location: (d['location'] ?? 'PRC Sorsogon Chapter blood bank').toString(),
      status: (d['status'] ?? '').toString(),
    );
  }

  int get placesLeft => (capacity - booked).clamp(0, capacity);

  /// PRC is open that day and it is far enough ahead to book (it may be
  /// full).
  bool isBookableDay(DateTime nowPh) =>
      status == 'open' && date.compareTo(earliestBookingDay(nowPh)) >= 0;

  /// Open, not full, and at least two days ahead (Philippine time).
  bool bookable(DateTime nowPh) {
    if (!isBookableDay(nowPh) || placesLeft < 1) return false;
    final start = DateTime.tryParse('${date}T$startTime:00');
    return start != null && start.isAfter(nowPh);
  }

  String get timeLabel => appointmentTimeLabel(startTime, endTime);
}

/// Donors book at least two days ahead (the day after tomorrow), so PRC can
/// confirm and the reminder goes out the day before. Walk-ins can come any
/// day PRC is open (Monday to Friday, 8 AM - 3 PM by default).
const int minBookingDaysAhead = 2;

String earliestBookingDay(DateTime nowPh) =>
    isoDate(DateTime(nowPh.year, nowPh.month, nowPh.day + minBookingDaysAhead));

/// "8:00 AM - 9:00 AM" from "08:00" and "09:00".
String appointmentTimeLabel(String start, String end) {
  String one(String v) {
    final parts = v.split(':');
    final h = int.tryParse(parts.first);
    if (h == null || parts.length < 2) return v;
    final hour = ((h + 11) % 12) + 1;
    return '$hour:${parts[1]} ${h < 12 ? 'AM' : 'PM'}';
  }

  return end.isEmpty ? one(start) : '${one(start)} - ${one(end)}';
}

/// The current date and time in the Philippines (UTC+8), as a local-looking
/// DateTime for comparing with slot dates and times.
DateTime philippinesNow({DateTime? nowUtc}) {
  final t = (nowUtc ?? DateTime.now()).toUtc().add(const Duration(hours: 8));
  return DateTime(t.year, t.month, t.day, t.hour, t.minute);
}

String isoDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Upcoming slots from today (status filtered in the app so no composite
/// index is needed).
Stream<List<AppointmentSlot>> watchUpcomingSlots(
  FirebaseFirestore firestore,
  String today,
) => firestore
    .collection('appointment_slots')
    .where('date', isGreaterThanOrEqualTo: today)
    .snapshots()
    .map(
      (s) =>
          s.docs
              .map((d) => AppointmentSlot.fromFirestore(d.id, d.data()))
              .toList()
            ..sort(
              (a, b) => '${a.date} ${a.startTime}'.compareTo(
                '${b.date} ${b.startTime}',
              ),
            ),
    );

/// Whether My Donor Application shows the visit card (walk in / book a visit).
///
/// Hidden while an active donor rests after a donation or a PRC deferral:
/// it returns on the day before `nextEligibleDonationDate`, the first day the
/// backend accepts a booking (the visit is the day after PRC confirms;
/// blood_connect_backend appointments/model.py visit_request_problem). A
/// booking already made is always shown so it can be followed or cancelled.
bool showVisitCard(Map<String, dynamic> donor, {DateTime? now}) {
  final nowPh = now ?? philippinesNow();
  final today = isoDate(nowPh);
  if (DonorAppointment.of(donor)?.isActive(today) ?? false) return true;
  final next = donor['nextEligibleDonationDate'];
  if (next is! String || !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(next)) {
    return true;
  }
  final tomorrow = isoDate(DateTime(nowPh.year, nowPh.month, nowPh.day + 1));
  return next.compareTo(tomorrow) <= 0;
}
