import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../theme/app_theme.dart';

/// Date pickers shared by every screen in the app.
///
/// The Material calendar dialog is slow for birthdays (one swipe per month,
/// hundreds of swipes back to a birth year) and heavy on low-end phones, so:
///
/// - [showBirthdayPicker]: a bottom sheet with Month / Day / Year wheels.
///   Any year is a flick away, impossible dates (Feb 30) cannot be picked,
///   and the age is shown as the user scrolls.
/// - [showNeededByPicker]: quick choices (Today, Tomorrow, In 3 days,
///   In 1 week) above a compact calendar limited to the allowed range.

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

DateTime _clamp(DateTime d, DateTime min, DateTime max) =>
    d.isBefore(min) ? min : (d.isAfter(max) ? max : d);

int _age(DateTime birth, DateTime today) {
  var years = today.year - birth.year;
  if (today.month < birth.month ||
      (today.month == birth.month && today.day < birth.day)) {
    years--;
  }
  return years;
}

/// The sheet's frame: drag handle, title, body and one confirm button.
class _PickerSheet extends StatelessWidget {
  const _PickerSheet({
    required this.title,
    required this.summary,
    required this.body,
    required this.confirmLabel,
    required this.onConfirm,
    required this.accent,
  });

  final String title;
  final Widget summary;
  final Widget body;
  final String confirmLabel;
  final VoidCallback? onConfirm;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Close',
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            summary,
            const SizedBox(height: 12),
            body,
            const SizedBox(height: 16),
            SizedBox(
              height: 50,
              child: ElevatedButton(
                key: const ValueKey('datePickerConfirm'),
                onPressed: onConfirm,
                style: ElevatedButton.styleFrom(
                  backgroundColor: accent,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: Text(
                  confirmLabel,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Future<T?> _showSheet<T>(BuildContext context, Widget child) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => child,
  );
}

/// Date of birth: Month / Day / Year wheels. Returns a date-only value, or
/// null when the sheet is closed without confirming.
Future<DateTime?> showBirthdayPicker(
  BuildContext context, {
  DateTime? initialDate,
  required DateTime firstDate,
  required DateTime lastDate,
  String title = 'Date of birth',
  Color accent = AppColors.primaryRed,
  DateTime? today,
}) {
  final min = _day(firstDate);
  final max = _day(lastDate);
  final now = _day(today ?? DateTime.now());
  final start = _clamp(
    _day(initialDate ?? DateTime(now.year - 18, now.month, now.day)),
    min,
    max,
  );
  return _showSheet<DateTime>(
    context,
    _BirthdaySheet(
      title: title,
      initial: start,
      min: min,
      max: max,
      today: now,
      accent: accent,
    ),
  );
}

class _BirthdaySheet extends StatefulWidget {
  const _BirthdaySheet({
    required this.title,
    required this.initial,
    required this.min,
    required this.max,
    required this.today,
    required this.accent,
  });

  final String title;
  final DateTime initial;
  final DateTime min;
  final DateTime max;
  final DateTime today;
  final Color accent;

  @override
  State<_BirthdaySheet> createState() => _BirthdaySheetState();
}

class _BirthdaySheetState extends State<_BirthdaySheet> {
  late DateTime _value = widget.initial;

  @override
  Widget build(BuildContext context) {
    final age = _age(_value, widget.today);
    return _PickerSheet(
      title: widget.title,
      accent: widget.accent,
      confirmLabel: 'Set birthday',
      onConfirm: () => Navigator.of(context).pop(_value),
      summary: Text(
        '${DateFormat('MMMM d, y').format(_value)}  ·  '
        '$age year${age == 1 ? '' : 's'} old',
        key: const ValueKey('birthdayPickerSummary'),
        style: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          color: widget.accent,
        ),
      ),
      body: SizedBox(
        height: 200,
        child: CupertinoTheme(
          data: const CupertinoThemeData(
            textTheme: CupertinoTextThemeData(
              dateTimePickerTextStyle: TextStyle(
                fontSize: 20,
                color: Colors.black,
              ),
            ),
          ),
          child: CupertinoDatePicker(
            mode: CupertinoDatePickerMode.date,
            dateOrder: DatePickerDateOrder.mdy,
            initialDateTime: widget.initial,
            minimumDate: widget.min,
            // End of the last allowed day, so that day itself can be picked.
            maximumDate: widget.max.add(const Duration(hours: 23, minutes: 59)),
            onDateTimeChanged: (d) => setState(() => _value = _day(d)),
          ),
        ),
      ),
    );
  }
}

/// A date within the next [maxDays] days (blood needed by). Quick choices
/// first, a compact calendar for anything else.
Future<DateTime?> showNeededByPicker(
  BuildContext context, {
  DateTime? initialDate,
  int maxDays = 90,
  String title = 'Blood needed by',
  Color accent = AppColors.primaryRed,
  DateTime? today,
}) {
  final first = _day(today ?? DateTime.now());
  final last = first.add(Duration(days: maxDays));
  return _showSheet<DateTime>(
    context,
    _NeededBySheet(
      title: title,
      initial: initialDate == null
          ? null
          : _clamp(_day(initialDate), first, last),
      first: first,
      last: last,
      accent: accent,
    ),
  );
}

class _NeededBySheet extends StatefulWidget {
  const _NeededBySheet({
    required this.title,
    required this.initial,
    required this.first,
    required this.last,
    required this.accent,
  });

  final String title;
  final DateTime? initial;
  final DateTime first;
  final DateTime last;
  final Color accent;

  @override
  State<_NeededBySheet> createState() => _NeededBySheetState();
}

class _NeededBySheetState extends State<_NeededBySheet> {
  late DateTime? _value = widget.initial;

  @override
  Widget build(BuildContext context) {
    final quick = <(String, DateTime)>[
      ('Today', widget.first),
      ('Tomorrow', widget.first.add(const Duration(days: 1))),
      ('In 3 days', widget.first.add(const Duration(days: 3))),
      ('In 1 week', widget.first.add(const Duration(days: 7))),
    ];
    final value = _value;
    return _PickerSheet(
      title: widget.title,
      accent: widget.accent,
      confirmLabel: 'Set date',
      onConfirm: value == null ? null : () => Navigator.of(context).pop(value),
      summary: Text(
        value == null
            ? 'Pick a quick choice or a day on the calendar.'
            : DateFormat('EEEE, MMMM d, y').format(value),
        style: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          color: value == null ? Colors.grey.shade700 : widget.accent,
        ),
      ),
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (label, date) in quick)
                ChoiceChip(
                  label: Text(label),
                  selected: value == date,
                  selectedColor: widget.accent.withValues(alpha: 0.15),
                  labelStyle: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: value == date ? widget.accent : Colors.black87,
                  ),
                  side: BorderSide(
                    color: value == date ? widget.accent : Colors.grey.shade300,
                  ),
                  onSelected: (_) => setState(() => _value = date),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Theme(
            data: Theme.of(context).copyWith(
              colorScheme: Theme.of(context).colorScheme.copyWith(
                primary: widget.accent,
                onPrimary: Colors.white,
              ),
            ),
            child: SizedBox(
              height: 300,
              child: CalendarDatePicker(
                // Rebuilt when a quick choice moves the selection.
                key: ValueKey(value),
                initialDate: value,
                currentDate: widget.first,
                firstDate: widget.first,
                lastDate: widget.last,
                onDateChanged: (d) => setState(() => _value = _day(d)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
