import 'package:blood_connect/features/dashboard/presentation/views/history_tab_view.dart';
import 'package:blood_connect/features/help/presentation/help_guides_screen.dart';
import 'package:blood_connect/features/history/domain/history_entries.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final allText = [
    for (final s in helpSections)
      for (final t in s.topics) '${t.question}\n${t.answer}',
  ].join('\n');

  test('Help explains anonymous donor codes', () {
    expect(allText, contains('DNR-0023'));
    expect(allText, contains('What is a donor code'));
    expect(allText, contains('Will the requester see my name?'));
    expect(allText, contains('Code pending'));
  });

  test('Help states no donation interval of its own (PRC decides)', () {
    expect(allText, isNot(contains('56 days')));
    expect(allText, isNot(contains('8 weeks')));
    expect(allText, contains('PRC decides how long you wait'));
  });

  test('Help no longer points to the removed Urgent Requests screen', () {
    expect(allText, isNot(contains('Urgent Requests')));
  });

  testWidgets('Next eligible date is not estimated when PRC has none', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: DonationSummaryBar(summary: DonationSummary(completedCount: 1)),
        ),
      ),
    );
    expect(find.text('Not recorded by PRC yet'), findsOneWidget);
    expect(find.text('Eligible to donate now'), findsNothing);
  });

  testWidgets('Next eligible date reached: eligible now', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DonationSummaryBar(
            summary: DonationSummary(
              completedCount: 1,
              nextEligible: DateTime(2026, 1, 15),
            ),
            today: DateTime(2026, 2, 1),
          ),
        ),
      ),
    );
    expect(find.text('Eligible to donate now'), findsOneWidget);
  });
}
