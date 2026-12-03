import 'package:blood_connect/features/announcements/domain/announcement.dart';
import 'package:blood_connect/features/announcements/presentation/screens/announcements_screen.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Announcements (Official Workflow §6.2 #10): PRC announcements and events,
/// read-only in the app for every user.
void main() {
  group('Announcement', () {
    test('parses legacy fields safely', () {
      final created = Timestamp.fromDate(DateTime(2026, 11, 1));
      final a = Announcement.fromMap('a1', {
        'title': 'A',
        'content': 'Body',
        'createdAt': created,
      })!;
      expect(a.message, 'Body');
      expect(a.publishedAt, DateTime(2026, 11, 1));
      expect(a.isEvent, isFalse);
      expect(Announcement.fromMap('empty', {}), isNull);
    });

    test('published keeps only published, newest first', () {
      Timestamp at(int day) => Timestamp.fromDate(DateTime(2026, 12, day));
      final list = Announcement.published([
        MapEntry('old', {'title': 'Old', 'status': 'published', 'publishedAt': at(1)}),
        MapEntry('gone', {'title': 'Gone', 'status': 'archived', 'publishedAt': at(9)}),
        MapEntry('legacy', {'title': 'Legacy', 'status': 'Archived', 'publishedAt': at(8)}),
        MapEntry('new', {'title': 'New', 'status': 'Published', 'publishedAt': at(5)}),
        MapEntry('undated', {'title': 'Undated', 'status': 'published'}),
      ]);
      expect([for (final a in list) a.id], ['new', 'old', 'undated']);
    });
  });

  group('AnnouncementsScreen', () {
    Future<void> pump(WidgetTester tester, List<Announcement> items) async {
      await tester.pumpWidget(
        MaterialApp(home: AnnouncementsScreen(announcements: Stream.value(items))),
      );
      await tester.pump();
    }

    testWidgets('shows event date, time and place', (tester) async {
      final event = Announcement.fromMap('e1', {
        'kind': 'event',
        'title': 'Mobile Blood Drive',
        'message': 'Bring a valid ID.',
        'eventDate': '2026-12-20',
        'eventTime': '14:30',
        'eventPlace': 'Sorsogon City Gym',
        'status': 'published',
      })!;
      await pump(tester, [event]);

      expect(find.text('Mobile Blood Drive'), findsOneWidget);
      expect(find.text('Bring a valid ID.'), findsOneWidget);
      expect(find.text('Sorsogon City Gym'), findsOneWidget);
      expect(find.textContaining('December 20, 2026'), findsOneWidget);
      expect(find.textContaining('2:30 PM'), findsOneWidget);
      expect(find.text('Event'), findsOneWidget);
    });

    testWidgets('empty list shows a friendly message', (tester) async {
      await pump(tester, const []);
      expect(find.text('No announcements from PRC-Sorsogon yet.'), findsOneWidget);
    });
  });
}
