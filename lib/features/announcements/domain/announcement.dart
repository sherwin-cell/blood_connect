import 'package:cloud_firestore/cloud_firestore.dart';

/// A PRC-Sorsogon announcement or event (`announcements/{id}`, Official
/// Workflow §6.2 #10). PRC writes them in the admin web; the app only reads.
class Announcement {
  const Announcement({
    required this.id,
    required this.kind,
    required this.title,
    required this.message,
    this.eventDate,
    this.eventTime,
    this.eventPlace,
    this.publishedAt,
  });

  final String id;

  /// 'announcement' or 'event'.
  final String kind;
  final String title;
  final String message;

  /// Events only: 'YYYY-MM-DD', optional 'HH:MM', and the place.
  final String? eventDate;
  final String? eventTime;
  final String? eventPlace;

  /// When PRC published it (older records: when it was created).
  final DateTime? publishedAt;

  bool get isEvent => kind == 'event';

  static String? _text(dynamic value) {
    final text = value?.toString().trim();
    return (text == null || text.isEmpty) ? null : text;
  }

  static DateTime? _date(dynamic value) => switch (value) {
    Timestamp t => t.toDate(),
    DateTime d => d,
    _ => null,
  };

  /// Null when the record has neither a title nor a message. Older records
  /// kept the text in `content`.
  static Announcement? fromMap(String id, Map<String, dynamic> data) {
    final title = _text(data['title']);
    final message = _text(data['message']) ?? _text(data['content']);
    if (title == null && message == null) return null;
    return Announcement(
      id: id,
      kind: _text(data['kind']) == 'event' ? 'event' : 'announcement',
      title: title ?? 'PRC announcement',
      message: message ?? '',
      eventDate: _text(data['eventDate']),
      eventTime: _text(data['eventTime']),
      eventPlace: _text(data['eventPlace']),
      publishedAt: _date(data['publishedAt']) ?? _date(data['createdAt']),
    );
  }

  /// The published ones, newest first; undated ones last.
  static List<Announcement> published(
    Iterable<MapEntry<String, Map<String, dynamic>>> docs,
  ) {
    final list = [
      for (final d in docs)
        if ((d.value['status'] ?? '').toString().trim().toLowerCase() ==
            'published')
          ?fromMap(d.key, d.value),
    ];
    final far = DateTime.fromMillisecondsSinceEpoch(0);
    list.sort((a, b) {
      if (a.publishedAt == null && b.publishedAt == null) return 0;
      if (a.publishedAt == null) return 1;
      if (b.publishedAt == null) return -1;
      return (b.publishedAt ?? far).compareTo(a.publishedAt ?? far);
    });
    return list;
  }
}
