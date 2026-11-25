import 'package:blood_connect/features/dashboard/presentation/views/activity_tab_view.dart';
import 'package:blood_connect/features/dashboard/presentation/views/history_tab_view.dart';
import 'package:blood_connect/features/history/domain/history_entries.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Activity and History (Chapter 3, PB-06 / PB-08): current requests in
/// Activity, finished ones in History.
void main() {
  Timestamp ts(int day) => Timestamp.fromDate(DateTime(2026, 11, day, 9));

  MapEntry<String, Map<String, dynamic>> req(
    String id,
    String status, {
    int day = 10,
  }) => MapEntry(id, {
    'userId': 'u1',
    'status': status,
    'bloodType': 'A+',
    'unitsRequired': 1,
    'hospitalName': 'Sorsogon Provincial Hospital',
    'createdAt': ts(day),
    if (status == 'fulfilled') 'fulfilledAt': ts(day + 1),
    if (status == 'cancelled') 'cancelledAt': ts(day + 1),
  });

  void bigScreen(WidgetTester tester) {
    tester.view.physicalSize = const Size(1200, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  group('Activity', () {
    Future<List<String>> pump(
      WidgetTester tester,
      List<MapEntry<String, Map<String, dynamic>>> docs,
    ) async {
      bigScreen(tester);
      final opened = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ActivityView(
              userId: 'u1',
              requests: Stream.value(docs),
              donationTab: (_) => const Text('DONATION TAB'),
              openDetails: (_, id) => opened.add(id),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return opened;
    }

    testWidgets('shows in-progress and rejected requests, not finished ones', (
      tester,
    ) async {
      final opened = await pump(tester, [
        req('active1', 'active'),
        req('pending1', 'pending', day: 12),
        req('rejected1', 'rejected', day: 11),
        req('done1', 'fulfilled'),
        req('cancel1', 'cancelled'),
      ]);

      expect(find.text('View Request Details'), findsNWidgets(3));

      await tester.tap(find.text('View Request Details').first);
      await tester.pump();
      expect(opened, hasLength(1));
      expect(['active1', 'pending1', 'rejected1'], contains(opened.single));
    });

    testWidgets('empty state when nothing is in progress', (tester) async {
      await pump(tester, [req('done1', 'fulfilled')]);
      expect(find.text('No active blood requests'), findsOneWidget);
      expect(find.text('View Request Details'), findsNothing);
    });

    testWidgets('Donation tab shows the donation section', (tester) async {
      await pump(tester, const []);
      await tester.tap(find.text('Donation'));
      await tester.pumpAndSettle();
      expect(find.text('DONATION TAB'), findsOneWidget);
    });
  });

  group('History', () {
    Future<void> pump(
      WidgetTester tester,
      List<MapEntry<String, Map<String, dynamic>>> docs,
    ) async {
      bigScreen(tester);
      final DonationHistory donations = (
        entries: const [],
        summary: const DonationSummary(completedCount: 0),
        status: null,
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: HistoryView(
              requests: Stream.value(RequestHistoryEntry.fromDocs(docs)),
              donations: Stream.value(donations),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('lists only finished requests', (tester) async {
      final docs = [
        req('done1', 'fulfilled'),
        req('cancel1', 'cancelled', day: 12),
        req('active1', 'active'),
      ];
      await pump(tester, docs);

      final shown = RequestHistoryEntry.fromDocs(docs);
      expect([for (final e in shown) e.id]..sort(), ['cancel1', 'done1']);
      for (final e in shown) {
        expect(find.text(e.reference), findsOneWidget);
      }
    });

    testWidgets('tapping a request opens its details', (tester) async {
      final docs = [req('done1', 'fulfilled')];
      await pump(tester, docs);
      await tester.tap(
        find.text(RequestHistoryEntry.fromDocs(docs).single.reference),
      );
      await tester.pumpAndSettle();
      expect(find.text('Blood Request Details'), findsOneWidget);
    });

    testWidgets('empty state when there are no past requests', (tester) async {
      await pump(tester, [req('active1', 'active')]);
      expect(find.text('No past blood requests'), findsOneWidget);
    });

    testWidgets('Donation section shows its empty state', (tester) async {
      await pump(tester, const []);
      await tester.tap(find.text('Donation'));
      await tester.pumpAndSettle();
      expect(find.text('No donations yet'), findsOneWidget);
    });
  });
}
