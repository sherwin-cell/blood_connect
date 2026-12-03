import 'package:blood_connect/core/widgets/date_pickers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// A button that opens [open] and stores what it returns.
Widget host(
  Future<DateTime?> Function(BuildContext) open,
  void Function(DateTime?) onResult,
) {
  return MaterialApp(
    home: Scaffold(
      body: Builder(
        builder: (context) => TextButton(
          onPressed: () async => onResult(await open(context)),
          child: const Text('open'),
        ),
      ),
    ),
  );
}

void main() {
  final today = DateTime(2026, 12, 2);
  final confirm = find.byKey(const ValueKey('datePickerConfirm'));

  testWidgets('birthday wheels start on the given date and show the age', (
    tester,
  ) async {
    DateTime? result;
    await tester.pumpWidget(
      host(
        (c) => showBirthdayPicker(
          c,
          initialDate: DateTime(1998, 3, 14),
          firstDate: DateTime(1900),
          lastDate: today,
          today: today,
        ),
        (d) => result = d,
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('March 14, 1998  ·  28 years old'), findsOneWidget);
    await tester.tap(confirm);
    await tester.pumpAndSettle();
    expect(result, DateTime(1998, 3, 14));
  });

  testWidgets('birthday picker keeps the start date inside the allowed range', (
    tester,
  ) async {
    DateTime? result;
    await tester.pumpWidget(
      host(
        (c) => showBirthdayPicker(
          c,
          initialDate: DateTime(2030, 1, 1),
          firstDate: DateTime(1900),
          lastDate: today,
          today: today,
        ),
        (d) => result = d,
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(confirm);
    await tester.pumpAndSettle();
    expect(result, today);
  });

  testWidgets('closing the birthday sheet returns null', (tester) async {
    DateTime? result = DateTime(2000);
    await tester.pumpWidget(
      host(
        (c) => showBirthdayPicker(
          c,
          firstDate: DateTime(1900),
          lastDate: today,
          today: today,
        ),
        (d) => result = d,
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(result, isNull);
  });

  testWidgets(
    'needed-by: confirm waits for a choice; quick choices pick the day',
    (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      DateTime? result;
      await tester.pumpWidget(
        host((c) => showNeededByPicker(c, today: today), (d) => result = d),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(tester.widget<ElevatedButton>(confirm).onPressed, isNull);
      await tester.tap(find.text('In 3 days'));
      await tester.pumpAndSettle();
      expect(find.text('Saturday, December 5, 2026'), findsOneWidget);
      await tester.tap(confirm);
      await tester.pumpAndSettle();
      expect(result, DateTime(2026, 12, 5));
    },
  );
}
